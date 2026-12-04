import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:terron/core/models/carbon_footprint.dart';
import 'package:terron/core/services/carbon_calculator_engine.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/utils/geo_utils.dart';
import 'package:terron/core/widgets/terron_widgets.dart';

class FarmCarbonFootprintScreen extends StatefulWidget {
  final String? initialFarmId;

  const FarmCarbonFootprintScreen({super.key, this.initialFarmId});

  @override
  State<FarmCarbonFootprintScreen> createState() =>
      _FarmCarbonFootprintScreenState();
}

class _FarmCarbonFootprintScreenState extends State<FarmCarbonFootprintScreen> {
  static const List<String> _cropOptions = [
    'Coffee',
    'Tea',
    'Cocoa',
    'Maize',
    'Rice / Paddy',
    'Mixed',
    'Agroforestry',
    'Other',
  ];

  String? _selectedFarmId;
  String _cropType = 'Coffee';
  String _fertilizerType = 'Urea (46% N)';
  int _fertilizerFrequency = 2;
  bool _fertilizerUnknown = false;

  String _irrigationMethod = 'Rain-fed (No irrigation)';
  String _gridRegionId = 'india_cea_2024';
  bool _electricityUnknown = false;
  bool _dieselUnknown = false;

  String _otherFuelType = 'None';
  String _riceWaterRegime = 'Continuously flooded';
  bool _showOptionalActivities = false;
  bool _isSaving = false;

  final _areaCtrl = TextEditingController();
  final _fertKgCtrl = TextEditingController();
  final _electricityKwhCtrl = TextEditingController();
  final _dieselLitresCtrl = TextEditingController();
  final _otherFuelAmtCtrl = TextEditingController();
  final _limeKgCtrl = TextEditingController();
  final _residueBurnCtrl = TextEditingController();
  final _riceDaysCtrl = TextEditingController();

  CarbonFootprintRecord? _activeRecord;
  CarbonFootprintRecord? _comparisonRecord;

  @override
  void initState() {
    super.initState();
    _initSelectedFarm();
  }

  @override
  void dispose() {
    _areaCtrl.dispose();
    _fertKgCtrl.dispose();
    _electricityKwhCtrl.dispose();
    _dieselLitresCtrl.dispose();
    _otherFuelAmtCtrl.dispose();
    _limeKgCtrl.dispose();
    _residueBurnCtrl.dispose();
    _riceDaysCtrl.dispose();
    super.dispose();
  }

  void _initSelectedFarm() {
    final farms = TerronState.instance.farms;
    if (farms.isEmpty) return;

    Farm selected = farms.first;
    if (widget.initialFarmId != null) {
      final match = TerronState.instance.getFarmById(widget.initialFarmId!);
      if (match != null) selected = match;
    }
    _applyFarmToForm(selected);
  }

  void _applyFarmToForm(Farm farm) {
    _selectedFarmId = farm.id;
    final gpsArea = farm.polygon.length >= 3
        ? GeoUtils.calculatePolygonAreaHa(farm.polygon)
        : farm.areaHa;
    _areaCtrl.text = gpsArea > 0 ? gpsArea.toStringAsFixed(3) : '';
    _cropType = _cropOptions.contains(farm.cropType) ? farm.cropType : 'Other';
    _gridRegionId =
        farm.county.trim().isNotEmpty ? 'india_cea_2024' : 'india_cea_2024';
    _activeRecord = farm.latestCarbonFootprint;
    _comparisonRecord = null;
    if (farm.latestCarbonFootprint != null) {
      _loadInputsIntoForm(farm.latestCarbonFootprint!.inputs);
    }
    TerronState.instance.loadFarmIntelligenceHistory(farm.id);
  }

  void _loadInputsIntoForm(CarbonFootprintInputs inputs) {
    _areaCtrl.text = inputs.areaHa > 0 ? inputs.areaHa.toStringAsFixed(3) : '';
    _cropType =
        _cropOptions.contains(inputs.cropType) ? inputs.cropType : 'Other';
    _fertilizerType =
        CarbonCalculatorEngine.fertilizerTypes.containsKey(inputs.fertilizerType)
        ? inputs.fertilizerType
        : 'Urea (46% N)';
    _fertilizerFrequency = inputs.fertilizerApplicationsPerYear;
    _fertilizerUnknown = inputs.fertilizerUnknown;
    _fertKgCtrl.text = inputs.fertilizerKgPerApplication?.toString() ?? '';

    _irrigationMethod =
        CarbonCalculatorEngine.irrigationMethods.contains(
          inputs.irrigationMethod,
        )
        ? inputs.irrigationMethod
        : 'Rain-fed (No irrigation)';
    _gridRegionId =
        CarbonCalculatorEngine.gridEmissionFactors.containsKey(
          inputs.gridRegionId,
        )
        ? inputs.gridRegionId
        : 'india_cea_2024';
    _electricityUnknown = inputs.electricityUnknown;
    _electricityKwhCtrl.text = inputs.electricityKwhPerYear?.toString() ?? '';

    _dieselUnknown = inputs.dieselUnknown;
    _dieselLitresCtrl.text = inputs.dieselLitresPerYear?.toString() ?? '';

    _otherFuelType =
        CarbonCalculatorEngine.otherFuelTypes.contains(inputs.otherFuelType)
        ? inputs.otherFuelType
        : 'None';
    _otherFuelAmtCtrl.text = inputs.otherFuelAmountPerYear?.toString() ?? '';
    _limeKgCtrl.text = inputs.limestoneKgPerYear?.toString() ?? '';
    _residueBurnCtrl.text = inputs.residueBurnedKgDmPerYear?.toString() ?? '';
    _riceDaysCtrl.text = inputs.floodedRiceDaysPerYear?.toString() ?? '';
    _riceWaterRegime = inputs.riceWaterRegime;
  }

  double? _parseOptionalDouble(TextEditingController ctrl) {
    final text = ctrl.text.trim();
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  int? _parseOptionalInt(TextEditingController ctrl) {
    final text = ctrl.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  Future<void> _calculateAndSave(Farm farm) async {
    final areaVal = _parseOptionalDouble(_areaCtrl);
    if (areaVal == null || areaVal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Valid farm area (ha) is required. Map the farm GPS boundary or enter area.',
          ),
        ),
      );
      return;
    }

    final inputs = CarbonFootprintInputs(
      farmId: farm.id,
      areaHa: areaVal,
      cropType: _cropType,
      fertilizerType: _fertilizerType,
      fertilizerKgPerApplication: _parseOptionalDouble(_fertKgCtrl),
      fertilizerApplicationsPerYear: _fertilizerFrequency,
      fertilizerUnknown: _fertilizerUnknown,
      irrigationMethod: _irrigationMethod,
      electricityKwhPerYear: _parseOptionalDouble(_electricityKwhCtrl),
      gridRegionId: _gridRegionId,
      electricityUnknown: _electricityUnknown,
      dieselLitresPerYear: _parseOptionalDouble(_dieselLitresCtrl),
      dieselUnknown: _dieselUnknown,
      otherFuelType: _otherFuelType,
      otherFuelAmountPerYear: _parseOptionalDouble(_otherFuelAmtCtrl),
      limestoneKgPerYear: _parseOptionalDouble(_limeKgCtrl),
      residueBurnedKgDmPerYear: _parseOptionalDouble(_residueBurnCtrl),
      floodedRiceDaysPerYear: _parseOptionalInt(_riceDaysCtrl),
      riceWaterRegime: _riceWaterRegime,
    );

    setState(() => _isSaving = true);
    final previousLatest = _activeRecord;
    final record = CarbonCalculatorEngine.calculate(inputs);
    final synced = await TerronState.instance.saveCarbonFootprint(record);

    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (previousLatest != null &&
          previousLatest.calculationId != record.calculationId) {
        _comparisonRecord = previousLatest;
      }
      _activeRecord = record;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          synced
              ? 'Carbon footprint calculated & saved to Firestore (${record.totalKgCo2e.toStringAsFixed(1)} kg CO2e).'
              : 'Carbon footprint saved locally (${record.totalKgCo2e.toStringAsFixed(1)} kg CO2e). Cloud sync pending.',
        ),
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
        if (farms.isEmpty) {
          return Scaffold(
            backgroundColor: TerronColors.darkBg,
            appBar: AppBar(title: const Text('Farm Carbon Footprint')),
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
        final history = TerronState.instance.carbonFootprintHistoryForFarm(
          selectedFarm.id,
        );
        final displayRecord =
            _activeRecord ??
            selectedFarm.latestCarbonFootprint ??
            (history.isNotEmpty ? history.first : null);

        return Scaffold(
          backgroundColor: TerronColors.darkBg,
          appBar: AppBar(
            title: const Text('Farm Carbon Footprint'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TerronBadge(
                  label: 'IPCC / CEA',
                  color: TerronColors.mint,
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFarmSelector(farms, selectedFarm),
                const SizedBox(height: 14),
                _buildInputsForm(selectedFarm),
                const SizedBox(height: 16),
                TerronButton(
                  label: displayRecord == null
                      ? 'Calculate & Save Carbon Footprint'
                      : 'Recalculate & Save New Entry',
                  icon: Icons.calculate_rounded,
                  isLoading: _isSaving,
                  onPressed: _isSaving
                      ? null
                      : () => _calculateAndSave(selectedFarm),
                ),
                if (displayRecord != null) ...[
                  const SizedBox(height: 24),
                  _buildDashboardSummary(displayRecord),
                  const SizedBox(height: 16),
                  _buildCategoryCardsAndChart(displayRecord),
                  const SizedBox(height: 16),
                  if (_comparisonRecord != null &&
                      _comparisonRecord!.calculationId !=
                          displayRecord.calculationId) ...[
                    _buildComparisonCard(displayRecord, _comparisonRecord!),
                    const SizedBox(height: 16),
                  ],
                  _buildRecommendationsCard(displayRecord),
                  const SizedBox(height: 16),
                  _buildEmissionFactorsCard(displayRecord),
                  const SizedBox(height: 16),
                ],
                const SizedBox(height: 16),
                _buildHistoryCard(history, displayRecord),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFarmSelector(List<Farm> farms, Farm selectedFarm) {
    final gpsMapped = selectedFarm.polygon.length >= 3;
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
                  'Target Farm (Area auto-filled from GPS)',
                  style: TextStyle(
                    color: TerronColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TerronBadge(
                label: gpsMapped ? 'GPS Mapped' : 'Unmapped',
                color: gpsMapped ? TerronColors.mint : TerronColors.amber,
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
                    '${f.name} (${f.areaHa.toStringAsFixed(2)} ha • ${f.cropType})',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  final match = TerronState.instance.getFarmById(val);
                  if (match != null) {
                    setState(() => _applyFarmToForm(match));
                  }
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputsForm(Farm selectedFarm) {
    final isElectricPump = _irrigationMethod == 'Electric Grid Pump';
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Agricultural Activity Inputs',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Missing data is marked unavailable rather than assumed zero.',
            style: TextStyle(color: TerronColors.textSecondary, fontSize: 11),
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          Row(
            children: [
              Expanded(
                child: TerronTextField(
                  label: 'Farm Area (ha)',
                  hint: 'From GPS mapping',
                  controller: _areaCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _dropdownField(
                  label: 'Crop Type',
                  value: _cropType,
                  items: _cropOptions,
                  onChanged: (v) {
                    if (v != null) setState(() => _cropType = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Fertilizer Section
          _dropdownField(
            label: 'Fertilizer Type',
            value: _fertilizerType,
            items: CarbonCalculatorEngine.fertilizerTypes.keys.toList(),
            onChanged: (v) {
              if (v != null) setState(() => _fertilizerType = v);
            },
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Fertilizer data unavailable (Optional)',
              style: TextStyle(
                color: TerronColors.textSecondary,
                fontSize: 12,
              ),
            ),
            value: _fertilizerUnknown,
            activeThumbColor: TerronColors.amber,
            onChanged: (v) => setState(() => _fertilizerUnknown = v),
          ),
          if (!_fertilizerUnknown && _fertilizerType != 'None Applied') ...[
            Row(
              children: [
                Expanded(
                  child: TerronTextField(
                    label: 'Quantity / Application (kg)',
                    hint: 'e.g. 100',
                    controller: _fertKgCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dropdownField(
                    label: 'Applications / Year',
                    value: '$_fertilizerFrequency',
                    items: const ['1', '2', '3', '4', '6'],
                    onChanged: (v) {
                      if (v != null) {
                        setState(
                          () => _fertilizerFrequency = int.tryParse(v) ?? 1,
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
          const Divider(height: 24, color: TerronColors.darkBorder),

          // Irrigation & Electricity Section
          _dropdownField(
            label: 'Irrigation Method',
            value: _irrigationMethod,
            items: CarbonCalculatorEngine.irrigationMethods,
            onChanged: (v) {
              if (v != null) setState(() => _irrigationMethod = v);
            },
          ),
          if (isElectricPump) ...[
            const SizedBox(height: 10),
            _dropdownField(
              label: 'Grid Electricity Factor Source',
              value: _gridRegionId,
              items: CarbonCalculatorEngine.gridEmissionFactors.keys.toList(),
              itemLabel: (id) {
                final spec = CarbonCalculatorEngine.gridEmissionFactors[id]!;
                return '${spec.geographicApplicability} (${spec.value} ${spec.unit})';
              },
              onChanged: (v) {
                if (v != null) setState(() => _gridRegionId = v);
              },
            ),
            const SizedBox(height: 6),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Electricity kWh reading unavailable',
                style: TextStyle(
                  color: TerronColors.textSecondary,
                  fontSize: 12,
                ),
              ),
              value: _electricityUnknown,
              activeThumbColor: TerronColors.amber,
              onChanged: (v) => setState(() => _electricityUnknown = v),
            ),
            if (!_electricityUnknown)
              TerronTextField(
                label: 'Electricity for Irrigation (kWh / year)',
                hint: 'e.g. 1200',
                controller: _electricityKwhCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
          ],
          const Divider(height: 24, color: TerronColors.darkBorder),

          // Diesel Section
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Diesel consumption unavailable',
              style: TextStyle(
                color: TerronColors.textSecondary,
                fontSize: 12,
              ),
            ),
            value: _dieselUnknown,
            activeThumbColor: TerronColors.amber,
            onChanged: (v) => setState(() => _dieselUnknown = v),
          ),
          if (!_dieselUnknown)
            TerronTextField(
              label: 'Diesel Consumed (litres / year)',
              hint: 'Tractors, machinery, diesel pumps (0 if none)',
              controller: _dieselLitresCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),

          const SizedBox(height: 12),
          InkWell(
            onTap: () => setState(
              () => _showOptionalActivities = !_showOptionalActivities,
            ),
            child: Row(
              children: [
                Icon(
                  _showOptionalActivities
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: TerronColors.cyan,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Other Fuels & Field Activities (Optional)',
                    style: TextStyle(
                      color: TerronColors.cyan,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_showOptionalActivities) ...[
            const SizedBox(height: 12),
            _dropdownField(
              label: 'Other Fuel Type (Optional)',
              value: _otherFuelType,
              items: CarbonCalculatorEngine.otherFuelTypes,
              onChanged: (v) {
                if (v != null) setState(() => _otherFuelType = v);
              },
            ),
            if (_otherFuelType != 'None') ...[
              const SizedBox(height: 10),
              TerronTextField(
                label: _otherFuelType.startsWith('LPG')
                    ? 'LPG Consumed (kg / year)'
                    : 'Petrol Consumed (litres / year)',
                hint: 'e.g. 50',
                controller: _otherFuelAmtCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ],
            const SizedBox(height: 10),
            TerronTextField(
              label: 'Agricultural Limestone Applied (kg / year, Optional)',
              hint: 'e.g. 200',
              controller: _limeKgCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 10),
            TerronTextField(
              label: 'Crop Residue Burned (kg dry matter / year, Optional)',
              hint: '0 if mulched/composted',
              controller: _residueBurnCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            if (_cropType == 'Rice / Paddy') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TerronTextField(
                      label: 'Flooded Days / Year',
                      hint: 'e.g. 110',
                      controller: _riceDaysCtrl,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _dropdownField(
                      label: 'Rice Water Regime',
                      value: _riceWaterRegime,
                      items: CarbonCalculatorEngine.riceWaterRegimes,
                      onChanged: (v) {
                        if (v != null) setState(() => _riceWaterRegime = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _dropdownField({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    String Function(String)? itemLabel,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: TerronColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: TerronColors.darkSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: TerronColors.darkBorder),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              dropdownColor: TerronColors.darkCard,
              style: const TextStyle(
                color: TerronColors.textPrimary,
                fontSize: 13,
              ),
              items: items
                  .map(
                    (it) => DropdownMenuItem(
                      value: it,
                      child: Text(
                        itemLabel != null ? itemLabel(it) : it,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDashboardSummary(CarbonFootprintRecord record) {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.co2_rounded, color: TerronColors.mint, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Carbon Footprint Summary',
                  style: TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TerronBadge(
                label:
                    '${record.dataCompletenessPct.toStringAsFixed(0)}% Complete',
                color: record.dataCompletenessPct >= 99
                    ? TerronColors.mint
                    : TerronColors.amber,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Calculated ${DateFormat('yyyy-MM-dd HH:mm').format(record.calculatedAt)} • Area ${record.inputs.areaHa.toStringAsFixed(2)} ha',
            style: const TextStyle(
              color: TerronColors.textMuted,
              fontSize: 11,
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
                  _summaryTile(
                    'Total Footprint',
                    '${record.totalKgCo2e.toStringAsFixed(1)} kg CO2e',
                    '${record.totalTonnesCo2e.toStringAsFixed(3)} t CO2e',
                    TerronColors.mint,
                    tileWidth,
                  ),
                  _summaryTile(
                    'Emissions / Hectare',
                    record.emissionsPerHaKg != null
                        ? '${record.emissionsPerHaKg!.toStringAsFixed(1)} kg/ha'
                        : 'Unavailable',
                    record.emissionsPerHaTonnes != null
                        ? '${record.emissionsPerHaTonnes!.toStringAsFixed(3)} t CO2e/ha'
                        : 'Area required',
                    TerronColors.cyan,
                    tileWidth,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: record.dataCompletenessPct / 100.0,
              minHeight: 6,
              backgroundColor: TerronColors.darkBorder,
              valueColor: AlwaysStoppedAnimation(
                record.dataCompletenessPct >= 99
                    ? TerronColors.mint
                    : TerronColors.amber,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            record.unavailableCategories.isEmpty
                ? 'All core activity categories (${record.availableCoreCategories}/${record.totalCoreCategories}) included.'
                : 'Unavailable categories excluded (not assumed zero): ${record.unavailableCategories.join(', ')}',
            style: TextStyle(
              color: record.unavailableCategories.isEmpty
                  ? TerronColors.textSecondary
                  : TerronColors.amber,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryTile(
    String title,
    String primary,
    String sub,
    Color color,
    double width,
  ) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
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
            primary,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            sub,
            style: const TextStyle(
              color: TerronColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryCardsAndChart(CarbonFootprintRecord record) {
    final palette = {
      'fertilizer': TerronColors.emerald,
      'electricity': TerronColors.cyan,
      'diesel': TerronColors.amber,
      'other': TerronColors.violet,
    };

    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Category-wise Emissions Breakdown',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 150,
            child: BarChart(
              BarChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: TerronColors.darkBorder,
                    strokeWidth: 0.8,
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
                      reservedSize: 40,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}',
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
                      reservedSize: 28,
                      getTitlesWidget: (v, _) {
                        final idx = v.toInt();
                        if (idx < 0 || idx >= record.categories.length) {
                          return const SizedBox();
                        }
                        final key = record.categories[idx].key;
                        final short = switch (key) {
                          'fertilizer' => 'Fertilizer',
                          'electricity' => 'Electricity',
                          'diesel' => 'Diesel',
                          _ => 'Other',
                        };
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
                barGroups: List.generate(record.categories.length, (i) {
                  final cat = record.categories[i];
                  final val =
                      cat.status == CategoryCalculationStatus.calculated
                          ? (cat.kgCo2e ?? 0.0)
                          : 0.0;
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: val,
                        color: palette[cat.key] ?? TerronColors.mint,
                        width: 24,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const Divider(height: 22, color: TerronColors.darkBorder),
          ...record.categories.map((cat) {
            final color = palette[cat.key] ?? TerronColors.mint;
            final valueLabel = switch (cat.status) {
              CategoryCalculationStatus.calculated =>
                '${(cat.kgCo2e ?? 0).toStringAsFixed(1)} kg CO2e (${(cat.sharePct ?? 0).toStringAsFixed(1)}%)',
              CategoryCalculationStatus.notApplicable => '0.0 kg (N/A)',
              CategoryCalculationStatus.unavailable => 'Unavailable',
            };
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: TerronColors.darkSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: cat.status == CategoryCalculationStatus.unavailable
                        ? TerronColors.amber.withValues(alpha: 0.45)
                        : TerronColors.darkBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            cat.label,
                            style: const TextStyle(
                              color: TerronColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            valueLabel,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: cat.status ==
                                      CategoryCalculationStatus.unavailable
                                  ? TerronColors.amber
                                  : color,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      cat.unavailableReason ?? cat.detail,
                      style: const TextStyle(
                        color: TerronColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(
    CarbonFootprintRecord current,
    CarbonFootprintRecord previous,
  ) {
    final diffKg = current.totalKgCo2e - previous.totalKgCo2e;
    final sign = diffKg >= 0 ? '+' : '';
    final diffColor = diffKg <= 0 ? TerronColors.mint : TerronColors.amber;

    return TerronCard(
      color: TerronColors.darkSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.compare_arrows_rounded,
                color: TerronColors.cyan,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Comparison vs Selected Past Calculation',
                  style: TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TerronBadge(
                label: '$sign${diffKg.toStringAsFixed(1)} kg CO2e',
                color: diffColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Current (${DateFormat('MMM d, HH:mm').format(current.calculatedAt)}): '
            '${current.totalKgCo2e.toStringAsFixed(1)} kg CO2e\n'
            'Previous (${DateFormat('MMM d, HH:mm').format(previous.calculatedAt)}): '
            '${previous.totalKgCo2e.toStringAsFixed(1)} kg CO2e',
            style: const TextStyle(
              color: TerronColors.textSecondary,
              fontSize: 11,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationsCard(CarbonFootprintRecord record) {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.eco_rounded, color: TerronColors.mint, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sustainability Recommendations',
                  style: TextStyle(
                    color: TerronColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          ...record.recommendations.map(
            (rec) => Padding(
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            rec.title,
                            style: const TextStyle(
                              color: TerronColors.mint,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TerronBadge(
                          label: rec.category,
                          color: TerronColors.cyan,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rec.description,
                      style: const TextStyle(
                        color: TerronColors.textSecondary,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Based on: ${rec.basedOnInput}',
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
        ],
      ),
    );
  }

  Widget _buildEmissionFactorsCard(CarbonFootprintRecord record) {
    return TerronCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Documented Methodology & Emission Factors',
            style: TextStyle(
              color: TerronColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            record.methodology,
            style: const TextStyle(
              color: TerronColors.textSecondary,
              fontSize: 11,
            ),
          ),
          const Divider(height: 20, color: TerronColors.darkBorder),
          if (record.emissionFactorsUsed.isEmpty)
            const Text(
              'No emission factors applied (all reported activities were zero or unavailable).',
              style: TextStyle(color: TerronColors.textMuted, fontSize: 11),
            )
          else
            ...record.emissionFactorsUsed.map(
              (ef) => Padding(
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
                        '${ef.name}: ${ef.value.toStringAsFixed(4)} ${ef.unit}',
                        style: const TextStyle(
                          color: TerronColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Source: ${ef.source} (${ef.referenceYear}) • ${ef.geographicApplicability}',
                        style: const TextStyle(
                          color: TerronColors.mint,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ef.assumptionsAndLimitations,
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
        ],
      ),
    );
  }

  Widget _buildHistoryCard(
    List<CarbonFootprintRecord> history,
    CarbonFootprintRecord? active,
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
                  'Calculation History (${history.length})',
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
              'No saved carbon footprint calculations for this farm yet.',
              style: TextStyle(color: TerronColors.textMuted, fontSize: 12),
            )
          else
            ...history.map((item) {
              final isSelected = active?.calculationId == item.calculationId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? TerronColors.emerald.withValues(alpha: 0.12)
                        : TerronColors.darkSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? TerronColors.mint
                          : TerronColors.darkBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() {
                            if (_activeRecord != null &&
                                _activeRecord!.calculationId !=
                                    item.calculationId) {
                              _comparisonRecord = _activeRecord;
                            }
                            _activeRecord = item;
                          }),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.totalKgCo2e.toStringAsFixed(1)} kg CO2e • '
                                '${item.dataCompletenessPct.toStringAsFixed(0)}% complete',
                                style: const TextStyle(
                                  color: TerronColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                DateFormat('yyyy-MM-dd HH:mm')
                                    .format(item.calculatedAt),
                                style: const TextStyle(
                                  color: TerronColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _loadInputsIntoForm(item.inputs);
                            _comparisonRecord = item;
                          });
                        },
                        child: const Text(
                          'Edit & Compare',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
