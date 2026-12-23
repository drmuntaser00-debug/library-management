import 'dart:convert';

import '../utils/type_parsers.dart';

class SubscriptionPlan {
  const SubscriptionPlan({
    this.id,
    required this.code,
    required this.name,
    required this.nameAr,
    required this.price,
    required this.durationDays,
    this.maxUsers = 3,
    this.maxSubscribers = 100,
    this.maxProducts = 500,
    this.features = const <String>[],
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String code;
  final String name;
  final String nameAr;
  final double price;
  final int durationDays;
  final int maxUsers;
  final int maxSubscribers;
  final int maxProducts;
  final List<String> features;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SubscriptionPlan.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return SubscriptionPlan(
      id: parseIntOrNull(map['id']),
      code: (map['code'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      nameAr: (map['name_ar'] as String?) ?? '',
      price: parseDouble(map['price']),
      durationDays: parseInteger(map['duration_days'], fallback: 30),
      maxUsers: parseInteger(map['max_users'], fallback: 3),
      maxSubscribers: parseInteger(map['max_subscribers'], fallback: 100),
      maxProducts: parseInteger(map['max_products'], fallback: 500),
      features: _decodeFeatures(map['features']),
      isActive: parseBool(map['is_active']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  static List<String> _decodeFeatures(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
    }
    return const <String>[];
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'code': code,
        'name': name,
        'name_ar': nameAr,
        'price': price,
        'duration_days': durationDays,
        'max_users': maxUsers,
        'max_subscribers': maxSubscribers,
        'max_products': maxProducts,
        'features': jsonEncode(features),
        'is_active': boolToInt(isActive),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  SubscriptionPlan copyWith({
    String? nameAr,
    double? price,
    int? durationDays,
    int? maxUsers,
    int? maxSubscribers,
    int? maxProducts,
    List<String>? features,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return SubscriptionPlan(
      id: id,
      code: code,
      name: name,
      nameAr: nameAr ?? this.nameAr,
      price: price ?? this.price,
      durationDays: durationDays ?? this.durationDays,
      maxUsers: maxUsers ?? this.maxUsers,
      maxSubscribers: maxSubscribers ?? this.maxSubscribers,
      maxProducts: maxProducts ?? this.maxProducts,
      features: features ?? this.features,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
