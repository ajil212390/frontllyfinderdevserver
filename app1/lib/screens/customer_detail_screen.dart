import 'package:flutter/material.dart';
import '../services/api_service.dart';

class CustomerDetailScreen extends StatefulWidget {
  final String companyName;
  final int? userId;
  final List<Map<String, dynamic>> customers;
  final List<Map<String, dynamic>> customerBills;
  final List<Map<String, dynamic>> customerNotes;
  final List<Map<String, dynamic>> customerPayments;

  const CustomerDetailScreen({
    super.key,
    required this.companyName,
    this.userId,
    required this.customers,
    this.customerBills = const [],
    this.customerNotes = const [],
    this.customerPayments = const [],
  });

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  String _searchText = '';
  late List<Map<String, dynamic>> _customers;
  late List<Map<String, dynamic>> _customerBills;
  late List<Map<String, dynamic>> _customerNotes;
  late List<Map<String, dynamic>> _customerPayments;

  @override
  void initState() {
    super.initState();
    _customers = widget.customers;
    _customerBills = widget.customerBills;
    _customerNotes = widget.customerNotes;
    _customerPayments = widget.customerPayments;
  }

  String _formatCurrency(double amount) {
    return amount.toStringAsFixed(2);
  }

  Future<void> _refreshCustomers() async {
    if (widget.userId == null) {
      setState(() {});
      return;
    }
    try {
      final overviewData = await ApiService.fetchCustomerSupplierOverview(widget.userId!);
      if (mounted) {
        setState(() {
          final custData = overviewData['customers'];
          if (custData is Map) {
            _customers = List<Map<String, dynamic>>.from(custData.values);
          } else if (custData is List) {
            _customers = List<Map<String, dynamic>>.from(custData);
          }
          _customerBills = List<Map<String, dynamic>>.from(overviewData['customer_bills'] ?? []);
          _customerNotes = List<Map<String, dynamic>>.from(overviewData['customer_notes'] ?? []);
          _customerPayments = List<Map<String, dynamic>>.from(overviewData['customer_payments'] ?? []);
        });
      }
    } catch (e) {
      // ignore
    }
  }

  List<Map<String, dynamic>> get _filteredCustomers {
    if (_searchText.trim().isEmpty) {
      return _customers;
    }
    final query = _searchText.toLowerCase();
    return _customers.where((customer) {
      final name = (customer['name'] ?? '').toString().toLowerCase();
      final phone = (customer['phone'] ?? '').toString().toLowerCase();
      final email = (customer['email'] ?? '').toString().toLowerCase();
      return name.contains(query) || phone.contains(query) || email.contains(query);
    }).toList();
  }

  List<Map<String, dynamic>> _transactionsForCustomer(Map<String, dynamic> customer) {
    final customerId = customer['id']?.toString();
    final customerName = (customer['name'] ?? '').toString();
    final entries = <Map<String, dynamic>>[];
    // Include both bills and note entries so returns are shown as transactions.
    final bills = [..._customerBills, ..._customerNotes];
    final paymentSources = [..._customerPayments, ...bills];

    for (final entry in bills) {
      final entryCustomerId = entry['customer_id']?.toString() ?? entry['id']?.toString();
      final entryCustomerName = (entry['customer_name'] ?? '').toString();
      final matches = (customerId != null && customerId.isNotEmpty && entryCustomerId != null && entryCustomerId == customerId) ||
          (customerName.isNotEmpty && entryCustomerName == customerName);

      if (!matches) continue;

      final billNo = entry['bill_no'] ?? entry['id']?.toString() ?? '';
      final entryType = (entry['type'] ?? '').toString().toLowerCase();
      final billNoLower = billNo.toString().toLowerCase();
      // If this `bill` entry is actually a receipt/payment, skip creating a separate transaction tile.
      if (entryType.contains('receipt') || entryType.contains('payment') || entryType.contains('payments') || billNoLower.startsWith('rcpt') || billNoLower.contains('rcpt-') || billNoLower.startsWith('pay') || billNoLower.contains('pay-')) {
        continue;
      }

      // find payment/receipt entries by the bill id / bill reference rather than only customer match
      final paymentCandidates = paymentSources.where((b) {
        final bt = (b['type'] ?? '').toString().toLowerCase();
        final bno = (b['bill_no'] ?? b['id']?.toString() ?? '').toString().toLowerCase();
        final isPaymentLike = bt.contains('receipt') || bt.contains('payment') || bt.contains('payments') || bno.startsWith('rcpt') || bno.startsWith('pay') || bno.contains('rcpt-') || bno.contains('pay-');
        if (!isPaymentLike) return false;

        final candidateRefs = [
          b['bill_id'],
          b['customer_bill_id'],
          b['customerbillid'],
          b['reference'],
          b['against'],
          b['bill_no'],
          b['id'],
          b['payment_id'],
          b['payment_no'],
          b['receipt_no'],
          b['receipt_id'],
        ].where((value) => value != null).map((value) => value.toString().trim().toLowerCase()).toList();

        final normalizedBillNo = billNo.toString().trim().toLowerCase();
        final billIdStr = entry['id']?.toString().trim().toLowerCase() ?? '';

        // Match only by direct bill references, not by broad substring overlap.
        if (normalizedBillNo.isNotEmpty && candidateRefs.contains(normalizedBillNo)) {
          return true;
        }
        if (billIdStr.isNotEmpty && candidateRefs.contains(billIdStr)) {
          return true;
        }

        return false;
      }).cast<Map<String, dynamic>>().toList();

      final matchedPayments = paymentCandidates.map((p) => {
            'payment_id': p['bill_no'] ?? p['receipt_no'] ?? p['payment_no'] ?? p['payment_id'] ?? p['rcpt_id'] ?? p['id'] ?? p['id']?.toString() ?? '',
            'date': p['date'] ?? p['receipt_date'] ?? p['payment_date'] ?? p['bill_date'] ?? '',
            'amount': double.tryParse(p['amount']?.toString() ?? p['paid_amount']?.toString() ?? p['paid']?.toString() ?? p['payment_amount']?.toString() ?? p['receipt_amount']?.toString() ?? p['customerbillamount']?.toString() ?? '') ?? 0.0,
            'type': p['type'] ?? p['customerbilltype'] ?? '',
          }).toList();

      final paymentsSum = matchedPayments.fold<double>(0.0, (s, r) => s + ((r['amount'] as num).toDouble()));

      final amountVal = double.tryParse(entry['amount']?.toString() ?? '') ?? 0.0;
      final isReturn = entryType.contains('return') || entryType.contains('credit') || entryType.contains('refund');
      final paidVal = isReturn
          ? 0.0
          : (paymentsSum > 0 ? paymentsSum : (double.tryParse(entry['paid_amount']?.toString() ?? '') ?? 0.0));
      final balanceVal = (amountVal - paidVal);

      entries.add({
        'bill_no': billNo,
        'date': entry['date'] ?? '',
        'amount': amountVal,
        'paid_amount': paidVal,
        'balance': balanceVal,
        'type': entry['type'] ?? '',
        'payments': matchedPayments,
      });
    }

    // Standalone payments are intentionally not added as separate transaction tiles.
    // Payments/receipts should only appear under their matching bill (attached above).

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final customers = _filteredCustomers;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        title: const Text('Customers', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: const Color(0xFF0EA5E9),
        foregroundColor: Colors.white,
        titleSpacing: 0,
        leadingWidth: 44,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshCustomers,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: TextField(
              onChanged: (value) => setState(() => _searchText = value),
              decoration: const InputDecoration(
                hintText: 'Search customer',
                border: InputBorder.none,
                icon: Icon(Icons.search, color: Color(0xFF0EA5E9)),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshCustomers,
              color: const Color(0xFF0EA5E9),
              child: customers.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        const SizedBox(height: 50),
                        Center(
                          child: Text(
                            'No customers found for ${widget.companyName}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: customers.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final customer = customers[index];
                        final customerTransactions = _transactionsForCustomer(customer);
                        final saleTransactions = customerTransactions.where((entry) {
                          final lowerType = (entry['type'] ?? '').toString().toLowerCase();
                          return !(lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund'));
                        }).toList();
                        final billCount = saleTransactions.length;
                        final totalBillsAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
                        final creditNoteTransactions = customerTransactions.where((entry) {
                          final lowerType = (entry['type'] ?? '').toString().toLowerCase();
                          return lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund');
                        }).toList();
                        final creditNotesCount = creditNoteTransactions.length;
                        final totalCreditNotes = creditNoteTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
                        
                        final grossBillAmount = totalBillsAmount - totalCreditNotes;
                        final totalPaidAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['paid_amount'] as num).toDouble());
                        final totalOutstanding = grossBillAmount - totalPaidAmount;
                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Header (gradient)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFF29B6F6), Color(0xFF0EA5E9)],
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                ),
                                borderRadius: BorderRadius.only(
                                  topLeft: Radius.circular(16),
                                  topRight: Radius.circular(16),
                                ),
                              ),
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CustomerLedgerScreen(
                                        customer: customer,
                                        transactions: _transactionsForCustomer(customer),
                                      ),
                                    ),
                                  );
                                },
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        customer['name'] ?? 'Customer',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const Icon(Icons.open_in_new_rounded, color: Colors.white, size: 20),
                                  ],
                                ),
                              ),
                            ),
                            // Body
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if ((customer['gst_number'] ?? '').toString().isNotEmpty) _infoRow('GST No', customer['gst_number'] ?? ''),
                                  if ((customer['phone'] ?? '').toString().isNotEmpty) _infoRow('Phone', customer['phone'] ?? ''),
                                  if ((customer['email'] ?? '').toString().isNotEmpty) _infoRow('Email', customer['email'] ?? ''),
                                  if ((customer['address'] ?? '').toString().isNotEmpty) _infoRow('Address', customer['address'] ?? ''),
                                  const SizedBox(height: 12),
                                  Divider(thickness: 1.4, color: const Color(0xFFCBD5E1)),
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      children: [
                                        _twoColumnRow('Total bills ($billCount)', _formatCurrency(totalBillsAmount)),
                                        const SizedBox(height: 8),
                                        _twoColumnRow('Total credit notes ($creditNotesCount)', _formatCurrency(totalCreditNotes)),
                                        const SizedBox(height: 8),
                                        _twoColumnRow('Gross bill amount', _formatCurrency(grossBillAmount)),
                                        const SizedBox(height: 8),
                                        _twoColumnRow('Paid', _formatCurrency(totalPaidAmount)),
                                        const SizedBox(height: 8),
                                        const Divider(thickness: 1.2, color: Color(0xFFCBD5E1)),
                                        const SizedBox(height: 8),
                                        Builder(
                                          builder: (context) {
                                            final isPositive = totalOutstanding > 0.0001;
                                            final isNegative = totalOutstanding < -0.0001;
                                            final displayColor = isPositive
                                                ? const Color(0xFFDC2626)
                                                : isNegative
                                                    ? const Color(0xFF16A34A)
                                                    : const Color(0xFF0EA5E9);

                                            return _twoColumnRow(
                                              isNegative ? 'Exceeding Amount' : 'Total Outstanding',
                                              '',
                                              valueWidget: Text(
                                                _formatCurrency(isNegative ? totalOutstanding.abs() : totalOutstanding),
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w900,
                                                  fontFamily: 'monospace',
                                                  color: displayColor,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
          ),
        ],
      ),
    );
  }

  

  Widget _twoColumnRow(String left, String right, {TextStyle? valueStyle, Widget? valueWidget}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(
            left,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Color(0xFF374151), fontWeight: FontWeight.w700),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Align(
            alignment: Alignment.centerRight,
            child: valueWidget ?? Text(
              right,
              textAlign: TextAlign.right,
              style: valueStyle ?? const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF111827), fontWeight: FontWeight.w900),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF374151), fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF111827), fontWeight: FontWeight.w500),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerLedgerScreen extends StatefulWidget {
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>> transactions;

  const CustomerLedgerScreen({super.key, required this.customer, required this.transactions});

  @override
  State<CustomerLedgerScreen> createState() => _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends State<CustomerLedgerScreen> {
  String _formatCurrency(double amount) => amount.toStringAsFixed(2);

  String _formatDate(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return '-';
    try {
      final dt = DateTime.tryParse(value.toString().trim());
      if (dt != null) {
        return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year.toString().substring(2)}';
      }
    } catch (_) {}
    return value.toString().trim();
  }

  Future<void> _refreshTransactions() async {
    setState(() {});
    await Future.delayed(const Duration(milliseconds: 300));
  }

  final Map<int, bool> _expanded = {};

  @override
  Widget build(BuildContext context) {
    final transactions = widget.transactions;
    final saleTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      return !(typeText.contains('return') || typeText.contains('credit') || typeText.contains('refund'));
    }).toList();
    final returnTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      return typeText.contains('return') || typeText.contains('credit') || typeText.contains('refund');
    }).toList();

    final totalBillsAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    final totalCreditNotes = returnTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    final grossBillAmount = totalBillsAmount - totalCreditNotes;
    final totalPaidAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['paid_amount'] as num).toDouble());
    final totalOutstanding = grossBillAmount - totalPaidAmount;
    final saleTxnCount = saleTransactions.length;
    final creditNoteTxnCount = returnTransactions.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        title: Text(widget.customer['name'] ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: const Color(0xFF0EA5E9),
        foregroundColor: Colors.white,
        titleSpacing: 0,
        leadingWidth: 44,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshTransactions,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshTransactions,
        color: const Color(0xFF0EA5E9),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 8),
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(12), topRight: Radius.circular(12)),
                  border: Border(
                    top: BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                    left: BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                    right: BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Totals & Calculations', style: TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: Color(0xFFE5E7EB)),
                    const SizedBox(height: 12),
                    _totalRow('Total bills ($saleTxnCount)', _formatCurrency(totalBillsAmount)),
                    const SizedBox(height: 10),
                    _totalRow('Total credit notes ($creditNoteTxnCount)', _formatCurrency(totalCreditNotes)),
                    const SizedBox(height: 10),
                    _totalRow('Gross bill amount', _formatCurrency(grossBillAmount)),
                    const SizedBox(height: 10),
                    _totalRow('Paid', _formatCurrency(totalPaidAmount)),
                    const SizedBox(height: 10),
                    const Divider(height: 1, color: Color(0xFFE5E7EB)),
                    const SizedBox(height: 10),
                    Builder(
                      builder: (context) {
                        final isPositive = totalOutstanding > 0.0001;
                        final isNegative = totalOutstanding < -0.0001;
                        // Customer in Company login: Outstanding = GREEN, Exceeding = RED
                        final displayColor = isPositive
                            ? const Color(0xFF16A34A)
                            : isNegative
                                ? const Color(0xFFDC2626)
                                : const Color(0xFF0EA5E9);
                        return _totalRow(
                          isNegative ? 'Exceeding Amount' : 'Total outstanding',
                          _formatCurrency(isNegative ? totalOutstanding.abs() : totalOutstanding),
                          isBold: true,
                          isHighlight: false,
                          customColor: displayColor,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: transactions.isEmpty
                  ? Column(
                      children: const [
                        SizedBox(height: 80),
                        Center(
                          child: Text('No transaction data found for this customer.', style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF64748B))),
                        ),
                      ],
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Transactions',
                            style: TextStyle(fontFamily: 'monospace', fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                          ),
                          const SizedBox(height: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: transactions.asMap().entries.map((entry) {
                                    final idx = entry.key;
                                    final txn = entry.value;
                                    final typeText = txn['type']?.toString() ?? '-';
                                    final balance = (txn['balance'] as num).toDouble();
                                    final payments = (txn['payments'] as List<dynamic>?) ?? <dynamic>[];
                                    final isExpanded = _expanded[idx] ?? false;

                                    final lowerType = typeText.toLowerCase();
                                    final isReturn = lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund');
                                    Color badgeColor = const Color(0xFFEFF6FF);
                                    Color badgeTextColor = const Color(0xFF1D4ED8);
                                    String badgeLabel = '';

                                    if (isReturn) {
                                      badgeLabel = 'CREDIT NOTE';
                                      badgeColor = const Color(0xFFFEF2F2);
                                      badgeTextColor = const Color(0xFFB91C1C);
                                    } else if (!lowerType.contains('receipt')) {
                                      badgeLabel = 'SALE';
                                    }

                                    return Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 12, offset: const Offset(0, 6))],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              crossAxisAlignment: CrossAxisAlignment.center,
                                              children: [
                                                if (badgeLabel.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                    decoration: BoxDecoration(
                                                      color: badgeColor,
                                                      borderRadius: BorderRadius.circular(10),
                                                    ),
                                                    child: Text(
                                                      badgeLabel,
                                                      style: TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w800, color: badgeTextColor),
                                                    ),
                                                  )
                                                else
                                                  const SizedBox(),
                                                Text(_formatDate(txn['date']), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569))),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              txn['bill_no']?.toString() ?? '-',
                                              style: const TextStyle(fontFamily: 'monospace', fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                                            ),
                                            const SizedBox(height: 12),
                                            // Rows-wise: Amount then Paid (with expand)
                                            Row(children: [
                                              Expanded(child: Text('Amount', style: const TextStyle(fontFamily: 'monospace', color: Color(0xFF475569)))),
                                              Text(_formatCurrency((txn['amount'] as num).toDouble()), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800)),
                                            ]),
                                            const SizedBox(height: 8),
                                            if (!(lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund'))) ...[
                                            GestureDetector(
                                              behavior: HitTestBehavior.translucent,
                                              onTap: () => setState(() => _expanded[idx] = !isExpanded),
                                              child: Row(children: [
                                                Row(children: [
                                                  Text('Paid', style: const TextStyle(fontFamily: 'monospace', color: Color(0xFF475569))),
                                                  Icon(isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18, color: const Color(0xFF475569)),
                                                ]),
                                                const Spacer(),
                                                Text(_formatCurrency((txn['paid_amount'] as num).toDouble()), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800)),
                                              ]),
                                            ),
                                            // Expandable payments
                                            AnimatedCrossFade(
                                              firstChild: const SizedBox.shrink(),
                                              secondChild: ClipRect(
                                                child: Row(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Expanded(
                                                      child: SingleChildScrollView(
                                                        scrollDirection: Axis.horizontal,
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Container(
                                                              height: 36,
                                                              padding: const EdgeInsets.only(left: 12, top: 10, bottom: 10),
                                                              margin: const EdgeInsets.only(bottom: 8),
                                                              decoration: const BoxDecoration(
                                                                color: Color(0xFFF8FAFC),
                                                                borderRadius: BorderRadius.horizontal(left: Radius.circular(12)),
                                                              ),
                                                              child: Row(
                                                                children: const [
                                                                  SizedBox(width: 140, child: Text('Receipt', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black))),
                                                                  SizedBox(width: 120, child: Text('Date', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black))),
                                                                ],
                                                              ),
                                                            ),
                                                            ...payments.map<Widget>((r) {
                                                              return GestureDetector(
                                                                behavior: HitTestBehavior.translucent,
                                                                onTap: () => setState(() => _expanded[idx] = false),
                                                                child: Container(
                                                                  height: 32,
                                                                  padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
                                                                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                                                                  child: Row(
                                                                    children: [
                                                                      SizedBox(
                                                                        width: 140,
                                                                        child: Text(r['payment_id']?.toString() ?? r['rcpt_id']?.toString() ?? '-', style: const TextStyle(fontFamily: 'monospace')),
                                                                      ),
                                                                      SizedBox(
                                                                        width: 120,
                                                                        child: Text(_formatDate(r['date']), style: const TextStyle(fontFamily: 'monospace')),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                ),
                                                              );
                                                            }).toList(),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    Column(
                                                      crossAxisAlignment: CrossAxisAlignment.end,
                                                      children: [
                                                        Container(
                                                          height: 36,
                                                          padding: const EdgeInsets.only(right: 12, top: 10, bottom: 10, left: 16),
                                                          margin: const EdgeInsets.only(bottom: 8),
                                                          decoration: const BoxDecoration(
                                                            color: Color(0xFFF8FAFC),
                                                            borderRadius: BorderRadius.horizontal(right: Radius.circular(12)),
                                                          ),
                                                          alignment: Alignment.centerRight,
                                                          child: const Text('Amount', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black)),
                                                        ),
                                                        ...payments.map<Widget>((r) {
                                                          return GestureDetector(
                                                            behavior: HitTestBehavior.translucent,
                                                            onTap: () => setState(() => _expanded[idx] = false),
                                                            child: Container(
                                                              height: 32,
                                                              padding: const EdgeInsets.only(right: 12, top: 6, bottom: 6, left: 16),
                                                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                                                              alignment: Alignment.centerRight,
                                                              child: Text(
                                                                _formatCurrency((r['amount'] as num).toDouble()),
                                                                style: const TextStyle(fontFamily: 'monospace'),
                                                              ),
                                                            ),
                                                          );
                                                        }).toList(),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              crossFadeState: isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                                              duration: const Duration(milliseconds: 250),
                                              sizeCurve: Curves.easeInOut,
                                              firstCurve: Curves.easeOut,
                                              secondCurve: Curves.easeIn,
                                            ),
                                            ],
                                            const Divider(thickness: 1, color: Color(0xFFE5E7EB)),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund') ? 'Credit Note' : 'Outstanding',
                                                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569), fontWeight: FontWeight.w700),
                                                ),
                                                Text(
                                                  _formatCurrency(lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund') ? (txn['amount'] as num).toDouble() : balance),
                                                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0EA5E9)),
                                                ),
                                              ],
                                            ),
                                            if ((txn['narration']?.toString() ?? '').isNotEmpty) ...[
                                              const SizedBox(height: 12),
                                              Text(txn['narration'].toString(), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF374151))),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, String value, {bool isBold = false, bool isHighlight = false, Color? customColor}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
              color: isHighlight ? const Color(0xFF0EA5E9) : const Color(0xFF374151),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: customColor ?? (isHighlight ? const Color(0xFF0EA5E9) : const Color(0xFF111827)),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
