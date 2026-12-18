import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class Product {
  final int? id;
  final int? customerProductId;
  final int? supplierProductId;
  final int? mapId;
  final int? globalProductId;
  final String name;
  final String category;
  final double price;
  final String? unit;
  final String? date;
  final String? companyName;
  final String? companyPhone;
  final String? supplierName;
  final int? userId;
  final List<XFile> images;
  final DateTime? createdAt;

  Product({
    this.id,
    this.customerProductId,
    this.supplierProductId,
    this.mapId,
    this.globalProductId,
    required this.name,
    required this.category,
    required this.price,
    this.unit,
    this.date,
    this.companyName,
    this.companyPhone,
    this.supplierName,
    this.userId,
    required this.images,
    this.createdAt,
  });

  static IconData getCategoryIcon(String? nameOrCategory) {
    if (nameOrCategory == null || nameOrCategory.trim().isEmpty) {
      return Icons.inventory_2_rounded;
    }
    final text = nameOrCategory.toLowerCase().trim();

    if (text.contains('grocery') || text.contains('rice') || text.contains('dal') || text.contains('grain') || text.contains('sugar') || text.contains('flour') || text.contains('atta')) {
      return Icons.local_grocery_store_rounded;
    }
    if (text.contains('drink') || text.contains('beverage') || text.contains('water') || text.contains('juice') || text.contains('soda') || text.contains('tea') || text.contains('coffee')) {
      return Icons.local_drink_rounded;
    }
    if (text.contains('snack') || text.contains('maggie') || text.contains('maggi') || text.contains('biscuit') || text.contains('chip') || text.contains('chocolate') || text.contains('noodle') || text.contains('food')) {
      return Icons.fastfood_rounded;
    }
    if (text.contains('dairy') || text.contains('milk') || text.contains('curd') || text.contains('butter') || text.contains('cheese') || text.contains('egg')) {
      return Icons.egg_alt_rounded;
    }
    if (text.contains('electronic') || text.contains('phone') || text.contains('iphone') || text.contains('mobile') || text.contains('laptop') || text.contains('tech') || text.contains('gadget')) {
      return Icons.devices_other_rounded;
    }
    if (text.contains('bakery') || text.contains('bread') || text.contains('cake') || text.contains('pastry')) {
      return Icons.bakery_dining_rounded;
    }
    if (text.contains('beauty') || text.contains('soap') || text.contains('shampoo') || text.contains('personal') || text.contains('care')) {
      return Icons.clean_hands_rounded;
    }
    if (text.contains('house') || text.contains('clean') || text.contains('detergent') || text.contains('wash')) {
      return Icons.cleaning_services_rounded;
    }
    if (text.contains('cloth') || text.contains('apparel') || text.contains('wear') || text.contains('shirt') || text.contains('pant')) {
      return Icons.checkroom_rounded;
    }

    return Icons.inventory_2_rounded;
  }

  static String? getCategoryAssetImage(String? name) {
    final lower = (name ?? '').trim().toLowerCase();
    if (lower.isEmpty) return null;
    if (lower.contains('fmcg')) return 'assets/fmcg_category.jpg';
    if (lower.contains('packet')) return 'assets/packets_category.jpg';
    if (lower.contains('cake')) return 'assets/cake_category.jpg';
    if (lower.contains('bakery')) return 'assets/bakery_category.jpg';
    if (lower.contains('headphone')) return 'assets/headphone_category.jpg';
    if (lower.contains('laptop')) return 'assets/laptop_category.jpg';
    if (lower.contains('mobile') || lower.contains('phone')) {
      return 'assets/mobile_category.jpg';
    }
    if (lower.contains('watch')) return 'assets/smartwatch_category.jpg';
    if (RegExp(r'(?:^|[^a-z])tv(?:[^a-z]|$)').hasMatch(lower) ||
        lower.contains('television')) {
      return 'assets/tv_category.jpg';
    }
    return null;
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    // Backend provides a URL to the image via productphotourl
    final dynamic photoUrlData = json['productphotourl'];
    final List<XFile> parsedImages = [];
    
    if (photoUrlData is List) {
      for (var url in photoUrlData) {
        parsedImages.add(XFile(url.toString()));
      }
    } else if (photoUrlData is String && photoUrlData.isNotEmpty) {
      parsedImages.add(XFile(photoUrlData));
    }

    return Product(
      id: (json['customer_product_id'] as num?)?.toInt() ?? (json['productid'] as num?)?.toInt(),
      customerProductId: (json['customer_product_id'] as num?)?.toInt(),
      supplierProductId: (json['supplier_product_id'] as num?)?.toInt(),
      mapId: (json['map_id'] as num?)?.toInt() ?? (json['customer_supplier_map_id'] as num?)?.toInt(),
      globalProductId: (json['global_product_id'] as num?)?.toInt(),
      name: (json['productname'] ?? '').toString(),
      category: (json['categoryname'] ?? '').toString(),
      price: double.tryParse(json['productprice']?.toString() ?? '0') ?? 0.0,
      unit: json['unitname'] as String?,
      date: json['dateadded'] as String?,
      companyName: json['companyname'] as String?,
      companyPhone: (json['companyphonenumber'] ?? json['companyphone'] ?? json['phone'] ?? json['company_phone']) as String?,
      supplierName: json['supplier_name']?.toString(),
      userId: (json['userid'] as num?)?.toInt(),
      images: parsedImages,
      createdAt: null,
    );
  }
}
