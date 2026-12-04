import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/state/terron_state.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isScreeningAll = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _runScreeningAll() async {
    setState(() => _isScreeningAll = true);
    await Future.delayed(const Duration(seconds: 2));
    await TerronState.instance.screenAllPendingFarms();
    if (mounted) {
      setState(() => _isScreeningAll = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Bulk screening completed across all pending farms!'),
          backgroundColor: TerronColors.emerald,
        ),
      );
    }
  }

  void _showRiskDetailModal(Farm farm) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: TerronColors.darkCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: TerronColors.darkBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.satellite_alt_rounded, color: TerronColors.cyan, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Audit Breakdown: ${farm.name}',
                        style: const TextStyle(color: TerronColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('EUDR Baseline Dec 31, 2020 Compliance Audit', style: TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
                const Divider(height: 24, color: TerronColors.darkBorder),
                _modalRow('Hansen GFW 2020 Loss Score', '${(farm.hansenScore * 100).toStringAsFixed(1)}%',
                    farm.hansenScore < 0.1 ? TerronColors.mint : farm.hansenScore < 0.3 ? TerronColors.amber : TerronColors.danger),
                _modalRow('Tree Cover Loss Threshold', '< 10.0% (EUDR Standard)', TerronColors.textSecondary),
                _modalRow('Protected Area Overlap', '${(farm.overlapScore * 100).toStringAsFixed(1)}%',
                    farm.overlapScore == 0 ? TerronColors.mint : TerronColors.danger),
                _modalRow('Sentinel-2 Multi-spectral Cloud Pass', '98.4% Confidence', TerronColors.mint),
                _modalRow('Cadastral Ownership Proof', farm.documents.join(', '), TerronColors.textSecondary),
                _modalRow('Final Compliance Verdict', farm.isVerified ? 'VERIFIED PASSED' : 'ACTION REQUIRED',
                    farm.isVerified ? TerronColors.mint : TerronColors.danger),
                const SizedBox(height: 20),
                TerronButton(
                  label: 'Close Audit Details',
                  onPressed: () => Navigator.pop(ctx),
                  isOutlined: true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _modalRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: TerronColors.textMuted, fontSize: 12))),
          const SizedBox(width: 10),
          Text(value, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final state = TerronState.instance;
        final farms = state.farms;

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          appBar: AppBar(
            title: const Text('Verification Engine'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TerronBadge(label: 'Milestone 3', color: TerronColors.violet),
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: TerronColors.mint,
              labelColor: TerronColors.mint,
              unselectedLabelColor: TerronColors.textMuted,
              tabs: const [
                Tab(text: 'Farm Screening'),
                Tab(text: 'Data & Methodology'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tabController,
            children: [
              _buildFarmScreeningTab(farms),
              _buildMethodologyTab(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFarmScreeningTab(List<Farm> farms) {
    final state = TerronState.instance;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Overview Card
          GradientContainer(
            colors: [TerronColors.darkCard, TerronColors.darkSurface],
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shield_rounded, color: TerronColors.mint, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Verification Overview',
                        style: TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      TerronBadge(label: 'EUDR Ready', color: TerronColors.cyan),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _statChip('Verified', '${state.verifiedFarmsCount}', TerronColors.success),
                      const SizedBox(width: 10),
                      _statChip('Flagged', '${state.flaggedFarmsCount}', TerronColors.danger),
                      const SizedBox(width: 10),
                      _statChip('Pending', '${state.pendingFarmsCount}', TerronColors.amber),
                    ],
                  ),
                  if (state.pendingFarmsCount > 0) ...[
                    const SizedBox(height: 16),
                    TerronButton(
                      label: _isScreeningAll ? 'Screening All Farms...' : 'Screen All Pending Farms (${state.pendingFarmsCount})',
                      onPressed: _isScreeningAll ? null : _runScreeningAll,
                      isLoading: _isScreeningAll,
                      icon: Icons.satellite_alt_rounded,
                      color: TerronColors.emerald,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Farm list
          const Text('Registered Farms & Risk Status', style: TextStyle(color: TerronColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),

          ...farms.map((farm) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildFarmCard(farm),
          )),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildFarmCard(Farm farm) {
    final statusColor = farm.status == 'verified'
        ? TerronColors.success
        : farm.status == 'flagged'
            ? TerronColors.danger
            : TerronColors.amber;

    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  farm.isVerified ? Icons.verified_rounded : Icons.pending_actions_rounded,
                  color: statusColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(farm.name, style: const TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    Text('${farm.county} • ${farm.areaHa.toStringAsFixed(1)} ha • ${farm.cropType}',
                        style: const TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
              TerronBadge(label: farm.status.toUpperCase(), color: statusColor),
            ],
          ),
          const Divider(height: 22, color: TerronColors.darkBorder),

          // Metric columns
          Row(
            children: [
              _metricCol('Hansen GFW', '${(farm.hansenScore * 100).toStringAsFixed(1)}%',
                  farm.hansenScore < 0.1 ? TerronColors.mint : TerronColors.amber),
              _metricCol('PA Overlap', farm.overlapScore > 0 ? '${(farm.overlapScore * 100).toInt()}%' : '0.0%',
                  farm.overlapScore > 0 ? TerronColors.danger : TerronColors.mint),
              _metricCol('EUDR Verdict', farm.eudrCompliant == true ? 'Passed' : farm.eudrCompliant == false ? 'Flagged' : 'Pending',
                  farm.eudrCompliant == true ? TerronColors.mint : TerronColors.amber),
            ],
          ),

          if (farm.flags.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...farm.flags.map((flag) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: TerronColors.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: TerronColors.danger.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: TerronColors.danger, size: 14),
                  const SizedBox(width: 6),
                  Expanded(child: Text(flag, style: const TextStyle(color: TerronColors.danger, fontSize: 11))),
                ],
              ),
            )),
          ],

          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TerronButton(
                  label: 'Satellite Deforestation Analysis',
                  onPressed: () => context.push('/deforestation-risk?farmId=${farm.id}'),
                  icon: Icons.satellite_alt_rounded,
                  isOutlined: farm.isVerified,
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                icon: const Icon(Icons.info_outline_rounded, color: TerronColors.cyan),
                onPressed: () => _showRiskDetailModal(farm),
                tooltip: 'Audit Details',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricCol(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: TerronColors.textMuted, fontSize: 10)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildMethodologyTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TerronCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.satellite_alt_rounded, color: TerronColors.cyan, size: 18),
                    const SizedBox(width: 8),
                    const Text('Hansen GFW Baseline Layer', style: TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    TerronBadge(label: '2020 Cutoff', color: TerronColors.cyan),
                  ],
                ),
                const Divider(height: 24, color: TerronColors.darkBorder),
                _infoRow('Data Source', 'Global Forest Watch - Hansen et al.'),
                _infoRow('Deforestation Threshold', '> 30% canopy cover loss'),
                _infoRow('Reference Cutoff', 'December 31, 2020 (EUDR Art. 9)'),
                _infoRow('Spatial Resolution', '30m × 30m multi-band pixels'),
                _infoRow('Satellite Constellation', 'Sentinel-2A/B + Landsat 8/9'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TerronCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.gavel_rounded, color: TerronColors.amber, size: 18),
                    const SizedBox(width: 8),
                    const Text('EUDR Compliance Mandatory Checks', style: TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                  ],
                ),
                const Divider(height: 24, color: TerronColors.darkBorder),
                ...[
                  'Parcel polygon geolocation with WGS84 coordinates',
                  'Zero tree canopy loss after Dec 31, 2020',
                  'Absence of indigenous and protected area overlap',
                  'National legal compliance & land tenure proof',
                  'Digital Due Diligence Statement (DDS) reference',
                ].map((check) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_rounded, color: TerronColors.mint, size: 16),
                      const SizedBox(width: 10),
                      Expanded(child: Text(check, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 12))),
                    ],
                  ),
                )),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 140, child: Text(label, style: const TextStyle(color: TerronColors.textMuted, fontSize: 12))),
          Expanded(child: Text(value, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 12))),
        ],
      ),
    );
  }
}
