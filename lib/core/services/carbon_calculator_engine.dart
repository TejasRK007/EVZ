import 'package:terron/core/models/carbon_footprint.dart';

class FertilizerSpec {
  final String label;
  final double nitrogenFraction;
  final bool isUrea;
  final bool isOrganic;
  final bool isNone;

  const FertilizerSpec({
    required this.label,
    required this.nitrogenFraction,
    this.isUrea = false,
    this.isOrganic = false,
    this.isNone = false,
  });
}

class CarbonCalculatorEngine {
  CarbonCalculatorEngine._();

  // Molecular weight conversion factors
  static const double n2oNToN2o = 44.0 / 28.0;
  static const double cToCo2 = 44.0 / 12.0;

  // IPCC AR6 WG1 Ch. 7 (2021) GWP100 values
  static const double gwpN2oAr6 = 273.0;
  static const double gwpCh4FossilAr6 = 29.8;
  static const double gwpCh4BiogenicAr6 = 27.0;

  // IPCC 2019 Refinement to 2006 IPCC Guidelines, Vol. 4, Ch. 11
  static const double ipccEf1DirectN2o = 0.010; // kg N2O-N / kg N
  static const double ipccFracGasfSynthetic = 0.11; // kg volatilized N / kg N
  static const double ipccFracGasmOrganic = 0.21; // kg volatilized N / kg N
  static const double ipccEf4Deposition = 0.010; // kg N2O-N / kg volatilized N
  static const double ipccFracLeach = 0.24; // kg N leached / kg N
  static const double ipccEf5Leaching = 0.011; // kg N2O-N / kg N leached
  static const double ipccUreaCarbonEf = 0.20; // kg C / kg urea

  // IPCC 2006 Vol. 2 Ch. 2 & 3 Stationary/Off-road Fuel Combustion (AR6 GWP)
  // Diesel: density 0.84 kg/L, NCV 43.0 TJ/Gg -> 0.00003612 TJ/L
  // CO2: 74,100 kg/TJ = 2.676492 kg/L; CH4: 4.15 kg/TJ; N2O: 28.6 kg/TJ
  static const double dieselKgCo2ePerLitre =
      0.84 * 1e-6 * 43.0 * (74100.0 + 4.15 * gwpCh4FossilAr6 + 28.6 * gwpN2oAr6);

  // Petrol/Gasoline: density 0.74 kg/L, NCV 44.3 TJ/Gg
  // CO2: 69,300 kg/TJ; CH4: 10.0 kg/TJ; N2O: 2.0 kg/TJ
  static const double petrolKgCo2ePerLitre =
      0.74 * 1e-6 * 44.3 * (69300.0 + 10.0 * gwpCh4FossilAr6 + 2.0 * gwpN2oAr6);

  // LPG: NCV 47.3 TJ/Gg = 0.0000473 TJ/kg
  // CO2: 63,100 kg/TJ; CH4: 5.0 kg/TJ; N2O: 0.1 kg/TJ
  static const double lpgKgCo2ePerKg =
      1e-6 * 47.3 * (63100.0 + 5.0 * gwpCh4FossilAr6 + 0.1 * gwpN2oAr6);

  // IPCC 2006 / 2019 Vol. 4 Ch. 11 Lime EF
  static const double limestoneCarbonEf = 0.12; // kg C / kg CaCO3 -> 0.44 kg CO2/kg

  // IPCC 2006 Vol. 4 Ch. 2 Table 2.5 Crop Residue Burning (non-CO2 only)
  static const double residueBurnCh4KgPerKgDm = 0.0027;
  static const double residueBurnN2oKgPerKgDm = 0.00007;

  // IPCC 2019 Vol. 4 Ch. 5 Table 5.11 Rice Cultivation Methane
  static const double riceBaselineCh4KgPerHaDay = 1.19;

  static const Map<String, FertilizerSpec> fertilizerTypes = {
    'Urea (46% N)': FertilizerSpec(
      label: 'Urea (46% N)',
      nitrogenFraction: 0.46,
      isUrea: true,
    ),
    'CAN (26% N)': FertilizerSpec(
      label: 'CAN (26% N)',
      nitrogenFraction: 0.26,
    ),
    'DAP (18% N)': FertilizerSpec(
      label: 'DAP (18% N)',
      nitrogenFraction: 0.18,
    ),
    'NPK 17-17-17 (17% N)': FertilizerSpec(
      label: 'NPK 17-17-17 (17% N)',
      nitrogenFraction: 0.17,
    ),
    'NPK 23-23-0 (23% N)': FertilizerSpec(
      label: 'NPK 23-23-0 (23% N)',
      nitrogenFraction: 0.23,
    ),
    'Ammonium Sulfate (21% N)': FertilizerSpec(
      label: 'Ammonium Sulfate (21% N)',
      nitrogenFraction: 0.21,
    ),
    'Organic Compost / Manure (~1.5% N)': FertilizerSpec(
      label: 'Organic Compost / Manure (~1.5% N)',
      nitrogenFraction: 0.015,
      isOrganic: true,
    ),
    'None Applied': FertilizerSpec(
      label: 'None Applied',
      nitrogenFraction: 0.0,
      isNone: true,
    ),
  };

  static const List<String> irrigationMethods = [
    'Rain-fed (No irrigation)',
    'Gravity / Canal (No pump)',
    'Solar-powered Pump',
    'Electric Grid Pump',
    'Diesel Pump',
  ];

  static const List<String> otherFuelTypes = [
    'None',
    'Petrol / Gasoline (litres)',
    'LPG (kg)',
  ];

  static const List<String> riceWaterRegimes = [
    'Continuously flooded',
    'Intermittent (single aeration)',
    'Intermittent (multiple aeration)',
  ];

  static const Map<String, EmissionFactorSpec> gridEmissionFactors = {
    'india_cea_2024': EmissionFactorSpec(
      id: 'grid_india_cea_2024',
      name: 'India National Grid Electricity (Weighted Average incl. RE)',
      value: 0.727,
      unit: 'kg CO2/kWh',
      source: 'Central Electricity Authority (CEA) CO2 Baseline Database v20.0',
      referenceYear: 'FY 2023–24 (Published Dec 2024)',
      geographicApplicability: 'India (All synchronized regional grids)',
      assumptionsAndLimitations:
          'Generation-weighted average factor (0.727 tCO2/MWh) including renewable energy; '
          'Scope 2 location-based CO2 intensity (excludes upstream T&D losses).',
    ),
    'india_cea_2023': EmissionFactorSpec(
      id: 'grid_india_cea_2023',
      name: 'India National Grid Electricity (Weighted Average incl. RE)',
      value: 0.716,
      unit: 'kg CO2/kWh',
      source: 'Central Electricity Authority (CEA) CO2 Baseline Database v20.0',
      referenceYear: 'FY 2022–23 (Published Dec 2024)',
      geographicApplicability: 'India (All synchronized regional grids)',
      assumptionsAndLimitations:
          'Historical FY 2022–23 generation-weighted average factor (0.716 tCO2/MWh).',
    ),
    'kenya_epra_2025': EmissionFactorSpec(
      id: 'grid_kenya_epra_2025',
      name: 'Kenya National Grid Electricity',
      value: 0.053,
      unit: 'kg CO2/kWh',
      source: 'Energy and Petroleum Regulatory Authority (EPRA) Kenya',
      referenceYear: 'FY 2025/26',
      geographicApplicability: 'Kenya National Grid',
      assumptionsAndLimitations:
          'Reflects high geothermal, hydro, and wind share (~53 g CO2/kWh); thermal backup dispatch can cause seasonal variance.',
    ),
  };

  static const EmissionFactorSpec _efDirectN2o = EmissionFactorSpec(
    id: 'ipcc_2019_ef1',
    name: 'Direct Soil N2O Emission Factor (EF1)',
    value: ipccEf1DirectN2o,
    unit: 'kg N2O-N / kg N applied',
    source: 'IPCC 2019 Refinement to 2006 Guidelines, Vol. 4, Ch. 11 (Table 11.1)',
    referenceYear: '2019',
    geographicApplicability: 'Global Tier-1 default (all climates)',
    assumptionsAndLimitations:
        'Aggregated global default (0.010); wet climates may reach 0.016 and dry climates 0.005.',
  );

  static const EmissionFactorSpec _efIndirectN2o = EmissionFactorSpec(
    id: 'ipcc_2019_ef4_ef5',
    name: 'Indirect N2O Volatilization & Leaching (EF4=0.010, EF5=0.011)',
    value: 0.00374,
    unit: 'kg N2O-N / kg synthetic N (combined Frac_GASF*EF4 + Frac_LEACH*EF5)',
    source:
        'IPCC 2019 Refinement Vol. 4, Ch. 11 (Tables 11.2 & 11.3; Frac_GASF=0.11, Frac_LEACH=0.24)',
    referenceYear: '2019',
    geographicApplicability: 'Global / Wet-Tropical leaching regime default',
    assumptionsAndLimitations:
        'Assumes 11% volatilization for synthetic N (21% organic) and 24% leaching/runoff fraction.',
  );

  static const EmissionFactorSpec _efUreaCo2 = EmissionFactorSpec(
    id: 'ipcc_urea_co2',
    name: 'Urea Hydrolysis CO2 Emission Factor',
    value: ipccUreaCarbonEf * cToCo2,
    unit: 'kg CO2 / kg Urea',
    source: 'IPCC 2006 / 2019 Refinement Vol. 4, Ch. 11 (Eq. 11.13; EF=0.20 kg C/kg)',
    referenceYear: '2006 / 2019',
    geographicApplicability: 'Global Tier-1 default',
    assumptionsAndLimitations:
        'Applied strictly to Urea mass only to avoid double-counting on non-urea fertilizers.',
  );

  static const EmissionFactorSpec _efGwpN2o = EmissionFactorSpec(
    id: 'ipcc_ar6_n2o_gwp',
    name: 'Nitrous Oxide (N2O) 100-year GWP',
    value: gwpN2oAr6,
    unit: 'kg CO2e / kg N2O',
    source: 'IPCC Sixth Assessment Report (AR6) WG1, Chapter 7',
    referenceYear: '2021',
    geographicApplicability: 'Global',
    assumptionsAndLimitations: '100-year time horizon (GWP100 = 273).',
  );

  static const EmissionFactorSpec _efDiesel = EmissionFactorSpec(
    id: 'ipcc_diesel_offroad',
    name: 'Agricultural Off-road Diesel Combustion (CO2 + CH4 + N2O)',
    value: dieselKgCo2ePerLitre,
    unit: 'kg CO2e / litre',
    source: 'IPCC 2006 Guidelines Vol. 2, Ch. 2 & 3 (with AR6 GWP100)',
    referenceYear: '2006 (AR6 GWP 2021)',
    geographicApplicability: 'Global mobile/off-road agricultural diesel',
    assumptionsAndLimitations:
        'Uses diesel density 0.84 kg/L, NCV 43.0 TJ/Gg, CO2 74,100 kg/TJ, CH4 4.15 kg/TJ, N2O 28.6 kg/TJ (Scope 1 tank-to-wheel).',
  );

  static const EmissionFactorSpec _efPetrol = EmissionFactorSpec(
    id: 'ipcc_petrol_offroad',
    name: 'Petrol / Gasoline Off-road Combustion (CO2 + CH4 + N2O)',
    value: petrolKgCo2ePerLitre,
    unit: 'kg CO2e / litre',
    source: 'IPCC 2006 Guidelines Vol. 2, Ch. 2 & 3 (with AR6 GWP100)',
    referenceYear: '2006 (AR6 GWP 2021)',
    geographicApplicability: 'Global off-road gasoline equipment',
    assumptionsAndLimitations:
        'Uses gasoline density 0.74 kg/L, NCV 44.3 TJ/Gg, CO2 69,300 kg/TJ.',
  );

  static const EmissionFactorSpec _efLpg = EmissionFactorSpec(
    id: 'ipcc_lpg',
    name: 'LPG Fuel Combustion (CO2 + CH4 + N2O)',
    value: lpgKgCo2ePerKg,
    unit: 'kg CO2e / kg',
    source: 'IPCC 2006 Guidelines Vol. 2, Ch. 2 (with AR6 GWP100)',
    referenceYear: '2006 (AR6 GWP 2021)',
    geographicApplicability: 'Global stationary/agricultural LPG',
    assumptionsAndLimitations: 'Uses LPG NCV 47.3 TJ/Gg, CO2 63,100 kg/TJ.',
  );

  static const EmissionFactorSpec _efLimestone = EmissionFactorSpec(
    id: 'ipcc_lime_caco3',
    name: 'Agricultural Limestone (CaCO3) Application CO2',
    value: limestoneCarbonEf * cToCo2,
    unit: 'kg CO2 / kg limestone',
    source: 'IPCC 2006 / 2019 Refinement Vol. 4, Ch. 11 (Eq. 11.12)',
    referenceYear: '2006 / 2019',
    geographicApplicability: 'Global Tier-1 default',
    assumptionsAndLimitations:
        'Assumes pure calcitic limestone (12% C mass); dolomite has slightly higher C content (~13%).',
  );

  static const EmissionFactorSpec _efResidueBurn = EmissionFactorSpec(
    id: 'ipcc_residue_burn',
    name: 'Crop Residue Burning Non-CO2 (CH4 + N2O)',
    value: residueBurnCh4KgPerKgDm * gwpCh4BiogenicAr6 +
        residueBurnN2oKgPerKgDm * gwpN2oAr6,
    unit: 'kg CO2e / kg dry matter burned',
    source: 'IPCC 2006 Guidelines Vol. 4, Ch. 2 (Table 2.5) + AR6 GWP100',
    referenceYear: '2006 (AR6 GWP 2021)',
    geographicApplicability: 'Global agricultural residue burning',
    assumptionsAndLimitations:
        'Biogenic CO2 from annual crop residue burning is excluded per IPCC to avoid double-counting.',
  );

  static const EmissionFactorSpec _efRiceCh4 = EmissionFactorSpec(
    id: 'ipcc_2019_rice_ch4',
    name: 'Flooded Rice Cultivation Methane Baseline (EFc)',
    value: riceBaselineCh4KgPerHaDay * gwpCh4BiogenicAr6,
    unit: 'kg CO2e / ha / day (continuously flooded)',
    source:
        'IPCC 2019 Refinement Vol. 4, Ch. 5 (Table 5.11 EFc=1.19 kg CH4/ha/day) + AR6 GWP100 (27.0)',
    referenceYear: '2019 (AR6 GWP 2021)',
    geographicApplicability: 'Global Tier-1 baseline (scaled by SF_w water regime)',
    assumptionsAndLimitations:
        'Water regime scaling SF_w: 1.0 continuously flooded, 0.71 single aeration, 0.55 multiple aeration; country-specific NATCOM/ICAR factors differ by soil/cultivar.',
  );

  static CarbonFootprintRecord calculate(
    CarbonFootprintInputs inputs, {
    DateTime? now,
    String? calculationId,
  }) {
    final timestamp = now ?? DateTime.now();
    final factorsUsed = <EmissionFactorSpec>[];
    final categories = <CarbonCategoryResult>[];
    final unavailable = <String>[];
    final recommendations = <CarbonRecommendation>[];

    // 1. FERTILIZER EMISSIONS
    final fertSpec =
        fertilizerTypes[inputs.fertilizerType] ??
        fertilizerTypes['Urea (46% N)']!;
    if (inputs.fertilizerUnknown) {
      unavailable.add('Fertilizer Usage');
      categories.add(
        const CarbonCategoryResult(
          key: 'fertilizer',
          label: 'Fertilizer Usage',
          status: CategoryCalculationStatus.unavailable,
          detail: 'Marked unknown / unavailable',
          unavailableReason:
              'Fertilizer quantity was marked unavailable; excluded rather than assumed zero.',
        ),
      );
    } else if (fertSpec.isNone) {
      categories.add(
        const CarbonCategoryResult(
          key: 'fertilizer',
          label: 'Fertilizer Usage',
          status: CategoryCalculationStatus.calculated,
          kgCo2e: 0.0,
          detail: 'None applied (0 kg/yr)',
        ),
      );
    } else if (inputs.fertilizerKgPerApplication == null) {
      unavailable.add('Fertilizer Usage');
      categories.add(
        const CarbonCategoryResult(
          key: 'fertilizer',
          label: 'Fertilizer Usage',
          status: CategoryCalculationStatus.unavailable,
          detail: 'Missing fertilizer quantity',
          unavailableReason:
              'Enter kg applied per application (or mark None Applied / 0) to calculate N2O and urea CO2.',
        ),
      );
    } else {
      final apps = inputs.fertilizerApplicationsPerYear < 1
          ? 1
          : inputs.fertilizerApplicationsPerYear;
      final totalFertKg = inputs.fertilizerKgPerApplication! * apps;
      final totalNitrogenKg = totalFertKg * fertSpec.nitrogenFraction;

      final directN2oKg = totalNitrogenKg * ipccEf1DirectN2o * n2oNToN2o;
      final directCo2e = directN2oKg * gwpN2oAr6;

      final fracGas = fertSpec.isOrganic
          ? ipccFracGasmOrganic
          : ipccFracGasfSynthetic;
      final indirectN2oKg =
          totalNitrogenKg *
          (fracGas * ipccEf4Deposition + ipccFracLeach * ipccEf5Leaching) *
          n2oNToN2o;
      final indirectCo2e = indirectN2oKg * gwpN2oAr6;

      final ureaCo2Kg = fertSpec.isUrea
          ? totalFertKg * ipccUreaCarbonEf * cToCo2
          : 0.0;

      final totalFertCo2e = directCo2e + indirectCo2e + ureaCo2Kg;

      factorsUsed.addAll([_efDirectN2o, _efIndirectN2o, _efGwpN2o]);
      if (fertSpec.isUrea) factorsUsed.add(_efUreaCo2);

      categories.add(
        CarbonCategoryResult(
          key: 'fertilizer',
          label: 'Fertilizer Usage',
          status: CategoryCalculationStatus.calculated,
          kgCo2e: totalFertCo2e,
          detail:
              '${totalFertKg.toStringAsFixed(1)} kg/yr ${fertSpec.label} '
              '(${totalNitrogenKg.toStringAsFixed(1)} kg N): '
              'Direct N2O ${directCo2e.toStringAsFixed(1)} kg, '
              'Indirect N2O ${indirectCo2e.toStringAsFixed(1)} kg'
              '${fertSpec.isUrea ? ', Urea CO2 ${ureaCo2Kg.toStringAsFixed(1)} kg' : ''}',
        ),
      );

      if (fertSpec.isUrea && totalFertKg > 0) {
        recommendations.add(
          CarbonRecommendation(
            title: 'Reduce Urea Volatilization & Hydrolysis Losses',
            description:
                'Split urea applications into smaller doses timed with soil moisture, '
                'incorporate lightly into soil rather than surface broadcasting, or consider '
                'replacing a portion with neem-coated urea / organic compost where locally available.',
            category: 'Fertilizer',
            basedOnInput:
                '${totalFertKg.toStringAsFixed(0)} kg/yr of ${fertSpec.label} recorded',
          ),
        );
      }
      if (inputs.areaHa > 0 && (totalNitrogenKg / inputs.areaHa) > 120.0) {
        final rate = totalNitrogenKg / inputs.areaHa;
        recommendations.add(
          CarbonRecommendation(
            title: 'Optimize High Nitrogen Application Rate',
            description:
                'Your applied nitrogen rate is ${rate.toStringAsFixed(1)} kg N/ha/yr. '
                'Conduct soil nitrogen testing before top-dressing to match crop uptake '
                'and avoid excess N2O emissions and nitrate leaching.',
            category: 'Fertilizer',
            basedOnInput:
                '${rate.toStringAsFixed(1)} kg N/ha across ${inputs.areaHa.toStringAsFixed(2)} ha',
          ),
        );
      }
    }

    // 2. IRRIGATION ELECTRICITY EMISSIONS
    final gridSpec =
        gridEmissionFactors[inputs.gridRegionId] ??
        gridEmissionFactors['india_cea_2024']!;
    if (inputs.irrigationMethod == 'Rain-fed (No irrigation)' ||
        inputs.irrigationMethod == 'Gravity / Canal (No pump)' ||
        inputs.irrigationMethod == 'Solar-powered Pump') {
      categories.add(
        CarbonCategoryResult(
          key: 'electricity',
          label: 'Irrigation Electricity',
          status: CategoryCalculationStatus.notApplicable,
          kgCo2e: 0.0,
          detail:
              '0 kg CO2e operational grid electricity (${inputs.irrigationMethod})',
        ),
      );
    } else if (inputs.irrigationMethod == 'Diesel Pump') {
      categories.add(
        const CarbonCategoryResult(
          key: 'electricity',
          label: 'Irrigation Electricity',
          status: CategoryCalculationStatus.notApplicable,
          kgCo2e: 0.0,
          detail: 'Diesel Pump selected — accounted under Diesel Consumption',
        ),
      );
    } else if (inputs.electricityUnknown ||
        inputs.electricityKwhPerYear == null) {
      unavailable.add('Irrigation Electricity');
      categories.add(
        const CarbonCategoryResult(
          key: 'electricity',
          label: 'Irrigation Electricity',
          status: CategoryCalculationStatus.unavailable,
          detail: 'Missing kWh reading for Electric Grid Pump',
          unavailableReason:
              'Electric Grid Pump selected without annual kWh data; marked unavailable rather than assumed zero.',
        ),
      );
    } else {
      final kwh = inputs.electricityKwhPerYear!;
      final elecCo2e = kwh * gridSpec.value;
      factorsUsed.add(gridSpec);
      categories.add(
        CarbonCategoryResult(
          key: 'electricity',
          label: 'Irrigation Electricity',
          status: CategoryCalculationStatus.calculated,
          kgCo2e: elecCo2e,
          detail:
              '${kwh.toStringAsFixed(0)} kWh/yr × ${gridSpec.value} ${gridSpec.unit}',
        ),
      );

      if (kwh > 500) {
        recommendations.add(
          CarbonRecommendation(
            title: 'Improve Electric Pump & Irrigation Scheduling Efficiency',
            description:
                'High grid electricity usage (${kwh.toStringAsFixed(0)} kWh/yr) for pumping '
                'can be lowered through drip/micro-irrigation, fixing pipe leaks, matching '
                'pump sizing to head pressure, or evaluating solar-powered pumping.',
            category: 'Irrigation Electricity',
            basedOnInput:
                '${kwh.toStringAsFixed(0)} kWh/yr on ${inputs.irrigationMethod}',
          ),
        );
      }
    }

    // 3. DIESEL CONSUMPTION EMISSIONS
    if (inputs.dieselUnknown || inputs.dieselLitresPerYear == null) {
      unavailable.add('Diesel Consumption');
      categories.add(
        const CarbonCategoryResult(
          key: 'diesel',
          label: 'Diesel Consumption',
          status: CategoryCalculationStatus.unavailable,
          detail: 'Missing diesel litres/yr',
          unavailableReason:
              'Diesel consumption was not entered (or marked unknown); excluded rather than assumed zero.',
        ),
      );
    } else {
      final litres = inputs.dieselLitresPerYear!;
      final dieselCo2e = litres * dieselKgCo2ePerLitre;
      if (litres > 0) factorsUsed.add(_efDiesel);
      categories.add(
        CarbonCategoryResult(
          key: 'diesel',
          label: 'Diesel Consumption',
          status: CategoryCalculationStatus.calculated,
          kgCo2e: dieselCo2e,
          detail:
              '${litres.toStringAsFixed(1)} L/yr × ${dieselKgCo2ePerLitre.toStringAsFixed(3)} kg CO2e/L',
        ),
      );

      if (litres > 100 || inputs.irrigationMethod == 'Diesel Pump') {
        recommendations.add(
          CarbonRecommendation(
            title: 'Reduce Machinery & Pump Diesel Usage',
            description:
                'Maintain tractor/pump injectors and air filters regularly, combine field '
                'passes where practical (minimum tillage), and assess electric or solar '
                'pumping if diesel is used heavily for irrigation.',
            category: 'Diesel Fuel',
            basedOnInput:
                '${litres.toStringAsFixed(0)} L/yr diesel (${inputs.irrigationMethod})',
          ),
        );
      }
    }

    // 4. OTHER SUPPORTED AGRICULTURAL ACTIVITIES
    double otherCo2e = 0.0;
    final otherParts = <String>[];
    bool anyOtherProvided = false;

    if (inputs.otherFuelType != 'None' &&
        (inputs.otherFuelAmountPerYear ?? 0.0) > 0) {
      anyOtherProvided = true;
      final amt = inputs.otherFuelAmountPerYear!;
      if (inputs.otherFuelType.startsWith('Petrol')) {
        final c = amt * petrolKgCo2ePerLitre;
        otherCo2e += c;
        factorsUsed.add(_efPetrol);
        otherParts.add('Petrol ${amt.toStringAsFixed(1)} L (${c.toStringAsFixed(1)} kg CO2e)');
      } else if (inputs.otherFuelType.startsWith('LPG')) {
        final c = amt * lpgKgCo2ePerKg;
        otherCo2e += c;
        factorsUsed.add(_efLpg);
        otherParts.add('LPG ${amt.toStringAsFixed(1)} kg (${c.toStringAsFixed(1)} kg CO2e)');
      }
    }

    if ((inputs.limestoneKgPerYear ?? 0.0) > 0) {
      anyOtherProvided = true;
      final limeKg = inputs.limestoneKgPerYear!;
      final limeCo2 = limeKg * limestoneCarbonEf * cToCo2;
      otherCo2e += limeCo2;
      factorsUsed.add(_efLimestone);
      otherParts.add('Limestone ${limeKg.toStringAsFixed(0)} kg (${limeCo2.toStringAsFixed(1)} kg CO2e)');
    }

    if ((inputs.residueBurnedKgDmPerYear ?? 0.0) > 0) {
      anyOtherProvided = true;
      final dm = inputs.residueBurnedKgDmPerYear!;
      final burnCo2e = dm *
          (residueBurnCh4KgPerKgDm * gwpCh4BiogenicAr6 +
              residueBurnN2oKgPerKgDm * gwpN2oAr6);
      otherCo2e += burnCo2e;
      factorsUsed.add(_efResidueBurn);
      otherParts.add('Residue burning ${dm.toStringAsFixed(0)} kg DM (${burnCo2e.toStringAsFixed(1)} kg CO2e)');
      recommendations.add(
        CarbonRecommendation(
          title: 'Eliminate Open Crop Residue Burning',
          description:
              'Incorporate crop residues into soil as mulch or compost instead of open '
              'burning to avoid non-CO2 CH4 and N2O emissions and preserve soil organic matter.',
          category: 'Crop Residue',
          basedOnInput: '${dm.toStringAsFixed(0)} kg dry matter burned/yr',
        ),
      );
    }

    if ((inputs.floodedRiceDaysPerYear ?? 0) > 0 && inputs.areaHa > 0) {
      anyOtherProvided = true;
      final days = inputs.floodedRiceDaysPerYear!;
      final sfw = switch (inputs.riceWaterRegime) {
        'Intermittent (single aeration)' => 0.71,
        'Intermittent (multiple aeration)' => 0.55,
        _ => 1.0,
      };
      final riceCh4Kg = inputs.areaHa * days * riceBaselineCh4KgPerHaDay * sfw;
      final riceCo2e = riceCh4Kg * gwpCh4BiogenicAr6;
      otherCo2e += riceCo2e;
      factorsUsed.add(_efRiceCh4);
      otherParts.add(
        'Flooded rice $days d × SF_w=$sfw (${riceCo2e.toStringAsFixed(1)} kg CO2e)',
      );
      if (sfw == 1.0) {
        recommendations.add(
          CarbonRecommendation(
            title: 'Consider Alternate Wetting & Drying (AWD) in Paddy',
            description:
                'Single or multiple mid-season drainage aerations where agronomically '
                'feasible lower anaerobic methane generation compared to continuous flooding.',
            category: 'Rice Cultivation',
            basedOnInput: 'Continuously flooded rice ($days days/yr)',
          ),
        );
      }
    }

    categories.add(
      CarbonCategoryResult(
        key: 'other',
        label: 'Other Fuels & Field Activities',
        status: anyOtherProvided
            ? CategoryCalculationStatus.calculated
            : CategoryCalculationStatus.notApplicable,
        kgCo2e: otherCo2e,
        detail: anyOtherProvided
            ? otherParts.join(' • ')
            : 'No optional fuel, liming, burning, or flooded rice reported',
      ),
    );

    // TOTALS & SHARES
    final totalKgCo2e = categories.fold<double>(
      0.0,
      (sum, c) =>
          sum +
          (c.status == CategoryCalculationStatus.calculated
              ? (c.kgCo2e ?? 0.0)
              : 0.0),
    );
    final totalTonnesCo2e = totalKgCo2e / 1000.0;

    final withShares = categories.map((c) {
      if (c.status != CategoryCalculationStatus.calculated || totalKgCo2e <= 0) {
        return CarbonCategoryResult(
          key: c.key,
          label: c.label,
          status: c.status,
          kgCo2e: c.kgCo2e,
          sharePct: c.status == CategoryCalculationStatus.calculated ? 0.0 : null,
          detail: c.detail,
          unavailableReason: c.unavailableReason,
        );
      }
      return CarbonCategoryResult(
        key: c.key,
        label: c.label,
        status: c.status,
        kgCo2e: c.kgCo2e,
        sharePct: ((c.kgCo2e ?? 0.0) / totalKgCo2e) * 100.0,
        detail: c.detail,
        unavailableReason: c.unavailableReason,
      );
    }).toList();

    final coreKeys = {'fertilizer', 'electricity', 'diesel'};
    final coreCats = withShares.where((c) => coreKeys.contains(c.key)).toList();
    final availableCore = coreCats
        .where((c) => c.status != CategoryCalculationStatus.unavailable)
        .length;
    final completenessPct = (availableCore / coreCats.length) * 100.0;

    final double? perHaKg =
        inputs.areaHa > 0 ? totalKgCo2e / inputs.areaHa : null;
    final double? perHaTonnes =
        inputs.areaHa > 0 ? totalTonnesCo2e / inputs.areaHa : null;

    if (recommendations.isEmpty && availableCore > 0) {
      recommendations.add(
        const CarbonRecommendation(
          title: 'Maintain Activity Logs & Soil Testing',
          description:
              'Continue recording annual fertilizer volumes, energy meter readings, and '
              'fuel logs per plot so year-over-year emissions intensity per hectare can be tracked accurately.',
          category: 'Monitoring',
          basedOnInput: 'Current farm activity profile',
        ),
      );
    }

    // Deduplicate emission factor specs by id
    final uniqueFactors = <String, EmissionFactorSpec>{
      for (final f in factorsUsed) f.id: f,
    }.values.toList();

    return CarbonFootprintRecord(
      calculationId:
          calculationId ?? 'CF-${timestamp.millisecondsSinceEpoch}',
      farmId: inputs.farmId,
      inputs: inputs,
      totalKgCo2e: totalKgCo2e,
      totalTonnesCo2e: totalTonnesCo2e,
      emissionsPerHaKg: perHaKg,
      emissionsPerHaTonnes: perHaTonnes,
      categories: withShares,
      emissionFactorsUsed: uniqueFactors,
      methodology:
          'IPCC 2006 & 2019 Refinement Tier-1 (Vol. 2 Energy; Vol. 4 AFOLU Ch. 2, 5, 11) '
          'with IPCC AR6 GWP100 & Official National Grid Factors (CEA India v20.0 / EPRA Kenya)',
      dataCompletenessPct: completenessPct,
      availableCoreCategories: availableCore,
      totalCoreCategories: coreCats.length,
      unavailableCategories: unavailable,
      recommendations: recommendations,
      calculatedAt: timestamp,
    );
  }
}
