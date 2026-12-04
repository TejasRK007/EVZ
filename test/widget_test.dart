import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/utils/geo_utils.dart';
import 'package:terron/features/gps_mapping/gps_mapping_screen.dart';
import 'package:terron/main.dart';

void main() {
  testWidgets('TERRON app renders on standard phone (390x844)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TerronApp());
    expect(find.byType(TerronApp), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('TERRON app renders on narrow screen (320x568) without pixel overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320 * 2, 568 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TerronApp());
    expect(find.byType(TerronApp), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('TERRON app renders on tablet view (800x1280)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800 * 2, 1280 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TerronApp());
    expect(find.byType(TerronApp), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('TerronState handles demo data, authentication, and farm calculations', (WidgetTester tester) async {
    final state = TerronState.instance;
    expect(state.farms.isNotEmpty, isTrue);
    expect(state.batches.isNotEmpty, isTrue);

    // Test farm stats
    expect(state.farms.length, greaterThan(0));
    expect(state.totalAreaHa, greaterThan(0));
    expect(state.totalCarbonOffsetTons, greaterThan(0));

    // Test user profile switching
    state.setUserProfile(name: 'Inspector Jane', email: 'jane@eudr.eu', role: 'EUDR Lead Inspector');
    expect(state.userName, 'Inspector Jane');
    expect(state.userEmail, 'jane@eudr.eu');
    expect(state.userRole, 'EUDR Lead Inspector');
  });

  test('GeoUtils calculates geodesic walking distance, perimeter, and area accurately', () {
    // Approx 100m x 100m square near equator (~1.0 ha, ~400m perimeter)
    const p1 = LatLng(0.0, 36.9000);
    const p2 = LatLng(0.0, 36.9009); // ~100.1 m east
    const p3 = LatLng(0.0009, 36.9009); // ~100.1 m north
    const p4 = LatLng(0.0009, 36.9000); // ~100.1 m west

    final walkDist = GeoUtils.calculateWalkingDistanceMeters([p1, p2, p3, p4]);
    final perimeter = GeoUtils.calculatePerimeterMeters([p1, p2, p3, p4], closed: true);
    final areaHa = GeoUtils.calculatePolygonAreaHa([p1, p2, p3, p4]);
    final areaSqM = GeoUtils.calculatePolygonAreaSqMeters([p1, p2, p3, p4]);

    // Walking distance is 3 sides (~300m); closed perimeter is 4 sides (~400m)
    expect(walkDist, inInclusiveRange(295.0, 305.0));
    expect(perimeter, inInclusiveRange(395.0, 405.0));
    expect(perimeter, greaterThan(walkDist));
    expect(areaHa, inInclusiveRange(0.98, 1.03));
    expect(areaSqM, closeTo(areaHa * 10000.0, 0.01));
    expect(GeoUtils.haToAcres(1.0), closeTo(2.47105381, 0.0001));
    expect(GeoUtils.calculatePolygonAreaHa([p1, p2]), 0.0);
  });

  test('TerronState.updateFarmBoundary persists geometry & does not repeatedly inflate progress', () async {
    final state = TerronState.instance;
    final farm = Farm(
      id: 'FRM-TEST-GPS',
      name: 'Test GPS Parcel',
      ownerName: 'Test Farmer',
      phone: '+254700000000',
      cropType: 'Coffee',
      county: 'Nyeri',
      subCounty: 'Tetu',
      village: 'Karogoto',
      landRef: 'L.R. 101/1',
      areaHa: 0.0,
      progress: 0.35,
      polygon: const [],
      registeredDate: DateTime(2025, 1, 1),
    );
    state.addFarm(farm);

    const poly = [
      LatLng(-0.4200, 36.9400),
      LatLng(-0.4200, 36.9410),
      LatLng(-0.4210, 36.9410),
      LatLng(-0.4210, 36.9400),
    ];
    final areaHa = GeoUtils.calculatePolygonAreaHa(poly);
    final perimeter = GeoUtils.calculatePerimeterMeters(poly);
    final walkDist = GeoUtils.calculateWalkingDistanceMeters(poly);

    await state.updateFarmBoundary(
      farmId: farm.id,
      polygon: poly,
      areaHa: areaHa,
      perimeterMeters: perimeter,
      walkingDistanceMeters: walkDist,
      gpsAccuracyMeters: 6.5,
      boundaryRecordedAt: DateTime(2025, 1, 2),
    );

    final updated = state.getFarmById(farm.id)!;
    expect(updated.polygon.length, 4);
    expect(updated.areaHa, closeTo(areaHa, 0.0001));
    expect(updated.perimeterMeters, closeTo(perimeter, 0.01));
    expect(updated.walkingDistanceMeters, closeTo(walkDist, 0.01));
    expect(updated.gpsAccuracyMeters, 6.5);
    expect(updated.progress, 0.65);

    // Re-saving an already mapped boundary must not inflate progress further
    await state.updateFarmBoundary(
      farmId: farm.id,
      polygon: poly,
      areaHa: areaHa,
      perimeterMeters: perimeter,
      walkingDistanceMeters: walkDist,
    );
    expect(state.getFarmById(farm.id)!.progress, 0.65);
  });

  testWidgets('GpsMappingScreen selects initialFarmId and renders cleanly on narrow & standard viewports', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320 * 2, 568 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: GpsMappingScreen(initialFarmId: 'FRM-002'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('Green Valley Tea B'), findsOneWidget);
    expect(find.text('Start Walking'), findsOneWidget);
    expect(find.text('Current Location'), findsOneWidget);
    expect(find.text('Manual Drawing'), findsOneWidget);
    expect(find.text('Walking Dist'), findsOneWidget);
    expect(find.text('Perimeter'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('GpsMappingScreen renders OpenStreetMap without GOOGLE_MAPS_CONFIGURED and supports manual drawing & map controls', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: GpsMappingScreen(initialFarmId: 'FRM-002'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Renders OpenStreetMap immediately without any Google Maps setup gate
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(TileLayer), findsOneWidget);
    expect(find.byType(PolygonLayer), findsOneWidget);
    expect(find.byType(PolylineLayer), findsOneWidget);
    expect(find.byType(MarkerLayer), findsOneWidget);
    expect(find.text('Google Maps setup required'), findsNothing);
    expect(find.text('© OpenStreetMap'), findsOneWidget);

    // Map interaction buttons exist & respond
    expect(find.byTooltip('Zoom In'), findsOneWidget);
    expect(find.byTooltip('Zoom Out'), findsOneWidget);
    expect(find.byTooltip('Recenter on current GPS location'), findsOneWidget);
    expect(find.byTooltip('Fit boundary on screen'), findsOneWidget);
    expect(find.byTooltip('Toggle satellite view'), findsOneWidget);

    await tester.tap(find.byTooltip('Zoom In'));
    await tester.pump();
    await tester.tap(find.byTooltip('Zoom Out'));
    await tester.pump();
    await tester.tap(find.byTooltip('Fit boundary on screen'));
    await tester.pump();

    // Toggle satellite layer
    await tester.tap(find.byTooltip('Toggle satellite view'));
    await tester.pump();
    expect(find.text('© Esri World Imagery'), findsOneWidget);

    // Manual drawing mode works without Google Maps key/flag
    await tester.tap(find.text('Manual Drawing'));
    await tester.pump();
    expect(find.text('Done Drawing'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);

    // Clear existing polygon points, then tap map 3 times to draw a triangle
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('0'), findsOneWidget);

    // Re-enter manual drawing after clear
    await tester.tap(find.text('Manual Drawing'));
    await tester.pump();

    final mapCenter = tester.getCenter(find.byType(FlutterMap));
    await tester.tapAt(Offset(mapCenter.dx - 40, mapCenter.dy - 60));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(Offset(mapCenter.dx + 40, mapCenter.dy - 60));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(Offset(mapCenter.dx, mapCenter.dy - 110));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3'), findsOneWidget);

    // Undo removes last point
    await tester.tap(find.byTooltip('Undo last point'));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);

    // Add 3rd point again and finish drawing -> Completed state
    await tester.tapAt(Offset(mapCenter.dx, mapCenter.dy - 110));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Done Drawing'));
    await tester.pump();
    expect(find.text('COMPLETED'), findsOneWidget);
    expect(find.text('Save Boundary'), findsOneWidget);
  });
}
