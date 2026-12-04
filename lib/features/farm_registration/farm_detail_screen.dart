import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:terron/core/models/deforestation_analysis.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/utils/geo_utils.dart';

class FarmDetailScreen extends StatelessWidget {
  final String farmId;
  const FarmDetailScreen({super.key, required this.farmId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final farm = TerronState.instance.getFarmById(farmId);
        if (farm == null) {
          return Scaffold(
            backgroundColor: TerronColors.darkBg,
            appBar: AppBar(title: const Text('Farm Details')),
            body: const Center(
              child: Text('Farm not found', style: TextStyle(color: TerronColors.textSecondary)),
            ),
          );
        }

        final statusColor = farm.status == 'verified'
            ? TerronColors.success
            : farm.status == 'flagged'
                ? TerronColors.danger
                : TerronColors.amber;

        final center = farm.polygon.isNotEmpty
            ? farm.polygon.first
            : const LatLng(-0.4197, 36.9477);
        final displayPerimeterMeters = farm.perimeterMeters > 0
            ? farm.perimeterMeters
            : GeoUtils.calculatePerimeterMeters(
                farm.polygon,
                closed: farm.polygon.length >= 3,
              );

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          appBar: AppBar(
            title: Text(farm.name),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: () => context.pop(),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.share_rounded),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Farm Dossier Link for ${farm.name} copied!')),
                  );
                },
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Status Card
                TerronCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              farm.isVerified ? Icons.verified_user_rounded : Icons.pending_actions_rounded,
                              color: statusColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  farm.name,
                                  style: const TextStyle(
                                    color: TerronColors.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'ID: ${farm.id} • ${farm.cropType}',
                                  style: const TextStyle(
                                    color: TerronColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TerronBadge(
                            label: farm.status.toUpperCase(),
                            color: statusColor,
                          ),
                        ],
                      ),
                      const Divider(height: 24, color: TerronColors.darkBorder),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final itemWidth = constraints.maxWidth > 320
                              ? (constraints.maxWidth - 12) / 2
                              : constraints.maxWidth;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _statBox('Area', '${farm.areaHa.toStringAsFixed(1)} ha', Icons.square_foot_rounded, TerronColors.cyan, itemWidth),
                              _statBox(
                                'Deforest Risk',
                                farm.latestDeforestationAnalysis != null
                                    ? farm.latestDeforestationAnalysis!.outcomeLabel
                                    : farm.hansenRisk,
                                Icons.forest_rounded,
                                farm.latestDeforestationAnalysis != null
                                    ? (farm.latestDeforestationAnalysis!.eudrOutcome == EudrOutcome.green
                                        ? TerronColors.mint
                                        : farm.latestDeforestationAnalysis!.eudrOutcome == EudrOutcome.red
                                        ? TerronColors.danger
                                        : TerronColors.amber)
                                    : (farm.hansenRisk == 'Low' ? TerronColors.mint : TerronColors.danger),
                                itemWidth,
                              ),
                              _statBox(
                                'Carbon Footprint',
                                farm.latestCarbonFootprint != null
                                    ? '${farm.latestCarbonFootprint!.totalKgCo2e.toStringAsFixed(0)} kg'
                                    : '${farm.carbonOffsetTons.toStringAsFixed(0)} t',
                                Icons.co2_rounded,
                                TerronColors.emerald,
                                itemWidth,
                              ),
                              _statBox('EUDR Status', farm.eudrCompliant == true ? 'Preliminary Clear' : farm.eudrCompliant == false ? 'Flagged' : 'Pending',
                                  Icons.gavel_rounded, farm.eudrCompliant == true ? TerronColors.mint : TerronColors.amber, itemWidth),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Interactive Polygon Map Preview
                TerronCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(Icons.map_rounded, color: TerronColors.mint, size: 18),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'GPS Boundary Geofence',
                                style: TextStyle(color: TerronColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                farm.polygon.isEmpty
                                    ? 'Not mapped'
                                    : '${farm.polygon.length} Vertices • ${GeoUtils.formatDistance(displayPerimeterMeters)}',
                                textAlign: TextAlign.end,
                                style: const TextStyle(color: TerronColors.textMuted, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                        child: farm.polygon.isEmpty
                            ? Container(
                                height: 150,
                                width: double.infinity,
                                color: TerronColors.darkSurface,
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.share_location_rounded,
                                      color: TerronColors.amber,
                                      size: 28,
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'No GPS boundary recorded yet for this farm.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: TerronColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextButton.icon(
                                      onPressed: () => context.push('/gps-mapping?farmId=${farm.id}'),
                                      icon: const Icon(Icons.directions_walk_rounded, size: 16),
                                      label: const Text('Walk or Draw Boundary'),
                                    ),
                                  ],
                                ),
                              )
                            : SizedBox(
                                height: 180,
                                child: FlutterMap(
                                  options: MapOptions(
                                    initialCenter: center,
                                    initialZoom: 14.5,
                                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                                  ),
                                  children: [
                                    TileLayer(
                                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                      userAgentPackageName: 'com.terron.app',
                                      tileProvider: NetworkTileProvider(silenceExceptions: true),
                                    ),
                                    PolygonLayer(
                                      polygons: [
                                        Polygon(
                                          points: farm.polygon,
                                          color: TerronColors.emerald.withValues(alpha: 0.35),
                                          borderColor: TerronColors.mint,
                                          borderStrokeWidth: 2.5,
                                        ),
                                      ],
                                    ),
                                    MarkerLayer(
                                      markers: farm.polygon.map((pt) => Marker(
                                        point: pt,
                                        width: 12,
                                        height: 12,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: TerronColors.mint,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 1.5),
                                          ),
                                        ),
                                      )).toList(),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Administrative & Owner Information
                TerronCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Administrative Details',
                        style: TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const Divider(height: 20, color: TerronColors.darkBorder),
                      _detailRow('Owner / Operator', farm.ownerName),
                      _detailRow('Contact Phone', farm.phone),
                      _detailRow('County / Sub-County', '${farm.county}, ${farm.subCounty}'),
                      _detailRow('Village / Ward', farm.village),
                      _detailRow('Parcel / Land Ref', farm.landRef),
                      _detailRow('Registration Date', '${farm.registeredDate.year}-${farm.registeredDate.month.toString().padLeft(2, '0')}-${farm.registeredDate.day.toString().padLeft(2, '0')}'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Land Evidence & Legal Documents
                TerronCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Verified Land Documents',
                        style: TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const Divider(height: 20, color: TerronColors.darkBorder),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: farm.documents.map((doc) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: TerronColors.darkSurface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: TerronColors.darkBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.check_circle_outline_rounded, color: TerronColors.mint, size: 16),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(doc, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Risk & EUDR Flags
                if (farm.flags.isNotEmpty) ...[
                  TerronCard(
                    color: TerronColors.danger.withValues(alpha: 0.08),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: const [
                            Icon(Icons.warning_amber_rounded, color: TerronColors.danger, size: 18),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Deforestation & Compliance Alerts',
                                style: TextStyle(color: TerronColors.danger, fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ...farm.flags.map((flag) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              const Text('• ', style: TextStyle(color: TerronColors.danger, fontWeight: FontWeight.bold)),
                              Expanded(child: Text(flag, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 12))),
                            ],
                          ),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: TerronButton(
                        label: 'Deforestation Risk Analysis',
                        onPressed: () => context.push('/deforestation-risk?farmId=${farm.id}'),
                        icon: Icons.forest_rounded,
                        color: TerronColors.emerald,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TerronButton(
                        label: 'Farm Carbon Footprint',
                        onPressed: () => context.push('/carbon-footprint?farmId=${farm.id}'),
                        icon: Icons.co2_rounded,
                        color: TerronColors.teal,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TerronButton(
                        label: 'Edit Boundary',
                        onPressed: () => context.push('/gps-mapping?farmId=${farm.id}'),
                        icon: Icons.edit_location_alt_rounded,
                        isOutlined: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TerronButton(
                        label: 'Generate Dossier',
                        onPressed: () => context.push('/dossier?farmId=${farm.id}'),
                        icon: Icons.description_rounded,
                        color: TerronColors.violet,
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

  Widget _statBox(String title, String value, IconData icon, Color color, [double? width]) {
    return Container(
      width: width ?? 145,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: TerronColors.textMuted, fontSize: 10), overflow: TextOverflow.ellipsis),
                Text(value, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: TerronColors.textMuted, fontSize: 12)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: TerronColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}
