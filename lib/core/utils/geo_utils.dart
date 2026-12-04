import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Immutable record of an accepted GPS reading collected during boundary tracking.
class GpsTrackPoint {
  final LatLng point;
  final double accuracyMeters;
  final DateTime timestamp;

  const GpsTrackPoint({
    required this.point,
    required this.accuracyMeters,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'lat': point.latitude,
    'lng': point.longitude,
    'accuracyMeters': accuracyMeters,
    'timestamp': timestamp.toUtc().toIso8601String(),
  };

  factory GpsTrackPoint.fromMap(Map<String, dynamic> map) {
    return GpsTrackPoint(
      point: LatLng(
        (map['lat'] as num).toDouble(),
        (map['lng'] as num).toDouble(),
      ),
      accuracyMeters: (map['accuracyMeters'] as num?)?.toDouble() ?? 0.0,
      timestamp:
          DateTime.tryParse(map['timestamp']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// Geodesic distance, perimeter, and polygon area utilities on WGS84 coordinates.
class GeoUtils {
  GeoUtils._();

  static const double earthRadiusMeters = 6371008.8;
  static const double sqMetersPerHectare = 10000.0;
  static const double acresPerHectare = 2.47105381;

  static double _degToRad(double degrees) => degrees * (math.pi / 180.0);

  /// Haversine geodesic distance in metres between two WGS84 coordinates.
  static double distanceMeters(LatLng a, LatLng b) {
    if (a.latitude == b.latitude && a.longitude == b.longitude) return 0.0;

    final dLat = _degToRad(b.latitude - a.latitude);
    final dLon = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);

    final sinHalfLat = math.sin(dLat / 2.0);
    final sinHalfLon = math.sin(dLon / 2.0);
    final h =
        sinHalfLat * sinHalfLat +
        math.cos(lat1) * math.cos(lat2) * sinHalfLon * sinHalfLon;
    final c = 2.0 * math.atan2(math.sqrt(h), math.sqrt(math.max(0.0, 1.0 - h)));
    return earthRadiusMeters * c;
  }

  /// Total distance travelled along an open sequence of GPS points (in metres).
  static double calculateWalkingDistanceMeters(List<LatLng> points) {
    if (points.length < 2) return 0.0;
    double total = 0.0;
    for (int i = 0; i < points.length - 1; i++) {
      total += distanceMeters(points[i], points[i + 1]);
    }
    return total;
  }

  /// Boundary perimeter in metres, including the closing segment when [closed] is true
  /// and at least 3 points are present.
  static double calculatePerimeterMeters(
    List<LatLng> points, {
    bool closed = true,
  }) {
    if (points.length < 2) return 0.0;
    double perimeter = calculateWalkingDistanceMeters(points);
    if (closed && points.length >= 3) {
      perimeter += distanceMeters(points.last, points.first);
    }
    return perimeter;
  }

  /// Geodesic distance between the starting point and the last recorded point.
  static double closingGapMeters(List<LatLng> points) {
    if (points.length < 2) return 0.0;
    return distanceMeters(points.first, points.last);
  }

  /// Spherical-excess geodesic polygon area in square metres (m^2).
  static double calculatePolygonAreaSqMeters(List<LatLng> points) {
    if (points.length < 3) return 0.0;

    double areaAccumulator = 0.0;
    for (int i = 0; i < points.length; i++) {
      final j = (i + 1) % points.length;
      final latA = _degToRad(points[i].latitude);
      final latB = _degToRad(points[j].latitude);
      final lonDelta = _degToRad(points[j].longitude - points[i].longitude);
      areaAccumulator += lonDelta * (2.0 + math.sin(latA) + math.sin(latB));
    }

    return areaAccumulator.abs() * earthRadiusMeters * earthRadiusMeters / 2.0;
  }

  /// Geodesic polygon area in hectares (ha).
  static double calculatePolygonAreaHa(List<LatLng> points) {
    return calculatePolygonAreaSqMeters(points) / sqMetersPerHectare;
  }

  static double haToAcres(double hectares) => hectares * acresPerHectare;

  static String formatDistance(double meters) {
    if (meters < 1000.0) {
      return '${meters.toStringAsFixed(1)} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(2)} km';
  }
}
