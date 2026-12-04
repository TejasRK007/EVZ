import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:terron/core/models/carbon_footprint.dart';
import 'package:terron/core/models/deforestation_analysis.dart';
import 'package:terron/core/services/carbon_calculator_engine.dart';
import 'package:terron/core/services/deforestation_service.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/features/carbon_footprint/farm_carbon_footprint_screen.dart';
import 'package:terron/features/deforestation_risk/deforestation_risk_screen.dart';
import 'package:terron/features/farm_registration/farm_detail_screen.dart';

void main() {
  test('CarbonCalculatorEngine matches independent IPCC 2019 / AR6 / CEA India calculations', () {
    const inputs = CarbonFootprintInputs(
      farmId: 'FRM-IN-01',
      areaHa: 2.0,
      cropType: 'Coffee',
      fertilizerType: 'Urea (46% N)',
      fertilizerKgPerApplication: 100.0,
      fertilizerApplicationsPerYear: 2,
      irrigationMethod: 'Electric Grid Pump',
      electricityKwhPerYear: 1000.0,
      gridRegionId: 'india_cea_2024',
      dieselLitresPerYear: 100.0,
      limestoneKgPerYear: 100.0,
    );

    final record = CarbonCalculatorEngine.calculate(
      inputs,
      now: DateTime(2026, 1, 15),
    );

    // 200 kg Urea => 92 kg N
    // Direct N2O: 92 * 0.01 * (44/28) * 273 = 394.68 kg CO2e
    // Indirect N2O: 92 * (0.11*0.01 + 0.24*0.011) * (44/28) * 273 = 147.6102857 kg CO2e
    // Urea CO2: 200 * 0.20 * (44/12) = 146.6666667 kg CO2e
    // Fertilizer total = 688.9569524 kg CO2e
    // Electricity (India CEA 2024): 1000 * 0.727 = 727.0 kg CO2e
    // Diesel (IPCC 2006 + AR6): 100 * 2.962958664 = 296.2958664 kg CO2e
    // Limestone: 100 * 0.12 * (44/12) = 44.0 kg CO2e
    // Total = 1756.2528188 kg CO2e
    final fert = record.categories.firstWhere((c) => c.key == 'fertilizer');
    final elec = record.categories.firstWhere((c) => c.key == 'electricity');
    final diesel = record.categories.firstWhere((c) => c.key == 'diesel');
    final other = record.categories.firstWhere((c) => c.key == 'other');

    expect(fert.status, CategoryCalculationStatus.calculated);
    expect(fert.kgCo2e, closeTo(688.957, 0.01));
    expect(elec.kgCo2e, closeTo(727.0, 0.01));
    expect(diesel.kgCo2e, closeTo(296.296, 0.01));
    expect(other.kgCo2e, closeTo(44.0, 0.01));
    expect(record.totalKgCo2e, closeTo(1756.253, 0.02));
    expect(record.totalTonnesCo2e, closeTo(1.75625, 0.0001));
    expect(record.emissionsPerHaKg, closeTo(878.126, 0.02));
    expect(record.dataCompletenessPct, 100.0);
    expect(record.unavailableCategories, isEmpty);
    expect(record.emissionFactorsUsed.length, greaterThanOrEqualTo(5));
    expect(record.recommendations, isNotEmpty);

    // Round-trip serialization check for Firestore
    final restored = CarbonFootprintRecord.fromMap(record.toMap());
    expect(restored.calculationId, record.calculationId);
    expect(restored.totalKgCo2e, closeTo(record.totalKgCo2e, 0.001));
    expect(restored.inputs.gridRegionId, 'india_cea_2024');
  });

  test('CarbonCalculatorEngine marks missing inputs as unavailable instead of zero', () {
    const inputs = CarbonFootprintInputs(
      farmId: 'FRM-MISSING',
      areaHa: 1.5,
      cropType: 'Tea',
      fertilizerType: 'Urea (46% N)',
      fertilizerUnknown: true,
      irrigationMethod: 'Electric Grid Pump',
      electricityKwhPerYear: null,
      dieselLitresPerYear: 0.0,
    );

    final record = CarbonCalculatorEngine.calculate(inputs);
    final fert = record.categories.firstWhere((c) => c.key == 'fertilizer');
    final elec = record.categories.firstWhere((c) => c.key == 'electricity');
    final diesel = record.categories.firstWhere((c) => c.key == 'diesel');

    expect(fert.status, CategoryCalculationStatus.unavailable);
    expect(fert.kgCo2e, isNull);
    expect(elec.status, CategoryCalculationStatus.unavailable);
    expect(elec.kgCo2e, isNull);
    expect(diesel.status, CategoryCalculationStatus.calculated);
    expect(diesel.kgCo2e, 0.0);
    expect(record.availableCoreCategories, 1);
    expect(record.totalCoreCategories, 3);
    expect(record.dataCompletenessPct, closeTo(33.33, 0.1));
    expect(record.unavailableCategories, containsAll(['Fertilizer Usage', 'Irrigation Electricity']));
  });

  test('DeforestationService parses real backend payload & handles offline fallback as Yellow', () async {
    final farm = Farm(
      id: 'FRM-IN-COORG',
      name: 'Coorg Arabica Estate',
      ownerName: 'Ramesh Rao',
      phone: '+91 9800000000',
      cropType: 'Coffee',
      county: 'Kodagu',
      subCounty: 'Madikeri',
      village: 'Galibeedu',
      landRef: 'SY-42/1',
      areaHa: 19.7,
      polygon: const [
        LatLng(12.418, 75.738),
        LatLng(12.418, 75.742),
        LatLng(12.422, 75.742),
        LatLng(12.422, 75.738),
      ],
      registeredDate: DateTime(2025, 1, 1),
    );

    late Map<String, dynamic> capturedBody;
    final successClient = MockClient((request) async {
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'farmId': 'FRM-IN-COORG',
          'analyzedAt': '2026-12-05T00:00:00Z',
          'totalFarmAreaSqM': 197000.0,
          'totalFarmAreaHa': 19.7,
          'historicalForestAreaSqM': 20685.0,
          'historicalForestAreaHa': 2.0685,
          'historicalForestPct': 10.5,
          'post2020LossDetected': false,
          'affectedAreaSqM': 0.0,
          'affectedAreaHa': 0.0,
          'affectedPercentage': 0.0,
          'lossByYearHa': {'2021': 0.0, '2022': 0.0, '2023': 0.0, '2024': 0.0},
          'lossCrossTab': {'treeCoverHa': 0.0, 'mangrovesHa': 0.0, 'croplandHa': 0.0, 'otherLandCoverHa': 0.0, 'unclassifiedHa': 0.0},
          'eudrOutcome': 'green',
          'statusHeadline': 'No qualifying post-2020 deforestation detected in the available datasets.',
          'statusReason': 'ESA WorldCover 2020 indicates 10.5% pre-cutoff tree cover with 0.00 ha post-2020 loss.',
          'confidence': 'High',
          'limitations': ['Preliminary screening only.'],
          'eudrDisclaimer': 'Preliminary deforestation-risk assessment only.',
          'esa2020Breakdown': [{'code': 10, 'label': 'Tree cover', 'areaSqM': 20685, 'areaHa': 2.0685, 'percentage': 10.5}],
          'esa2021Breakdown': [{'code': 10, 'label': 'Tree cover', 'areaSqM': 20685, 'areaHa': 2.0685, 'percentage': 10.5}],
          'observationCells': [
            {
              'bounds': [
                [12.418, 75.738],
                [12.4181, 75.7381],
              ],
              'kind': 'historical_tree_cover',
              'year': 2020,
              'dataset': 'ESA WorldCover 2020 (v100)',
            },
          ],
          'datasets': [],
          'coveragePct': 100.0,
          'coverageBreakdown': {'esa2020Pct': 100.0, 'esa2021Pct': 100.0, 'hansenPct': 100.0},
          'crsVerified': ['EPSG:4326'],
        }),
        200,
      );
    });

    final okResult = await DeforestationService.analyzeFarm(
      farm: farm,
      client: successClient,
      baseUrl: 'http://localhost:8000',
    );
    expect(capturedBody['farmId'], 'FRM-IN-COORG');
    expect((capturedBody['polygon'] as List).length, 4);
    expect(okResult.eudrOutcome, EudrOutcome.green);
    expect(okResult.historicalForestPct, 10.5);
    expect(okResult.observationCells.length, 1);
    expect(okResult.isOfflineOrBackendUnavailable, isFalse);

    // Offline / Backend unavailable must return YELLOW and never fabricate zero deforestation
    final offlineClient = MockClient((_) async => throw Exception('Connection refused'));
    final offlineResult = await DeforestationService.analyzeFarm(
      farm: farm,
      client: offlineClient,
      baseUrl: 'http://localhost:8000',
    );
    expect(offlineResult.eudrOutcome, EudrOutcome.yellow);
    expect(offlineResult.isOfflineOrBackendUnavailable, isTrue);
    expect(offlineResult.post2020LossDetected, isNull);
    expect(offlineResult.affectedAreaHa, isNull);
  });

  test('TerronState retains multiple non-overwritten deforestation & carbon history records', () async {
    final state = TerronState.instance;
    const farmId = 'FRM-001';

    final def1 = DeforestationAnalysisModel(
      analysisId: 'DEF-H1',
      farmId: farmId,
      analyzedAt: DateTime(2026, 1, 1),
      totalFarmAreaSqM: 250000,
      totalFarmAreaHa: 25.0,
      eudrOutcome: EudrOutcome.green,
      statusHeadline: 'No qualifying post-2020 deforestation detected.',
      statusReason: 'Run 1',
      confidence: 'High',
      eudrDisclaimer: 'Preliminary only.',
      coveragePct: 100.0,
    );
    final def2 = DeforestationAnalysisModel(
      analysisId: 'DEF-H2',
      farmId: farmId,
      analyzedAt: DateTime(2026, 2, 1),
      totalFarmAreaSqM: 250000,
      totalFarmAreaHa: 25.0,
      eudrOutcome: EudrOutcome.red,
      statusHeadline: 'Potential post-2020 forest conversion detected.',
      statusReason: 'Run 2',
      affectedAreaHa: 0.4,
      affectedPercentage: 1.6,
      confidence: 'Moderate',
      eudrDisclaimer: 'Preliminary only.',
      coveragePct: 100.0,
    );

    await state.saveDeforestationAnalysis(def1);
    await state.saveDeforestationAnalysis(def2);
    final defHistory = state.deforestationHistoryForFarm(farmId);
    expect(defHistory.length, greaterThanOrEqualTo(2));
    expect(defHistory.any((e) => e.analysisId == 'DEF-H1'), isTrue);
    expect(defHistory.any((e) => e.analysisId == 'DEF-H2'), isTrue);

    final cf1 = CarbonCalculatorEngine.calculate(
      const CarbonFootprintInputs(
        farmId: farmId,
        areaHa: 25.0,
        cropType: 'Coffee',
        fertilizerType: 'Urea (46% N)',
        fertilizerKgPerApplication: 100,
        fertilizerApplicationsPerYear: 1,
        irrigationMethod: 'Rain-fed (No irrigation)',
        dieselLitresPerYear: 50,
      ),
      calculationId: 'CF-H1',
    );
    final cf2 = CarbonCalculatorEngine.calculate(
      const CarbonFootprintInputs(
        farmId: farmId,
        areaHa: 25.0,
        cropType: 'Coffee',
        fertilizerType: 'Urea (46% N)',
        fertilizerKgPerApplication: 200,
        fertilizerApplicationsPerYear: 2,
        irrigationMethod: 'Rain-fed (No irrigation)',
        dieselLitresPerYear: 100,
      ),
      calculationId: 'CF-H2',
    );

    await state.saveCarbonFootprint(cf1);
    await state.saveCarbonFootprint(cf2);
    final cfHistory = state.carbonFootprintHistoryForFarm(farmId);
    expect(cfHistory.length, greaterThanOrEqualTo(2));
    expect(cfHistory.any((e) => e.calculationId == 'CF-H1'), isTrue);
    expect(cfHistory.any((e) => e.calculationId == 'CF-H2'), isTrue);
  });

  testWidgets('FarmDetailScreen, DeforestationRiskScreen & FarmCarbonFootprintScreen render cleanly on narrow Android viewport', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320 * 2, 568 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: FarmDetailScreen(farmId: 'FRM-001')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Deforestation Risk Analysis'), findsOneWidget);
    expect(find.text('Farm Carbon Footprint'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: DeforestationRiskScreen(initialFarmId: 'FRM-001')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Deforestation Risk Analysis'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.textContaining('Green: No potential post-2020'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: FarmCarbonFootprintScreen(initialFarmId: 'FRM-001')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Farm Carbon Footprint'), findsOneWidget);
    expect(find.text('Agricultural Activity Inputs'), findsOneWidget);

    // Enter fertilizer & diesel and run calculation in UI
    await tester.enterText(find.widgetWithText(TextFormField, 'e.g. 100'), '120');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tractors, machinery, diesel pumps (0 if none)'),
      '60',
    );
    final calcButton = find.text('Recalculate & Save New Entry').evaluate().isNotEmpty
        ? find.text('Recalculate & Save New Entry')
        : find.text('Calculate & Save Carbon Footprint');
    await tester.ensureVisible(calcButton);
    await tester.tap(calcButton);
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Carbon Footprint Summary'), findsOneWidget);
    expect(find.text('Sustainability Recommendations'), findsOneWidget);
    expect(find.text('Documented Methodology & Emission Factors'), findsOneWidget);
  });
}
