import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../ledger/customer_detail_screen.dart';
import 'company_glass_theme.dart';

enum _ReceivableSort { highestBalance, lowestBalance, nameAz, nameZa }

enum _CustInvoiceSort { dueSoonest, dateNewest, amountHigh, amountLow }

DateTime? _tryParseCustomerDate(dynamic raw) => parseFlexDate(raw);

bool _isCustomerReturnOrCredit(String lowerType) =>
    lowerType.contains('return') ||
    lowerType.contains('credit') ||
    lowerType.contains('refund');

bool _isCustomerPaymentEntry(String lowerType, String lowerBillNo) =>
    lowerType.contains('receipt') ||
    lowerType.contains('payment') ||
    lowerType.contains('payments') ||
    lowerBillNo.startsWith('rcpt') ||
    lowerBillNo.contains('rcpt-') ||
    lowerBillNo.startsWith('pay') ||
    lowerBillNo.contains('pay-');

List<Map<String, dynamic>> buildCustomerTransactions({
  required Map<String, dynamic> customer,
  required List<Map<String, dynamic>> customerBills,
  required List<Map<String, dynamic>> customerNotes,
  required List<Map<String, dynamic>> customerPayments,
}) {
  final customerId = customer['id']?.toString();
  final customerName = (customer['name'] ?? '').toString();
  final entries = <Map<String, dynamic>>[];
  final bills = [...customerBills, ...customerNotes];
  final paymentSources = [...customerPayments, ...bills];

  for (final entry in bills) {
    final entryCustomerId =
        entry['customer_id']?.toString() ?? entry['id']?.toString();
    final entryCustomerName = (entry['customer_name'] ?? '').toString();
    final matches = (customerId != null &&
            customerId.isNotEmpty &&
            entryCustomerId != null &&
            entryCustomerId == customerId) ||
        (customerName.isNotEmpty && entryCustomerName == customerName);

    if (!matches) continue;

    final billNo = (entry['bill_no'] ?? entry['id']?.toString() ?? '').toString();
    final entryType = (entry['type'] ?? '').toString().toLowerCase();
    final billNoLower = billNo.toLowerCase();

    if (_isCustomerPaymentEntry(entryType, billNoLower)) {
      continue;
    }

    final paymentCandidates = paymentSources.where((b) {
      final bt = (b['type'] ?? '').toString().toLowerCase();
      final bno = (b['bill_no'] ?? b['id']?.toString() ?? '')
          .toString()
          .toLowerCase();
      if (!_isCustomerPaymentEntry(bt, bno)) return false;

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
      ]
          .where((value) => value != null)
          .map((value) => value.toString().trim().toLowerCase())
          .toList();

      final normalizedBillNo = billNo.trim().toLowerCase();
      final billIdStr = entry['id']?.toString().trim().toLowerCase() ?? '';

      if (normalizedBillNo.isNotEmpty &&
          candidateRefs.contains(normalizedBillNo)) {
        return true;
      }
      if (billIdStr.isNotEmpty && candidateRefs.contains(billIdStr)) {
        return true;
      }

      final normNo = normalizedBillNo.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final normBno = bno.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final normBnoNoR = normBno.replaceAll('r', '');
      if (normNo.isNotEmpty &&
          (normBno.contains(normNo) || normBnoNoR.contains(normNo))) {
        return true;
      }
      return false;
    }).map((e) => Map<String, dynamic>.from(e)).toList();

    List<Map<String, dynamic>> matchedPayments = [];
    if (entry['payments'] is List && (entry['payments'] as List).isNotEmpty) {
      matchedPayments = (entry['payments'] as List).map((p) {
        final pMap = Map<String, dynamic>.from(p as Map);
        return {
          'payment_id':
              pMap['payment_id'] ?? pMap['bill_no'] ?? pMap['id']?.toString() ?? '',
          'date': pMap['date'] ?? '',
          'amount': double.tryParse(pMap['amount']?.toString() ?? '') ?? 0.0,
          'type': pMap['type'] ?? pMap['payment_mode'] ?? 'Receipt',
          'narration': pMap['narration'] ?? '',
        };
      }).toList();
    } else {
      matchedPayments = paymentCandidates
          .map((p) => {
                'payment_id': p['bill_no'] ??
                    p['payment_no'] ??
                    p['payment_id'] ??
                    p['receipt_no'] ??
                    p['rcpt_id'] ??
                    p['id']?.toString() ??
                    '',
                'date': p['date'] ??
                    p['payment_date'] ??
                    p['receipt_date'] ??
                    p['bill_date'] ??
                    '',
                'amount': double.tryParse(p['amount']?.toString() ??
                        p['paid_amount']?.toString() ??
                        p['paid']?.toString() ??
                        p['payment_amount']?.toString() ??
                        p['receipt_amount']?.toString() ??
                        p['customerbillamount']?.toString() ??
                        '') ??
                    0.0,
                'type': p['type'] ??
                    p['payment_mode'] ??
                    p['customerbilltype'] ??
                    'Receipt',
                'narration': p['narration'] ??
                    p['description'] ??
                    p['notes'] ??
                    p['remarks'] ??
                    '',
              })
          .toList();
    }

    final paymentsSum = matchedPayments.fold<double>(
        0.0, (sum, item) => sum + ((item['amount'] as num).toDouble()));
    final amountVal =
        double.tryParse(entry['amount']?.toString() ?? '') ?? 0.0;
    final isReturn = _isCustomerReturnOrCredit(entryType);
    final paidVal = isReturn
        ? 0.0
        : (paymentsSum > 0
            ? paymentsSum
            : (double.tryParse(entry['paid_amount']?.toString() ?? '') ?? 0.0));
    final balanceVal = amountVal - paidVal;

    entries.add({
      'id': entry['id'] ?? entry['customerbillid'],
      'bill_no': billNo,
      'date': entry['date'] ?? '',
      'due_date': entry['extended_due_date'] ??
          entry['current_due_date'] ??
          entry['due_date'] ??
          entry['customerbillduedate'] ??
          entry['dueDate'] ??
          '',
      'amount': amountVal,
      'paid_amount': paidVal,
      'balance': balanceVal,
      'type': entry['type'] ?? '',
      'narration': entry['narration'] ??
          entry['description'] ??
          entry['notes'] ??
          entry['remarks'] ??
          '',
      'payments': matchedPayments,
    });
  }

  return entries;
}

/// Page 5 of the Liquid Glass design: "Total Receivable" customer list screen.
class CompanyReceivablesScreen extends StatefulWidget {
  final String companyName;
  final int? userId;
  final List<Map<String, dynamic>> customers;
  final List<Map<String, dynamic>> customerBills;
  final List<Map<String, dynamic>> customerNotes;
  final List<Map<String, dynamic>> customerPayments;
  final VoidCallback? onDataUpdated;

  const CompanyReceivablesScreen({
    super.key,
    required this.companyName,
    this.userId,
    required this.customers,
    this.customerBills = const [],
    this.customerNotes = const [],
    this.customerPayments = const [],
    this.onDataUpdated,
  });

  @override
  State<CompanyReceivablesScreen> createState() =>
      _CompanyReceivablesScreenState();
}

class _CompanyReceivablesScreenState extends State<CompanyReceivablesScreen> {
  final TextEditingController _searchController = TextEditingController();

  late List<Map<String, dynamic>> _customers;
  late List<Map<String, dynamic>> _customerBills;
  late List<Map<String, dynamic>> _customerNotes;
  late List<Map<String, dynamic>> _customerPayments;

  String _searchText = '';
  _ReceivableSort _sortMode = _ReceivableSort.highestBalance;

  @override
  void initState() {
    super.initState();
    _customers = List<Map<String, dynamic>>.from(widget.customers);
    _customerBills = List<Map<String, dynamic>>.from(widget.customerBills);
    _customerNotes = List<Map<String, dynamic>>.from(widget.customerNotes);
    _customerPayments = List<Map<String, dynamic>>.from(widget.customerPayments);
    _refreshCustomers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshCustomers() async {
    if (widget.userId == null) return;
    try {
      final overviewData =
          await ApiService.fetchCustomerSupplierOverview(widget.userId!);
      if (!mounted) return;
      setState(() {
        final custData =
            overviewData['customer_list'] ?? overviewData['customers'];
        if (custData is List) {
          _customers = List<Map<String, dynamic>>.from(custData);
        } else if (custData is Map) {
          _customers = List<Map<String, dynamic>>.from(
            custData.values.map((e) => Map<String, dynamic>.from(e as Map)),
          );
        }
        _customerBills = List<Map<String, dynamic>>.from(
          overviewData['customer_bills'] ?? [],
        );
        _customerNotes = List<Map<String, dynamic>>.from(
          overviewData['customer_notes'] ?? [],
        );
        _customerPayments = List<Map<String, dynamic>>.from(
          overviewData['customer_payments'] ?? [],
        );
      });
      widget.onDataUpdated?.call();
    } catch (_) {}
  }

  List<Map<String, dynamic>> _txnsFor(Map<String, dynamic> customer) =>
      buildCustomerTransactions(
        customer: customer,
        customerBills: _customerBills,
        customerNotes: _customerNotes,
        customerPayments: _customerPayments,
      );

  double _customerOutstanding(Map<String, dynamic> customer) {
    final txns = _txnsFor(customer);
    final saleTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return !(t.contains('return') || t.contains('credit') || t.contains('refund'));
    }).toList();
    final totalBillsAmount = saleTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final creditNoteTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return t.contains('return') || t.contains('credit') || t.contains('refund');
    }).toList();
    final totalCreditNotes = creditNoteTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final totalPaidAmount = saleTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['paid_amount'] as num).toDouble()),
    );
    return (totalBillsAmount - totalCreditNotes) - totalPaidAmount;
  }

  List<Map<String, dynamic>> get _filteredCustomers {
    final query = _searchText.trim().toLowerCase();
    final list = _customers.where((customer) {
      if (query.isEmpty) return true;
      final name = (customer['name'] ?? '').toString().toLowerCase();
      final phone = (customer['phone'] ?? '').toString().toLowerCase();
      final email = (customer['email'] ?? '').toString().toLowerCase();
      return name.contains(query) || phone.contains(query) || email.contains(query);
    }).toList();

    list.sort((a, b) {
      switch (_sortMode) {
        case _ReceivableSort.highestBalance:
          return _customerOutstanding(b).compareTo(_customerOutstanding(a));
        case _ReceivableSort.lowestBalance:
          return _customerOutstanding(a).compareTo(_customerOutstanding(b));
        case _ReceivableSort.nameAz:
          return (a['name'] ?? '')
              .toString()
              .toLowerCase()
              .compareTo((b['name'] ?? '').toString().toLowerCase());
        case _ReceivableSort.nameZa:
          return (b['name'] ?? '')
              .toString()
              .toLowerCase()
              .compareTo((a['name'] ?? '').toString().toLowerCase());
      }
    });
    return list;
  }

  String get _sortLabel {
    switch (_sortMode) {
      case _ReceivableSort.highestBalance:
      case _ReceivableSort.lowestBalance:
        return 'Sort';
      case _ReceivableSort.nameAz:
        return 'A–Z';
      case _ReceivableSort.nameZa:
        return 'Z–A';
    }
  }

  void _showSortMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => Container(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          MediaQuery.of(modalCtx).padding.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sort customers',
              style: CompanyGlassTokens.textStyle(size: 18, weight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _sortOption(modalCtx, _ReceivableSort.highestBalance, 'Highest balance first'),
            _sortOption(modalCtx, _ReceivableSort.lowestBalance, 'Lowest balance first'),
            _sortOption(modalCtx, _ReceivableSort.nameAz, 'Name (A–Z)'),
            _sortOption(modalCtx, _ReceivableSort.nameZa, 'Name (Z–A)'),
          ],
        ),
      ),
    );
  }

  Widget _sortOption(BuildContext modalCtx, _ReceivableSort mode, String title) {
    final selected = _sortMode == mode;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Icon(
        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.subtle,
      ),
      title: Text(
        title,
        style: CompanyGlassTokens.textStyle(
          size: 14.5,
          weight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.ink,
        ),
      ),
      onTap: () {
        setState(() => _sortMode = mode);
        Navigator.pop(modalCtx);
      },
    );
  }

  void _openDetailedCustomerLedger() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerDetailScreen(
          companyName: widget.companyName,
          userId: widget.userId,
          customers: _customers,
          customerBills: _customerBills,
          customerNotes: _customerNotes,
          customerPayments: _customerPayments,
        ),
      ),
    ).then((_) => _refreshCustomers());
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final filtered = _filteredCustomers;

    final double totalReceivable = _customers.fold<double>(
      0.0,
      (sum, c) => sum + _customerOutstanding(c),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: RefreshIndicator(
            onRefresh: _refreshCustomers,
            color: CompanyGlassTokens.blue,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const GlassBackButton(),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Total Receivable',
                                style: CompanyGlassTokens.textStyle(
                                  size: 27,
                                  weight: FontWeight.w800,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        GlassSearchAndSortBar(
                          controller: _searchController,
                          hintText: 'Search Customers',
                          sortLabel: _sortLabel,
                          onSortTap: _showSortMenu,
                          onChanged: (v) => setState(() => _searchText = v),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _searchText = '');
                          },
                        ),
                        const SizedBox(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    totalReceivable < 0
                                        ? 'EXCEEDING CREDIT'
                                        : 'TOTAL RECEIVABLE',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11.5,
                                      weight: FontWeight.w800,
                                      color: CompanyGlassTokens.blue,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatInr(totalReceivable.abs()),
                                    style: CompanyGlassTokens.textStyle(
                                      size: 31,
                                      weight: FontWeight.w800,
                                      color: totalReceivable < 0
                                          ? CompanyGlassTokens.red
                                          : CompanyGlassTokens.green,
                                      letterSpacing: -0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Across ${_customers.length} customer${_customers.length == 1 ? '' : 's'}',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13.5,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GlassCard(
                              borderRadius: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              onTap: _openDetailedCustomerLedger,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Detailed view',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13,
                                      weight: FontWeight.w700,
                                      color: CompanyGlassTokens.blue,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: CompanyGlassTokens.blue,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _customers.isEmpty
                              ? 'No customers added yet.'
                              : 'No matching customers found.',
                          style: CompanyGlassTokens.textStyle(
                            size: 15,
                            color: CompanyGlassTokens.muted,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      6,
                      16,
                      bottomInset > 0 ? bottomInset + 20 : 28,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final customer = filtered[index];
                          final txns = _txnsFor(customer);
                          final outstanding = _customerOutstanding(customer);
                          final name = (customer['name'] ?? 'Customer').toString();
                          final phone = (customer['phone'] ?? '').toString().trim();
                          final subParts = <String>[
                            if (phone.isNotEmpty) phone,
                            '${txns.length} invoice${txns.length == 1 ? '' : 's'}',
                          ];

                          return Column(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CompanyCustomerInvoicesScreen(
                                        companyName: widget.companyName,
                                        userId: widget.userId,
                                        customer: customer,
                                        customerBills: _customerBills,
                                        customerNotes: _customerNotes,
                                        customerPayments: _customerPayments,
                                        onUpdated: _refreshCustomers,
                                      ),
                                    ),
                                  ).then((_) => _refreshCustomers());
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                    horizontal: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      GlassAvatarCircle(name: name, size: 46),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: CompanyGlassTokens.textStyle(
                                                size: 15.5,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              subParts.join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: CompanyGlassTokens.textStyle(
                                                size: 12.5,
                                                color: CompanyGlassTokens.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        outstanding.abs() <= 0.01
                                            ? 'Settled'
                                            : formatInr(outstanding.abs()),
                                        style: CompanyGlassTokens.textStyle(
                                          size: 15.5,
                                          weight: FontWeight.w700,
                                          color: outstanding < -0.01
                                              ? CompanyGlassTokens.red
                                              : CompanyGlassTokens.green,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (index < filtered.length - 1)
                                const Padding(
                                  padding: EdgeInsets.only(left: 60),
                                  child: Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: CompanyGlassTokens.divider,
                                  ),
                                ),
                            ],
                          );
                        },
                        childCount: filtered.length,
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
}

/// Page 6 of the Liquid Glass design: Per-customer invoice list with
/// expandable PREVIOUS PAYMENTS timeline.
class CompanyCustomerInvoicesScreen extends StatefulWidget {
  final String companyName;
  final int? userId;
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>> customerBills;
  final List<Map<String, dynamic>> customerNotes;
  final List<Map<String, dynamic>> customerPayments;
  final VoidCallback? onUpdated;

  const CompanyCustomerInvoicesScreen({
    super.key,
    required this.companyName,
    this.userId,
    required this.customer,
    required this.customerBills,
    required this.customerNotes,
    required this.customerPayments,
    this.onUpdated,
  });

  @override
  State<CompanyCustomerInvoicesScreen> createState() =>
      _CompanyCustomerInvoicesScreenState();
}

class _CompanyCustomerInvoicesScreenState
    extends State<CompanyCustomerInvoicesScreen> {
  final TextEditingController _searchController = TextEditingController();

  late List<Map<String, dynamic>> _customerBills;
  late List<Map<String, dynamic>> _customerNotes;
  late List<Map<String, dynamic>> _customerPayments;

  final Set<int> _expandedIndices = {};
  String _searchText = '';
  _CustInvoiceSort _sortMode = _CustInvoiceSort.dueSoonest;

  @override
  void initState() {
    super.initState();
    _customerBills = List<Map<String, dynamic>>.from(widget.customerBills);
    _customerNotes = List<Map<String, dynamic>>.from(widget.customerNotes);
    _customerPayments = List<Map<String, dynamic>>.from(widget.customerPayments);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reloadData() async {
    if (widget.userId == null) return;
    try {
      final overviewData =
          await ApiService.fetchCustomerSupplierOverview(widget.userId!);
      if (!mounted) return;
      setState(() {
        _customerBills = List<Map<String, dynamic>>.from(
          overviewData['customer_bills'] ?? [],
        );
        _customerNotes = List<Map<String, dynamic>>.from(
          overviewData['customer_notes'] ?? [],
        );
        _customerPayments = List<Map<String, dynamic>>.from(
          overviewData['customer_payments'] ?? [],
        );
      });
      widget.onUpdated?.call();
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _allTransactions => buildCustomerTransactions(
        customer: widget.customer,
        customerBills: _customerBills,
        customerNotes: _customerNotes,
        customerPayments: _customerPayments,
      );

  double get _totalOutstanding {
    final txns = _allTransactions;
    final saleTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return !(t.contains('return') || t.contains('credit') || t.contains('refund'));
    }).toList();
    final totalBillsAmount = saleTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final creditNoteTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return t.contains('return') || t.contains('credit') || t.contains('refund');
    }).toList();
    final totalCreditNotes = creditNoteTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final totalPaidAmount = saleTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['paid_amount'] as num).toDouble()),
    );
    return (totalBillsAmount - totalCreditNotes) - totalPaidAmount;
  }

  List<Map<String, dynamic>> get _filteredTransactions {
    final q = _searchText.trim().toLowerCase();
    final list = _allTransactions.where((txn) {
      if (q.isEmpty) return true;
      final billNo = (txn['bill_no'] ?? '').toString().toLowerCase();
      final narration = (txn['narration'] ?? '').toString().toLowerCase();
      final type = (txn['type'] ?? '').toString().toLowerCase();
      return billNo.contains(q) || narration.contains(q) || type.contains(q);
    }).toList();

    list.sort((a, b) {
      switch (_sortMode) {
        case _CustInvoiceSort.dueSoonest:
          final da = _tryParseCustomerDate(a['due_date']) ?? DateTime(2099);
          final db = _tryParseCustomerDate(b['due_date']) ?? DateTime(2099);
          return da.compareTo(db);
        case _CustInvoiceSort.dateNewest:
          final da = _tryParseCustomerDate(a['date']) ?? DateTime(1970);
          final db = _tryParseCustomerDate(b['date']) ?? DateTime(1970);
          return db.compareTo(da);
        case _CustInvoiceSort.amountHigh:
          return ((b['balance'] as num).toDouble())
              .compareTo((a['balance'] as num).toDouble());
        case _CustInvoiceSort.amountLow:
          return ((a['balance'] as num).toDouble())
              .compareTo((b['balance'] as num).toDouble());
      }
    });
    return list;
  }

  void _showSortSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => Container(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          MediaQuery.of(modalCtx).padding.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sort invoices',
              style: CompanyGlassTokens.textStyle(size: 18, weight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _sortOpt(modalCtx, _CustInvoiceSort.dueSoonest, 'Due date (earliest first)'),
            _sortOpt(modalCtx, _CustInvoiceSort.dateNewest, 'Invoice date (newest first)'),
            _sortOpt(modalCtx, _CustInvoiceSort.amountHigh, 'Balance (highest first)'),
            _sortOpt(modalCtx, _CustInvoiceSort.amountLow, 'Balance (lowest first)'),
          ],
        ),
      ),
    );
  }

  Widget _sortOpt(BuildContext modalCtx, _CustInvoiceSort mode, String title) {
    final selected = _sortMode == mode;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Icon(
        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.subtle,
      ),
      title: Text(
        title,
        style: CompanyGlassTokens.textStyle(
          size: 14.5,
          weight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.ink,
        ),
      ),
      onTap: () {
        setState(() => _sortMode = mode);
        Navigator.pop(modalCtx);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final customerName = (widget.customer['name'] ?? 'Customer').toString();
    final phone = (widget.customer['phone'] ?? '').toString().trim();
    final txns = _filteredTransactions;
    final allCount = _allTransactions.length;
    final totalOut = _totalOutstanding;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: RefreshIndicator(
            onRefresh: _reloadData,
            color: CompanyGlassTokens.blue,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const GlassBackButton(),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    customerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: CompanyGlassTokens.textStyle(
                                      size: 24,
                                      weight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    '${phone.isNotEmpty ? '$phone · ' : ''}$allCount invoice${allCount == 1 ? '' : 's'}',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13.5,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        GlassSearchAndSortBar(
                          controller: _searchController,
                          hintText: 'Search invoices',
                          sortLabel: 'Sort',
                          onSortTap: _showSortSheet,
                          onChanged: (v) => setState(() => _searchText = v),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _searchText = '');
                          },
                        ),
                        const SizedBox(height: 16),
                        GlassCard(
                          borderRadius: 24,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 18,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      totalOut < 0
                                          ? 'EXCEEDING CREDIT'
                                          : 'TOTAL RECEIVABLE',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 11.5,
                                        weight: FontWeight.w800,
                                        color: CompanyGlassTokens.blue,
                                        letterSpacing: 0.7,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      formatInr(totalOut.abs()),
                                      style: CompanyGlassTokens.textStyle(
                                        size: 30,
                                        weight: FontWeight.w800,
                                        color: totalOut < 0
                                            ? CompanyGlassTokens.red
                                            : CompanyGlassTokens.green,
                                        letterSpacing: -0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: CompanyGlassTokens.softBlue,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Text(
                                  '$allCount invoice${allCount == 1 ? '' : 's'}',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 13,
                                    weight: FontWeight.w700,
                                    color: CompanyGlassTokens.blue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (txns.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No matching customer invoices found.',
                          style: CompanyGlassTokens.textStyle(
                            size: 14.5,
                            color: CompanyGlassTokens.muted,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      bottomInset > 0 ? bottomInset + 20 : 28,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _buildInvoiceRow(txns[index], index, txns.length),
                        childCount: txns.length,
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

  Widget _buildInvoiceRow(Map<String, dynamic> txn, int index, int totalCount) {
    final billNo = (txn['bill_no'] ?? '').toString();
    final typeLower = (txn['type'] ?? '').toString().toLowerCase();
    final isNote = _isCustomerReturnOrCredit(typeLower);
    final amount = (txn['amount'] as num).toDouble();
    final paidAmount = (txn['paid_amount'] as num).toDouble();
    final balance = (txn['balance'] as num).toDouble();
    final issuedDate = _tryParseCustomerDate(txn['date']);
    final dueDate = _tryParseCustomerDate(txn['due_date']);
    final isSettled = !isNote && balance <= 0.01;
    final payments = (txn['payments'] is List)
        ? List<Map<String, dynamic>>.from(txn['payments'] as List)
        : <Map<String, dynamic>>[];
    final isExpanded = _expandedIndices.contains(index);

    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            setState(() {
              if (isExpanded) {
                _expandedIndices.remove(index);
              } else {
                _expandedIndices.add(index);
              }
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isNote ? 'Credit Note $billNo' : 'Invoice $billNo',
                            style: CompanyGlassTokens.textStyle(
                              size: 16,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          if (issuedDate != null)
                            Text(
                              'Issued ${formatShortDayMonth(issuedDate)}',
                              style: CompanyGlassTokens.textStyle(
                                size: 13,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            isSettled
                                ? 'Settled'
                                : isNote
                                    ? 'Credit / Return Note'
                                    : dueDate != null
                                        ? 'Due ${formatShortDayMonth(dueDate)}'
                                        : 'Open receivable',
                            style: CompanyGlassTokens.textStyle(
                              size: 13,
                              weight: FontWeight.w600,
                              color: CompanyGlassTokens.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatInr(isNote ? amount : (isSettled ? amount : balance)),
                          style: CompanyGlassTokens.textStyle(
                            size: 16,
                            weight: FontWeight.w700,
                            color: isNote
                                ? CompanyGlassTokens.red
                                : CompanyGlassTokens.green,
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedRotation(
                          turns: isExpanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          child: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: CompanyGlassTokens.muted,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 220),
                  crossFadeState: isExpanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: GlassCard(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PREVIOUS PAYMENTS',
                            style: CompanyGlassTokens.textStyle(
                              size: 11,
                              weight: FontWeight.w800,
                              color: CompanyGlassTokens.blue,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (payments.isEmpty)
                            Text(
                              'No payments yet',
                              style: CompanyGlassTokens.textStyle(
                                size: 13,
                                color: CompanyGlassTokens.muted,
                              ),
                            )
                          else ...[
                            for (int pIdx = 0; pIdx < payments.length; pIdx++) ...[
                              _buildPaymentTimelineRow(
                                payments[pIdx],
                                isLast: pIdx == payments.length - 1,
                              ),
                            ],
                            const Divider(height: 16, color: CompanyGlassTokens.divider),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Paid so far',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 13,
                                    weight: FontWeight.w600,
                                    color: CompanyGlassTokens.muted,
                                  ),
                                ),
                                Text(
                                  formatInr(paidAmount),
                                  style: CompanyGlassTokens.textStyle(
                                    size: 14,
                                    weight: FontWeight.w700,
                                    color: CompanyGlassTokens.green,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (index < totalCount - 1)
          const Divider(
            height: 1,
            thickness: 1,
            color: CompanyGlassTokens.divider,
          ),
      ],
    );
  }

  Widget _buildPaymentTimelineRow(
    Map<String, dynamic> payment, {
    required bool isLast,
  }) {
    final parsedDate = _tryParseCustomerDate(payment['date']);
    final dateStr = parsedDate != null
        ? formatShortDayMonth(parsedDate)
        : (payment['date'] ?? '-').toString();
    final mode = (payment['type'] ?? 'Receipt').toString();
    final narration = (payment['narration'] ?? '').toString().trim();
    final pAmt = (payment['amount'] as num).toDouble();

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 2 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(top: 5),
                decoration: const BoxDecoration(
                  color: CompanyGlassTokens.blue,
                  shape: BoxShape.circle,
                ),
              ),
              if (!isLast)
                Container(
                  width: 1.5,
                  height: 28,
                  color: CompanyGlassTokens.blue.withValues(alpha: 0.25),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      dateStr,
                      style: CompanyGlassTokens.textStyle(
                        size: 12,
                        weight: FontWeight.w600,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      mode,
                      style: CompanyGlassTokens.textStyle(
                        size: 13.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                if (narration.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    narration,
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatInr(pAmt),
            style: CompanyGlassTokens.textStyle(
              size: 14,
              weight: FontWeight.w700,
              color: CompanyGlassTokens.green,
            ),
          ),
        ],
      ),
    );
  }
}
