/// A category as returned by GET /services/categories.
///
/// ASSUMPTION: fields are `id` and `name` — the Postman collection has no
/// sample response body for this endpoint (only a //FILLED placeholder),
/// so please confirm the exact keys once you have a real response (or the
/// Laravel Resource class) and I'll adjust `fromJson`.
class ServiceCategoryModel {
  final int id;
  final String name;

  const ServiceCategoryModel({required this.id, required this.name});

  factory ServiceCategoryModel.fromJson(Map<String, dynamic> json) {
    return ServiceCategoryModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse('${json['id']}') ?? 0,
      name: (json['name'] ?? json['title'] ?? '').toString(),
    );
  }
}

/// One entry of the `availability` array, e.g.
/// {"day":"sunday","from":"10:00","to":"18:00"}.
class AvailabilitySlot {
  final String day;
  final String from;
  final String to;

  const AvailabilitySlot({
    required this.day,
    required this.from,
    required this.to,
  });

  factory AvailabilitySlot.fromJson(Map<String, dynamic> json) {
    return AvailabilitySlot(
      day: (json['day'] ?? '').toString(),
      from: (json['from'] ?? '').toString(),
      to: (json['to'] ?? '').toString(),
    );
  }
}

/// Raw service record as returned by every GET /services* endpoint.
///
/// ASSUMPTION (please verify — the Postman collection only shows the
/// *request* body of "Submit Service (Pending)", never a list/detail
/// response):
///  - list endpoints return `{"data": [ {...}, ... ]}`, optionally
///    Laravel-paginated as `{"data": {"data": [...], ...}}` — both shapes
///    are handled in ServicesRepository.
///  - each service object has `id`, `category_id` (maybe a nested
///    `category` object too), `name`, `latitude`, `longitude`, `city`,
///    `contact_phone`, `availability`, `status`, `user_id`.
///  - `contact_phone` is the ONLY contact method the backend stores (no
///    separate whatsapp/email) — the old mock UI showed all three, so the
///    card below only renders a phone chip now.
///  - Services have NO price field. The old mock had one (`priceLabel`)
///    because that model was cloned from the Marketplace screen — the $
///    badge has been removed from the card since there's nothing backing
///    it.
class ServiceModel {
  final int id;
  final int? categoryId;
  final String? categoryName;
  final String? categorySlug; // NEW — reliable icon matching, see service_provider.dart
  final String name;
  final double? latitude;
  final double? longitude;
  final String? city;
  final String? contactPhone;
  final List<AvailabilitySlot> availability;
  final String? status;
  final int? userId;         // CHANGED — now sourced from provider.id (no top-level user_id in the real response)
  final String? providerName; // NEW — provider.name, e.g. "Trusted Member 086"
  final String? imageUrl;     // NEW — was previously ignored entirely

  const ServiceModel({
    required this.id,
    required this.name,
    this.categoryId,
    this.categoryName,
    this.categorySlug,
    this.latitude,
    this.longitude,
    this.city,
    this.contactPhone,
    this.availability = const [],
    this.status,
    this.userId,
    this.providerName,
    this.imageUrl,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> json) {
    double? toDouble(dynamic v) =>
        v == null ? null : double.tryParse(v.toString());

    final category = json['category'];
    final provider = json['provider'];

    return ServiceModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id']}') ?? 0,
      categoryId: category is Map
          ? (category['id'] is int ? category['id'] as int : int.tryParse('${category['id']}'))
          : (json['category_id'] is int
              ? json['category_id'] as int
              : int.tryParse('${json['category_id']}')),
      categoryName: category is Map ? category['name']?.toString() : json['category_name']?.toString(),
      categorySlug: category is Map ? category['slug']?.toString() : null,
      name: (json['name'] ?? '').toString(),
      latitude: toDouble(json['latitude']),
      longitude: toDouble(json['longitude']),
      city: json['city']?.toString(),
      contactPhone: json['contact_phone']?.toString(),
      availability: (json['availability'] is List)
          ? (json['availability'] as List)
              .whereType<Map<String, dynamic>>()
              .map(AvailabilitySlot.fromJson)
              .toList()
          : const [],
      status: json['status']?.toString(),
      userId: provider is Map
          ? (provider['id'] is int ? provider['id'] as int : int.tryParse('${provider['id']}'))
          : null,
      providerName: provider is Map ? provider['name']?.toString() : null,
      imageUrl: json['image']?.toString(),
    );
  }
}

/// The `meta` block returned alongside `data` on service list endpoints.
/// Confirmed shape (from GET /services / Nearby):
///   {"context": "none", "group": null, "temporary_membership_granted": false}
/// ASSUMPTION: /services/home returns the same shape with `context`
/// something like "home" and `group` populated as {"id":.., "name":..} —
/// please confirm with a full (untruncated) /services/home response.
class ServicesListMeta {
  final String? context;
  final int? groupId;
  final String? groupName;
  final bool temporaryMembershipGranted;

  const ServicesListMeta({
    this.context,
    this.groupId,
    this.groupName,
    this.temporaryMembershipGranted = false,
  });

  factory ServicesListMeta.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ServicesListMeta();
    final group = json['group'];
    return ServicesListMeta(
      context: json['context']?.toString(),
      groupId: group is Map
          ? (group['id'] is int ? group['id'] as int : int.tryParse('${group['id']}'))
          : null,
      groupName: group is Map ? group['name']?.toString() : null,
      temporaryMembershipGranted: json['temporary_membership_granted'] == true,
    );
  }
}

/// Bundles a parsed service list with its `meta` block — callers need
/// both: the list to display, the meta to label which group/context it
/// came from.
class ServicesListResult {
  final List<ServiceModel> services;
  final ServicesListMeta meta;
  const ServicesListResult({required this.services, required this.meta});
}