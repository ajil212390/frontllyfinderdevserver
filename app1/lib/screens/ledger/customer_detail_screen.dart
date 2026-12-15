import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import 'package:flutter/services.dart';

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
  String _sortOption = 'Name (A-Z)';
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
          final custData = overviewData['customer_list'] ?? overviewData['customers'];
          if (custData is List) {
            _customers = List<Map<String, dynamic>>.from(custData);
          } else if (custData is Map) {
            _customers = List<Map<String, dynamic>>.from(custData.values);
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

  double _getCustomerOutstanding(Map<String, dynamic> customer) {
    final customerTransactions = _transactionsForCustomer(customer);
    final saleTransactions = customerTransactions.where((entry) {
      final lowerType = (entry['type'] ?? '').toString().toLowerCase();
      return !(lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund'));
    }).toList();
    final totalBillsAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    
    final creditNoteTransactions = customerTransactions.where((entry) {
      final lowerType = (entry['type'] ?? '').toString().toLowerCase();
      return lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund');
    }).toList();
    final totalCreditNotes = creditNoteTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    
    final grossBillAmount = totalBillsAmount - totalCreditNotes;
    final totalPaidAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['paid_amount'] as num).toDouble());
    return grossBillAmount - totalPaidAmount;
  }

  List<Map<String, dynamic>> get _filteredCustomers {
    var list = _customers;
    if (_searchText.trim().isNotEmpty) {
      final query = _searchText.toLowerCase();
      list = list.where((customer) {
        final name = (customer['name'] ?? '').toString().toLowerCase();
        final phone = (customer['phone'] ?? '').toString().toLowerCase();
        final email = (customer['email'] ?? '').toString().toLowerCase();
        return name.contains(query) || phone.contains(query) || email.contains(query);
      }).toList();
    } else {
      list = List.from(list);
    }
    
    list.sort((a, b) {
      final nameA = (a['name'] ?? '').toString().toLowerCase();
      final nameB = (b['name'] ?? '').toString().toLowerCase();
      
      if (_sortOption == 'Highest Balance' || _sortOption == 'Lowest Balance') {
        final balA = _getCustomerOutstanding(a);
        final balB = _getCustomerOutstanding(b);
        if (_sortOption == 'Highest Balance') return balB.compareTo(balA);
        return balA.compareTo(balB);
      }
      
      if (_sortOption == 'Name (Z-A)') return nameB.compareTo(nameA);
      return nameA.compareTo(nameB);
    });
    
    return list;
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

        // Match by direct bill references or receipt pattern
        if (normalizedBillNo.isNotEmpty && candidateRefs.contains(normalizedBillNo)) {
          return true;
        }
        if (billIdStr.isNotEmpty && candidateRefs.contains(billIdStr)) {
          return true;
        }

        final normNo = normalizedBillNo.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        final normPno = bno.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        final normPnoNoR = normPno.replaceAll('r', '');
        if (normNo.isNotEmpty && (normPno.contains(normNo) || normPnoNoR.contains(normNo))) {
          return true;
        }

        return false;
      }).cast<Map<String, dynamic>>().toList();

      List<Map<String, dynamic>> matchedPayments = [];
      if (entry['payments'] is List && (entry['payments'] as List).isNotEmpty) {
        matchedPayments = (entry['payments'] as List).map((p) {
          final pMap = Map<String, dynamic>.from(p as Map);
          return {
            'payment_id': pMap['payment_id'] ?? pMap['bill_no'] ?? pMap['id']?.toString() ?? '',
            'date': pMap['date'] ?? '',
            'amount': double.tryParse(pMap['amount']?.toString() ?? '') ?? 0.0,
            'type': pMap['type'] ?? '',
            'narration': pMap['narration'] ?? '',
          };
        }).toList();
      } else {
        matchedPayments = paymentCandidates.map((p) => {
              'payment_id': p['bill_no'] ?? p['receipt_no'] ?? p['payment_no'] ?? p['payment_id'] ?? p['rcpt_id'] ?? p['id'] ?? p['id']?.toString() ?? '',
              'date': p['date'] ?? p['receipt_date'] ?? p['payment_date'] ?? p['bill_date'] ?? '',
              'amount': double.tryParse(p['amount']?.toString() ?? p['paid_amount']?.toString() ?? p['paid']?.toString() ?? p['payment_amount']?.toString() ?? p['receipt_amount']?.toString() ?? p['customerbillamount']?.toString() ?? '') ?? 0.0,
              'type': p['type'] ?? p['customerbilltype'] ?? '',
              'narration': p['narration'] ?? p['description'] ?? p['notes'] ?? p['remarks'] ?? '',
            }).toList();
      }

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
        'narration': entry['narration'] ?? entry['description'] ?? entry['notes'] ?? entry['remarks'] ?? '',
        'payments': matchedPayments,
      });
    }

    // Standalone payments are intentionally not added as separate transaction tiles.
    // Payments/receipts should only appear under their matching bill (attached above).

    return entries;
  }

  PopupMenuItem<String> _buildSortMenuItem(String text, IconData icon, bool isSelected) {
    return PopupMenuItem<String>(
      value: text,
      child: Row(
        children: [
          Icon(icon, size: 20, color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFF64748B)),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFF333333),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customers = _filteredCustomers;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          body: SafeArea(
        child: Column(
          children: [
            // Custom Stacked Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const AppBackButton(),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Customers',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1E293B),
                                letterSpacing: -0.6,
                                height: 1.1,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Manage customers and track balances',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Search & Sort Tabs
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
                    ),
                    child: TextField(
                      onChanged: (value) => setState(() => _searchText = value),
                      decoration: const InputDecoration(
                        hintText: 'Search customer...',
                        hintStyle: TextStyle(fontSize: 14, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                        border: InputBorder.none,
                        icon: Icon(Icons.search, color: Color(0xFF0EA5E9)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
                  ),
                  child: PopupMenuButton<String>(
                    icon: const Icon(Icons.tune_rounded, color: Color(0xFF0EA5E9)),
                    tooltip: 'Sort Options',
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    color: Colors.white,
                    elevation: 8,
                    offset: const Offset(0, 48),
                    onSelected: (val) => setState(() => _sortOption = val),
                    itemBuilder: (context) => [
                      _buildSortMenuItem('Name (A-Z)', Icons.sort_by_alpha_rounded, _sortOption == 'Name (A-Z)'),
                      _buildSortMenuItem('Name (Z-A)', Icons.sort_by_alpha_rounded, _sortOption == 'Name (Z-A)'),
                      const PopupMenuDivider(height: 1),
                      _buildSortMenuItem('Highest Balance', Icons.arrow_upward_rounded, _sortOption == 'Highest Balance'),
                      _buildSortMenuItem('Lowest Balance', Icons.arrow_downward_rounded, _sortOption == 'Lowest Balance'),
                    ],
                  ),
                ),
              ],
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
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Header (Pill Style)
                            GestureDetector(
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
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    // Left Title Pill
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFE0F2FE),
                                                borderRadius: BorderRadius.circular(100),
                                                border: Border.all(color: const Color(0xFF0284C7), width: 0.5),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.person_rounded, color: Color(0xFF0284C7), size: 16),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: Text(
                                                      customer['name'] ?? 'Customer',
                                                      style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight: FontWeight.w900,
                                                        color: Color(0xFF0284C7),
                                                        letterSpacing: 0.3,
                                                      ),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Right Action Icon
                                    const Padding(
                                      padding: EdgeInsets.only(left: 8.0, right: 4.0),
                                      child: Icon(
                                        Icons.open_in_new_rounded,
                                        color: Color(0xFF0284C7),
                                        size: 22,
                                      ),
                                    ),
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
                                            // Customer in Company login: Outstanding = GREEN, Exceeding = RED
                                            final displayColor = isPositive
                                                ? const Color(0xFF16A34A)
                                                : isNegative
                                                    ? const Color(0xFFDC2626)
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
      ),
    ),
  ),
);
}

  

  Widget _twoColumnRow(String left, String right, {TextStyle? valueStyle, Widget? valueWidget}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            left,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Color(0xFF374151), fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: valueWidget ?? Text(
            right,
            textAlign: TextAlign.right,
            style: valueStyle ?? const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF111827), fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value, {bool isPhone = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Color(0xFF374151), fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF111827), fontWeight: FontWeight.w500),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isPhone && value.trim().isNotEmpty) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                HapticFeedback.selectionClick();
                final cleanPhone = value.replaceAll(RegExp(r'[^0-9+]'), '');
                final url = Uri.parse('tel:$cleanPhone');
                if (await canLaunchUrl(url)) {
                  await launchUrl(url);
                }
              },
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFBAE6FD), width: 1),
                ),
                child: const Icon(
                  Icons.call_rounded,
                  size: 15,
                  color: Color(0xFF0284C7),
                ),
              ),
            ),
          ],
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
  String _searchText = '';
  String _sortOption = 'Date (Newest)';
  final ScrollController _scrollController = ScrollController();
  bool _showOutstandingInHeader = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      final shouldShow = _scrollController.hasClients && _scrollController.offset > 120;
      if (shouldShow != _showOutstandingInHeader) {
        setState(() {
          _showOutstandingInHeader = shouldShow;
        });
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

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

  PopupMenuItem<String> _buildSortMenuItem(String text, IconData icon, bool isSelected) {
    return PopupMenuItem<String>(
      value: text,
      child: Row(
        children: [
          Icon(icon, size: 20, color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFF64748B)),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFF333333),
            ),
          ),
        ],
      ),
    );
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

    var filteredTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      final isReturn = typeText.contains('debit') || typeText.contains('return') || typeText.contains('credit') || typeText.contains('refund');
      if (_sortOption == 'Sale Only' && isReturn) return false;
      if (_sortOption == 'Credit Note Only' && !isReturn) return false;

      if (_searchText.trim().isEmpty) return true;
      final q = _searchText.toLowerCase();
      final billNo = (entry['bill_no'] ?? '').toString().toLowerCase();
      final narration = (entry['narration'] ?? entry['description'] ?? entry['notes'] ?? '').toString().toLowerCase();
      return billNo.contains(q) || narration.contains(q);
    }).toList();

    filteredTransactions.sort((a, b) {
      final dtA = DateTime.tryParse((a['date'] ?? '').toString()) ?? DateTime(2000);
      final dtB = DateTime.tryParse((b['date'] ?? '').toString()) ?? DateTime(2000);
      final amtA = double.tryParse(a['amount']?.toString() ?? '') ?? 0.0;
      final amtB = double.tryParse(b['amount']?.toString() ?? '') ?? 0.0;
      final balA = double.tryParse(a['balance']?.toString() ?? '') ?? (amtA - (double.tryParse(a['paid_amount']?.toString() ?? '') ?? 0.0));
      final balB = double.tryParse(b['balance']?.toString() ?? '') ?? (amtB - (double.tryParse(b['paid_amount']?.toString() ?? '') ?? 0.0));
      final idA = int.tryParse((a['id'] ?? a['bill_id'] ?? a['customerbillid'] ?? '').toString()) ?? 0;
      final idB = int.tryParse((b['id'] ?? b['bill_id'] ?? b['customerbillid'] ?? '').toString()) ?? 0;
      final noA = (a['bill_no'] ?? a['billno'] ?? a['customerbillno'] ?? '').toString();
      final noB = (b['bill_no'] ?? b['billno'] ?? b['customerbillno'] ?? '').toString();

      switch (_sortOption) {
        case 'Date (Newest)':
        case 'Sale Only':
        case 'Credit Note Only':
          final dateCmp = dtB.compareTo(dtA);
          if (dateCmp != 0) return dateCmp;
          final idCmp = idB.compareTo(idA);
          if (idCmp != 0) return idCmp;
          return noB.compareTo(noA);
        case 'Date (Oldest)':
          final dateCmp = dtA.compareTo(dtB);
          if (dateCmp != 0) return dateCmp;
          final idCmp = idA.compareTo(idB);
          if (idCmp != 0) return idCmp;
          return noA.compareTo(noB);
        case 'Highest Amount':
          final amtCmp = amtB.compareTo(amtA);
          if (amtCmp != 0) return amtCmp;
          final dateCmp = dtB.compareTo(dtA);
          if (dateCmp != 0) return dateCmp;
          return idB.compareTo(idA);
        case 'Highest Balance':
          final balCmp = balB.compareTo(balA);
          if (balCmp != 0) return balCmp;
          final dateCmp = dtB.compareTo(dtA);
          if (dateCmp != 0) return dateCmp;
          return idB.compareTo(idA);
        default:
          final dateCmp = dtB.compareTo(dtA);
          if (dateCmp != 0) return dateCmp;
          return idB.compareTo(idA);
      }
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          body: SafeArea(
        child: Column(
          children: [
            // Custom Stacked Header
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                border: Border(
                  bottom: BorderSide(
                    color: _showOutstandingInHeader ? const Color(0xFFE2E8F0) : Colors.transparent,
                    width: 1.2,
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const AppBackButton(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: Stack(
                        alignment: Alignment.centerRight,
                        children: [
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                padding: EdgeInsets.only(right: _showOutstandingInHeader ? 125 : 0),
                                child: Text(
                                  widget.customer['name'] ?? 'Customer',
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF1E293B),
                                    letterSpacing: -0.8,
                                    height: 1.1,
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                          // Animated Outstanding Badge in Header with JUMP effect!
                          AnimatedOpacity(
                            opacity: _showOutstandingInHeader ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            child: AnimatedSlide(
                              offset: _showOutstandingInHeader ? Offset.zero : const Offset(0.2, 0.4),
                              duration: const Duration(milliseconds: 320),
                              curve: Curves.easeOutBack,
                              child: AnimatedScale(
                                scale: _showOutstandingInHeader ? 1.0 : 0.7,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutBack,
                                child: IgnorePointer(
                                  ignoring: !_showOutstandingInHeader,
                                  child: Container(
                                    constraints: const BoxConstraints(minWidth: 95, maxWidth: 175),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFFBAE6FD),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.08),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'OUTSTANDING',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF0284C7),
                                            letterSpacing: 0.8,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerRight,
                                          child: Text(
                                            _formatCurrency(totalOutstanding),
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 14,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFF0284C7),
                                            ),
                                            maxLines: 1,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshTransactions,
              color: const Color(0xFF0EA5E9),
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 1. Totals & Calculations Card (scrolls upward)
                  SliverToBoxAdapter(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 16),
                      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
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

                  // 2. Search & Filter Bar (sticky / fixed to top when scrolled)
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _StickyHeaderDelegate(
                      minExtentHeight: 70,
                      maxExtentHeight: 70,
                      child: Container(
                        color: const Color(0xFFF3F4F6),
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
                                ),
                                child: TextField(
                                  onChanged: (value) => setState(() => _searchText = value),
                                  decoration: const InputDecoration(
                                    hintText: 'Search bill #...',
                                    hintStyle: TextStyle(fontFamily: 'monospace', fontSize: 13),
                                    border: InputBorder.none,
                                    icon: Icon(Icons.search, color: Color(0xFF0EA5E9)),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
                              ),
                              child: PopupMenuButton<String>(
                                icon: const Icon(Icons.tune_rounded, color: Color(0xFF0EA5E9)),
                                tooltip: 'Sort Options',
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                color: Colors.white,
                                elevation: 8,
                                offset: const Offset(0, 48),
                                onSelected: (val) => setState(() => _sortOption = val),
                                itemBuilder: (context) => [
                                  _buildSortMenuItem('Date (Newest)', Icons.calendar_today_rounded, _sortOption == 'Date (Newest)'),
                                  _buildSortMenuItem('Date (Oldest)', Icons.calendar_today_rounded, _sortOption == 'Date (Oldest)'),
                                  const PopupMenuDivider(height: 1),
                                  _buildSortMenuItem('Highest Amount', Icons.currency_rupee_rounded, _sortOption == 'Highest Amount'),
                                  _buildSortMenuItem('Highest Balance', Icons.trending_up_rounded, _sortOption == 'Highest Balance'),
                                  const PopupMenuDivider(height: 1),
                                  _buildSortMenuItem('Sale Only', Icons.filter_alt_rounded, _sortOption == 'Sale Only'),
                                  _buildSortMenuItem('Credit Note Only', Icons.filter_alt_rounded, _sortOption == 'Credit Note Only'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 3. Transactions List
                  SliverToBoxAdapter(
                    child: filteredTransactions.isEmpty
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
                            style: TextStyle(fontFamily: 'monospace', fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                          ),
                          const SizedBox(height: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: filteredTransactions.asMap().entries.map((entry) {
                                    final index = entry.key;
                                    final txn = entry.value;
                                    final typeText = txn['type']?.toString() ?? '-';
                                    final amt = (txn['amount'] as num).toDouble();
                                    final paid = (txn['paid_amount'] as num?)?.toDouble() ?? 0.0;
                                    final balance = amt - paid;
                                    final payments = (txn['payments'] as List<dynamic>?) ?? <dynamic>[];
                                    final isExpanded = _expanded[index] ?? false;

                                    String badgeLabel = '';
                                   Color badgeColor = const Color(0xFFE0F7FF);       // light, visible blue background
                                    Color badgeTextColor = const Color(0xFF0277BD);   // dark blue text
                                    final lowerType = typeText.toLowerCase();
                                    if (lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund')) {
                                      badgeLabel = 'CREDIT NOTES';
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
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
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
                                                      border: Border.all(color: badgeTextColor, width: 1),
                                                      borderRadius: BorderRadius.circular(10),
                                                    ),
                                                    child: Text(
                                                      badgeLabel,
                                                      style: TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w900, color: badgeTextColor),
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
                                              onTap: () => setState(() => _expanded[index] = !isExpanded),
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
                                              secondChild: Container(
                                                margin: const EdgeInsets.only(top: 12, bottom: 8),
                                                decoration: BoxDecoration(
                                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: ClipRRect(
                                                  borderRadius: BorderRadius.circular(11),
                                                  child: Row(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Expanded(
                                                        child: SingleChildScrollView(
                                                          scrollDirection: Axis.horizontal,
                                                          child: Table(
                                                            defaultColumnWidth: const IntrinsicColumnWidth(),
                                                            columnWidths: const {
                                                              0: FixedColumnWidth(140),
                                                              1: FixedColumnWidth(100),
                                                              2: IntrinsicColumnWidth(),
                                                            },
                                                            children: [
                                                              TableRow(
                                                                decoration: const BoxDecoration(
                                                                  color: Color(0xFFF8FAFC),
                                                                  border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                                                                ),
                                                                children: [
                                                                  Container(height: 36, padding: const EdgeInsets.only(left: 12), alignment: Alignment.centerLeft, child: const Text('Receipt', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black))),
                                                                  Container(height: 36, alignment: Alignment.centerLeft, child: const Text('Date', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black))),
                                                                  Container(height: 36, padding: const EdgeInsets.only(right: 12), alignment: Alignment.centerLeft, child: const Text('Narration', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black))),
                                                                ],
                                                              ),
                                                              ...payments.map<TableRow>((r) {
                                                                return TableRow(
                                                                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                                                                  children: [
                                                                    GestureDetector(
                                                                      behavior: HitTestBehavior.translucent,
                                                                      onTap: () => setState(() => _expanded[index] = false),
                                                                      child: Container(height: 36, padding: const EdgeInsets.only(left: 12), alignment: Alignment.centerLeft, child: Text(r['payment_id']?.toString() ?? r['rcpt_id']?.toString() ?? '-', style: const TextStyle(fontFamily: 'monospace'))),
                                                                    ),
                                                                    GestureDetector(
                                                                      behavior: HitTestBehavior.translucent,
                                                                      onTap: () => setState(() => _expanded[index] = false),
                                                                      child: Container(height: 36, alignment: Alignment.centerLeft, child: Text(_formatDate(r['date']), style: const TextStyle(fontFamily: 'monospace'))),
                                                                    ),
                                                                    GestureDetector(
                                                                      behavior: HitTestBehavior.translucent,
                                                                      onTap: () => setState(() => _expanded[index] = false),
                                                                      child: Container(height: 36, padding: const EdgeInsets.only(right: 12), alignment: Alignment.centerLeft, child: Text(r['narration']?.toString() ?? '-', style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
                                                                    ),
                                                                  ],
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
                                                          padding: const EdgeInsets.only(right: 12, left: 16),
                                                          decoration: const BoxDecoration(
                                                            color: Color(0xFFF8FAFC),
                                                            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                                                          ),
                                                          alignment: Alignment.centerRight,
                                                          child: const Text('Amount', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black)),
                                                        ),
                                                        ...payments.map<Widget>((r) {
                                                          return GestureDetector(
                                                            behavior: HitTestBehavior.translucent,
                                                            onTap: () => setState(() => _expanded[index] = false),
                                                            child: Container(
                                                              height: 36,
                                                              padding: const EdgeInsets.only(right: 12, left: 16),
                                                              alignment: Alignment.centerRight,
                                                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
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
    ),
  ],
),
),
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
              color: const Color(0xFF374151),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: customColor ?? (isHighlight ? const Color(0xFF0EA5E9) : const Color(0xFF111827)),
            ),
          ),
        ),
      ],
    );
  }
}

class _StickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double minExtentHeight;
  final double maxExtentHeight;
  final Widget child;

  _StickyHeaderDelegate({
    required this.minExtentHeight,
    required this.maxExtentHeight,
    required this.child,
  });

  @override
  double get minExtent => minExtentHeight;
  @override
  double get maxExtent => maxExtentHeight;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return SizedBox.expand(child: child);
  }

  @override
  bool shouldRebuild(_StickyHeaderDelegate oldDelegate) {
    return oldDelegate.minExtentHeight != minExtentHeight ||
        oldDelegate.maxExtentHeight != maxExtentHeight ||
        oldDelegate.child != child;
  }
}