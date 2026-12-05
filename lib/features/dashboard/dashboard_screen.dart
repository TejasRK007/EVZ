import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/state/terron_state.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final state = TerronState.instance;

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          body: SafeArea(
            child: RefreshIndicator(
              color: TerronColors.mint,
              backgroundColor: TerronColors.darkCard,
              onRefresh: () async {
                HapticFeedback.lightImpact();
                await Future<void>.delayed(const Duration(milliseconds: 350));
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 14),
                    _buildHeader(state),
                    const SizedBox(height: 18),
                    if (state.flaggedFarmsCount > 0 || state.pendingFarmsCount > 0) ...[
                      _buildAlertBanner(state),
                      const SizedBox(height: 18),
                    ],
                    _buildKpiGrid(state),
                    const SizedBox(height: 20),
                    _buildQuickActions(),
                    const SizedBox(height: 20),
                    _buildCarbonChart(),
                    const SizedBox(height: 20),
                    _buildFarmList(state.farms),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _timeGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  Widget _buildHeader(TerronState state) {
    final initials = state.userName.trim().isNotEmpty
        ? state.userName.trim().split(' ').map((e) => e.isNotEmpty ? e[0].toUpperCase() : '').take(2).join()
        : 'TK';
    final hasAlerts = state.flaggedFarmsCount > 0 || state.pendingFarmsCount > 0;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _timeGreeting(),
                style: const TextStyle(color: TerronColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                state.userName,
                style: Theme.of(context).textTheme.headlineLarge,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Stack(
          children: [
            Material(
              color: TerronColors.emerald.withValues(alpha: 0.2),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  context.go('/profile');
                },
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.transparent,
                  child: Text(initials, style: const TextStyle(color: TerronColors.mint, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
            if (hasAlerts)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: TerronColors.danger,
                    shape: BoxShape.circle,
                    border: Border.all(color: TerronColors.darkBg, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildAlertBanner(TerronState state) {
    return TerronCard(
      color: TerronColors.amber.withValues(alpha: 0.08),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: TerronColors.amber.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.warning_amber_rounded, color: TerronColors.amber, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Forest Risk Screening Alert',
                  style: TextStyle(color: TerronColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  '${state.flaggedFarmsCount} flagged & ${state.pendingFarmsCount} pending EUDR checks',
                  style: const TextStyle(color: TerronColors.textSecondary, fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => context.go('/verification'),
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
            child: const Text('Review', style: TextStyle(color: TerronColors.amber, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid(TerronState state) {
    final kpis = [
      _KpiData('Total Farms', '${state.farms.length}', Icons.agriculture_rounded, TerronColors.mint, '${state.verifiedFarmsCount} verified'),
      _KpiData('Verified Area', '${state.verifiedAreaHa.toStringAsFixed(0)} ha', Icons.check_circle_rounded, TerronColors.cyan, '${state.totalAreaHa.toStringAsFixed(0)} ha total'),
      _KpiData('CO₂ Offset', '${state.totalCarbonOffsetTons.toStringAsFixed(0)} t', Icons.co2_rounded, TerronColors.emerald, 'IPCC Tier-1'),
      _KpiData('Trace Batches', '${state.batches.length}', Icons.qr_code_2_rounded, TerronColors.violet, 'EUDR DDS ready'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: kpis.map((kpi) {
            return SizedBox(
              width: itemWidth,
              child: TerronCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: kpi.color.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(kpi.icon, color: kpi.color, size: 16),
                        ),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: kpi.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              kpi.badge,
                              style: TextStyle(color: kpi.color, fontSize: 10, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      kpi.value,
                      style: const TextStyle(color: TerronColors.textPrimary, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      kpi.label,
                      style: const TextStyle(color: TerronColors.textSecondary, fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildQuickActions() {
    final actions = [
      _Action('Add Farm', Icons.add_location_alt_rounded, TerronColors.emerald, '/farm-registration'),
      _Action('GPS Map', Icons.map_rounded, TerronColors.cyan, '/gps-mapping'),
      _Action('Verify', Icons.shield_rounded, TerronColors.amber, '/verification'),
      _Action('Supply Chain', Icons.local_shipping_rounded, TerronColors.teal, '/supply-chain'),
      _Action('CO₂ Calc', Icons.co2_rounded, TerronColors.violet, '/carbon-calculator'),
      _Action('Dossier', Icons.description_rounded, TerronColors.mint, '/dossier'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quick Actions', style: TextStyle(color: TerronColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: actions.length,
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final action = actions[index];
              return Material(
                color: TerronColors.darkCard,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    context.push(action.path);
                  },
                  child: Container(
                    width: 80,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: TerronColors.darkBorder),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: action.color.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(action.icon, color: action.color, size: 18),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          action.label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: TerronColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCarbonChart() {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Carbon Sequestration Trend', style: TextStyle(color: TerronColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
              TerronBadge(label: '2024 Insetting', color: TerronColors.mint),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 130,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 300,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: TerronColors.darkBorder,
                    strokeWidth: 0.8,
                  ),
                ),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        const months = ['Jan', 'Mar', 'May', 'Jul', 'Sep', 'Nov'];
                        if (value.toInt() < months.length) {
                          return Text(months[value.toInt()], style: const TextStyle(color: TerronColors.textMuted, fontSize: 9));
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      getTitlesWidget: (value, meta) => Text(
                        '${value.toInt()}',
                        style: const TextStyle(color: TerronColors.textMuted, fontSize: 8),
                      ),
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: const [
                      FlSpot(0, 240),
                      FlSpot(1, 490),
                      FlSpot(2, 620),
                      FlSpot(3, 850),
                      FlSpot(4, 990),
                      FlSpot(5, 1247),
                    ],
                    isCurved: true,
                    gradient: const LinearGradient(colors: [TerronColors.teal, TerronColors.mint]),
                    barWidth: 2.5,
                    dotData: FlDotData(
                      getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                        radius: 3,
                        color: TerronColors.mint,
                        strokeWidth: 1.5,
                        strokeColor: TerronColors.darkBg,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [TerronColors.emerald.withValues(alpha: 0.25), Colors.transparent],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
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

  Widget _buildFarmList(List<Farm> farms) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Registered Farms', style: TextStyle(color: TerronColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
            TextButton(
              onPressed: () => context.go('/farm-registration'),
              child: const Text('View All →', style: TextStyle(color: TerronColors.mint, fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...farms.take(3).map((farm) {
          final statusColor = farm.status == 'verified'
              ? TerronColors.success
              : farm.status == 'flagged'
                  ? TerronColors.danger
                  : TerronColors.amber;

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TerronCard(
              onTap: () => context.push('/farm-detail/${farm.id}'),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      farm.isVerified ? Icons.verified_rounded : Icons.pending_rounded,
                      color: statusColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          farm.name,
                          style: const TextStyle(color: TerronColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${farm.county} • ${farm.areaHa.toStringAsFixed(1)} ha • ${farm.cropType}',
                          style: const TextStyle(color: TerronColors.textSecondary, fontSize: 11),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: farm.progress,
                            backgroundColor: TerronColors.darkBorder,
                            valueColor: AlwaysStoppedAnimation(statusColor),
                            minHeight: 4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${(farm.progress * 100).toInt()}%',
                    style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _KpiData {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String badge;
  _KpiData(this.label, this.value, this.icon, this.color, this.badge);
}

class _Action {
  final String label;
  final IconData icon;
  final Color color;
  final String path;
  _Action(this.label, this.icon, this.color, this.path);
}
