import 'package:latlong2/latlong.dart';

enum EudrOutcome { green, red, yellow }

class LandCoverBreakdownItem {
  final int code;
  final String label;
  final double areaSqM;
  final double areaHa;
  final double percentage;

  const LandCoverBreakdownItem({
    required this.code,
    required this.label,
    required this.areaSqM,
    required this.areaHa,
    required this.percentage,
  });

  Map<String, dynamic> toMap() => {
    'code': code,
    'label': label,
    'areaSqM': areaSqM,
    'areaHa': areaHa,
    'percentage': percentage,
  };

  factory LandCoverBreakdownItem.fromMap(Map<String, dynamic> map) {
    return LandCoverBreakdownItem(
      code: (map['code'] as num?)?.toInt() ?? 0,
      label: map['label']?.toString() ?? '',
      areaSqM: (map['areaSqM'] as num?)?.toDouble() ?? 0.0,
      areaHa: (map['areaHa'] as num?)?.toDouble() ?? 0.0,
      percentage: (map['percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DatasetMetadata {
  final String name;
  final String referenceYear;
  final String resolution;
  final String license;
  final String sourceUrl;
  final String limitations;

  const DatasetMetadata({
    required this.name,
    required this.referenceYear,
    required this.resolution,
    required this.license,
    required this.sourceUrl,
    required this.limitations,
  });

  Map<String, dynamic> toMap() => {
    'name': name,
    'referenceYear': referenceYear,
    'resolution': resolution,
    'license': license,
    'sourceUrl': sourceUrl,
    'limitations': limitations,
  };

  factory DatasetMetadata.fromMap(Map<String, dynamic> map) {
    return DatasetMetadata(
      name: map['name']?.toString() ?? '',
      referenceYear: map['referenceYear']?.toString() ?? '',
      resolution: map['resolution']?.toString() ?? '',
      license: map['license']?.toString() ?? '',
      sourceUrl: map['sourceUrl']?.toString() ?? '',
      limitations: map['limitations']?.toString() ?? '',
    );
  }
}

class ObservationCell {
  final LatLng southWest;
  final LatLng northEast;
  final String kind; // 'post_2020_loss' | 'historical_tree_cover' | 'uncertain_loss'
  final int year;
  final String dataset;

  const ObservationCell({
    required this.southWest,
    required this.northEast,
    required this.kind,
    required this.year,
    required this.dataset,
  });

  List<LatLng> get rectanglePoints => [
    southWest,
    LatLng(southWest.latitude, northEast.longitude),
    northEast,
    LatLng(northEast.latitude, southWest.longitude),
  ];

  Map<String, dynamic> toMap() => {
    'bounds': [
      [southWest.latitude, southWest.longitude],
      [northEast.latitude, northEast.longitude],
    ],
    'kind': kind,
    'year': year,
    'dataset': dataset,
  };

  factory ObservationCell.fromMap(Map<String, dynamic> map) {
    final bounds = (map['bounds'] as List<dynamic>?) ?? const [];
    LatLng sw = const LatLng(0, 0);
    LatLng ne = const LatLng(0, 0);
    if (bounds.length >= 2 &&
        bounds[0] is List &&
        bounds[1] is List &&
        (bounds[0] as List).length >= 2 &&
        (bounds[1] as List).length >= 2) {
      sw = LatLng(
        ((bounds[0] as List)[0] as num).toDouble(),
        ((bounds[0] as List)[1] as num).toDouble(),
      );
      ne = LatLng(
        ((bounds[1] as List)[0] as num).toDouble(),
        ((bounds[1] as List)[1] as num).toDouble(),
      );
    }
    return ObservationCell(
      southWest: sw,
      northEast: ne,
      kind: map['kind']?.toString() ?? 'historical_tree_cover',
      year: (map['year'] as num?)?.toInt() ?? 2020,
      dataset: map['dataset']?.toString() ?? '',
    );
  }
}

class LossCrossTabulation {
  final double treeCoverHa;
  final double mangrovesHa;
  final double croplandHa;
  final double otherLandCoverHa;
  final double unclassifiedHa;

  const LossCrossTabulation({
    this.treeCoverHa = 0.0,
    this.mangrovesHa = 0.0,
    this.croplandHa = 0.0,
    this.otherLandCoverHa = 0.0,
    this.unclassifiedHa = 0.0,
  });

  bool get hasAnyData =>
      treeCoverHa > 0 ||
      mangrovesHa > 0 ||
      croplandHa > 0 ||
      otherLandCoverHa > 0 ||
      unclassifiedHa > 0;

  Map<String, dynamic> toMap() => {
    'treeCoverHa': treeCoverHa,
    'mangrovesHa': mangrovesHa,
    'croplandHa': croplandHa,
    'otherLandCoverHa': otherLandCoverHa,
    'unclassifiedHa': unclassifiedHa,
  };

  factory LossCrossTabulation.fromMap(Map<String, dynamic> map) {
    return LossCrossTabulation(
      treeCoverHa: (map['treeCoverHa'] as num?)?.toDouble() ?? 0.0,
      mangrovesHa: (map['mangrovesHa'] as num?)?.toDouble() ?? 0.0,
      croplandHa: (map['croplandHa'] as num?)?.toDouble() ?? 0.0,
      otherLandCoverHa: (map['otherLandCoverHa'] as num?)?.toDouble() ?? 0.0,
      unclassifiedHa: (map['unclassifiedHa'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DeforestationAnalysisModel {
  final String analysisId;
  final String farmId;
  final DateTime analyzedAt;
  final double totalFarmAreaSqM;
  final double totalFarmAreaHa;
  final double? historicalForestAreaSqM;
  final double? historicalForestAreaHa;
  final double? historicalForestPct;
  final double? croplandAreaSqM;
  final double? croplandPct;
  final bool? post2020LossDetected;
  final double? affectedAreaSqM;
  final double? affectedAreaHa;
  final double? affectedPercentage;
  final Map<String, double> lossByYearHa;
  final LossCrossTabulation lossCrossTab;
  final EudrOutcome eudrOutcome;
  final String statusHeadline;
  final String statusReason;
  final String confidence;
  final List<String> limitations;
  final String eudrDisclaimer;
  final List<LandCoverBreakdownItem> esa2020Breakdown;
  final List<LandCoverBreakdownItem> esa2021Breakdown;
  final List<ObservationCell> observationCells;
  final List<DatasetMetadata> datasets;
  final double coveragePct;
  final Map<String, double> coverageBreakdown;
  final List<String> crsVerified;
  final bool isOfflineOrBackendUnavailable;

  const DeforestationAnalysisModel({
    required this.analysisId,
    required this.farmId,
    required this.analyzedAt,
    required this.totalFarmAreaSqM,
    required this.totalFarmAreaHa,
    this.historicalForestAreaSqM,
    this.historicalForestAreaHa,
    this.historicalForestPct,
    this.croplandAreaSqM,
    this.croplandPct,
    this.post2020LossDetected,
    this.affectedAreaSqM,
    this.affectedAreaHa,
    this.affectedPercentage,
    this.lossByYearHa = const {},
    this.lossCrossTab = const LossCrossTabulation(),
    required this.eudrOutcome,
    required this.statusHeadline,
    required this.statusReason,
    required this.confidence,
    this.limitations = const [],
    required this.eudrDisclaimer,
    this.esa2020Breakdown = const [],
    this.esa2021Breakdown = const [],
    this.observationCells = const [],
    this.datasets = const [],
    required this.coveragePct,
    this.coverageBreakdown = const {},
    this.crsVerified = const [],
    this.isOfflineOrBackendUnavailable = false,
  });

  String get outcomeLabel {
    switch (eudrOutcome) {
      case EudrOutcome.green:
        return 'GREEN';
      case EudrOutcome.red:
        return 'RED';
      case EudrOutcome.yellow:
        return 'YELLOW';
    }
  }

  Map<String, dynamic> toMap() => {
    'analysisId': analysisId,
    'farmId': farmId,
    'analyzedAt': analyzedAt.toUtc().toIso8601String(),
    'totalFarmAreaSqM': totalFarmAreaSqM,
    'totalFarmAreaHa': totalFarmAreaHa,
    'historicalForestAreaSqM': historicalForestAreaSqM,
    'historicalForestAreaHa': historicalForestAreaHa,
    'historicalForestPct': historicalForestPct,
    'croplandAreaSqM': croplandAreaSqM,
    'croplandPct': croplandPct,
    'post2020LossDetected': post2020LossDetected,
    'affectedAreaSqM': affectedAreaSqM,
    'affectedAreaHa': affectedAreaHa,
    'affectedPercentage': affectedPercentage,
    'lossByYearHa': lossByYearHa,
    'lossCrossTab': lossCrossTab.toMap(),
    'eudrOutcome': eudrOutcome.name,
    'statusHeadline': statusHeadline,
    'statusReason': statusReason,
    'confidence': confidence,
    'limitations': limitations,
    'eudrDisclaimer': eudrDisclaimer,
    'esa2020Breakdown': esa2020Breakdown.map((e) => e.toMap()).toList(),
    'esa2021Breakdown': esa2021Breakdown.map((e) => e.toMap()).toList(),
    'observationCells': observationCells.map((e) => e.toMap()).toList(),
    'datasets': datasets.map((e) => e.toMap()).toList(),
    'coveragePct': coveragePct,
    'coverageBreakdown': coverageBreakdown,
    'crsVerified': crsVerified,
    'isOfflineOrBackendUnavailable': isOfflineOrBackendUnavailable,
  };

  factory DeforestationAnalysisModel.fromMap(
    Map<String, dynamic> map, {
    String? fallbackId,
  }) {
    final outcomeStr = (map['eudrOutcome']?.toString() ?? 'yellow').toLowerCase();
    final outcome = switch (outcomeStr) {
      'green' => EudrOutcome.green,
      'red' => EudrOutcome.red,
      _ => EudrOutcome.yellow,
    };

    final rawLossByYear = (map['lossByYearHa'] as Map?) ?? const {};
    final lossByYear = <String, double>{
      for (final entry in rawLossByYear.entries)
        entry.key.toString(): (entry.value as num?)?.toDouble() ?? 0.0,
    };

    final rawCovBreakdown = (map['coverageBreakdown'] as Map?) ?? const {};
    final covBreakdown = <String, double>{
      for (final entry in rawCovBreakdown.entries)
        entry.key.toString(): (entry.value as num?)?.toDouble() ?? 0.0,
    };

    final analyzedRaw = map['analyzedAt']?.toString() ?? '';
    final parsedDate = DateTime.tryParse(analyzedRaw)?.toLocal() ?? DateTime.now();

    return DeforestationAnalysisModel(
      analysisId:
          map['analysisId']?.toString() ??
          fallbackId ??
          'DEF-${parsedDate.millisecondsSinceEpoch}',
      farmId: map['farmId']?.toString() ?? '',
      analyzedAt: parsedDate,
      totalFarmAreaSqM: (map['totalFarmAreaSqM'] as num?)?.toDouble() ?? 0.0,
      totalFarmAreaHa: (map['totalFarmAreaHa'] as num?)?.toDouble() ?? 0.0,
      historicalForestAreaSqM:
          (map['historicalForestAreaSqM'] as num?)?.toDouble(),
      historicalForestAreaHa:
          (map['historicalForestAreaHa'] as num?)?.toDouble(),
      historicalForestPct: (map['historicalForestPct'] as num?)?.toDouble(),
      croplandAreaSqM: (map['croplandAreaSqM'] as num?)?.toDouble(),
      croplandPct: (map['croplandPct'] as num?)?.toDouble(),
      post2020LossDetected: map['post2020LossDetected'] as bool?,
      affectedAreaSqM: (map['affectedAreaSqM'] as num?)?.toDouble(),
      affectedAreaHa: (map['affectedAreaHa'] as num?)?.toDouble(),
      affectedPercentage: (map['affectedPercentage'] as num?)?.toDouble(),
      lossByYearHa: lossByYear,
      lossCrossTab: map['lossCrossTab'] is Map
          ? LossCrossTabulation.fromMap(
              Map<String, dynamic>.from(map['lossCrossTab'] as Map),
            )
          : const LossCrossTabulation(),
      eudrOutcome: outcome,
      statusHeadline: map['statusHeadline']?.toString() ??
          'Insufficient data or uncertain classification. Manual verification required.',
      statusReason: map['statusReason']?.toString() ?? '',
      confidence: map['confidence']?.toString() ?? 'Unavailable',
      limitations: (map['limitations'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      eudrDisclaimer: map['eudrDisclaimer']?.toString() ??
          'Preliminary deforestation-risk assessment only; does not establish legal EUDR certification.',
      esa2020Breakdown: (map['esa2020Breakdown'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) => LandCoverBreakdownItem.fromMap(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList() ??
          const [],
      esa2021Breakdown: (map['esa2021Breakdown'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) => LandCoverBreakdownItem.fromMap(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList() ??
          const [],
      observationCells: (map['observationCells'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => ObservationCell.fromMap(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      datasets: (map['datasets'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => DatasetMetadata.fromMap(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      coveragePct: (map['coveragePct'] as num?)?.toDouble() ?? 0.0,
      coverageBreakdown: covBreakdown,
      crsVerified: (map['crsVerified'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isOfflineOrBackendUnavailable:
          map['isOfflineOrBackendUnavailable'] as bool? ?? false,
    );
  }
}
