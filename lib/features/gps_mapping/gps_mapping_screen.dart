import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/utils/geo_utils.dart';
import 'package:terron/core/widgets/terron_widgets.dart';

enum _TrackingStatus { ready, recording, paused, completed }

class _LocationException implements Exception {
  final String message;
  final bool openAppSettings;
  final bool openLocationSettings;

  const _LocationException(
    this.message, {
    this.openAppSettings = false,
    this.openLocationSettings = false,
  });
}

class GpsMappingScreen extends StatefulWidget {
  final String? initialFarmId;

  const GpsMappingScreen({super.key, this.initialFarmId});

  @override
  State<GpsMappingScreen> createState() => _GpsMappingScreenState();
}

class _GpsMappingScreenState extends State<GpsMappingScreen>
    with WidgetsBindingObserver {
  // Configurable GPS quality filtering thresholds
  static const double maxAcceptedAccuracyMeters = 15.0;
  static const double minPointSpacingMeters = 3.0;
  static const double duplicateThresholdMeters = 0.5;
  static const double maxWalkingSpeedMps = 12.0;
  static const double maxInstantJumpMeters = 80.0;
  static const double endpointGapWarningMeters = 25.0;

  // Fallback camera center when no farm polygon or GPS fix is available
  static const LatLng _defaultCenter = LatLng(-0.4197, 36.9477);

  final MapController _mapController = MapController();
  bool _isMapReady = false;
  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;
  Timer? _durationTimer;

  final List<LatLng> _polygonPoints = [];
  final List<GpsTrackPoint> _acceptedTrackPoints = [];

  String? _selectedFarmId;
  LatLng? _currentLocation;
  double? _locationAccuracyMeters;

  _TrackingStatus _trackingStatus = _TrackingStatus.ready;
  bool _isManualDrawing = false;
  bool _isSatellite = false;
  bool _isLocating = false;
  bool _isSaving = false;
  bool _isStartingTracking = false;
  bool _justResumed = false;
  bool _loadedFromSavedFarm = false;
  bool _panelExpanded = true;

  double _walkingDistanceMeters = 0.0;
  double _calculatedAreaSqMeters = 0.0;
  double _calculatedAreaHa = 0.0;
  double _calculatedPerimeterMeters = 0.0;
  Duration _recordingDuration = Duration.zero;
  String? _gpsWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectInitialFarm();
  }

  @override
  void didUpdateWidget(covariant GpsMappingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFarmId != null &&
        widget.initialFarmId != oldWidget.initialFarmId &&
        widget.initialFarmId != _selectedFarmId) {
      final farm = TerronState.instance.getFarmById(widget.initialFarmId!);
      if (farm != null &&
          _trackingStatus != _TrackingStatus.recording &&
          _trackingStatus != _TrackingStatus.paused) {
        _selectedFarmId = farm.id;
        _loadFarmPolygon(farm);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      _stopStreamsAndTimers();
    } else if (state == AppLifecycleState.resumed &&
        _trackingStatus == _TrackingStatus.recording) {
      _verifyServiceAfterResume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopStreamsAndTimers();
    _mapController.dispose();
    super.dispose();
  }

  void _selectInitialFarm() {
    final farms = TerronState.instance.farms;
    if (farms.isEmpty) return;

    Farm target = farms.first;
    if (widget.initialFarmId != null) {
      final match = TerronState.instance.getFarmById(widget.initialFarmId!);
      if (match != null) {
        target = match;
      }
    }
    _selectedFarmId = target.id;
    _loadFarmPolygon(target, animateCamera: false);
  }

  Future<void> _verifyServiceAfterResume() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!mounted) return;
    if (!enabled && _trackingStatus == _TrackingStatus.recording) {
      await _pauseTracking(
        warning: 'Location services were turned off. Tracking paused.',
      );
      return;
    }
    if (_trackingStatus == _TrackingStatus.recording &&
        _positionSubscription == null) {
      _justResumed = true;
      await _startPositionStream();
    }
  }

  void _loadFarmPolygon(Farm farm, {bool animateCamera = true}) {
    _stopStreamsAndTimers();
    setState(() {
      _polygonPoints
        ..clear()
        ..addAll(farm.polygon);
      _acceptedTrackPoints
        ..clear()
        ..addAll(farm.gpsTrackPoints);
      _trackingStatus = _TrackingStatus.ready;
      _isManualDrawing = false;
      _loadedFromSavedFarm = farm.polygon.isNotEmpty;
      _walkingDistanceMeters = farm.walkingDistanceMeters;
      _recordingDuration = Duration.zero;
      _gpsWarning = null;
      _recalculateMetrics();
    });

    if (animateCamera && _polygonPoints.isNotEmpty) {
      _fitPolygonBounds(_polygonPoints);
    }
  }

  void _recalculateMetrics() {
    final isClosed =
        _trackingStatus == _TrackingStatus.completed ||
        (_loadedFromSavedFarm && _polygonPoints.length >= 3);
    _calculatedAreaSqMeters = GeoUtils.calculatePolygonAreaSqMeters(
      _polygonPoints,
    );
    _calculatedAreaHa = _calculatedAreaSqMeters / GeoUtils.sqMetersPerHectare;
    _calculatedPerimeterMeters = GeoUtils.calculatePerimeterMeters(
      _polygonPoints,
      closed: isClosed || _polygonPoints.length >= 3,
    );
  }

  void _stopStreamsAndTimers() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = null;
    _durationTimer?.cancel();
    _durationTimer = null;
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _trackingStatus != _TrackingStatus.recording) return;
      setState(() {
        _recordingDuration += const Duration(seconds: 1);
      });
    });
  }

  Future<void> _ensureLocationReady() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const _LocationException(
        'Device GPS is turned off. Enable location services to continue.',
        openLocationSettings: true,
      );
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      throw const _LocationException(
        'Location permission is permanently denied. Enable it in app settings.',
        openAppSettings: true,
      );
    }

    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const _LocationException('Location permission was not granted.');
    }
  }

  Future<void> _getCurrentLocation() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);
    try {
      await _ensureLocationReady();
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final userLoc = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _currentLocation = userLoc;
        _locationAccuracyMeters = pos.accuracy;
        if (pos.accuracy > maxAcceptedAccuracyMeters &&
            _trackingStatus == _TrackingStatus.recording) {
          _gpsWarning =
              'GPS accuracy is ±${pos.accuracy.round()} m (needs <= ${maxAcceptedAccuracyMeters.round()} m).';
        } else {
          _gpsWarning = null;
        }
      });
      _moveCamera(userLoc, 17.5);
    } on _LocationException catch (error) {
      _showLocationError(error);
    } catch (_) {
      _showMessage('Could not get a GPS fix. Move outdoors and try again.');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _startWalking() async {
    if (_isStartingTracking || _trackingStatus == _TrackingStatus.recording) {
      return;
    }

    // Confirm replacing an already-saved boundary before clearing it for a fresh walk
    if (_loadedFromSavedFarm && _polygonPoints.isNotEmpty) {
      final confirmed = await _confirmReplaceBoundary();
      if (!confirmed || !mounted) return;
    }

    setState(() => _isStartingTracking = true);
    try {
      await _ensureLocationReady();

      setState(() {
        _polygonPoints.clear();
        _acceptedTrackPoints.clear();
        _walkingDistanceMeters = 0.0;
        _calculatedAreaSqMeters = 0.0;
        _calculatedAreaHa = 0.0;
        _calculatedPerimeterMeters = 0.0;
        _recordingDuration = Duration.zero;
        _isManualDrawing = false;
        _loadedFromSavedFarm = false;
        _justResumed = false;
        _gpsWarning = null;
        _trackingStatus = _TrackingStatus.recording;
      });

      _startServiceStatusListener();
      _startDurationTimer();
      await _startPositionStream();

      // Fetch an immediate initial position so the farmer sees their starting fix right away
      try {
        final initialPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            timeLimit: Duration(seconds: 10),
          ),
        );
        if (mounted && _trackingStatus == _TrackingStatus.recording) {
          final initLatLng = LatLng(initialPos.latitude, initialPos.longitude);
          _moveCamera(initLatLng, 18.0);
          _onPositionUpdate(initialPos);
        }
      } catch (_) {
        // Position stream remains active and will capture fixes as soon as available
      }
    } on _LocationException catch (error) {
      _stopStreamsAndTimers();
      if (mounted) {
        setState(() => _trackingStatus = _TrackingStatus.ready);
      }
      _showLocationError(error);
    } catch (_) {
      _stopStreamsAndTimers();
      if (mounted) {
        setState(() => _trackingStatus = _TrackingStatus.ready);
      }
      _showMessage('Unable to start live GPS tracking.');
    } finally {
      if (mounted) setState(() => _isStartingTracking = false);
    }
  }

  void _startServiceStatusListener() {
    _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = Geolocator.getServiceStatusStream().listen((
      status,
    ) {
      if (!mounted) return;
      if (status == ServiceStatus.disabled &&
          _trackingStatus == _TrackingStatus.recording) {
        _pauseTracking(
          warning:
              'GPS signal disabled. Tracking paused — enable GPS to resume.',
        );
      }
    });
  }

  Future<void> _startPositionStream() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;

    final LocationSettings locationSettings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
        intervalDuration: const Duration(seconds: 2),
      );
    } else {
      locationSettings = const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
      );
    }

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          _onPositionUpdate,
          onError: (_) {
            if (!mounted) return;
            _pauseTracking(
              warning:
                  'Temporary GPS interruption. Check signal and tap Resume.',
            );
          },
        );
  }

  void _onPositionUpdate(Position position) {
    if (!mounted) return;
    final point = LatLng(position.latitude, position.longitude);
    final accuracy = position.accuracy;

    // Always update the live location indicator without forcing camera lock
    setState(() {
      _currentLocation = point;
      _locationAccuracyMeters = accuracy;
    });

    if (_trackingStatus != _TrackingStatus.recording) return;

    // 1. Reject poor-accuracy readings while keeping tracking alive
    if (accuracy > maxAcceptedAccuracyMeters) {
      setState(() {
        _gpsWarning =
            'Weak GPS (±${accuracy.round()} m). Waiting for <= ${maxAcceptedAccuracyMeters.round()} m accuracy…';
      });
      return;
    }

    final timestamp = position.timestamp;

    if (_acceptedTrackPoints.isNotEmpty) {
      final last = _acceptedTrackPoints.last;
      final distMeters = GeoUtils.distanceMeters(last.point, point);

      // 2. Ignore duplicate coordinates
      if ((point.latitude == last.point.latitude &&
              point.longitude == last.point.longitude) ||
          distMeters < duplicateThresholdMeters) {
        setState(() => _gpsWarning = null);
        return;
      }

      // 3. Ignore excessively close readings to filter stationary GPS drift
      if (distMeters < minPointSpacingMeters) {
        setState(() => _gpsWarning = null);
        return;
      }

      // 4. Reject sudden impossible GPS jumps during continuous walking
      if (!_justResumed) {
        final dtSeconds =
            timestamp.difference(last.timestamp).inMilliseconds / 1000.0;
        final isSpeedJump =
            dtSeconds > 0 && (distMeters / dtSeconds) > maxWalkingSpeedMps;
        final isInstantJump =
            dtSeconds <= 3.0 && distMeters > maxInstantJumpMeters;
        if (isSpeedJump || isInstantJump) {
          setState(() {
            _gpsWarning =
                'Ignored sudden GPS jump (${distMeters.round()} m). Tracking continues.';
          });
          return;
        }
      }
    }

    // 5. Accept point, store accuracy & timestamp, and recompute geodesic metrics
    setState(() {
      _justResumed = false;
      _gpsWarning = null;
      if (_polygonPoints.isNotEmpty) {
        _walkingDistanceMeters += GeoUtils.distanceMeters(
          _polygonPoints.last,
          point,
        );
      }
      _acceptedTrackPoints.add(
        GpsTrackPoint(
          point: point,
          accuracyMeters: accuracy,
          timestamp: timestamp,
        ),
      );
      _polygonPoints.add(point);
      _recalculateMetrics();
    });
  }

  Future<void> _pauseTracking({String? warning}) async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    if (!mounted) return;
    setState(() {
      _trackingStatus = _TrackingStatus.paused;
      if (warning != null) {
        _gpsWarning = warning;
      }
    });
  }

  Future<void> _resumeTracking() async {
    if (_isStartingTracking) return;
    setState(() => _isStartingTracking = true);
    try {
      await _ensureLocationReady();
      _justResumed = true;
      setState(() {
        _trackingStatus = _TrackingStatus.recording;
        _gpsWarning = null;
      });
      _startServiceStatusListener();
      _startDurationTimer();
      await _startPositionStream();
    } on _LocationException catch (error) {
      _showLocationError(error);
    } catch (_) {
      _showMessage('Unable to resume GPS tracking.');
    } finally {
      if (mounted) setState(() => _isStartingTracking = false);
    }
  }

  Future<void> _stopAndComplete() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = null;
    _durationTimer?.cancel();
    _durationTimer = null;

    if (!mounted) return;

    if (_polygonPoints.length < 3) {
      setState(() {
        _trackingStatus = _TrackingStatus.paused;
        _gpsWarning =
            'At least 3 valid boundary points are required (${_polygonPoints.length}/3 recorded). Resume walking or add points manually.';
      });
      _showMessage(
        'Need at least 3 boundary points to complete a farm polygon.',
      );
      return;
    }

    final gapMeters = GeoUtils.closingGapMeters(_polygonPoints);
    final gapWarning = gapMeters > endpointGapWarningMeters
        ? 'Start and end points are ${GeoUtils.formatDistance(gapMeters)} apart. Review the closed boundary before saving.'
        : null;

    setState(() {
      _trackingStatus = _TrackingStatus.completed;
      _isManualDrawing = false;
      _gpsWarning = gapWarning;
      _recalculateMetrics();
    });

    await _fitPolygonBounds(_polygonPoints);

    if (gapWarning != null && mounted) {
      _showEndpointGapDialog(gapMeters);
    }
  }

  Future<void> _cancelTracking() async {
    _stopStreamsAndTimers();
    final farm = _selectedFarmId != null
        ? TerronState.instance.getFarmById(_selectedFarmId!)
        : null;

    setState(() {
      _polygonPoints.clear();
      _acceptedTrackPoints.clear();
      if (farm != null && farm.polygon.isNotEmpty) {
        _polygonPoints.addAll(farm.polygon);
        _acceptedTrackPoints.addAll(farm.gpsTrackPoints);
        _loadedFromSavedFarm = true;
        _walkingDistanceMeters = farm.walkingDistanceMeters;
      } else {
        _loadedFromSavedFarm = false;
        _walkingDistanceMeters = 0.0;
      }
      _trackingStatus = _TrackingStatus.ready;
      _isManualDrawing = false;
      _recordingDuration = Duration.zero;
      _gpsWarning = null;
      _recalculateMetrics();
    });
  }

  void _toggleManualDrawing() {
    if (_trackingStatus == _TrackingStatus.recording ||
        _trackingStatus == _TrackingStatus.paused) {
      return;
    }

    if (!_isManualDrawing) {
      setState(() {
        _isManualDrawing = true;
        _trackingStatus = _TrackingStatus.ready;
        _gpsWarning = null;
      });
      return;
    }

    // Done Drawing
    setState(() {
      _isManualDrawing = false;
      if (_polygonPoints.length >= 3) {
        _trackingStatus = _TrackingStatus.completed;
      }
      _recalculateMetrics();
    });
  }

  void _onMapTap(LatLng latlng) {
    if (!_isManualDrawing) return;
    HapticFeedback.lightImpact();
    setState(() {
      if (_loadedFromSavedFarm &&
          _acceptedTrackPoints.isEmpty &&
          _polygonPoints.isEmpty) {
        _loadedFromSavedFarm = false;
      }
      if (_polygonPoints.isNotEmpty) {
        _walkingDistanceMeters += GeoUtils.distanceMeters(
          _polygonPoints.last,
          latlng,
        );
      }
      _polygonPoints.add(latlng);
      _recalculateMetrics();
    });
  }

  void _undoLastPoint() {
    if (_polygonPoints.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _polygonPoints.removeLast();
      if (_acceptedTrackPoints.length > _polygonPoints.length) {
        _acceptedTrackPoints.removeLast();
      }
      _walkingDistanceMeters = GeoUtils.calculateWalkingDistanceMeters(
        _polygonPoints,
      );
      _recalculateMetrics();
    });
  }

  void _redrawBoundary() {
    _stopStreamsAndTimers();
    setState(() {
      _polygonPoints.clear();
      _acceptedTrackPoints.clear();
      _walkingDistanceMeters = 0.0;
      _calculatedAreaSqMeters = 0.0;
      _calculatedAreaHa = 0.0;
      _calculatedPerimeterMeters = 0.0;
      _recordingDuration = Duration.zero;
      _trackingStatus = _TrackingStatus.ready;
      _isManualDrawing = false;
      _loadedFromSavedFarm = false;
      _gpsWarning = null;
    });
  }

  Future<void> _saveBoundary() async {
    if (_isSaving) return;
    final farms = TerronState.instance.farms;
    final targetFarmId = farms.any((f) => f.id == _selectedFarmId)
        ? _selectedFarmId
        : (farms.isNotEmpty ? farms.first.id : null);
    if (targetFarmId == null || _polygonPoints.length < 3) {
      _showMessage(
        'Select a farm and record at least 3 valid boundary points before saving.',
      );
      return;
    }

    setState(() => _isSaving = true);
    _recalculateMetrics();

    final avgAccuracy = _acceptedTrackPoints.isNotEmpty
        ? _acceptedTrackPoints
                  .map((p) => p.accuracyMeters)
                  .reduce((a, b) => a + b) /
              _acceptedTrackPoints.length
        : _locationAccuracyMeters;

    final synced = await TerronState.instance.updateFarmBoundary(
      farmId: targetFarmId,
      polygon: List<LatLng>.from(_polygonPoints),
      areaHa: _calculatedAreaHa,
      perimeterMeters: _calculatedPerimeterMeters,
      walkingDistanceMeters: _walkingDistanceMeters,
      gpsAccuracyMeters: avgAccuracy,
      boundaryRecordedAt: DateTime.now(),
      gpsTrackPoints: List<GpsTrackPoint>.from(_acceptedTrackPoints),
    );

    if (!mounted) return;
    setState(() {
      _selectedFarmId = targetFarmId;
      _isSaving = false;
      _loadedFromSavedFarm = true;
    });

    final farmName =
        TerronState.instance.getFarmById(targetFarmId)?.name ?? 'Farm';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          synced
              ? 'Boundary saved & synced for $farmName (${_calculatedAreaHa.toStringAsFixed(2)} ha).'
              : 'Boundary saved locally for $farmName (${_calculatedAreaHa.toStringAsFixed(2)} ha). Cloud sync pending.',
        ),
        backgroundColor: TerronColors.emerald,
      ),
    );
  }

  Future<void> _recenterCamera() async {
    if (_currentLocation != null) {
      _moveCamera(_currentLocation!, 18.0);
      return;
    }
    await _getCurrentLocation();
  }

  void _moveCamera(LatLng point, double zoom) {
    if (!_isMapReady || !mounted) return;
    _mapController.move(point, zoom.clamp(2.0, 21.0));
  }

  Future<void> _fitPolygonBounds(List<LatLng> points) async {
    if (!_isMapReady || !mounted || points.isEmpty) return;

    if (points.length == 1) {
      _moveCamera(points.first, 17.5);
      return;
    }

    final bounds = LatLngBounds.fromPoints(points);
    if ((bounds.north - bounds.south).abs() < 0.00005 &&
        (bounds.east - bounds.west).abs() < 0.00005) {
      _moveCamera(points.first, 18.0);
      return;
    }

    final media = MediaQuery.of(context);
    final topPad = media.padding.top + 88.0;
    final bottomPad = _panelExpanded
        ? math.min(media.size.height * 0.42, 290.0)
        : 150.0;
    final maxVerticalPad = math.max(0.0, media.size.height - 120.0);
    final totalVertical = topPad + bottomPad;
    final scale = totalVertical > maxVerticalPad && totalVertical > 0
        ? maxVerticalPad / totalVertical
        : 1.0;

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: EdgeInsets.fromLTRB(
          40,
          topPad * scale,
          40,
          bottomPad * scale,
        ),
        maxZoom: 18.5,
      ),
    );
  }

  void _zoomBy(double amount) {
    if (!_isMapReady || !mounted) return;
    final camera = _mapController.camera;
    final nextZoom = (camera.zoom + amount).clamp(2.0, 21.0);
    _mapController.move(camera.center, nextZoom);
  }

  Future<bool> _confirmReplaceBoundary() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TerronColors.darkCard,
        title: const Text(
          'Replace Existing Boundary?',
          style: TextStyle(color: TerronColors.textPrimary, fontSize: 16),
        ),
        content: const Text(
          'Starting a new walk will clear the currently displayed boundary draft for this farm.',
          style: TextStyle(color: TerronColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Current'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Start Fresh Walk'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showEndpointGapDialog(double gapMeters) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TerronColors.darkCard,
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: TerronColors.amber),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Endpoints Are Far Apart',
                style: TextStyle(color: TerronColors.textPrimary, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Text(
          'Your last point is ${GeoUtils.formatDistance(gapMeters)} away from the starting corner. '
          'The closing segment has been drawn for review. You can save this polygon as-is or tap Redraw to remap.',
          style: const TextStyle(
            color: TerronColors.textSecondary,
            fontSize: 13,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Review on Map'),
          ),
        ],
      ),
    );
  }

  void _showReviewSheet() {
    _fitPolygonBounds(_polygonPoints);
    final gapMeters = GeoUtils.closingGapMeters(_polygonPoints);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: TerronColors.darkCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_outlined, color: TerronColors.mint),
                SizedBox(width: 8),
                Text(
                  'Boundary Review Summary',
                  style: TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const Divider(height: 20, color: TerronColors.darkBorder),
            _reviewRow(
              'Area (Hectares)',
              '${_calculatedAreaHa.toStringAsFixed(3)} ha',
            ),
            _reviewRow(
              'Area (Acres)',
              '${GeoUtils.haToAcres(_calculatedAreaHa).toStringAsFixed(2)} ac',
            ),
            _reviewRow(
              'Area (Square Metres)',
              '${_calculatedAreaSqMeters.toStringAsFixed(0)} m²',
            ),
            _reviewRow(
              'Boundary Perimeter',
              GeoUtils.formatDistance(_calculatedPerimeterMeters),
            ),
            _reviewRow(
              'Total Walking Distance',
              GeoUtils.formatDistance(_walkingDistanceMeters),
            ),
            _reviewRow('Recorded Vertices', '${_polygonPoints.length} points'),
            _reviewRow(
              'Start-to-End Gap',
              GeoUtils.formatDistance(gapMeters),
              valueColor: gapMeters > endpointGapWarningMeters
                  ? TerronColors.amber
                  : TerronColors.mint,
            ),
            _reviewRow('Recording Duration', _formatDuration(_recordingDuration)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TerronButton(
                    label: 'Close',
                    isOutlined: true,
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TerronButton(
                    label: 'Save Boundary',
                    icon: Icons.save_rounded,
                    onPressed: () {
                      Navigator.pop(ctx);
                      _saveBoundary();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _reviewRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: TerronColors.textSecondary,
              fontSize: 12,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? TerronColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  void _showLocationError(_LocationException error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error.message),
        action: error.openAppSettings || error.openLocationSettings
            ? SnackBarAction(
                label: 'Settings',
                textColor: TerronColors.mint,
                onPressed: () {
                  if (error.openAppSettings) {
                    Geolocator.openAppSettings();
                  } else {
                    Geolocator.openLocationSettings();
                  }
                },
              )
            : null,
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final mins = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mins:$secs';
    }
    return '$mins:$secs';
  }

  String get _statusLabel {
    if (_isManualDrawing) return 'Manual Draw';
    switch (_trackingStatus) {
      case _TrackingStatus.ready:
        return 'Ready';
      case _TrackingStatus.recording:
        return 'Recording';
      case _TrackingStatus.paused:
        return 'Paused';
      case _TrackingStatus.completed:
        return 'Completed';
    }
  }

  Color get _statusColor {
    if (_isManualDrawing) return TerronColors.cyan;
    switch (_trackingStatus) {
      case _TrackingStatus.ready:
        return TerronColors.textSecondary;
      case _TrackingStatus.recording:
        return TerronColors.mint;
      case _TrackingStatus.paused:
        return TerronColors.amber;
      case _TrackingStatus.completed:
        return TerronColors.emerald;
    }
  }

  List<Polygon> _buildPolygons() {
    if (_polygonPoints.length < 3) return const <Polygon>[];
    final isWalkingLive =
        _trackingStatus == _TrackingStatus.recording ||
        _trackingStatus == _TrackingStatus.paused;

    return [
      Polygon(
        points: List<LatLng>.from(_polygonPoints),
        color: TerronColors.emerald.withValues(
          alpha: isWalkingLive ? 0.18 : 0.32,
        ),
        // Avoid drawing an automatic closing line while the farmer is still walking
        borderColor: TerronColors.mint,
        borderStrokeWidth: isWalkingLive ? 0 : 3,
      ),
    ];
  }

  List<Polyline> _buildPolylines() {
    if (_polygonPoints.length < 2) return const <Polyline>[];
    final polylines = <Polyline>[
      Polyline(
        points: List<LatLng>.from(_polygonPoints),
        color: TerronColors.cyan,
        strokeWidth: 4,
      ),
    ];

    if (_trackingStatus == _TrackingStatus.completed &&
        _polygonPoints.length >= 3) {
      polylines.add(
        Polyline(
          points: [_polygonPoints.last, _polygonPoints.first],
          color: TerronColors.mint,
          strokeWidth: 3,
          pattern: StrokePattern.dashed(segments: const [12, 8]),
        ),
      );
    }

    return polylines;
  }

  List<CircleMarker> _buildAccuracyCircles() {
    if (_currentLocation == null ||
        _locationAccuracyMeters == null ||
        _locationAccuracyMeters! <= 0) {
      return const <CircleMarker>[];
    }

    return [
      CircleMarker(
        point: _currentLocation!,
        radius: _locationAccuracyMeters!,
        useRadiusInMeter: true,
        color: Colors.blue.withValues(alpha: 0.14),
        borderColor: Colors.blue.withValues(alpha: 0.5),
        borderStrokeWidth: 1.5,
      ),
    ];
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    if (_polygonPoints.isNotEmpty) {
      final start = _polygonPoints.first;
      markers.add(
        Marker(
          key: const ValueKey('start-point-marker'),
          point: start,
          width: 28,
          height: 28,
          child: Tooltip(
            message: 'Starting Point',
            child: Container(
              decoration: BoxDecoration(
                color: TerronColors.emerald,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.flag_rounded,
                color: Colors.white,
                size: 14,
              ),
            ),
          ),
        ),
      );

      if (_isManualDrawing && _polygonPoints.length <= 30) {
        for (int i = 1; i < _polygonPoints.length; i++) {
          final pt = _polygonPoints[i];
          markers.add(
            Marker(
              key: ValueKey('manual-vertex-$i'),
              point: pt,
              width: 18,
              height: 18,
              child: Tooltip(
                message: 'Boundary point ${i + 1}',
                child: Container(
                  decoration: BoxDecoration(
                    color: TerronColors.amber,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ),
          );
        }
      } else if (_polygonPoints.length >= 2) {
        final last = _polygonPoints.last;
        markers.add(
          Marker(
            key: const ValueKey('last-point-marker'),
            point: last,
            width: 20,
            height: 20,
            child: Tooltip(
              message: _trackingStatus == _TrackingStatus.completed
                  ? 'Closing Corner'
                  : 'Last Recorded Point',
              child: Container(
                decoration: BoxDecoration(
                  color: TerronColors.amber,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ),
        );
      }
    }

    if (_currentLocation != null) {
      final accuracyText = _locationAccuracyMeters != null
          ? 'Current GPS Position (±${_locationAccuracyMeters!.toStringAsFixed(1)} m)'
          : 'Current GPS Position';
      markers.add(
        Marker(
          key: const ValueKey('current-location-marker'),
          point: _currentLocation!,
          width: 26,
          height: 26,
          child: Tooltip(
            message: accuracyText,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.blueAccent.withValues(alpha: 0.25),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: Colors.blueAccent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final farms = TerronState.instance.farms;
        final validSelectedId = farms.any((f) => f.id == _selectedFarmId)
            ? _selectedFarmId
            : (farms.isNotEmpty ? farms.first.id : null);

        final isTrackingActive =
            _trackingStatus == _TrackingStatus.recording ||
            _trackingStatus == _TrackingStatus.paused;

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          body: Stack(
            children: [
              // OpenStreetMap Layer via flutter_map
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _polygonPoints.isNotEmpty
                      ? _polygonPoints.first
                      : _defaultCenter,
                  initialZoom: 15.0,
                  minZoom: 2.0,
                  maxZoom: 21.0,
                  backgroundColor: TerronColors.darkBg,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onMapReady: () {
                    _isMapReady = true;
                    if (_polygonPoints.isNotEmpty) {
                      _fitPolygonBounds(_polygonPoints);
                    }
                  },
                  onTap: (_, point) => _onMapTap(point),
                ),
                children: [
                  if (_isSatellite)
                    TileLayer(
                      key: const ValueKey('esri-satellite'),
                      urlTemplate:
                          'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                      maxNativeZoom: 18,
                      maxZoom: 21,
                      userAgentPackageName: 'com.terron.app',
                      tileProvider: NetworkTileProvider(
                        silenceExceptions: true,
                      ),
                    )
                  else
                    TileLayer(
                      key: const ValueKey('osm-standard'),
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      maxNativeZoom: 19,
                      maxZoom: 21,
                      userAgentPackageName: 'com.terron.app',
                      tileProvider: NetworkTileProvider(
                        silenceExceptions: true,
                      ),
                    ),
                  if (_polygonPoints.length >= 3)
                    PolygonLayer(polygons: _buildPolygons()),
                  if (_polygonPoints.length >= 2)
                    PolylineLayer(polylines: _buildPolylines()),
                  if (_currentLocation != null &&
                      _locationAccuracyMeters != null &&
                      _locationAccuracyMeters! > 0)
                    CircleLayer(circles: _buildAccuracyCircles()),
                  MarkerLayer(markers: _buildMarkers()),
                ],
              ),

              // Tile Attribution Pill
              Positioned(
                left: 16,
                top: MediaQuery.of(context).padding.top + 68,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: TerronColors.darkCard.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: TerronColors.darkBorder),
                  ),
                  child: Text(
                    _isSatellite
                        ? '© Esri World Imagery'
                        : '© OpenStreetMap',
                    style: const TextStyle(
                      color: TerronColors.textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),

              // Top Bar with Farm Dropdown
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: TerronColors.darkCard.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: TerronColors.darkBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.agriculture_rounded,
                          color: TerronColors.mint,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: validSelectedId,
                              isExpanded: true,
                              dropdownColor: TerronColors.darkCard,
                              hint: const Text(
                                'Select Farm to Map',
                                style: TextStyle(
                                  color: TerronColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                              style: const TextStyle(
                                color: TerronColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              items: farms.map((f) {
                                return DropdownMenuItem(
                                  value: f.id,
                                  child: Text(
                                    '${f.name} (${f.county})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: isTrackingActive
                                  ? null
                                  : (val) {
                                      if (val != null) {
                                        setState(() => _selectedFarmId = val);
                                        final farm = TerronState.instance
                                            .getFarmById(val);
                                        if (farm != null) {
                                          _loadFarmPolygon(farm);
                                        }
                                      }
                                    },
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TerronBadge(
                          label: _statusLabel.toUpperCase(),
                          color: _statusColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Right Floating Map Controls
              Positioned(
                right: 16,
                top: MediaQuery.of(context).padding.top + 68,
                child: Column(
                  children: [
                    _mapFab(
                      Icons.layers_rounded,
                      () => setState(() => _isSatellite = !_isSatellite),
                      isActive: _isSatellite,
                      tooltip: 'Toggle satellite view',
                    ),
                    const SizedBox(height: 8),
                    _mapFab(Icons.add, () => _zoomBy(1), tooltip: 'Zoom In'),
                    const SizedBox(height: 8),
                    _mapFab(
                      Icons.remove,
                      () => _zoomBy(-1),
                      tooltip: 'Zoom Out',
                    ),
                    const SizedBox(height: 8),
                    _mapFab(
                      _isLocating
                          ? Icons.hourglass_top_rounded
                          : Icons.my_location_rounded,
                      _recenterCamera,
                      tooltip: 'Recenter on current GPS location',
                    ),
                    if (_polygonPoints.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _mapFab(
                        Icons.fit_screen_rounded,
                        () => _fitPolygonBounds(_polygonPoints),
                        tooltip: 'Fit boundary on screen',
                      ),
                    ],
                    if (_isManualDrawing && _polygonPoints.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _mapFab(
                        Icons.undo_rounded,
                        _undoLastPoint,
                        tooltip: 'Undo last point',
                      ),
                    ],
                  ],
                ),
              ),

              // Bottom Tracking Info & Control Panel
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _buildBottomPanel(validSelectedId),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomPanel(String? validSelectedId) {
    final accuracyLabel = _locationAccuracyMeters != null
        ? '±${_locationAccuracyMeters!.toStringAsFixed(1)} m'
        : '—';
    final accuracyColor = _locationAccuracyMeters == null
        ? TerronColors.textMuted
        : _locationAccuracyMeters! <= 8.0
        ? TerronColors.mint
        : _locationAccuracyMeters! <= maxAcceptedAccuracyMeters
        ? TerronColors.cyan
        : TerronColors.amber;

    final maxPanelHeight = MediaQuery.of(context).size.height * 0.45;

    return Container(
      constraints: BoxConstraints(maxHeight: maxPanelHeight),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        color: TerronColors.darkCard.withValues(alpha: 0.97),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: const Border(top: BorderSide(color: TerronColors.darkBorder)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Grabber Handle
            Center(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _panelExpanded = !_panelExpanded);
                },
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8, top: 2),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: TerronColors.textMuted.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
            // Status Header Row
            Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: _statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Status: $_statusLabel • ${_formatDuration(_recordingDuration)}',
                    style: const TextStyle(
                      color: TerronColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accuracyColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: accuracyColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'GPS $accuracyLabel',
                    style: TextStyle(
                      color: accuracyColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: Icon(
                    _panelExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    color: TerronColors.textSecondary,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _panelExpanded = !_panelExpanded),
                ),
              ],
            ),

            if (_isManualDrawing) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: TerronColors.cyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: TerronColors.cyan.withValues(alpha: 0.35),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.touch_app_rounded,
                      color: TerronColors.cyan,
                      size: 16,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tap on the map to add boundary corners • Use Undo to step back',
                        style: TextStyle(
                          color: TerronColors.cyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_gpsWarning != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: TerronColors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: TerronColors.amber.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: TerronColors.amber,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _gpsWarning!,
                        style: const TextStyle(
                          color: TerronColors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_panelExpanded) ...[
              const SizedBox(height: 10),
              // Tracking Information Metrics Grid
              LayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = (constraints.maxWidth - 16) / 3;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _metricTile(
                        'Walking Dist',
                        GeoUtils.formatDistance(_walkingDistanceMeters),
                        TerronColors.cyan,
                        tileWidth,
                      ),
                      _metricTile(
                        'Perimeter',
                        GeoUtils.formatDistance(_calculatedPerimeterMeters),
                        TerronColors.mint,
                        tileWidth,
                      ),
                      _metricTile(
                        'Points',
                        '${_polygonPoints.length}',
                        TerronColors.textPrimary,
                        tileWidth,
                      ),
                      _metricTile(
                        'Area (ha)',
                        '${_calculatedAreaHa.toStringAsFixed(2)} ha',
                        TerronColors.emerald,
                        tileWidth,
                      ),
                      _metricTile(
                        'Area (acres)',
                        '${GeoUtils.haToAcres(_calculatedAreaHa).toStringAsFixed(2)} ac',
                        TerronColors.lightMint,
                        tileWidth,
                      ),
                      _metricTile(
                        'Area (m²)',
                        '${_calculatedAreaSqMeters.toStringAsFixed(0)} m²',
                        TerronColors.textSecondary,
                        tileWidth,
                      ),
                    ],
                  );
                },
              ),
            ],

            const SizedBox(height: 12),
            _buildControls(validSelectedId),
          ],
        ),
      ),
    );
  }

  Widget _metricTile(String label, String value, Color color, double width) {
    return Container(
      width: width < 80 ? double.infinity : width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: TerronColors.darkSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TerronColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: TerronColors.textMuted, fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildControls(String? validSelectedId) {
    if (_trackingStatus == _TrackingStatus.recording ||
        _trackingStatus == _TrackingStatus.paused) {
      final isPaused = _trackingStatus == _TrackingStatus.paused;
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TerronButton(
                  label: isPaused ? 'Resume' : 'Pause',
                  icon: isPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  isOutlined: true,
                  color: isPaused ? TerronColors.mint : TerronColors.amber,
                  isLoading: _isStartingTracking,
                  onPressed: isPaused
                      ? _resumeTracking
                      : () => _pauseTracking(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TerronButton(
                  label: 'Stop & Complete',
                  icon: Icons.flag_rounded,
                  color: TerronColors.emerald,
                  onPressed: _stopAndComplete,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _cancelTracking,
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text('Cancel Tracking'),
              style: TextButton.styleFrom(foregroundColor: TerronColors.danger),
            ),
          ),
        ],
      );
    }

    if (_trackingStatus == _TrackingStatus.completed) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TerronButton(
                  label: 'Review Boundary',
                  icon: Icons.visibility_rounded,
                  isOutlined: true,
                  color: TerronColors.cyan,
                  onPressed: _showReviewSheet,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TerronButton(
                  label: 'Redraw',
                  icon: Icons.refresh_rounded,
                  isOutlined: true,
                  color: TerronColors.amber,
                  onPressed: _redrawBoundary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TerronButton(
            label: 'Save Boundary',
            icon: Icons.save_rounded,
            color: TerronColors.emerald,
            isLoading: _isSaving,
            onPressed: validSelectedId != null && _polygonPoints.length >= 3
                ? _saveBoundary
                : null,
          ),
        ],
      );
    }

    if (_isManualDrawing) {
      return Row(
        children: [
          Expanded(
            child: TerronButton(
              label: 'Done Drawing',
              icon: Icons.check_circle_outline_rounded,
              color: TerronColors.cyan,
              onPressed: _toggleManualDrawing,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TerronButton(
              label: 'Clear',
              icon: Icons.delete_outline_rounded,
              isOutlined: true,
              color: TerronColors.danger,
              onPressed: _polygonPoints.isNotEmpty ? _redrawBoundary : null,
            ),
          ),
        ],
      );
    }

    // Ready state controls
    return Column(
      children: [
        TerronButton(
          label: 'Start Walking',
          icon: Icons.directions_walk_rounded,
          color: TerronColors.emerald,
          isLoading: _isStartingTracking,
          onPressed: validSelectedId != null ? _startWalking : null,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TerronButton(
                label: 'Current Location',
                icon: Icons.my_location_rounded,
                isOutlined: true,
                color: TerronColors.cyan,
                isLoading: _isLocating,
                onPressed: _getCurrentLocation,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TerronButton(
                label: 'Manual Drawing',
                icon: Icons.edit_location_alt_rounded,
                isOutlined: true,
                color: TerronColors.mint,
                onPressed: _toggleManualDrawing,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _mapFab(
    IconData icon,
    VoidCallback onTap, {
    bool isActive = false,
    String? tooltip,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.32),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: isActive
              ? TerronColors.mint
              : TerronColors.darkCard.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isActive ? TerronColors.mint : TerronColors.darkBorder,
                ),
              ),
              child: Icon(
                icon,
                color: isActive ? Colors.black : TerronColors.textPrimary,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
