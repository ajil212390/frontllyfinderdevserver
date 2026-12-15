class SupplierOrderItem {
  final String productName;
  final int quantity;
  final double price;

  const SupplierOrderItem({
    required this.productName,
    required this.quantity,
    required this.price,
  });

  double get lineTotal => quantity * price;

  factory SupplierOrderItem.fromJson(Map<String, dynamic> json) {
    return SupplierOrderItem(
      productName: json['product_name'] ?? '',
      quantity: json['quantity'] ?? 1,
      price: double.tryParse((json['price'] ?? 0).toString()) ?? 0.0,
    );
  }
}

class SupplierOrder {
  final int orderId;
  final String companyName;
  final String? executiveName;
  final double totalAmount;
  final String status;
  final double? gpsLatitude;
  final double? gpsLongitude;
  final double? distanceMeters;
  final bool isLocationVerified;
  final DateTime? createdAt;
  final List<SupplierOrderItem> items;
  final bool isCompanyOrder;
  final String? orderSource;
  final String? sourceLabel;

  const SupplierOrder({
    required this.orderId,
    required this.companyName,
    this.executiveName,
    required this.totalAmount,
    this.status = 'Pending',
    this.gpsLatitude,
    this.gpsLongitude,
    this.distanceMeters,
    this.isLocationVerified = false,
    this.createdAt,
    this.items = const [],
    this.isCompanyOrder = false,
    this.orderSource,
    this.sourceLabel,
  });

  factory SupplierOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? [];
    final bool isCompOrder = json['is_company_order'] == true ||
        json['order_source'] == 'company' ||
        (json['source_label'] != null &&
            json['source_label'].toString().toLowerCase().contains('company'));

    return SupplierOrder(
      orderId: json['order_id'] ?? 0,
      companyName: json['company_name'] ?? '',
      executiveName: json['executive_name'],
      totalAmount: double.tryParse((json['total_amount'] ?? 0).toString()) ?? 0.0,
      status: json['status'] ?? 'Pending',
      gpsLatitude: json['gps_latitude'] != null
          ? double.tryParse(json['gps_latitude'].toString())
          : null,
      gpsLongitude: json['gps_longitude'] != null
          ? double.tryParse(json['gps_longitude'].toString())
          : null,
      distanceMeters: json['distance_meters'] != null
          ? double.tryParse(json['distance_meters'].toString())
          : null,
      isLocationVerified: json['is_location_verified'] ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      items: rawItems.map((i) => SupplierOrderItem.fromJson(i)).toList(),
      isCompanyOrder: isCompOrder,
      orderSource: json['order_source']?.toString(),
      sourceLabel: json['source_label']?.toString() ?? (isCompOrder ? 'Order from Company' : null),
    );
  }
}
