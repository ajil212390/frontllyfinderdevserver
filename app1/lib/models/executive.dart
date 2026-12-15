class SupplierExecutive {
  final int executiveId;
  final String name;
  final String username;
  final String phone;
  final int allocatedCompanies;
  final int ordersTaken;

  const SupplierExecutive({
    required this.executiveId,
    required this.name,
    required this.username,
    this.phone = '',
    this.allocatedCompanies = 0,
    this.ordersTaken = 0,
  });

  factory SupplierExecutive.fromJson(Map<String, dynamic> json) {
    return SupplierExecutive(
      executiveId: json['executive_id'] ?? json['executiveid'] ?? 0,
      name: json['name'] ?? json['executive_name'] ?? '',
      username: json['username'] ?? json['executive_username'] ?? '',
      phone: json['phone'] ?? json['executive_phone'] ?? '',
      allocatedCompanies: json['allocated_companies'] ?? 0,
      ordersTaken: json['orders_taken'] ?? 0,
    );
  }
}
