import 'package:maplibre_gl/maplibre_gl.dart';

class FitaAlarmPoint {
  final String id;
  final double latitude;
  final double longitude;
  final double meters;
  final bool reached;

  const FitaAlarmPoint({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.meters,
    this.reached = false,
  });

  FitaAlarmPoint copyWith({double? meters, bool? reached}) {
    return FitaAlarmPoint(
      id: id,
      latitude: latitude,
      longitude: longitude,
      meters: meters ?? this.meters,
      reached: reached ?? this.reached,
    );
  }

  LatLng toLatLng() => LatLng(latitude, longitude);

  Map<String, Object> toJson() => {
    'id': id,
    'latitude': latitude,
    'longitude': longitude,
    'meters': meters,
    'reached': reached,
  };

  factory FitaAlarmPoint.fromJson(Map<String, dynamic> json) {
    return FitaAlarmPoint(
      id: json['id'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      meters: (json['meters'] as num).toDouble(),
      reached: json['reached'] as bool? ?? false,
    );
  }
}
