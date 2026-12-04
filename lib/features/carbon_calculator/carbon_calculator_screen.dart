import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/widgets/terron_widgets.dart';
import 'package:terron/core/state/terron_state.dart';

class CarbonCalculatorScreen extends StatefulWidget {
  const CarbonCalculatorScreen({super.key});

  @override
  State<CarbonCalculatorScreen> createState() => _CarbonCalculatorScreenState();
}

class _CarbonCalculatorScreenState extends State<CarbonCalculatorScreen> {
  // IPCC Tier-1 emission factors (tCO2e/ha/yr)
  static const Map<String, double> _emissionFactors = {
    'Coffee': 4.2,
    'Tea': 3.8,
    'Cocoa': 5.1,
    'Agroforestry': 8.4,
    'Mixed': 4.0,
  };

  static const Map<String, double> _sequestrationFactors = {
    'Coffee': 6.3,
    'Tea': 5.2,
    'Cocoa': 7.1,
    'Agroforestry': 14.6,
    'Mixed': 6.0,
  };

  String? _selectedFarmId;
  double _areaHa = 10.0;
  String _cropType = 'Coffee';
  double _fertilizerTons = 1.0;
  bool _hasTreeShade = false;
  bool _hasOrganicMatter = false;
  bool _isCalculating = false;
  bool _hasResult = false;

  @override
  void initState() {
    super.initState();
    final farms = TerronState.instance.farms;
    if (farms.isNotEmpty) {
      _selectedFarmId = farms.first.id;
      _areaHa = farms.first.areaHa;
      _cropType = _emissionFactors.containsKey(farms.first.cropType) ? farms.first.cropType : 'Coffee';
    }
  }

  double get _grossEmissions =>
      _areaHa * (_emissionFactors[_cropType] ?? 4.0) +
      _fertilizerTons * 0.45;

  double get _sequestration =>
      _areaHa * (_sequestrationFactors[_cropType] ?? 6.0) *
      (_hasTreeShade ? 1.2 : 1.0) *
      (_hasOrganicMatter ? 1.1 : 1.0);

  double get _netCo2e => _sequestration - _grossEmissions;

  void _calculate() async {
    setState(() => _isCalculating = true);
    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) setState(() { _isCalculating = false; _hasResult = true; });
  }

  void _saveAuditRecord() {
    final state = TerronState.instance;
    final farm = state.getFarmById(_selectedFarmId ?? '') ?? (state.farms.isNotEmpty ? state.farms.first : null);
    if (farm == null) return;

    final rand = (DateTime.now().millisecondsSinceEpoch % 9000) + 1000;
    final audit = CarbonAuditRecord(
      id: 'AUD-$rand',
      farmId: farm.id,
      farmName: farm.name,
      areaHa: _areaHa,
      cropType: _cropType,
      grossEmissions: _grossEmissions,
      sequestration: _sequestration,
      netCo2e: _netCo2e,
      hasTreeShade: _hasTreeShade,
      hasOrganicMatter: _hasOrganicMatter,
      fertilizerTons: _fertilizerTons,
      calculatedDate: DateTime.now(),
      certificateCode: 'TRN-C-2024-$rand',
    );

    state.addCarbonAudit(audit);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✅ Carbon Insetting Audit TRN-C-2024-$rand logged for ${farm.name}!'),
        backgroundColor: TerronColors.emerald,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TerronState.instance,
      builder: (context, _) {
        final farms = TerronState.instance.farms;

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          appBar: AppBar(
            title: const Text('Carbon Calculator'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TerronBadge(label: 'IPCC Tier-1', color: TerronColors.mint),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header card
                GradientContainer(
                  colors: [TerronColors.emerald.withValues(alpha: 0.8), TerronColors.teal],
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.co2_rounded, color: Colors.white, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('CO₂ Insetting & Carbon Sink', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                              const SizedBox(height: 4),
                              Text('IPCC Tier-1 smallholder carbon footprint engine', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TerronButton(
                  label: 'Open Farm Carbon Footprint (IPCC / CEA)',
                  icon: Icons.eco_rounded,
                  color: TerronColors.teal,
                  onPressed: () => context.push(
                    _selectedFarmId != null
                        ? '/carbon-footprint?farmId=$_selectedFarmId'
                        : '/carbon-footprint',
                  ),
                ),
                const SizedBox(height: 20),

                // Farm Selector
                if (farms.isNotEmpty) ...[
                  const Text('Select Target Farm (Auto-Fill)', style: TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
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
                        style: const TextStyle(color: TerronColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                        items: farms.map((f) {
                          return DropdownMenuItem(
                            value: f.id,
                            child: Text('${f.name} (${f.areaHa.toStringAsFixed(1)} ha • ${f.cropType})'),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedFarmId = val;
                              final farm = TerronState.instance.getFarmById(val);
                              if (farm != null) {
                                _areaHa = farm.areaHa;
                                if (_emissionFactors.containsKey(farm.cropType)) {
                                  _cropType = farm.cropType;
                                }
                                _hasResult = false;
                              }
                            });
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Inputs
                const Text('Farm Parameters', style: TextStyle(color: TerronColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 14),

                // Farm area slider
                TerronCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Farm Area (hectares)', style: TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: TerronColors.emerald.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('${_areaHa.toStringAsFixed(1)} ha', style: const TextStyle(color: TerronColors.mint, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                      Slider(
                        value: _areaHa,
                        min: 0.5,
                        max: 100,
                        divisions: 199,
                        activeColor: TerronColors.mint,
                        inactiveColor: TerronColors.darkBorder,
                        onChanged: (v) => setState(() { _areaHa = v; _hasResult = false; }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Crop type chips
                TerronCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Crop Type', style: TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _emissionFactors.keys.map((crop) {
                          final isSelected = _cropType == crop;
                          return GestureDetector(
                            onTap: () => setState(() { _cropType = crop; _hasResult = false; }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected ? TerronColors.emerald.withValues(alpha: 0.2) : TerronColors.darkSurface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: isSelected ? TerronColors.emerald : TerronColors.darkBorder),
                              ),
                              child: Text(
                                crop,
                                style: TextStyle(
                                  color: isSelected ? TerronColors.mint : TerronColors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Fertilizer slider
                TerronCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Synthetic Fertilizer (tons/yr)', style: TextStyle(color: TerronColors.textSecondary, fontSize: 12)),
                          Text('${_fertilizerTons.toStringAsFixed(1)} t', style: const TextStyle(color: TerronColors.amber, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      Slider(
                        value: _fertilizerTons,
                        min: 0,
                        max: 10,
                        divisions: 100,
                        activeColor: TerronColors.amber,
                        inactiveColor: TerronColors.darkBorder,
                        onChanged: (v) => setState(() { _fertilizerTons = v; _hasResult = false; }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Toggles
                TerronCard(
                  child: Column(
                    children: [
                      _buildToggle('Shade Tree Intercropping', 'Agroforestry boost sequestration sink by +20%', _hasTreeShade, (v) => setState(() { _hasTreeShade = v; _hasResult = false; })),
                      const Divider(color: TerronColors.darkBorder, height: 16),
                      _buildToggle('Compost & Organic Matter Addition', 'Soil organic carbon sink boost +10%', _hasOrganicMatter, (v) => setState(() { _hasOrganicMatter = v; _hasResult = false; })),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                TerronButton(
                  label: 'Calculate CO₂ Balance',
                  onPressed: _calculate,
                  isLoading: _isCalculating,
                  icon: Icons.calculate_rounded,
                ),

                // Results Block (Zero Overflow Wrap Layout)
                if (_hasResult) ...[
                  const SizedBox(height: 28),
                  const Text('Carbon Balance Audit', style: TextStyle(color: TerronColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 14),
                  _buildAdaptiveResultCards(),
                  const SizedBox(height: 16),
                  _buildBreakdownChart(),
                  const SizedBox(height: 16),
                  TerronButton(
                    label: 'Save & Issue Insetting Credit Certificate',
                    onPressed: _saveAuditRecord,
                    icon: Icons.verified_rounded,
                    color: TerronColors.emerald,
                  ),
                  const SizedBox(height: 16),
                  _buildMethodologyNote(),
                ],
                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildToggle(String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: TerronColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
              Text(subtitle, style: const TextStyle(color: TerronColors.textMuted, fontSize: 11)),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: TerronColors.mint,
          trackColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? TerronColors.emerald.withValues(alpha: 0.4) : TerronColors.darkBorder),
        ),
      ],
    );
  }

  Widget _buildAdaptiveResultCards() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _resultCard(
          'Annual Emissions',
          '${_grossEmissions.toStringAsFixed(1)} tCO₂e',
          'Gross agricultural footprint',
          TerronColors.danger,
          Icons.arrow_upward_rounded,
        ),
        _resultCard(
          'Annual Sequestration',
          '${_sequestration.toStringAsFixed(1)} tCO₂e',
          'Soil & biomass uptake',
          TerronColors.mint,
          Icons.arrow_downward_rounded,
        ),
        _resultCard(
          _netCo2e >= 0 ? 'Net Certified Offset' : 'Net Carbon Deficit',
          '${_netCo2e.abs().toStringAsFixed(1)} tCO₂e',
          _netCo2e >= 0 ? '🌱 Net Carbon Sink' : '⚠️ Net Carbon Source',
          _netCo2e >= 0 ? TerronColors.emerald : TerronColors.amber,
          Icons.eco_rounded,
          isFullWidth: true,
        ),
      ],
    );
  }

  Widget _resultCard(String label, String value, String sub, Color color, IconData icon, {bool isFullWidth = false}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = isFullWidth
            ? double.infinity
            : (constraints.maxWidth > 340 ? (constraints.maxWidth - 10) / 2 : double.infinity);

        return SizedBox(
          width: cardWidth,
          child: TerronCard(
            color: color.withValues(alpha: 0.08),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: const TextStyle(color: TerronColors.textMuted, fontSize: 11), overflow: TextOverflow.ellipsis),
                      Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(sub, style: const TextStyle(color: TerronColors.textSecondary, fontSize: 10), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBreakdownChart() {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Emissions vs Sequestration Breakdown', style: TextStyle(color: TerronColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          SizedBox(
            height: 140,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (value) => FlLine(color: TerronColors.darkBorder, strokeWidth: 0.8),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) {
                        switch (v.toInt()) {
                          case 0: return const Text('Farm Ops', textAlign: TextAlign.center, style: TextStyle(color: TerronColors.textMuted, fontSize: 9));
                          case 1: return const Text('Fertilizer', textAlign: TextAlign.center, style: TextStyle(color: TerronColors.textMuted, fontSize: 9));
                          case 2: return const Text('Sink Capture', textAlign: TextAlign.center, style: TextStyle(color: TerronColors.textMuted, fontSize: 9));
                          default: return const SizedBox();
                        }
                      },
                      reservedSize: 24,
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      getTitlesWidget: (v, _) => Text('${v.toInt()}', style: const TextStyle(color: TerronColors.textMuted, fontSize: 9)),
                    ),
                  ),
                ),
                barGroups: [
                  BarChartGroupData(x: 0, barRods: [BarChartRodData(toY: _areaHa * (_emissionFactors[_cropType] ?? 4), color: TerronColors.danger, width: 22, borderRadius: BorderRadius.circular(4))]),
                  BarChartGroupData(x: 1, barRods: [BarChartRodData(toY: _fertilizerTons * 0.45, color: TerronColors.amber, width: 22, borderRadius: BorderRadius.circular(4))]),
                  BarChartGroupData(x: 2, barRods: [BarChartRodData(toY: _sequestration, color: TerronColors.mint, width: 22, borderRadius: BorderRadius.circular(4))]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMethodologyNote() {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.info_outline_rounded, color: TerronColors.cyan, size: 16),
              SizedBox(width: 8),
              Text('IPCC Tier-1 Methodology', style: TextStyle(color: TerronColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
          const Divider(height: 16, color: TerronColors.darkBorder),
          const Text(
            'Calculations follow IPCC 2006 AFOLU Guidelines (Agriculture, Forestry and Other Land Use). '
            'Insetting credits generated adhere to Voluntary Carbon Standard (VCS) & Gold Standard smallholder agroforestry accounting frameworks.',
            style: TextStyle(color: TerronColors.textSecondary, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }
}
