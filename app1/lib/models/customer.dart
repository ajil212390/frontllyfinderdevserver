class Customer {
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
  final int billsCount;
  final double billsAmount;
  final int creditNotesCount;
  final double creditNotesAmount;
  final double paidAmount;
  final double balanceAmount;

  const Customer({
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
    this.billsCount = 0,
    this.billsAmount = 0,
    this.creditNotesCount = 0,
    this.creditNotesAmount = 0,
    this.paidAmount = 0,
    this.balanceAmount = 0,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'] ?? json['customerid'] ?? 0,
      name: json['name'] ?? json['customername'] ?? '',
      phone: json['phone'] ?? json['customerphonenumber'] ?? '',
      email: json['email'] ?? json['customeremail'] ?? '',
      address: json['address'] ?? json['customeraddress'] ?? '',
      gstNumber: json['gst_number'] ?? json['customergst'] ?? '',
      panNo: json['pan_no'] ?? json['customerpanno'] ?? '',
      state: json['state'] ?? json['customerstate'] ?? '',
      pincode: json['pincode'] ?? json['customerpincode'] ?? '',
      openingBalance: _toDouble(json['opening_bal'] ?? json['customeropeningbal']),
      currentBalance: _toDouble(json['current_bal'] ?? json['customercurrentbal']),
      billsCount: json['bills_count'] ?? 0,
      billsAmount: _toDouble(json['bills_amount']),
      creditNotesCount: json['credit_notes_count'] ?? 0,
      creditNotesAmount: _toDouble(json['credit_notes_amount']),
      paidAmount: _toDouble(json['paid_amount']),
      balanceAmount: _toDouble(json['balance_amount']),
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0.0;
    return double.tryParse(v.toString()) ?? 0.0;
  }
}
