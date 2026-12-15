class Supplier {
  final int id;
  final String name;
  final String phone;
  final String email;
  final String address;
  final String gstNumber;
  final String panNo;
  final String state;
  final String pincode;
  final double openingBalance;
  final double currentBalance;
  final bool isConnected;
  final int billsCount;
  final double billsAmount;
  final int debitNotesCount;
  final double debitNotesAmount;
  final double paidAmount;
  final double balanceAmount;

  const Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.address = '',
    this.gstNumber = '',
    this.panNo = '',
    this.state = '',
    this.pincode = '',
    this.openingBalance = 0,
    this.currentBalance = 0,
    this.isConnected = false,
    this.billsCount = 0,
    this.billsAmount = 0,
    this.debitNotesCount = 0,
    this.debitNotesAmount = 0,
    this.paidAmount = 0,
    this.balanceAmount = 0,
  });

  factory Supplier.fromJson(Map<String, dynamic> json) {
    return Supplier(
      id: json['id'] ?? json['supplierid'] ?? 0,
      name: json['name'] ?? json['suppliername'] ?? '',
      phone: json['phone'] ?? json['supplierphonenumber'] ?? '',
      email: json['email'] ?? json['supplieremail'] ?? '',
      address: json['address'] ?? json['supplieraddress'] ?? '',
      gstNumber: json['gst_number'] ?? json['suppliergst'] ?? '',
      panNo: json['pan_no'] ?? json['supplierpanno'] ?? '',
      state: json['state'] ?? json['supplierstate'] ?? '',
      pincode: json['pincode'] ?? json['supplierpincode'] ?? '',
      openingBalance: _toDouble(json['opening_bal'] ?? json['supplieropeningbal']),
      currentBalance: _toDouble(json['current_bal'] ?? json['suppliercurrentbal']),
      isConnected: (json['isconnected'] == 1 || json['isconnected'] == true),
      billsCount: json['bills_count'] ?? 0,
      billsAmount: _toDouble(json['bills_amount']),
      debitNotesCount: json['debit_notes_count'] ?? 0,
      debitNotesAmount: _toDouble(json['debit_notes_amount']),
      paidAmount: _toDouble(json['paid_amount']),
      balanceAmount: _toDouble(json['balance_amount']),
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0.0;
    return double.tryParse(v.toString()) ?? 0.0;
  }
}
