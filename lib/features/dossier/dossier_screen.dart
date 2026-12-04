import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/state/terron_state.dart';

class DossierScreen extends StatefulWidget {
  final String? initialFarmId;
  const DossierScreen({super.key, this.initialFarmId});

  @override
  State<DossierScreen> createState() => _DossierScreenState();
}

class _DossierScreenState extends State<DossierScreen> {
  String? _selectedFarmId;

  @override
  void initState() {
    super.initState();
    final farms = TerronState.instance.farms;
    if (widget.initialFarmId != null &&
        farms.any((f) => f.id == widget.initialFarmId)) {
      _selectedFarmId = widget.initialFarmId;
    } else if (farms.isNotEmpty) {
      _selectedFarmId = farms.first.id;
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
            appBar: AppBar(title: const Text('Environmental Dossier')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.folder_open_rounded,
                      size: 42,
                      color: TerronColors.textMuted,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Register a farm to build its readiness report.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: TerronColors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    TerronButton(
                      label: 'Open farm registry',
                      icon: Icons.agriculture_rounded,
                      onPressed: () => context.go('/farm-registration'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final selectedFarm = farms.firstWhere(
          (f) => f.id == _selectedFarmId,
          orElse: () => farms.first,
        );

        final dateFormat = DateFormat('MMMM dd, yyyy');

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          appBar: AppBar(
            title: const Text('Environmental Dossier'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TerronBadge(
                  label: 'Readiness preview',
                  color: TerronColors.emerald,
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Farm selector
                if (farms.isNotEmpty) ...[
                  const Text(
                    'Select farm for readiness report',
                    style: TextStyle(
                      color: TerronColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: TerronColors.darkCard,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: TerronColors.darkBorder),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedFarmId,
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
                            child: Row(
                              children: [
                                Icon(
                                  f.isVerified
                                      ? Icons.verified_rounded
                                      : Icons.pending_rounded,
                                  size: 16,
                                  color: f.isVerified
                                      ? TerronColors.mint
                                      : TerronColors.amber,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${f.name} (${f.county})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() => _selectedFarmId = v),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                if (farms.isNotEmpty) ...[
                  _buildReadinessCard(selectedFarm),
                  const SizedBox(height: 16),
                ],

                // Dossier preview based on locally recorded data
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: TerronColors.darkCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: TerronColors.mint.withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: TerronColors.emerald.withValues(alpha: 0.08),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Seal
                      Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  TerronColors.emerald,
                                  TerronColors.teal,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.verified_user_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'FARM READINESS REPORT',
                                  style: TextStyle(
                                    color: TerronColors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  selectedFarm.latestDeforestationAnalysis != null ||
                                          selectedFarm.latestCarbonFootprint != null
                                      ? 'Farm data summary • saved satellite & carbon records'
                                      : 'Farm data summary • external checks not yet run',
                                  style: TextStyle(
                                    color: TerronColors.mint,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.data_object_rounded,
                            color: TerronColors.textPrimary,
                            size: 36,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: TerronColors.darkSurface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: TerronColors.darkBorder),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'DRAFT: ${selectedFarm.id} • ${DateFormat('yyyy').format(DateTime.now())}',
                              style: const TextStyle(
                                color: TerronColors.textPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              dateFormat.format(DateTime.now()),
                              style: const TextStyle(
                                color: TerronColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 24, color: TerronColors.darkBorder),

                      // Section 1: Producer & Origin
                      _sectionTitle('1. Producer & Geolocation Coordinates'),
                      const SizedBox(height: 8),
                      _metaRow('Operator Name', selectedFarm.ownerName),
                      _metaRow('Farm Designation', selectedFarm.name),
                      _metaRow(
                        'Administrative Location',
                        '${selectedFarm.village}, ${selectedFarm.subCounty}, ${selectedFarm.county}',
                      ),
                      _metaRow('Cadastral / Land Ref', selectedFarm.landRef),
                      _metaRow(
                        'Surface Area',
                        '${selectedFarm.areaHa.toStringAsFixed(2)} Hectares',
                      ),
                      _metaRow(
                        'Geofence Vertices',
                        '${selectedFarm.polygon.length} Polygon Anchor Points',
                      ),
                      const SizedBox(height: 16),

                      // Section 2: Deforestation Verification
                      _sectionTitle('2. Satellite Deforestation Screening (EUDR Cutoff: 31 Dec 2020)'),
                      const SizedBox(height: 8),
                      if (selectedFarm.latestDeforestationAnalysis != null) ...[
                        _metaRow(
                          'Assessment Outcome',
                          '${selectedFarm.latestDeforestationAnalysis!.outcomeLabel} — ${selectedFarm.latestDeforestationAnalysis!.statusHeadline}',
                          isHighlight: true,
                        ),
                        _metaRow(
                          'Historical Tree Cover (2020)',
                          selectedFarm.latestDeforestationAnalysis!.historicalForestPct != null
                              ? '${selectedFarm.latestDeforestationAnalysis!.historicalForestPct!.toStringAsFixed(1)}% (${selectedFarm.latestDeforestationAnalysis!.historicalForestAreaHa?.toStringAsFixed(3) ?? '—'} ha)'
                              : 'Unavailable',
                        ),
                        _metaRow(
                          'Post-2020 Loss Area',
                          selectedFarm.latestDeforestationAnalysis!.affectedAreaHa != null
                              ? '${selectedFarm.latestDeforestationAnalysis!.affectedAreaHa!.toStringAsFixed(3)} ha (${selectedFarm.latestDeforestationAnalysis!.affectedPercentage?.toStringAsFixed(2) ?? '0'}%)'
                              : 'Unavailable',
                        ),
                        _metaRow(
                          'Dataset Coverage',
                          '${selectedFarm.latestDeforestationAnalysis!.coveragePct.toStringAsFixed(1)}%',
                        ),
                        _metaRow(
                          'Analysis Date',
                          DateFormat('yyyy-MM-dd HH:mm').format(
                            selectedFarm.latestDeforestationAnalysis!.analyzedAt,
                          ),
                        ),
                      ] else ...[
                        _metaRow('Baseline Cutoff Date', 'December 31, 2020'),
                        _metaRow(
                          'Satellite Screening Status',
                          'Not yet analyzed with Hansen GFC / ESA WorldCover',
                        ),
                        _metaRow(
                          'Preliminary Status',
                          'Manual / Satellite verification required',
                          isHighlight: true,
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Section 3: Clearly labeled illustrative visualization
                      _sectionTitle(
                        '3. Canopy trend (illustrative sample data)',
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'No satellite time series is connected. This chart is illustrative only.',
                        style: TextStyle(
                          color: TerronColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 120,
                        child: LineChart(
                          LineChartData(
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              horizontalInterval: 0.2,
                              getDrawingHorizontalLine: (val) => FlLine(
                                color: TerronColors.darkBorder,
                                strokeWidth: 0.8,
                              ),
                            ),
                            titlesData: FlTitlesData(
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 22,
                                  getTitlesWidget: (v, _) {
                                    const m = ['S1', 'S2', 'S3', 'S4', 'S5'];
                                    if (v.toInt() < m.length) {
                                      return Text(
                                        m[v.toInt()],
                                        style: const TextStyle(
                                          color: TerronColors.textMuted,
                                          fontSize: 9,
                                        ),
                                      );
                                    }
                                    return const SizedBox();
                                  },
                                ),
                              ),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 28,
                                  getTitlesWidget: (v, _) => Text(
                                    v.toStringAsFixed(1),
                                    style: const TextStyle(
                                      color: TerronColors.textMuted,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                              ),
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            minY: 0.4,
                            maxY: 1.0,
                            lineBarsData: [
                              LineChartBarData(
                                spots: const [
                                  FlSpot(0, 0.78),
                                  FlSpot(1, 0.81),
                                  FlSpot(2, 0.83),
                                  FlSpot(3, 0.85),
                                  FlSpot(4, 0.87),
                                ],
                                isCurved: true,
                                color: TerronColors.mint,
                                barWidth: 2.5,
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: TerronColors.mint.withValues(
                                    alpha: 0.15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Section 4: Carbon Footprint Ledger
                      _sectionTitle('4. Farm Carbon Footprint Assessment'),
                      const SizedBox(height: 4),
                      if (selectedFarm.latestCarbonFootprint != null) ...[
                        Text(
                          selectedFarm.latestCarbonFootprint!.methodology,
                          style: const TextStyle(
                            color: TerronColors.textMuted,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _metaRow(
                          'Total Farm Footprint',
                          '${selectedFarm.latestCarbonFootprint!.totalKgCo2e.toStringAsFixed(1)} kg CO2e (${selectedFarm.latestCarbonFootprint!.totalTonnesCo2e.toStringAsFixed(3)} t CO2e)',
                          isHighlight: true,
                        ),
                        _metaRow(
                          'Emissions per Hectare',
                          selectedFarm.latestCarbonFootprint!.emissionsPerHaKg != null
                              ? '${selectedFarm.latestCarbonFootprint!.emissionsPerHaKg!.toStringAsFixed(1)} kg CO2e/ha'
                              : 'Unavailable',
                        ),
                        _metaRow(
                          'Data Completeness',
                          '${selectedFarm.latestCarbonFootprint!.dataCompletenessPct.toStringAsFixed(0)}%',
                        ),
                        _metaRow(
                          'Calculation Date',
                          DateFormat('yyyy-MM-dd HH:mm').format(
                            selectedFarm.latestCarbonFootprint!.calculatedAt,
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'No activity-based carbon footprint calculated yet for this farm.',
                          style: TextStyle(
                            color: TerronColors.textMuted,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _metaRow(
                          'Carbon Footprint Status',
                          'Not yet calculated',
                        ),
                      ],
                      const Divider(height: 24, color: TerronColors.darkBorder),

                      // Sign-off
                      Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Issued by:',
                                style: TextStyle(
                                  color: TerronColors.textMuted,
                                  fontSize: 10,
                                ),
                              ),
                              Text(
                                'TERRON Geospatial Protocol',
                                style: TextStyle(
                                  color: TerronColors.mint,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Text(
                                'Locally recorded draft • not an official certificate',
                                style: TextStyle(
                                  color: TerronColors.textMuted,
                                  fontSize: 9,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: TerronColors.emerald.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: TerronColors.emerald.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            child: const Text(
                              'DRAFT',
                              style: TextStyle(
                                color: TerronColors.mint,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Action buttons
                Row(
                  children: [
                    Expanded(
                      child: TerronButton(
                        label: 'Copy GeoJSON',
                        icon: Icons.data_object_rounded,
                        onPressed: () => _copyGeoJson(selectedFarm),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TerronButton(
                        label: 'Copy farm ID',
                        icon: Icons.share_rounded,
                        isOutlined: true,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: selectedFarm.id),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Farm ID copied. No public audit link is configured.',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: TerronColors.mint,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildReadinessCard(Farm farm) {
    final checks = <(String, bool)>[
      (
        'Producer identity and contact',
        farm.ownerName.trim().isNotEmpty && farm.phone.trim().isNotEmpty,
      ),
      ('Parcel reference recorded', farm.landRef.trim().isNotEmpty),
      (
        'Administrative location recorded',
        farm.county.trim().isNotEmpty &&
            farm.subCounty.trim().isNotEmpty &&
            farm.village.trim().isNotEmpty,
      ),
      ('Tenure document listed', farm.documents.isNotEmpty),
      ('Boundary has at least three vertices', farm.polygon.length >= 3),
      ('Local screening status recorded', farm.status != 'pending'),
    ];
    final complete = checks.where((check) => check.$2).length;
    final score = complete / checks.length;

    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'EUDR data readiness',
                  style: TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${(score * 100).round()}%',
                style: const TextStyle(
                  color: TerronColors.mint,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Completeness guide only. This score does not establish legal compliance or replace competent authority review.',
            style: TextStyle(color: TerronColors.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: score,
              minHeight: 6,
              backgroundColor: TerronColors.darkBorder,
              valueColor: const AlwaysStoppedAnimation(TerronColors.mint),
            ),
          ),
          const SizedBox(height: 8),
          ...checks.map(
            (check) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    check.$2
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: check.$2 ? TerronColors.success : TerronColors.amber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      check.$1,
                      style: const TextStyle(
                        color: TerronColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Text(
                    check.$2 ? 'Ready' : 'Needed',
                    style: TextStyle(
                      color: check.$2
                          ? TerronColors.success
                          : TerronColors.amber,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyGeoJson(Farm farm) async {
    if (farm.polygon.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add at least three GPS boundary points before exporting GeoJSON.',
          ),
        ),
      );
      return;
    }

    final ring = farm.polygon
        .map((point) => [point.longitude, point.latitude])
        .toList();
    if (ring.first[0] != ring.last[0] || ring.first[1] != ring.last[1]) {
      ring.add(ring.first);
    }
    final feature = {
      'type': 'Feature',
      'properties': {
        'farm_id': farm.id,
        'name': farm.name,
        'owner': farm.ownerName,
        'crop': farm.cropType,
        'county': farm.county,
        'sub_county': farm.subCounty,
        'village': farm.village,
        'land_reference': farm.landRef,
        'area_ha': farm.areaHa,
        'perimeter_m': farm.perimeterMeters,
        'source': 'TERRON locally recorded farm data',
      },
      'geometry': {
        'type': 'Polygon',
        'coordinates': [ring],
      },
    };
    await Clipboard.setData(ClipboardData(text: jsonEncode(feature)));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'GeoJSON copied. Coordinates use WGS84 longitude, latitude order.',
          ),
        ),
      );
    }
  }

  Widget _metaRow(String label, String value, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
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
              style: TextStyle(
                color: isHighlight
                    ? TerronColors.mint
                    : TerronColors.textPrimary,
                fontSize: 11,
                fontWeight: isHighlight ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
