class SupplierManager {
  final int managerId;
  final String name;
  final String username;
  final String phone;
  final String area;
  final int executiveCount;
  final int orderCount;
  final DateTime? createdAt;

  const SupplierManager({
    required this.managerId,
    required this.name,
    required this.username,
    this.phone = '',
    this.area = '',
    this.executiveCount = 0,
    this.orderCount = 0,
    this.createdAt,
  });

  factory SupplierManager.fromJson(Map<String, dynamic> json) {
    return SupplierManager(
      managerId: json['manager_id'] ?? 0,
      name: json['manager_name'] ?? '',
      username: json['manager_username'] ?? '',
      phone: json['manager_phone'] ?? '',
      area: json['manager_area'] ?? '',
      executiveCount: json['executive_count'] ?? 0,
      orderCount: json['order_count'] ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}
