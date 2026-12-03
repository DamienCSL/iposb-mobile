import 'package:flutter/material.dart';

/// A bookable product on the customer home catalogue; prefills the booking form.
class ShippingService {
  const ShippingService({
    required this.id,
    required this.title,
    required this.tagline,
    required this.icon,
    required this.color,
    required this.transportMode,
    this.serviceType = 'STD',
    this.linehaulMode,
    this.badge,
  });

  final String id;
  final String title;
  final String tagline;
  final IconData icon;
  final Color color;
  final String transportMode;
  final String serviceType;
  final String? linehaulMode;
  final String? badge;

  static const catalogue = <ShippingService>[
    ShippingService(
      id: 'standard',
      title: 'Standard',
      tagline: 'Door to door by road',
      icon: Icons.local_shipping_outlined,
      color: Color(0xFF1565C0),
      transportMode: 'road',
    ),
    ShippingService(
      id: 'express',
      title: 'Express',
      tagline: 'Priority handling, faster SLA',
      icon: Icons.bolt_outlined,
      color: Color(0xFFE65100),
      transportMode: 'road',
      serviceType: 'EXP',
      badge: 'Fast',
    ),
    ShippingService(
      id: 'air',
      title: 'Air Express',
      tagline: 'Across Sabah, Sarawak & Peninsular',
      icon: Icons.flight_takeoff_outlined,
      color: Color(0xFF6A1B9A),
      transportMode: 'air',
      serviceType: 'EXP',
    ),
    ShippingService(
      id: 'sea',
      title: 'Sea Freight',
      tagline: 'Bulky & heavy cargo, best value',
      icon: Icons.directions_boat_outlined,
      color: Color(0xFF00838F),
      transportMode: 'sea',
      badge: 'Save',
    ),
    ShippingService(
      id: 'multi',
      title: 'Multimodal',
      tagline: 'Road + sea or air in one booking',
      icon: Icons.route_outlined,
      color: Color(0xFF2E7D32),
      transportMode: 'multi',
      linehaulMode: 'sea',
    ),
  ];

  static ShippingService? byId(String? id) {
    for (final s in catalogue) {
      if (s.id == id) return s;
    }
    return null;
  }
}
