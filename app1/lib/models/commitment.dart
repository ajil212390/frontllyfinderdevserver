class BillCommitment {
  final int id;
  final String billNo;
  final int? billId;
  final int? companyId;
  final int? supplierId;
  final String previousDueDate;
  final String newDueDate;
  final int extensionDays;
  final String narration;
  final String createdAt;
  final int? coinsBalance;
  final int? coinsDeducted;

  const BillCommitment({
    required this.id,
    required this.billNo,
    this.billId,
    this.companyId,
    this.supplierId,
    this.previousDueDate = '',
    required this.newDueDate,
    this.extensionDays = 0,
    this.narration = '',
    required this.createdAt,
    this.coinsBalance,
    this.coinsDeducted,
  });

  factory BillCommitment.fromJson(Map<String, dynamic> json) {
    return BillCommitment(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      billNo: (json['bill_no'] ?? json['billno'] ?? json['supplierbillno'] ?? '').toString(),
      billId: json['bill_id'] is int ? json['bill_id'] : int.tryParse(json['bill_id']?.toString() ?? ''),
      companyId: json['company_id'] is int ? json['company_id'] : int.tryParse(json['company_id']?.toString() ?? ''),
      supplierId: json['supplier_id'] is int ? json['supplier_id'] : int.tryParse(json['supplier_id']?.toString() ?? ''),
      previousDueDate: (json['previous_due_date'] ?? json['old_due_date'] ?? '').toString(),
      newDueDate: (json['new_due_date'] ?? json['due_date'] ?? '').toString(),
      extensionDays: json['extension_days'] is int
          ? json['extension_days']
          : int.tryParse(json['extension_days']?.toString() ?? '0') ?? 0,
      narration: (json['narration'] ?? json['notes'] ?? json['reason'] ?? '').toString(),
      createdAt: (json['created_at'] ?? json['date'] ?? DateTime.now().toIso8601String()).toString(),
      coinsBalance: json['premium_tokens_balance'] is num
          ? (json['premium_tokens_balance'] as num).toInt()
          : (json['coins_balance'] is num ? (json['coins_balance'] as num).toInt() : null),
      coinsDeducted: json['coins_deducted'] is num
          ? (json['coins_deducted'] as num).toInt()
          : (json['premium_tokens_transferred'] is num
              ? (json['premium_tokens_transferred'] as num).toInt()
              : (json['tokens_transferred'] is num ? (json['tokens_transferred'] as num).toInt() : null)),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'bill_no': billNo,
      if (billId != null) 'bill_id': billId,
      if (companyId != null) 'company_id': companyId,
      if (supplierId != null) 'supplier_id': supplierId,
      'previous_due_date': previousDueDate,
      'new_due_date': newDueDate,
      'extension_days': extensionDays,
      'narration': narration,
      'created_at': createdAt,
      if (coinsBalance != null) 'coins_balance': coinsBalance,
      if (coinsDeducted != null) 'coins_deducted': coinsDeducted,
    };
  }
}

enum CommitmentMode {
  company, // Outgoing payables (company to supplier)
  supplier, // Incoming receivables (supplier from company)
}

class CommitmentItem {
  final String billNo;
  final int? billId;
  final String partyName;
  final int? partyId;
  final String? partyPhone;
  final DateTime? invoiceDate;
  final DateTime? originalDueDate;
  final DateTime currentDueDate;
  final double totalAmount;
  final double paidAmount;
  final double balance;
  final String narration;
  final List<BillCommitment> history;
  final Map<String, dynamic> rawBill;

  const CommitmentItem({
    required this.billNo,
    this.billId,
    required this.partyName,
    this.partyId,
    this.partyPhone,
    this.invoiceDate,
    this.originalDueDate,
    required this.currentDueDate,
    required this.totalAmount,
    required this.paidAmount,
    required this.balance,
    this.narration = '',
    this.history = const [],
    this.rawBill = const {},
  });

  bool get isSettled => balance <= 0 || (totalAmount > 0 && paidAmount >= totalAmount);

  bool get isDueToday {
    final now = DateTime.now();
    return currentDueDate.year == now.year &&
        currentDueDate.month == now.month &&
        currentDueDate.day == now.day;
  }

  bool get isOverdue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(currentDueDate.year, currentDueDate.month, currentDueDate.day);
    return due.isBefore(today);
  }

  bool get isUpcoming {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(currentDueDate.year, currentDueDate.month, currentDueDate.day);
    return due.isAfter(today);
  }

  int get daysDifference {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(currentDueDate.year, currentDueDate.month, currentDueDate.day);
    return due.difference(today).inDays;
  }

  bool get hasCommitmentExtension => history.isNotEmpty;
}

