class LocationData {
  final double latitude;
  final double longitude;
  final double? accuracy;
  final double? altitude;

  LocationData({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.altitude,
  });

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'altitude': altitude,
  };

  factory LocationData.fromJson(Map<String, dynamic> json) => LocationData(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    accuracy: json['accuracy'] != null ? (json['accuracy'] as num).toDouble() : null,
    altitude: json['altitude'] != null ? (json['altitude'] as num).toDouble() : null,
  );
}

class OtherUserPosition {
  final String username;
  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime lastUpdated;

  OtherUserPosition({
    required this.username,
    required this.latitude,
    required this.longitude,
    this.accuracy,
    required this.lastUpdated,
  });

  factory OtherUserPosition.fromJson(Map<String, dynamic> json) => OtherUserPosition(
    username: json['username'] ?? 'Unknown',
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    accuracy: json['accuracy'] != null ? (json['accuracy'] as num).toDouble() : null,
    lastUpdated: DateTime.parse(json['last_updated']),
  );
}
