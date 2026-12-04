import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:terron/core/models/deforestation_analysis.dart';
import 'package:terron/core/services/deforestation_service.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/utils/geo_utils.dart';
import 'package:terron/core/widgets/terron_widgets.dart';

enum _OverlayLayerMode { combined, baseline2020, post2020Loss }

class DeforestationRiskScreen extends StatefulWidget {
  final String? initialFarmId;

  const DeforestationRiskScreen({super.key, this.initialFarmId});

  @override
  State<DeforestationRiskScreen> createState() =>
      _DeforestationRiskScreenState();
}

class _DeforestationRiskScreenState extends State<DeforestationRiskScreen> {
  final MapController _mapController = MapController();
  bool _isMapReady = false;
  bool _isAnalyzing = false;
  String? _selectedFarmId;
  DeforestationAnalysisModel? _activeResult;
  _OverlayLayerMode _layerMode = _OverlayLayerMode.combined;

  @override
  void initState() {
    super.initState();
    _initSelectedFarm();
  }

  void _initSelectedFarm() {
    final farms = TerronState.instance.farms;
    if (farms.isEmpty) return;

    Farm selected = farms.first;
    if (widget.initialFarmId != null) {
      final match = TerronState.instance.getFarmById(widget.initialFarmId!);
      if (match != null) selected = match;
    }
    _selectedFarmId = selected.id;
    _activeResult = selected.latestDeforestationAnalysis;
    TerronState.instance.loadFarmIntelligenceHistory(selected.id);
  }

  void _selectFarm(String farmId) {
    final farm = TerronState.instance.getFarmById(farmId);
    if (farm == null) return;
    setState(() {
      _selectedFarmId = farmId;
      _activeResult = farm.latestDeforestationAnalysis;
    });
    TerronState.instance.loadFarmIntelligenceHistory(farmId);
    if (farm.polygon.isNotEmpty) {
      _fitPolygon(farm.polygon);
    }
  }

  void _fitPolygon(List<LatLng> polygon) {
    if (!_isMapReady || !mounted || polygon.isEmpty) return;
    if (polygon.length == 1) {
      _mapController.move(polygon.first, 16.0);
      return;
    }
    final bounds = LatLngBounds.fromPoints(polygon);
    if ((bounds.north - bounds.south).abs() < 0.00005 &&
        (bounds.east - bounds.west).abs() < 0.00005) {
      _mapController.move(polygon.first, 17.5);
      return;
    }
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(28),
        maxZoom: 18.0,
      ),
    );
  }

  Future<void> _runAnalysis(Farm farm) async {
    if (_isAnalyzing) return;
    setState(() => _isAnalyzing = true);

    final result = await DeforestationService.analyzeFarm(farm: farm);
    if (!mounted) return;

    bool synced = false;
    if (!result.isOfflineOrBackendUnavailable) {
      synced = await TerronState.instance.saveDeforestationAnalysis(result);
    }
    if (!mounted) return;

    setState(() {
      _isAnalyzing = false;
      _activeResult = result;
    });

    if (farm.polygon.isNotEmpty) {
      _fitPolygon(farm.polygon);
    }

    final snackMsg = result.isOfflineOrBackendUnavailable
        ? 'Backend unavailable — returned Yellow (unverified) state without fabricating data.'
        : synced
        ? 'Analysis completed and saved to Firestore.'
        : 'Analysis completed locally (Firestore sync pending).';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(snackMsg),
        backgroundColor: _outcomeColor(result.eudrOutcome),
      ),
    );
  }

  Future<void> _showBackendConfigDialog() async {
    final ctrl = TextEditingController(text: DeforestationService.backendUrl);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TerronColors.darkCard,
        title: const Text(
          'Geospatial Backend URL',
          style: TextStyle(color: TerronColors.textPrimary, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the FastAPI geospatial backend URL. For a USB-connected Android phone using "adb reverse tcp:8000 tcp:8000", keep http://127.0.0.1:8000. On Wi-Fi LAN, use http://<PC-LAN-IP>:8000.',
              style: TextStyle(color: TerronColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              style: const TextStyle(color: TerronColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Backend Base URL',
                hintText: 'http://127.0.0.1:8000',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save URL'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated != null && updated.trim().isNotEmpty) {
      setState(() => DeforestationService.setBackendUrl(updated));
    }
  }

  Color _outcomeColor(EudrOutcome outcome) {
    switch (outcome) {
      case EudrOutcome.green:
        return TerronColors.mint;
      case EudrOutcome.red:
        return TerronColors.danger;
      case EudrOutcome.yellow:
        return TerronColors.amber;
    }
  }

  IconData _outcomeIcon(EudrOutcome outcome) {
    switch (outcome) {
      case EudrOutcome.green:
        return Icons.verified_rounded;
      case EudrOutcome.red:
        return Icons.report_problem_rounded;
      case EudrOutcome.yellow:
        return Icons.help_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final farms = TerronState.instance.farms;
        if (farms.isEmpty) {
          return Scaffold(
            backgroundColor: TerronColors.darkBg,
            appBar: AppBar(title: const Text('Deforestation Risk Analysis')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: TerronButton(
                  label: 'Register a Farm First',
                  icon: Icons.agriculture_rounded,
                  onPressed: () => context.go('/farm-registration'),
                ),
              ),
            ),
          );
        }

        final selectedFarm = farms.firstWhere(
          (f) => f.id == _selectedFarmId,
          orElse: () => farms.first,
        );
        final history = TerronState.instance.deforestationHistoryForFarm(
          selectedFarm.id,
        );
        final displayResult =
            _activeResult ??
            selectedFarm.latestDeforestationAnalysis ??
            (history.isNotEmpty ? history.first : null);

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          appBar: AppBar(
            title: const Text('Deforestation Risk Analysis'),
            actions: [
              IconButton(
                icon: const Icon(Icons.dns_rounded),
                tooltip: 'Configure geospatial backend URL',
                onPressed: _showBackendConfigDialog,
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFarmSelector(farms, selectedFarm),
                const SizedBox(height: 12),
                _buildActionCard(selectedFarm),
                const SizedBox(height: 16),
                if (displayResult != null) ...[
                  _buildOutcomeBanner(displayResult),
                  const SizedBox(height: 16),
                ],
                _buildMapCard(selectedFarm, displayResult),
                const SizedBox(height: 16),
                if (displayResult != null) ...[
                  _buildMetricsGrid(selectedFarm, displayResult),
                  const SizedBox(height: 16),
                  if (displayResult.lossByYearHa.values.any((v) => v > 0) ||
                      displayResult.lossCrossTab.hasAnyData) ...[
                    _buildLossBreakdownCard(displayResult),
                    const SizedBox(height: 16),
                  ],
                  if (displayResult.esa2020Breakdown.isNotEmpty ||
                      displayResult.esa2021Breakdown.isNotEmpty) ...[
                    _buildLandCoverComparisonCard(displayResult),
                    const SizedBox(height: 16),
                  ],
                  _buildDatasetsAndLimitationsCard(displayResult),
                  const SizedBox(height: 16),
                ],
                _buildHistorySection(history, displayResult),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFarmSelector(List<Farm> farms, Farm selectedFarm) {
    return TerronCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.agriculture_rounded,
                color: TerronColors.mint,
                size: 16,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Selected Farm & Saved GPS Polygon',
                  style: TextStyle(
                    color: TerronColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${selectedFarm.polygon.length} pts',
                style: TextStyle(
                  color: selectedFarm.polygon.length >= 3
                      ? TerronColors.mint
                      : TerronColors.amber,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: selectedFarm.id,
              isExpanded: true,
              dropdownColor: TerronColors.darkCard,
              style: const TextStyle(
                color: TerronColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              items: farms.map((f) {
                return DropdownMenuItem(
                  value: f.id,
                  child: Text(
                    '${f.name} (${f.county} • ${f.areaHa.toStringAsFixed(2)} ha)',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) _selectFarm(val);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(Farm farm) {
    final hasValidPoly = farm.polygon.length >= 3;
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.satellite_alt_rounded,
                color: TerronColors.cyan,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'EUDR Cutoff Screening (31 Dec 2020)',
                  style: TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              GestureDetector(
                onTap: _showBackendConfigDialog,
                child: TerronBadge(
                  label: 'API',
                  color: TerronColors.cyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Backend: ${DeforestationService.backendUrl} • Datasets: UMD Hansen GFC v1.12 (2000–2024) & ESA WorldCover 2020/2021',
            style: const TextStyle(
              color: TerronColors.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 12),
          if (!hasValidPoly) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: TerronColors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: TerronColors.amber.withValues(alpha: 0.35),
                ),
              ),
              child: const Text(
                'This farm has fewer than 3 GPS boundary vertices. Record the physical farm boundary first before running satellite screening.',
                style: TextStyle(color: TerronColors.amber, fontSize: 11),
              ),
            ),
            const SizedBox(height: 10),
            TerronButton(
              label: 'Walk / Map GPS Boundary',
              icon: Icons.directions_walk_rounded,
              color: TerronColors.amber,
              onPressed: () => context.push('/gps-mapping?farmId=${farm.id}'),
            ),
          ] else
            TerronButton(
              label: _isAnalyzing
                  ? 'Analyzing Satellite Rasters…'
                  : 'Run Historical Deforestation Analysis',
              icon: Icons.analytics_rounded,
              isLoading: _isAnalyzing,
              onPressed: _isAnalyzing ? null : () => _runAnalysis(farm),
            ),
        ],
      ),
    );
  }

  Widget _buildOutcomeBanner(DeforestationAnalysisModel result) {
    final color = _outcomeColor(result.eudrOutcome);
    final icon = _outcomeIcon(result.eudrOutcome);

    return TerronCard(
      color: color.withValues(alpha: 0.10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        TerronBadge(
                          label: result.outcomeLabel,
                          color: color,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            DateFormat('MMM d, yyyy HH:mm')
                                .format(result.analyzedAt),
                            style: const TextStyle(
                              color: TerronColors.textMuted,
                              fontSize: 11,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      result.statusHeadline,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            result.statusReason,
            style: const TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: TerronColors.darkSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: TerronColors.darkBorder),
            ),
            child: Text(
              result.eudrDisclaimer,
              style: const TextStyle(
                color: TerronColors.textSecondary,
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapCard(Farm farm, DeforestationAnalysisModel? result) {
    final center = farm.polygon.isNotEmpty
        ? farm.polygon.first
        : const LatLng(-0.4197, 36.9477);
    final boundaryColor = result != null
        ? _outcomeColor(result.eudrOutcome)
        : TerronColors.mint;

    final cells = result?.observationCells ?? const <ObservationCell>[];
    final filteredCells = cells.where((c) {
      switch (_layerMode) {
        case _OverlayLayerMode.baseline2020:
          return c.kind == 'historical_tree_cover';
        case _OverlayLayerMode.post2020Loss:
          return c.kind == 'post_2020_loss' || c.kind == 'uncertain_loss';
        case _OverlayLayerMode.combined:
          return true;
      }
    }).toList();

    return TerronCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.map_rounded, color: TerronColors.mint, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Boundary & Satellite Observation Map',
                        style: TextStyle(
                          color: TerronColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (farm.polygon.isNotEmpty)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Fit farm boundary',
                        icon: const Icon(
                          Icons.fit_screen_rounded,
                          color: TerronColors.cyan,
                          size: 18,
                        ),
                        onPressed: () => _fitPolygon(farm.polygon),
                      ),
                  ],
                ),
                if (cells.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _layerChip(
                          'Combined',
                          _OverlayLayerMode.combined,
                        ),
                        const SizedBox(width: 6),
                        _layerChip(
                          '2020 Tree Baseline',
                          _OverlayLayerMode.baseline2020,
                        ),
                        const SizedBox(width: 6),
                        _layerChip(
                          'Post-2020 Loss',
                          _OverlayLayerMode.post2020Loss,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            height: 240,
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 15.0,
                backgroundColor: TerronColors.darkBg,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onMapReady: () {
                  _isMapReady = true;
                  if (farm.polygon.isNotEmpty) {
                    _fitPolygon(farm.polygon);
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.terron.app',
                  tileProvider: NetworkTileProvider(silenceExceptions: true),
                ),
                if (filteredCells.isNotEmpty)
                  PolygonLayer(
                    polygons: filteredCells.map((cell) {
                      final cellColor = cell.kind == 'post_2020_loss'
                          ? TerronColors.danger
                          : cell.kind == 'uncertain_loss'
                          ? TerronColors.amber
                          : TerronColors.emerald;
                      return Polygon(
                        points: cell.rectanglePoints,
                        color: cellColor.withValues(alpha: 0.45),
                        borderColor: cellColor,
                        borderStrokeWidth: 1.0,
                      );
                    }).toList(),
                  ),
                if (farm.polygon.length >= 3)
                  PolygonLayer(
                    polygons: [
                      Polygon(
                        points: farm.polygon,
                        color: boundaryColor.withValues(alpha: 0.14),
                        borderColor: boundaryColor,
                        borderStrokeWidth: 3.0,
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _legendDot(
                      TerronColors.mint,
                      'Green: No potential post-2020 forest conversion detected',
                    ),
                    _legendDot(
                      TerronColors.danger,
                      'Red: Potential forest conversion detected',
                    ),
                    _legendDot(
                      TerronColors.amber,
                      'Yellow: Uncertain / requires verification',
                    ),
                  ],
                ),
                if (cells.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    result == null
                        ? 'Run satellite analysis to load ESA 2020 tree-cover & Hansen post-2020 loss cells.'
                        : result.isOfflineOrBackendUnavailable
                        ? 'Raster overlay unavailable while offline / backend disconnected.'
                        : 'No post-2020 loss pixels detected inside this parcel.',
                    style: const TextStyle(
                      color: TerronColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _layerChip(String label, _OverlayLayerMode mode) {
    final active = _layerMode == mode;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: active,
      onSelected: (_) => setState(() => _layerMode = mode),
      selectedColor: TerronColors.emerald.withValues(alpha: 0.28),
      labelStyle: TextStyle(
        color: active ? TerronColors.mint : TerronColors.textSecondary,
      ),
      side: BorderSide(
        color: active ? TerronColors.emerald : TerronColors.darkBorder,
      ),
    );
  }

  Widget _legendDot(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(
              color: TerronColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricsGrid(Farm farm, DeforestationAnalysisModel result) {
    final totalSqM = result.totalFarmAreaSqM > 0
        ? result.totalFarmAreaSqM
        : GeoUtils.calculatePolygonAreaSqMeters(farm.polygon);
    final totalHa = totalSqM / GeoUtils.sqMetersPerHectare;

    final histAreaText = result.historicalForestAreaHa != null
        ? '${result.historicalForestAreaHa!.toStringAsFixed(3)} ha (${(result.historicalForestAreaSqM ?? result.historicalForestAreaHa! * 10000).toStringAsFixed(0)} m²)'
        : 'Unavailable';
    final histPctText = result.historicalForestPct != null
        ? '${result.historicalForestPct!.toStringAsFixed(1)}%'
        : 'Unavailable';
    final affectedAreaText = result.affectedAreaHa != null
        ? '${result.affectedAreaHa!.toStringAsFixed(3)} ha (${(result.affectedAreaSqM ?? result.affectedAreaHa! * 10000).toStringAsFixed(0)} m²)'
        : 'Unavailable';
    final affectedPctText = result.affectedPercentage != null
        ? '${result.affectedPercentage!.toStringAsFixed(2)}%'
        : 'Unavailable';

    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Geospatial Assessment Metrics',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = constraints.maxWidth > 320
                  ? (constraints.maxWidth - 10) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _metricCard(
                    'Total Farm Area',
                    '${totalHa.toStringAsFixed(3)} ha (${totalSqM.toStringAsFixed(0)} m²)',
                    TerronColors.cyan,
                    tileWidth,
                  ),
                  _metricCard(
                    'Dataset Coverage',
                    '${result.coveragePct.toStringAsFixed(1)}%',
                    result.coveragePct >= 90
                        ? TerronColors.mint
                        : TerronColors.amber,
                    tileWidth,
                  ),
                  _metricCard(
                    'Historical Tree Cover (2020)',
                    histAreaText,
                    TerronColors.emerald,
                    tileWidth,
                  ),
                  _metricCard(
                    'Tree Cover Overlap %',
                    histPctText,
                    TerronColors.lightMint,
                    tileWidth,
                  ),
                  _metricCard(
                    'Post-2020 Loss Area',
                    affectedAreaText,
                    (result.affectedAreaHa ?? 0) > 0
                        ? TerronColors.danger
                        : TerronColors.mint,
                    tileWidth,
                  ),
                  _metricCard(
                    'Affected Farm %',
                    affectedPctText,
                    (result.affectedPercentage ?? 0) > 0
                        ? TerronColors.danger
                        : TerronColors.mint,
                    tileWidth,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          _infoRow('Confidence', result.confidence),
          _infoRow(
            'Analysis Date',
            DateFormat('yyyy-MM-dd HH:mm').format(result.analyzedAt),
          ),
          if (result.crsVerified.isNotEmpty)
            _infoRow('Verified Raster CRS', result.crsVerified.join(', ')),
          if (result.coverageBreakdown.isNotEmpty)
            _infoRow(
              'Per-Dataset Coverage',
              'ESA 2020: ${result.coverageBreakdown['esa2020Pct'] ?? 0}% • '
                  'ESA 2021: ${result.coverageBreakdown['esa2021Pct'] ?? 0}% • '
                  'Hansen: ${result.coverageBreakdown['hansenPct'] ?? 0}%',
            ),
        ],
      ),
    );
  }

  Widget _metricCard(String title, String value, Color color, double width) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: TerronColors.darkSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TerronColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(color: TerronColors.textMuted, fontSize: 10),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLossBreakdownCard(DeforestationAnalysisModel result) {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Post-2020 Loss Breakdown & Cross-Tabulation',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          if (result.lossByYearHa.values.any((v) => v > 0)) ...[
            const Text(
              'Hansen GFC Annual Loss (2021–2024)',
              style: TextStyle(
                color: TerronColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: result.lossByYearHa.entries.map((e) {
                return TerronBadge(
                  label: '${e.key}: ${e.value.toStringAsFixed(3)} ha',
                  color: e.value > 0 ? TerronColors.danger : TerronColors.mint,
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
          ],
          if (result.lossCrossTab.hasAnyData) ...[
            const Text(
              'Overlap with ESA WorldCover 2020 Baseline',
              style: TextStyle(
                color: TerronColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            _infoRow(
              '2020 Tree Cover (Class 10)',
              '${result.lossCrossTab.treeCoverHa.toStringAsFixed(4)} ha',
            ),
            _infoRow(
              '2020 Mangroves (Class 95)',
              '${result.lossCrossTab.mangrovesHa.toStringAsFixed(4)} ha',
            ),
            _infoRow(
              '2020 Cropland (Class 40)',
              '${result.lossCrossTab.croplandHa.toStringAsFixed(4)} ha',
            ),
            _infoRow(
              'Other Land Cover',
              '${result.lossCrossTab.otherLandCoverHa.toStringAsFixed(4)} ha',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLandCoverComparisonCard(DeforestationAnalysisModel result) {
    final map2020 = {
      for (final item in result.esa2020Breakdown) item.label: item.percentage,
    };
    final map2021 = {
      for (final item in result.esa2021Breakdown) item.label: item.percentage,
    };
    final labels = {...map2020.keys, ...map2021.keys}.toList();

    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Historical vs Post-Cutoff Land Cover (ESA WorldCover 2020 vs 2021)',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Indicative comparison only (ESA v100 2020 and v200 2021 use updated classification models).',
            style: TextStyle(color: TerronColors.textMuted, fontSize: 10),
          ),
          const SizedBox(height: 12),
          if (labels.isNotEmpty)
            SizedBox(
              height: math.max(120.0, labels.length * 28.0),
              child: BarChart(
                BarChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: TerronColors.darkBorder,
                      strokeWidth: 0.7,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        getTitlesWidget: (v, _) => Text(
                          '${v.toInt()}%',
                          style: const TextStyle(
                            color: TerronColors.textMuted,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        getTitlesWidget: (v, _) {
                          final idx = v.toInt();
                          if (idx < 0 || idx >= labels.length) {
                            return const SizedBox();
                          }
                          final short = labels[idx].split(' ').first;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              short,
                              style: const TextStyle(
                                color: TerronColors.textSecondary,
                                fontSize: 9,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(labels.length, (i) {
                    final lbl = labels[i];
                    return BarChartGroupData(
                      x: i,
                      barsSpace: 4,
                      barRods: [
                        BarChartRodData(
                          toY: map2020[lbl] ?? 0.0,
                          color: TerronColors.mint,
                          width: 10,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        BarChartRodData(
                          toY: map2021[lbl] ?? 0.0,
                          color: TerronColors.cyan,
                          width: 10,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              _legendDot(TerronColors.mint, '2020 (v100)'),
              const SizedBox(width: 14),
              _legendDot(TerronColors.cyan, '2021 (v200)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDatasetsAndLimitationsCard(DeforestationAnalysisModel result) {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Satellite Datasets & Assessment Limitations',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          ...result.datasets.map(
            (ds) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: TerronColors.darkSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: TerronColors.darkBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ds.name,
                      style: const TextStyle(
                        color: TerronColors.mint,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Years: ${ds.referenceYear} • Resolution: ${ds.resolution}',
                      style: const TextStyle(
                        color: TerronColors.textPrimary,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'License: ${ds.license} • ${ds.sourceUrl}',
                      style: const TextStyle(
                        color: TerronColors.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ds.limitations,
                      style: const TextStyle(
                        color: TerronColors.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (result.limitations.isNotEmpty) ...[
            const Text(
              'Assessment Limitations',
              style: TextStyle(
                color: TerronColors.amber,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ...result.limitations.map(
              (lim) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '• ',
                      style: TextStyle(color: TerronColors.amber),
                    ),
                    Expanded(
                      child: Text(
                        lim,
                        style: const TextStyle(
                          color: TerronColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistorySection(
    List<DeforestationAnalysisModel> history,
    DeforestationAnalysisModel? active,
  ) {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.history_rounded,
                color: TerronColors.mint,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Saved Assessment History (${history.length})',
                  style: const TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          if (history.isEmpty)
            const Text(
              'No saved satellite assessments for this farm yet.',
              style: TextStyle(color: TerronColors.textMuted, fontSize: 12),
            )
          else
            ...history.map((item) {
              final selected = active?.analysisId == item.analysisId;
              final color = _outcomeColor(item.eudrOutcome);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => setState(() => _activeResult = item),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: selected
                          ? color.withValues(alpha: 0.12)
                          : TerronColors.darkSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? color : TerronColors.darkBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        TerronBadge(label: item.outcomeLabel, color: color),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                DateFormat('yyyy-MM-dd HH:mm')
                                    .format(item.analyzedAt),
                                style: const TextStyle(
                                  color: TerronColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Coverage ${item.coveragePct.toStringAsFixed(0)}% • '
                                'Loss ${item.affectedAreaHa?.toStringAsFixed(3) ?? 'Unavailable'} ha',
                                style: const TextStyle(
                                  color: TerronColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: TerronColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                color: TerronColors.textMuted,
                fontSize: 11,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: TerronColors.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
