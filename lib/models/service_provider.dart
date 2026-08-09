import 'package:flutter/material.dart';
import 'service.dart';

/// CHANGED — category is now whatever the backend returns (id + name)
/// instead of a hardcoded local enum, since categories come from
/// GET /services/categories.
class ServiceProviderCategoryInfo {
  final int? id;
  final String name;
  final String? slug; // NEW

  const ServiceProviderCategoryInfo({this.id, required this.name, this.slug});

  /// Exact match on the backend's category slug — confirmed values so far:
  /// ambulance, plumbing, electricity, rescue-truck, water-tanker. Falls
  /// back to a generic icon for any slug not yet seen (e.g. new categories
  /// added later).
  IconData get fallbackIcon {
    switch (slug) {
      case 'water-tanker':
        return Icons.local_shipping_outlined;
      case 'rescue-truck':
        return Icons.car_repair_outlined;
      case 'ambulance':
        return Icons.local_hospital_outlined;
      case 'electricity':
        return Icons.bolt_outlined;
      case 'plumbing':
        return Icons.plumbing_outlined;
      default:
        return Icons.handyman_outlined;
    }
  }
}

enum ContactType { phone, whatsapp, email }

class ContactInfo {
  final ContactType type;
  final String value;
  const ContactInfo({required this.type, required this.value});
}

/// A single entry in the Service Providers list — fed from [ServiceModel]
/// via [ServiceProvider.fromServiceModel]. Widgets never touch
/// [ServiceModel] directly.
class ServiceProvider {
  final String id;
  final String name;
  final ServiceProviderCategoryInfo category;
  final String? city;
  final String availabilityLabel;
  final List<ContactInfo> contacts;
  final String? imagePath;
  final String? providerName; // NEW — the person, distinct from `name` (the service itself)

  const ServiceProvider({
    required this.id,
    required this.name,
    required this.category,
    this.city,
    required this.availabilityLabel,
    required this.contacts,
    this.imagePath,
    this.providerName,
  });

  factory ServiceProvider.fromServiceModel(ServiceModel s) {
    return ServiceProvider(
      id: s.id.toString(),
      name: s.name,
      category: ServiceProviderCategoryInfo(
        id: s.categoryId,
        name: s.categoryName ?? 'Other',
        slug: s.categorySlug,
      ),
      city: s.city,
      availabilityLabel: _formatAvailability(s.availability),
      contacts: (s.contactPhone == null || s.contactPhone!.isEmpty)
          ? const []
          : [ContactInfo(type: ContactType.phone, value: s.contactPhone!)],
      imagePath: s.imageUrl,
      providerName: s.providerName,
    );
  }

  static String _formatAvailability(List<AvailabilitySlot> slots) {
    if (slots.isEmpty) return 'Not specified';
    return slots.map((s) {
      final day = s.day.isEmpty ? '' : '${s.day[0].toUpperCase()}${s.day.substring(1)}';
      return '$day ${s.from}-${s.to}'.trim();
    }).join(', ');
  }
}