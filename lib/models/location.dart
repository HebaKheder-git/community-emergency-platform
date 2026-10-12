/// Mirrors the response of GET /profile/location (ProfileLocationController).

class LocationModel {
  final double? latitude;
  final double? longitude;
  final String? country;
  final String? governorate; // JSON key: "state"
  final String? city;
  final bool isLocationPublic;
  final bool hasCoordinates;

  const LocationModel({
    this.latitude,
    this.longitude,
    this.country,
    this.governorate,
    this.city,
    this.isLocationPublic = false,
    this.hasCoordinates = false,
  });

  factory LocationModel.fromJson(Map<String, dynamic> json) {
    final root = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;

    double? toDouble(dynamic v) =>
        v == null ? null : double.tryParse(v.toString());

    final lat = toDouble(root['latitude']);
    final lng = toDouble(root['longitude']);

    return LocationModel(
      latitude: lat,
      longitude: lng,
      country: root['country'] as String?,
      governorate: root['state'] as String?,
      city: root['city'] as String?,
      isLocationPublic: root['is_location_public'] == true,
      hasCoordinates: root['has_coordinates'] == true || (lat != null && lng != null),
    );
  }

  LocationModel copyWith({
    double? latitude,
    double? longitude,
    String? country,
    String? governorate,
    String? city,
    bool? isLocationPublic,
    bool? hasCoordinates,
  }) {
    return LocationModel(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      country: country ?? this.country,
      governorate: governorate ?? this.governorate,
      city: city ?? this.city,
      isLocationPublic: isLocationPublic ?? this.isLocationPublic,
      hasCoordinates: hasCoordinates ?? this.hasCoordinates,
    );
  }
}