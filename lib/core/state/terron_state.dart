import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:terron/core/models/carbon_footprint.dart';
import 'package:terron/core/models/deforestation_analysis.dart';
import 'package:terron/core/services/firebase_service.dart';
import 'package:terron/core/utils/geo_utils.dart';

class Farm {
  final String id;
  final String name;
  final String ownerName;
  final String phone;
  final String cropType;
  final String county;
  final String subCounty;
  final String village;
  final String landRef;
  double areaHa;
  double perimeterMeters;
  double walkingDistanceMeters;
  double? gpsAccuracyMeters;
  DateTime? boundaryRecordedAt;
  List<GpsTrackPoint> gpsTrackPoints;
  bool isVerified;
  String status; // 'verified', 'flagged', 'pending'
  double progress;
  List<LatLng> polygon;
  double hansenScore;
  String hansenRisk; // 'Low', 'Medium', 'High'
  double overlapScore;
  bool? eudrCompliant;
  List<String> flags;
  double carbonOffsetTons;
  double carbonSequestrationTons;
  double harvestCapacityKg;
  final DateTime registeredDate;
  final List<String> documents;
  DeforestationAnalysisModel? latestDeforestationAnalysis;
  CarbonFootprintRecord? latestCarbonFootprint;

  Farm({
    required this.id,
    required this.name,
    required this.ownerName,
    required this.phone,
    required this.cropType,
    required this.county,
    required this.subCounty,
    required this.village,
    required this.landRef,
    required this.areaHa,
    this.perimeterMeters = 0.0,
    this.walkingDistanceMeters = 0.0,
    this.gpsAccuracyMeters,
    this.boundaryRecordedAt,
    this.gpsTrackPoints = const [],
    this.isVerified = false,
    this.status = 'pending',
    this.progress = 0.3,
    required this.polygon,
    this.hansenScore = 0.08,
    this.hansenRisk = 'Low',
    this.overlapScore = 0.0,
    this.eudrCompliant,
    this.flags = const [],
    this.carbonOffsetTons = 120.5,
    this.carbonSequestrationTons = 180.0,
    this.harvestCapacityKg = 4500.0,
    required this.registeredDate,
    this.documents = const ['Title Deed'],
    this.latestDeforestationAnalysis,
    this.latestCarbonFootprint,
  });

  Farm copyWith({
    String? name,
    String? ownerName,
    String? phone,
    String? cropType,
    String? county,
    String? subCounty,
    String? village,
    String? landRef,
    double? areaHa,
    double? perimeterMeters,
    double? walkingDistanceMeters,
    double? gpsAccuracyMeters,
    DateTime? boundaryRecordedAt,
    List<GpsTrackPoint>? gpsTrackPoints,
    bool? isVerified,
    String? status,
    double? progress,
    List<LatLng>? polygon,
    double? hansenScore,
    String? hansenRisk,
    double? overlapScore,
    bool? eudrCompliant,
    List<String>? flags,
    double? carbonOffsetTons,
    double? carbonSequestrationTons,
    double? harvestCapacityKg,
    List<String>? documents,
    DeforestationAnalysisModel? latestDeforestationAnalysis,
    CarbonFootprintRecord? latestCarbonFootprint,
  }) {
    return Farm(
      id: id,
      name: name ?? this.name,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      cropType: cropType ?? this.cropType,
      county: county ?? this.county,
      subCounty: subCounty ?? this.subCounty,
      village: village ?? this.village,
      landRef: landRef ?? this.landRef,
      areaHa: areaHa ?? this.areaHa,
      perimeterMeters: perimeterMeters ?? this.perimeterMeters,
      walkingDistanceMeters:
          walkingDistanceMeters ?? this.walkingDistanceMeters,
      gpsAccuracyMeters: gpsAccuracyMeters ?? this.gpsAccuracyMeters,
      boundaryRecordedAt: boundaryRecordedAt ?? this.boundaryRecordedAt,
      gpsTrackPoints: gpsTrackPoints ?? this.gpsTrackPoints,
      isVerified: isVerified ?? this.isVerified,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      polygon: polygon ?? this.polygon,
      hansenScore: hansenScore ?? this.hansenScore,
      hansenRisk: hansenRisk ?? this.hansenRisk,
      overlapScore: overlapScore ?? this.overlapScore,
      eudrCompliant: eudrCompliant ?? this.eudrCompliant,
      flags: flags ?? this.flags,
      carbonOffsetTons: carbonOffsetTons ?? this.carbonOffsetTons,
      carbonSequestrationTons: carbonSequestrationTons ?? this.carbonSequestrationTons,
      harvestCapacityKg: harvestCapacityKg ?? this.harvestCapacityKg,
      registeredDate: registeredDate,
      documents: documents ?? this.documents,
      latestDeforestationAnalysis:
          latestDeforestationAnalysis ?? this.latestDeforestationAnalysis,
      latestCarbonFootprint:
          latestCarbonFootprint ?? this.latestCarbonFootprint,
    );
  }
}

class CustodyCheckpoint {
  final String title;
  final String location;
  final DateTime timestamp;
  final String custodian;
  final bool isCompleted;
  final String? notes;

  CustodyCheckpoint({
    required this.title,
    required this.location,
    required this.timestamp,
    required this.custodian,
    this.isCompleted = true,
    this.notes,
  });
}

class SupplyChainBatch {
  final String id;
  final String batchCode;
  final String farmId;
  final String farmName;
  final String cropType;
  final double quantityKg;
  final DateTime harvestDate;
  int currentStepIndex; // 0..4
  final String ddsReference;
  final List<CustodyCheckpoint> checkpoints;

  SupplyChainBatch({
    required this.id,
    required this.batchCode,
    required this.farmId,
    required this.farmName,
    required this.cropType,
    required this.quantityKg,
    required this.harvestDate,
    this.currentStepIndex = 0,
    required this.ddsReference,
    required this.checkpoints,
  });

  String get currentStage {
    const stages = ['Farm Harvest', 'Cooperative Aggregation', 'Dry Mill Processing', 'Export Port Mombasa', 'EU Port Rotterdam'];
    if (currentStepIndex >= 0 && currentStepIndex < stages.length) {
      return stages[currentStepIndex];
    }
    return 'Delivered';
  }

  bool get isEuCompliant => currentStepIndex >= 1;
}

class CarbonAuditRecord {
  final String id;
  final String farmId;
  final String farmName;
  final double areaHa;
  final String cropType;
  final double grossEmissions;
  final double sequestration;
  final double netCo2e;
  final bool hasTreeShade;
  final bool hasOrganicMatter;
  final double fertilizerTons;
  final DateTime calculatedDate;
  final String certificateCode;

  CarbonAuditRecord({
    required this.id,
    required this.farmId,
    required this.farmName,
    required this.areaHa,
    required this.cropType,
    required this.grossEmissions,
    required this.sequestration,
    required this.netCo2e,
    required this.hasTreeShade,
    required this.hasOrganicMatter,
    required this.fertilizerTons,
    required this.calculatedDate,
    required this.certificateCode,
  });
}

class TerronState extends ChangeNotifier {
  static final TerronState _instance = TerronState._internal();
  factory TerronState() => _instance;
  static TerronState get instance => _instance;

  TerronState._internal() {
    _initDemoData();
  }

  String _userName = 'John Kamau';
  String _userEmail = 'john.kamau@terron.io';
  String _userRole = 'Farmer';

  String get userName => _userName;
  String get userEmail => _userEmail;
  String get userRole => _userRole;

  void setUserProfile({required String email, String? name, String? role}) {
    _userEmail = email;
    if (name != null && name.trim().isNotEmpty) {
      _userName = name.trim();
    } else {
      // derive nice name from email
      final localPart = email.split('@').first;
      final clean = localPart.replaceAll('.', ' ').replaceAll('_', ' ');
      _userName = clean.split(' ').map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '').join(' ');
    }
    if (role != null && role.isNotEmpty) {
      _userRole = role;
    }
    notifyListeners();
  }

  final List<Farm> _farms = [];
  final List<SupplyChainBatch> _batches = [];
  final List<CarbonAuditRecord> _carbonAudits = [];
  final Map<String, List<DeforestationAnalysisModel>> _deforestationHistory = {};
  final Map<String, List<CarbonFootprintRecord>> _carbonFootprintHistory = {};
  final Set<String> _firestoreFarmIds = {};
  String? _firestoreOwnerUid;

  List<Farm> get farms => List.unmodifiable(_farms);
  List<SupplyChainBatch> get batches => List.unmodifiable(_batches);
  List<CarbonAuditRecord> get carbonAudits => List.unmodifiable(_carbonAudits);

  List<DeforestationAnalysisModel> deforestationHistoryForFarm(String farmId) {
    return List.unmodifiable(_deforestationHistory[farmId] ?? const []);
  }

  List<CarbonFootprintRecord> carbonFootprintHistoryForFarm(String farmId) {
    return List.unmodifiable(_carbonFootprintHistory[farmId] ?? const []);
  }

  double get totalAreaHa => _farms.fold(0.0, (acc, f) => acc + f.areaHa);
  double get verifiedAreaHa => _farms.where((f) => f.isVerified).fold(0.0, (acc, f) => acc + f.areaHa);
  int get verifiedFarmsCount => _farms.where((f) => f.isVerified).length;
  int get flaggedFarmsCount => _farms.where((f) => f.status == 'flagged').length;
  int get pendingFarmsCount => _farms.where((f) => f.status == 'pending').length;
  double get totalCarbonOffsetTons => _farms.fold(0.0, (acc, f) => acc + f.carbonOffsetTons);

  void _initDemoData() {
    const frm001Poly = [
      LatLng(-0.4180, 36.9460),
      LatLng(-0.4165, 36.9490),
      LatLng(-0.4200, 36.9510),
      LatLng(-0.4220, 36.9475),
      LatLng(-0.4210, 36.9450),
    ];
    const frm002Poly = [
      LatLng(-0.5010, 37.2800),
      LatLng(-0.4980, 37.2840),
      LatLng(-0.5030, 37.2870),
      LatLng(-0.5050, 37.2810),
    ];
    const frm003Poly = [
      LatLng(-0.7100, 36.9800),
      LatLng(-0.7080, 36.9850),
      LatLng(-0.7140, 36.9830),
    ];
    const frm004Poly = [
      LatLng(0.0500, 37.6500),
      LatLng(0.0540, 37.6530),
      LatLng(0.0480, 37.6560),
      LatLng(0.0460, 37.6510),
    ];

    _farms.addAll([
      Farm(
        id: 'FRM-001',
        name: 'Kamau Coffee Estate A',
        ownerName: 'John Kamau',
        phone: '+254 712 345 678',
        cropType: 'Coffee',
        county: 'Nyeri',
        subCounty: 'Tetu',
        village: 'Karogoto',
        landRef: 'L.R. 8920/12',
        areaHa: GeoUtils.calculatePolygonAreaHa(frm001Poly),
        perimeterMeters: GeoUtils.calculatePerimeterMeters(frm001Poly),
        isVerified: true,
        status: 'verified',
        progress: 1.0,
        polygon: frm001Poly,
        hansenScore: 0.04,
        hansenRisk: 'Low',
        overlapScore: 0.0,
        eudrCompliant: true,
        flags: [],
        carbonOffsetTons: 420.8,
        carbonSequestrationTons: 540.0,
        harvestCapacityKg: 12000.0,
        registeredDate: DateTime(2024, 1, 15),
        documents: ['Title Deed', 'GPS Survey Certificate', 'GAP Audit'],
      ),
      Farm(
        id: 'FRM-002',
        name: 'Green Valley Tea B',
        ownerName: 'Mary Wangari',
        phone: '+254 722 987 654',
        cropType: 'Tea',
        county: 'Kirinyaga',
        subCounty: 'Gichugu',
        village: 'Kianyaga',
        landRef: 'L.R. 4410/3',
        areaHa: GeoUtils.calculatePolygonAreaHa(frm002Poly),
        perimeterMeters: GeoUtils.calculatePerimeterMeters(frm002Poly),
        isVerified: false,
        status: 'flagged',
        progress: 0.65,
        polygon: frm002Poly,
        hansenScore: 0.34,
        hansenRisk: 'Medium',
        overlapScore: 0.15,
        eudrCompliant: false,
        flags: ['Buffer Zone Proximity (<50m)', 'Canopy Loss Post-2020: 4.2%'],
        carbonOffsetTons: 195.4,
        carbonSequestrationTons: 260.0,
        harvestCapacityKg: 8500.0,
        registeredDate: DateTime(2024, 2, 20),
        documents: ['Lease Agreement', 'Cooperative Card'],
      ),
      Farm(
        id: 'FRM-003',
        name: 'Highland Cocoa & Coffee C',
        ownerName: 'David Ochieng',
        phone: '+254 733 112 233',
        cropType: 'Cocoa',
        county: "Murang'a",
        subCounty: 'Kigumo',
        village: 'Mariira',
        landRef: 'L.R. 6712/9',
        areaHa: GeoUtils.calculatePolygonAreaHa(frm003Poly),
        perimeterMeters: GeoUtils.calculatePerimeterMeters(frm003Poly),
        isVerified: false,
        status: 'pending',
        progress: 0.30,
        polygon: frm003Poly,
        hansenScore: 0.09,
        hansenRisk: 'Low',
        overlapScore: 0.0,
        eudrCompliant: null,
        flags: [],
        carbonOffsetTons: 145.0,
        carbonSequestrationTons: 190.0,
        harvestCapacityKg: 5200.0,
        registeredDate: DateTime(2024, 3, 5),
        documents: ['Land Certificate'],
      ),
      Farm(
        id: 'FRM-004',
        name: 'Mount Kenya Agroforestry D',
        ownerName: 'Grace Njeri',
        phone: '+254 701 445 566',
        cropType: 'Mixed',
        county: 'Meru',
        subCounty: 'Imenti North',
        village: 'Gitoro',
        landRef: 'L.R. 9102/4',
        areaHa: GeoUtils.calculatePolygonAreaHa(frm004Poly),
        perimeterMeters: GeoUtils.calculatePerimeterMeters(frm004Poly),
        isVerified: true,
        status: 'verified',
        progress: 0.95,
        polygon: frm004Poly,
        hansenScore: 0.02,
        hansenRisk: 'Low',
        overlapScore: 0.0,
        eudrCompliant: true,
        flags: [],
        carbonOffsetTons: 486.2,
        carbonSequestrationTons: 620.0,
        harvestCapacityKg: 9400.0,
        registeredDate: DateTime(2024, 1, 28),
        documents: ['Title Deed', 'Organic Certificate'],
      ),
    ]);

    _batches.addAll([
      SupplyChainBatch(
        id: 'BAT-901',
        batchCode: 'TRN-2024-COF-8821',
        farmId: 'FRM-001',
        farmName: 'Kamau Coffee Estate A',
        cropType: 'Coffee (SL28 / Ruiru 11)',
        quantityKg: 3500.0,
        harvestDate: DateTime(2024, 2, 14),
        currentStepIndex: 3,
        ddsReference: 'DDS-EUDR-KE-2024-009182',
        checkpoints: [
          CustodyCheckpoint(
            title: 'Farm Harvest & Tagging',
            location: 'Nyeri Plot A (-0.418, 36.946)',
            timestamp: DateTime(2024, 2, 14, 8, 30),
            custodian: 'John Kamau (Farmer)',
            isCompleted: true,
            notes: 'Picked ripe cherry, initial moisture 62%',
          ),
          CustodyCheckpoint(
            title: 'Cooperative Aggregation',
            location: 'Tetu Farmers Co-op Station',
            timestamp: DateTime(2024, 2, 16, 14, 0),
            custodian: 'Samuel K. (Aggregator)',
            isCompleted: true,
            notes: 'Batch weighed and assigned RFID barcode',
          ),
          CustodyCheckpoint(
            title: 'Washing & Dry Milling',
            location: 'Central Kenya Coffee Mills, Nyeri',
            timestamp: DateTime(2024, 2, 22, 11, 15),
            custodian: 'Mill Operator #4',
            isCompleted: true,
            notes: 'Graded Grade AA, moisture stabilized at 11.5%',
          ),
          CustodyCheckpoint(
            title: 'Export Consolidation & DDS Filing',
            location: 'Kilindini Port, Mombasa Container Terminal',
            timestamp: DateTime(2024, 3, 2, 9, 0),
            custodian: 'Ocean Freight Logistics Ltd',
            isCompleted: true,
            notes: 'EUDR Due Diligence Statement DDS-EUDR-KE-2024-009182 active',
          ),
          CustodyCheckpoint(
            title: 'EU Port Arrival & Customs Clearance',
            location: 'Port of Rotterdam, Netherlands',
            timestamp: DateTime(2024, 3, 28, 16, 0),
            custodian: 'EuroImport BV / EU Customs',
            isCompleted: false,
            notes: 'Scheduled container vessel arrival',
          ),
        ],
      ),
      SupplyChainBatch(
        id: 'BAT-902',
        batchCode: 'TRN-2024-TEA-4109',
        farmId: 'FRM-004',
        farmName: 'Mount Kenya Agroforestry D',
        cropType: 'Specialty Purple Tea',
        quantityKg: 2100.0,
        harvestDate: DateTime(2024, 2, 28),
        currentStepIndex: 1,
        ddsReference: 'DDS-EUDR-KE-2024-007421',
        checkpoints: [
          CustodyCheckpoint(
            title: 'Farm Harvest & Tagging',
            location: 'Meru Plot D (0.050, 37.650)',
            timestamp: DateTime(2024, 2, 28, 7, 45),
            custodian: 'Grace Njeri (Farmer)',
            isCompleted: true,
            notes: 'Two leaves and a bud hand-plucked',
          ),
          CustodyCheckpoint(
            title: 'Factory Collection Centre',
            location: 'Imenti Tea Factory, Meru',
            timestamp: DateTime(2024, 3, 1, 10, 30),
            custodian: 'Field Officer Evans',
            isCompleted: true,
            notes: 'Withering process initiated',
          ),
          CustodyCheckpoint(
            title: 'Processing & Vacuum Packing',
            location: 'Imenti Processing Plant',
            timestamp: DateTime(2024, 3, 6, 12, 0),
            custodian: 'Quality Lead Jane M.',
            isCompleted: false,
          ),
          CustodyCheckpoint(
            title: 'Export Consolidation',
            location: 'Mombasa Port CFS',
            timestamp: DateTime(2024, 3, 15, 8, 0),
            custodian: 'Pending Freight Agent',
            isCompleted: false,
          ),
          CustodyCheckpoint(
            title: 'EU Customs Verification',
            location: 'Port of Hamburg, Germany',
            timestamp: DateTime(2024, 4, 10, 14, 0),
            custodian: 'Pending Inspector',
            isCompleted: false,
          ),
        ],
      ),
    ]);

    _carbonAudits.addAll([
      CarbonAuditRecord(
        id: 'AUD-01',
        farmId: 'FRM-001',
        farmName: 'Kamau Coffee Estate A',
        areaHa: 34.2,
        cropType: 'Coffee',
        grossEmissions: 144.5,
        sequestration: 258.6,
        netCo2e: 114.1,
        hasTreeShade: true,
        hasOrganicMatter: true,
        fertilizerTons: 2.0,
        calculatedDate: DateTime(2024, 2, 10),
        certificateCode: 'TRN-C-2024-8812',
      ),
      CarbonAuditRecord(
        id: 'AUD-02',
        farmId: 'FRM-004',
        farmName: 'Mount Kenya Agroforestry D',
        areaHa: 22.0,
        cropType: 'Agroforestry',
        grossEmissions: 185.2,
        sequestration: 423.8,
        netCo2e: 238.6,
        hasTreeShade: true,
        hasOrganicMatter: true,
        fertilizerTons: 0.8,
        calculatedDate: DateTime(2024, 2, 25),
        certificateCode: 'TRN-C-2024-9104',
      ),
    ]);
  }

  Farm? getFarmById(String id) {
    try {
      return _farms.firstWhere((f) => f.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> loadFarmsFromFirestore() async {
    final uid = FirebaseService.instance.currentUser?.uid;
    if (uid == null) return;

    if (_firestoreOwnerUid != uid) {
      _farms.removeWhere(_firestoreFarmIds.contains);
      _firestoreFarmIds.clear();
      _deforestationHistory.clear();
      _carbonFootprintHistory.clear();
      _firestoreOwnerUid = uid;
    }

    final remoteFarms = await FirebaseService.instance.fetchFarms();
    if (remoteFarms.isEmpty) return;

    for (final remote in remoteFarms) {
      _firestoreFarmIds.add(remote.id);
      final idx = _farms.indexWhere((f) => f.id == remote.id);
      if (idx != -1) {
        _farms[idx] = remote;
      } else {
        _farms.insert(0, remote);
      }
    }
    notifyListeners();
  }

  void clearFirestoreAccountData() {
    _farms.removeWhere(_firestoreFarmIds.contains);
    _firestoreFarmIds.clear();
    _deforestationHistory.clear();
    _carbonFootprintHistory.clear();
    _firestoreOwnerUid = null;
    notifyListeners();
  }

  void addFarm(Farm farm) {
    _farms.insert(0, farm);
    final uid = FirebaseService.instance.currentUser?.uid;
    if (uid != null && uid == _firestoreOwnerUid) {
      _firestoreFarmIds.add(farm.id);
    }
    notifyListeners();
    // Fire-and-forget sync to Firestore
    FirebaseService.instance.syncFarmToFirestore(farm);
  }

  Future<bool> updateFarmBoundary({
    required String farmId,
    required List<LatLng> polygon,
    required double areaHa,
    required double perimeterMeters,
    double walkingDistanceMeters = 0.0,
    double? gpsAccuracyMeters,
    DateTime? boundaryRecordedAt,
    List<GpsTrackPoint> gpsTrackPoints = const [],
  }) async {
    final idx = _farms.indexWhere((f) => f.id == farmId);
    if (idx == -1) return false;

    final current = _farms[idx];
    final wasUnmapped = current.polygon.length < 3;
    final nextProgress = wasUnmapped
        ? math.max(current.progress, 0.65).clamp(0.0, 1.0)
        : current.progress;

    _farms[idx] = current.copyWith(
      polygon: polygon,
      areaHa: areaHa,
      perimeterMeters: perimeterMeters,
      walkingDistanceMeters: walkingDistanceMeters,
      gpsAccuracyMeters: gpsAccuracyMeters,
      boundaryRecordedAt: boundaryRecordedAt ?? DateTime.now(),
      gpsTrackPoints: gpsTrackPoints,
      progress: nextProgress,
    );
    notifyListeners();
    return FirebaseService.instance.syncFarmToFirestore(_farms[idx]);
  }

  Future<void> runVerification(String farmId) async {
    final idx = _farms.indexWhere((f) => f.id == farmId);
    if (idx != -1) {
      // Simulate verification algorithm based on Hansen 2020 baseline
      final current = _farms[idx];
      final isCompliant = current.hansenScore < 0.20 && current.overlapScore < 0.10;
      
      _farms[idx] = current.copyWith(
        isVerified: isCompliant,
        status: isCompliant ? 'verified' : 'flagged',
        eudrCompliant: isCompliant,
        progress: isCompliant ? 1.0 : 0.75,
        flags: isCompliant ? [] : ['Hansen 2020 Tree Cover Loss Alert', 'EUDR Buffer Zone Inspection Required'],
      );
      notifyListeners();
    }
  }

  Future<void> screenAllPendingFarms() async {
    for (int i = 0; i < _farms.length; i++) {
      if (_farms[i].status == 'pending') {
        await runVerification(_farms[i].id);
      }
    }
  }

  Future<void> loadFarmIntelligenceHistory(String farmId) async {
    final remoteDef = await FirebaseService.instance.fetchDeforestationHistory(
      farmId,
    );
    if (remoteDef.isNotEmpty) {
      final list = _deforestationHistory.putIfAbsent(farmId, () => []);
      for (final item in remoteDef) {
        if (!list.any((e) => e.analysisId == item.analysisId)) {
          list.add(item);
        }
      }
      list.sort((a, b) => b.analyzedAt.compareTo(a.analyzedAt));
      final idx = _farms.indexWhere((f) => f.id == farmId);
      if (idx != -1 && _farms[idx].latestDeforestationAnalysis == null) {
        _farms[idx] = _farms[idx].copyWith(
          latestDeforestationAnalysis: list.first,
        );
      }
    }

    final remoteCarbon =
        await FirebaseService.instance.fetchCarbonFootprintHistory(farmId);
    if (remoteCarbon.isNotEmpty) {
      final list = _carbonFootprintHistory.putIfAbsent(farmId, () => []);
      for (final item in remoteCarbon) {
        if (!list.any((e) => e.calculationId == item.calculationId)) {
          list.add(item);
        }
      }
      list.sort((a, b) => b.calculatedAt.compareTo(a.calculatedAt));
      final idx = _farms.indexWhere((f) => f.id == farmId);
      if (idx != -1 && _farms[idx].latestCarbonFootprint == null) {
        _farms[idx] = _farms[idx].copyWith(latestCarbonFootprint: list.first);
      }
    }
    notifyListeners();
  }

  Future<bool> saveDeforestationAnalysis(
    DeforestationAnalysisModel analysis,
  ) async {
    if (analysis.isOfflineOrBackendUnavailable) {
      return false;
    }
    final list = _deforestationHistory.putIfAbsent(analysis.farmId, () => []);
    list.removeWhere((e) => e.analysisId == analysis.analysisId);
    list.insert(0, analysis);

    final idx = _farms.indexWhere((f) => f.id == analysis.farmId);
    if (idx != -1) {
      final current = _farms[idx];
      final nextScore = (analysis.affectedPercentage ?? 0.0) / 100.0;
      final String nextRisk;
      final String nextStatus;
      final bool nextVerified;
      final bool? nextEudr;
      final List<String> nextFlags;

      switch (analysis.eudrOutcome) {
        case EudrOutcome.green:
          nextRisk = 'Low';
          nextStatus = 'verified';
          nextVerified = true;
          nextEudr = true;
          nextFlags = const [];
          break;
        case EudrOutcome.red:
          nextRisk = 'High';
          nextStatus = 'flagged';
          nextVerified = false;
          nextEudr = false;
          nextFlags = [analysis.statusHeadline, analysis.statusReason];
          break;
        case EudrOutcome.yellow:
          nextRisk = 'Verify';
          nextStatus = 'pending';
          nextVerified = false;
          nextEudr = null;
          nextFlags = [analysis.statusReason];
          break;
      }

      _farms[idx] = current.copyWith(
        latestDeforestationAnalysis: analysis,
        hansenScore: nextScore,
        hansenRisk: nextRisk,
        status: nextStatus,
        isVerified: nextVerified,
        eudrCompliant: nextEudr,
        flags: nextFlags,
        progress: analysis.eudrOutcome == EudrOutcome.green
            ? 1.0
            : math.max(current.progress, 0.75).clamp(0.0, 1.0),
      );
    }
    notifyListeners();

    final historySynced =
        await FirebaseService.instance.saveDeforestationAnalysis(analysis);
    if (idx != -1) {
      final farmSynced =
          await FirebaseService.instance.syncFarmToFirestore(_farms[idx]);
      return historySynced && farmSynced;
    }
    return historySynced;
  }

  Future<bool> saveCarbonFootprint(CarbonFootprintRecord record) async {
    final list = _carbonFootprintHistory.putIfAbsent(record.farmId, () => []);
    list.removeWhere((e) => e.calculationId == record.calculationId);
    list.insert(0, record);

    final idx = _farms.indexWhere((f) => f.id == record.farmId);
    if (idx != -1) {
      _farms[idx] = _farms[idx].copyWith(latestCarbonFootprint: record);
    }
    notifyListeners();

    final historySynced =
        await FirebaseService.instance.saveCarbonFootprint(record);
    if (idx != -1) {
      final farmSynced =
          await FirebaseService.instance.syncFarmToFirestore(_farms[idx]);
      return historySynced && farmSynced;
    }
    return historySynced;
  }

  void addCarbonAudit(CarbonAuditRecord audit) {
    _carbonAudits.insert(0, audit);
    // update farm carbon figures if matched
    final idx = _farms.indexWhere((f) => f.id == audit.farmId);
    if (idx != -1) {
      _farms[idx] = _farms[idx].copyWith(
        carbonOffsetTons: audit.netCo2e,
        carbonSequestrationTons: audit.sequestration,
      );
    }
    notifyListeners();
  }

  void addBatch(SupplyChainBatch batch) {
    _batches.insert(0, batch);
    notifyListeners();
  }

  void advanceBatchStage(String batchId) {
    final idx = _batches.indexWhere((b) => b.id == batchId);
    if (idx != -1) {
      final current = _batches[idx];
      if (current.currentStepIndex < current.checkpoints.length - 1) {
        current.currentStepIndex++;
        current.checkpoints[current.currentStepIndex] = CustodyCheckpoint(
          title: current.checkpoints[current.currentStepIndex].title,
          location: current.checkpoints[current.currentStepIndex].location,
          timestamp: DateTime.now(),
          custodian: 'Verified Custodian Lead',
          isCompleted: true,
          notes: 'Digital custody handshake confirmed via TERRON node',
        );
        notifyListeners();
      }
    }
  }
}
