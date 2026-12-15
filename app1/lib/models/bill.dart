class CustomerBill {
  final int id;
  final int? customerId;
  final String customerName;
  final String billNo;
  final String date;
  final String dueDate;
  final double amount;
  final double paidAmount;
  final double balance;
  final String narration;
  final String type;

  const CustomerBill({
    required this.id,
    this.customerId,
    this.customerName = '',
    this.billNo = '',
    this.date = '',
    this.dueDate = '',
    this.amount = 0,
    this.paidAmount = 0,
    this.balance = 0,
    this.narration = '',
    this.type = '',
  });

  factory CustomerBill.fromJson(Map<String, dynamic> json) {
    return CustomerBill(
      id: json['id'] ?? json['customerbillid'] ?? 0,
      customerId: json['customer_id'],
      customerName: json['customer_name'] ?? json['customername'] ?? '',
      billNo: json['bill_no'] ?? json['customerbillno'] ?? '',
      date: json['date'] ?? json['customerbilldate'] ?? '',
      dueDate: json['due_date'] ?? json['customerbillduedate'] ?? '',
      amount: _toDouble(json['amount'] ?? json['customerbillamount']),
      paidAmount: _toDouble(json['paid_amount'] ?? json['paidamount']),
      balance: _toDouble(json['balance']),
      narration: json['narration'] ?? '',
      type: json['type'] ?? json['customerbilltype'] ?? '',
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0.0;
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

class SupplierBill {
  final int id;
  final int? supplierId;
  final String supplierName;
  final String billNo;
  final String date;
  final String dueDate;
  final double amount;
  final double paidAmount;
  final double balance;
  final String narration;
  final String type;
  final int? companyId;
  final String companyName;

  const SupplierBill({
    required this.id,
    this.supplierId,
    this.supplierName = '',
    this.billNo = '',
    this.date = '',
    this.dueDate = '',
    this.amount = 0,
    this.paidAmount = 0,
    this.balance = 0,
    this.narration = '',
    this.type = '',
    this.companyId,
    this.companyName = '',
  });

  factory SupplierBill.fromJson(Map<String, dynamic> json) {
    return SupplierBill(
      id: json['id'] ?? json['supplierbillid'] ?? 0,
      supplierId: json['supplier_id'],
      supplierName: json['supplier_name'] ?? json['suppliername'] ?? '',
      billNo: json['bill_no'] ?? json['supplierbillno'] ?? '',
      date: json['date'] ?? json['supplierbilldate'] ?? '',
      dueDate: json['due_date'] ?? json['supplierbillduedate'] ?? '',
      amount: _toDouble(json['amount'] ?? json['supplierbillamount']),
      paidAmount: _toDouble(json['paid_amount'] ?? json['paidamount']),
      balance: _toDouble(json['balance']),
      narration: json['narration'] ?? '',
      type: json['type'] ?? json['supplierbilltype'] ?? '',
      companyId: json['company_id'],
      companyName: json['company_name'] ?? '',
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0.0;
    return double.tryParse(v.toString()) ?? 0.0;
  }
}
