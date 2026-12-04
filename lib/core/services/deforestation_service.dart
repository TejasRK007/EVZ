import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:terron/core/models/deforestation_analysis.dart';
import 'package:terron/core/state/terron_state.dart';
import 'package:terron/core/utils/geo_utils.dart';

class DeforestationService {
  DeforestationService._();

  static const String defaultBackendUrl = String.fromEnvironment(
    'TERRON_API_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static String _runtimeBackendUrl = defaultBackendUrl;

  static String get backendUrl => _runtimeBackendUrl;

  static void setBackendUrl(String url) {
    final trimmed = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) {
      _runtimeBackendUrl = trimmed;
    }
  }

  static Future<bool> checkBackendHealth({
    http.Client? client,
    String? baseUrl,
  }) async {
    final target = (baseUrl ?? _runtimeBackendUrl).replaceAll(RegExp(r'/+$'), '');
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(Uri.parse('$target/health'))
          .timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static Future<DeforestationAnalysisModel> analyzeFarm({
    required Farm farm,
    http.Client? client,
    String? baseUrl,
  }) async {
    final target = (baseUrl ?? _runtimeBackendUrl).replaceAll(RegExp(r'/+$'), '');
    final now = DateTime.now();
    final areaSqM = farm.polygon.length >= 3
        ? GeoUtils.calculatePolygonAreaSqMeters(farm.polygon)
        : farm.areaHa * GeoUtils.sqMetersPerHectare;
    final areaHa = areaSqM / GeoUtils.sqMetersPerHectare;

    if (farm.polygon.length < 3) {
      return DeforestationAnalysisModel(
        analysisId: 'DEF-${now.millisecondsSinceEpoch}',
        farmId: farm.id,
        analyzedAt: now,
        totalFarmAreaSqM: 0.0,
        totalFarmAreaHa: 0.0,
        eudrOutcome: EudrOutcome.yellow,
        statusHeadline:
            'Insufficient data or uncertain classification. Manual verification required.',
        statusReason:
            'Farm does not have a valid GPS polygon (>= 3 vertices). Walk or draw the boundary first.',
        confidence: 'Unavailable',
        limitations: const [
          'Satellite analysis requires a saved WGS84 farm boundary polygon.',
        ],
        eudrDisclaimer:
            'Missing farm geometry cannot be classified as zero deforestation.',
        coveragePct: 0.0,
        isOfflineOrBackendUnavailable: false,
      );
    }

    final httpClient = client ?? http.Client();
    try {
      final payload = {
        'farmId': farm.id,
        'polygon': farm.polygon
            .map((p) => {'lat': p.latitude, 'lng': p.longitude})
            .toList(),
      };

      final response = await httpClient
          .post(
            Uri.parse('$target/api/deforestation/analyze'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode != 200) {
        return _unavailableResult(
          farmId: farm.id,
          analyzedAt: now,
          areaSqM: areaSqM,
          areaHa: areaHa,
          reason:
              'Geospatial backend returned HTTP ${response.statusCode}. Historical forest status could not be verified reliably.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return _unavailableResult(
          farmId: farm.id,
          analyzedAt: now,
          areaSqM: areaSqM,
          areaHa: areaHa,
          reason: 'Unexpected response format from geospatial backend.',
        );
      }

      decoded['analysisId'] =
          decoded['analysisId'] ?? 'DEF-${now.millisecondsSinceEpoch}';
      return DeforestationAnalysisModel.fromMap(decoded);
    } on TimeoutException {
      return _unavailableResult(
        farmId: farm.id,
        analyzedAt: now,
        areaSqM: areaSqM,
        areaHa: areaHa,
        reason:
            'Timed out waiting for geospatial satellite analysis at $target. Check internet connectivity and ensure the Python backend is running.',
      );
    } catch (e) {
      return _unavailableResult(
        farmId: farm.id,
        analyzedAt: now,
        areaSqM: areaSqM,
        areaHa: areaHa,
        reason:
            'Geospatial backend unreachable at $target ($e). Start the Python FastAPI service or check network connectivity.',
      );
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static DeforestationAnalysisModel _unavailableResult({
    required String farmId,
    required DateTime analyzedAt,
    required double areaSqM,
    required double areaHa,
    required String reason,
  }) {
    return DeforestationAnalysisModel(
      analysisId: 'DEF-${analyzedAt.millisecondsSinceEpoch}',
      farmId: farmId,
      analyzedAt: analyzedAt,
      totalFarmAreaSqM: areaSqM,
      totalFarmAreaHa: areaHa,
      eudrOutcome: EudrOutcome.yellow,
      statusHeadline:
          'Insufficient data or uncertain classification. Manual verification required.',
      statusReason: reason,
      confidence: 'Unavailable (Backend / Dataset Offline)',
      limitations: const [
        'Geospatial satellite raster processing backend was unreachable or offline.',
        'No satellite forest-cover values were simulated or guessed.',
      ],
      eudrDisclaimer:
          'Unavailable satellite data is never treated as zero deforestation. Run analysis when connected to the geospatial backend.',
      datasets: const [
        DatasetMetadata(
          name: 'UMD Hansen Global Forest Change v1.12',
          referenceYear: '2000–2024 (Unavailable offline)',
          resolution: '~30 m',
          license: 'CC-BY 4.0',
          sourceUrl: 'https://glad.umd.edu/dataset/global-forest-change',
          limitations: 'Requires live geospatial backend access.',
        ),
        DatasetMetadata(
          name: 'ESA WorldCover 2020 (v100) & 2021 (v200)',
          referenceYear: '2020–2021 (Unavailable offline)',
          resolution: '10 m',
          license: 'CC-BY 4.0',
          sourceUrl: 'https://esa-worldcover.org/',
          limitations: 'Requires live geospatial backend access.',
        ),
      ],
      coveragePct: 0.0,
      isOfflineOrBackendUnavailable: true,
    );
  }
}
