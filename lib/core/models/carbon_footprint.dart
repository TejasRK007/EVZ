class EmissionFactorSpec {
  final String id;
  final String name;
  final double value;
  final String unit;
  final String source;
  final String referenceYear;
  final String geographicApplicability;
  final String assumptionsAndLimitations;

  const EmissionFactorSpec({
    required this.id,
    required this.name,
    required this.value,
    required this.unit,
    required this.source,
    required this.referenceYear,
    required this.geographicApplicability,
    required this.assumptionsAndLimitations,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'value': value,
    'unit': unit,
    'source': source,
    'referenceYear': referenceYear,
    'geographicApplicability': geographicApplicability,
    'assumptionsAndLimitations': assumptionsAndLimitations,
  };

  factory EmissionFactorSpec.fromMap(Map<String, dynamic> map) {
    return EmissionFactorSpec(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      value: (map['value'] as num?)?.toDouble() ?? 0.0,
      unit: map['unit']?.toString() ?? '',
      source: map['source']?.toString() ?? '',
      referenceYear: map['referenceYear']?.toString() ?? '',
      geographicApplicability: map['geographicApplicability']?.toString() ?? '',
      assumptionsAndLimitations:
          map['assumptionsAndLimitations']?.toString() ?? '',
    );
  }
}

enum CategoryCalculationStatus { calculated, notApplicable, unavailable }

class CarbonCategoryResult {
  final String key;
  final String label;
  final CategoryCalculationStatus status;
  final double? kgCo2e;
  final double? sharePct;
  final String detail;
  final String? unavailableReason;

  const CarbonCategoryResult({
    required this.key,
    required this.label,
    required this.status,
    this.kgCo2e,
    this.sharePct,
    required this.detail,
    this.unavailableReason,
  });

  Map<String, dynamic> toMap() => {
    'key': key,
    'label': label,
    'status': status.name,
    'kgCo2e': kgCo2e,
    'sharePct': sharePct,
    'detail': detail,
    'unavailableReason': unavailableReason,
  };

  factory CarbonCategoryResult.fromMap(Map<String, dynamic> map) {
    final statusStr = map['status']?.toString() ?? 'unavailable';
    final status = switch (statusStr) {
      'calculated' => CategoryCalculationStatus.calculated,
      'notApplicable' => CategoryCalculationStatus.notApplicable,
      _ => CategoryCalculationStatus.unavailable,
    };
    return CarbonCategoryResult(
      key: map['key']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      status: status,
      kgCo2e: (map['kgCo2e'] as num?)?.toDouble(),
      sharePct: (map['sharePct'] as num?)?.toDouble(),
      detail: map['detail']?.toString() ?? '',
      unavailableReason: map['unavailableReason']?.toString(),
    );
  }
}

class CarbonFootprintInputs {
  final String farmId;
  final double areaHa;
  final String cropType;
  final String fertilizerType;
  final double? fertilizerKgPerApplication;
  final int fertilizerApplicationsPerYear;
  final bool fertilizerUnknown;
  final String irrigationMethod;
  final double? electricityKwhPerYear;
  final String gridRegionId;
  final bool electricityUnknown;
  final double? dieselLitresPerYear;
  final bool dieselUnknown;
  final String otherFuelType;
  final double? otherFuelAmountPerYear;
  final double? limestoneKgPerYear;
  final double? residueBurnedKgDmPerYear;
  final int? floodedRiceDaysPerYear;
  final String riceWaterRegime;

  const CarbonFootprintInputs({
    required this.farmId,
    required this.areaHa,
    required this.cropType,
    required this.fertilizerType,
    this.fertilizerKgPerApplication,
    this.fertilizerApplicationsPerYear = 1,
    this.fertilizerUnknown = false,
    required this.irrigationMethod,
    this.electricityKwhPerYear,
    this.gridRegionId = 'india_cea_2024',
    this.electricityUnknown = false,
    this.dieselLitresPerYear,
    this.dieselUnknown = false,
    this.otherFuelType = 'None',
    this.otherFuelAmountPerYear,
    this.limestoneKgPerYear,
    this.residueBurnedKgDmPerYear,
    this.floodedRiceDaysPerYear,
    this.riceWaterRegime = 'Continuously flooded',
  });

  Map<String, dynamic> toMap() => {
    'farmId': farmId,
    'areaHa': areaHa,
    'cropType': cropType,
    'fertilizerType': fertilizerType,
    'fertilizerKgPerApplication': fertilizerKgPerApplication,
    'fertilizerApplicationsPerYear': fertilizerApplicationsPerYear,
    'fertilizerUnknown': fertilizerUnknown,
    'irrigationMethod': irrigationMethod,
    'electricityKwhPerYear': electricityKwhPerYear,
    'gridRegionId': gridRegionId,
    'electricityUnknown': electricityUnknown,
    'dieselLitresPerYear': dieselLitresPerYear,
    'dieselUnknown': dieselUnknown,
    'otherFuelType': otherFuelType,
    'otherFuelAmountPerYear': otherFuelAmountPerYear,
    'limestoneKgPerYear': limestoneKgPerYear,
    'residueBurnedKgDmPerYear': residueBurnedKgDmPerYear,
    'floodedRiceDaysPerYear': floodedRiceDaysPerYear,
    'riceWaterRegime': riceWaterRegime,
  };

  factory CarbonFootprintInputs.fromMap(Map<String, dynamic> map) {
    return CarbonFootprintInputs(
      farmId: map['farmId']?.toString() ?? '',
      areaHa: (map['areaHa'] as num?)?.toDouble() ?? 0.0,
      cropType: map['cropType']?.toString() ?? 'Coffee',
      fertilizerType: map['fertilizerType']?.toString() ?? 'Urea (46% N)',
      fertilizerKgPerApplication:
          (map['fertilizerKgPerApplication'] as num?)?.toDouble(),
      fertilizerApplicationsPerYear:
          (map['fertilizerApplicationsPerYear'] as num?)?.toInt() ?? 1,
      fertilizerUnknown: map['fertilizerUnknown'] as bool? ?? false,
      irrigationMethod:
          map['irrigationMethod']?.toString() ?? 'Rain-fed (No irrigation)',
      electricityKwhPerYear:
          (map['electricityKwhPerYear'] as num?)?.toDouble(),
      gridRegionId: map['gridRegionId']?.toString() ?? 'india_cea_2024',
      electricityUnknown: map['electricityUnknown'] as bool? ?? false,
      dieselLitresPerYear: (map['dieselLitresPerYear'] as num?)?.toDouble(),
      dieselUnknown: map['dieselUnknown'] as bool? ?? false,
      otherFuelType: map['otherFuelType']?.toString() ?? 'None',
      otherFuelAmountPerYear:
          (map['otherFuelAmountPerYear'] as num?)?.toDouble(),
      limestoneKgPerYear: (map['limestoneKgPerYear'] as num?)?.toDouble(),
      residueBurnedKgDmPerYear:
          (map['residueBurnedKgDmPerYear'] as num?)?.toDouble(),
      floodedRiceDaysPerYear:
          (map['floodedRiceDaysPerYear'] as num?)?.toInt(),
      riceWaterRegime:
          map['riceWaterRegime']?.toString() ?? 'Continuously flooded',
    );
  }
}

class CarbonRecommendation {
  final String title;
  final String description;
  final String category;
  final String basedOnInput;

  const CarbonRecommendation({
    required this.title,
    required this.description,
    required this.category,
    required this.basedOnInput,
  });

  Map<String, dynamic> toMap() => {
    'title': title,
    'description': description,
    'category': category,
    'basedOnInput': basedOnInput,
  };

  factory CarbonRecommendation.fromMap(Map<String, dynamic> map) {
    return CarbonRecommendation(
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      category: map['category']?.toString() ?? '',
      basedOnInput: map['basedOnInput']?.toString() ?? '',
    );
  }
}

class CarbonFootprintRecord {
  final String calculationId;
  final String farmId;
  final CarbonFootprintInputs inputs;
  final double totalKgCo2e;
  final double totalTonnesCo2e;
  final double? emissionsPerHaKg;
  final double? emissionsPerHaTonnes;
  final List<CarbonCategoryResult> categories;
  final List<EmissionFactorSpec> emissionFactorsUsed;
  final String methodology;
  final double dataCompletenessPct;
  final int availableCoreCategories;
  final int totalCoreCategories;
  final List<String> unavailableCategories;
  final List<CarbonRecommendation> recommendations;
  final DateTime calculatedAt;

  const CarbonFootprintRecord({
    required this.calculationId,
    required this.farmId,
    required this.inputs,
    required this.totalKgCo2e,
    required this.totalTonnesCo2e,
    this.emissionsPerHaKg,
    this.emissionsPerHaTonnes,
    required this.categories,
    required this.emissionFactorsUsed,
    required this.methodology,
    required this.dataCompletenessPct,
    required this.availableCoreCategories,
    required this.totalCoreCategories,
    required this.unavailableCategories,
    required this.recommendations,
    required this.calculatedAt,
  });

  Map<String, dynamic> toMap() => {
    'calculationId': calculationId,
    'farmId': farmId,
    'inputs': inputs.toMap(),
    'totalKgCo2e': totalKgCo2e,
    'totalTonnesCo2e': totalTonnesCo2e,
    'emissionsPerHaKg': emissionsPerHaKg,
    'emissionsPerHaTonnes': emissionsPerHaTonnes,
    'categories': categories.map((c) => c.toMap()).toList(),
    'emissionFactorsUsed': emissionFactorsUsed.map((e) => e.toMap()).toList(),
    'methodology': methodology,
    'dataCompletenessPct': dataCompletenessPct,
    'availableCoreCategories': availableCoreCategories,
    'totalCoreCategories': totalCoreCategories,
    'unavailableCategories': unavailableCategories,
    'recommendations': recommendations.map((r) => r.toMap()).toList(),
    'calculatedAt': calculatedAt.toUtc().toIso8601String(),
  };

  factory CarbonFootprintRecord.fromMap(
    Map<String, dynamic> map, {
    String? fallbackId,
  }) {
    final calcRaw = map['calculatedAt']?.toString() ?? '';
    final parsedDate = DateTime.tryParse(calcRaw)?.toLocal() ?? DateTime.now();

    return CarbonFootprintRecord(
      calculationId:
          map['calculationId']?.toString() ??
          fallbackId ??
          'CF-${parsedDate.millisecondsSinceEpoch}',
      farmId: map['farmId']?.toString() ?? '',
      inputs: map['inputs'] is Map
          ? CarbonFootprintInputs.fromMap(
              Map<String, dynamic>.from(map['inputs'] as Map),
            )
          : CarbonFootprintInputs(
              farmId: map['farmId']?.toString() ?? '',
              areaHa: 0.0,
              cropType: 'Coffee',
              fertilizerType: 'Urea (46% N)',
              irrigationMethod: 'Rain-fed (No irrigation)',
            ),
      totalKgCo2e: (map['totalKgCo2e'] as num?)?.toDouble() ?? 0.0,
      totalTonnesCo2e: (map['totalTonnesCo2e'] as num?)?.toDouble() ?? 0.0,
      emissionsPerHaKg: (map['emissionsPerHaKg'] as num?)?.toDouble(),
      emissionsPerHaTonnes: (map['emissionsPerHaTonnes'] as num?)?.toDouble(),
      categories: (map['categories'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) =>
                    CarbonCategoryResult.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList() ??
          const [],
      emissionFactorsUsed: (map['emissionFactorsUsed'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) =>
                    EmissionFactorSpec.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList() ??
          const [],
      methodology: map['methodology']?.toString() ?? '',
      dataCompletenessPct:
          (map['dataCompletenessPct'] as num?)?.toDouble() ?? 0.0,
      availableCoreCategories:
          (map['availableCoreCategories'] as num?)?.toInt() ?? 0,
      totalCoreCategories:
          (map['totalCoreCategories'] as num?)?.toInt() ?? 3,
      unavailableCategories:
          (map['unavailableCategories'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      recommendations: (map['recommendations'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) =>
                    CarbonRecommendation.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList() ??
          const [],
      calculatedAt: parsedDate,
    );
  }
}
