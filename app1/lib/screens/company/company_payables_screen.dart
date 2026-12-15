import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../commitments/commitments_screen.dart' show CommitmentRoadmapBottomSheet;
import 'company_bill_due_screen.dart';
import 'company_glass_theme.dart';

enum _PayableSort { highestBalance, lowestBalance, dueSoonest, nameAz, nameZa }

enum _InvoiceSort { dueSoonest, dateNewest, amountHigh, amountLow }

DateTime? _tryParseFlexDate(dynamic raw) => parseFlexDate(raw);

bool _isCreditOrReturnType(String lowerType) =>
    lowerType.contains('return') ||
    lowerType.contains('debit') ||
    lowerType.contains('refund') ||
    lowerType.contains('credit');

bool _isPaymentLikeEntry(String lowerType, String lowerBillNo) =>
    lowerType.contains('receipt') ||
    lowerType.contains('payment') ||
    lowerType.contains('payments') ||
    lowerBillNo.startsWith('rcpt') ||
    lowerBillNo.contains('rcpt-') ||
    lowerBillNo.startsWith('pay') ||
    lowerBillNo.contains('pay-');

List<Map<String, dynamic>> buildSupplierTransactions({
  required Map<String, dynamic> supplier,
  required List<Map<String, dynamic>> supplierBills,
  required List<Map<String, dynamic>> supplierNotes,
  required List<Map<String, dynamic>> supplierPayments,
  int? fallbackCompanyId,
}) {
  final supplierId = supplier['id']?.toString();
  final supplierName = (supplier['name'] ?? '').toString();
  final entries = <Map<String, dynamic>>[];
  final bills = [...supplierBills, ...supplierNotes];
  final paymentSources = [...supplierPayments, ...bills];

  for (final entry in bills) {
    final entrySupplierId =
        entry['supplier_id']?.toString() ?? entry['id']?.toString();
    final entrySupplierName = (entry['supplier_name'] ?? '').toString();
    final matches = (supplierId != null &&
            supplierId.isNotEmpty &&
            entrySupplierId != null &&
            entrySupplierId == supplierId) ||
        (supplierName.isNotEmpty && entrySupplierName == supplierName);

    if (!matches) continue;

    final billNo = (entry['bill_no'] ?? entry['id']?.toString() ?? '').toString();
    final entryType = (entry['type'] ?? '').toString().toLowerCase();
    final billNoLower = billNo.toLowerCase();

    if (_isPaymentLikeEntry(entryType, billNoLower)) {
      continue;
    }

    final paymentCandidates = paymentSources.where((p) {
      final pt = (p['type'] ?? '').toString().toLowerCase();
      final pno = (p['bill_no'] ?? p['id']?.toString() ?? '')
          .toString()
          .toLowerCase();
      if (!_isPaymentLikeEntry(pt, pno)) return false;

      final candidateRefs = [
        p['bill_id'],
        p['supplier_bill_id'],
        p['supplierbillid'],
        p['reference'],
        p['against'],
        p['bill_no'],
        p['id'],
        p['payment_id'],
        p['payment_no'],
        p['receipt_no'],
        p['receipt_id'],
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
      final normPno = pno.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final normPnoNoR = normPno.replaceAll('r', '');
      if (normNo.isNotEmpty &&
          (normPno.contains(normNo) || normPnoNoR.contains(normNo))) {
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
          'type': pMap['type'] ?? pMap['payment_mode'] ?? 'Payment',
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
                        p['supplierbillamount']?.toString() ??
                        '') ??
                    0.0,
                'type': p['type'] ??
                    p['payment_mode'] ??
                    p['supplierbilltype'] ??
                    'Payment',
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
    final isReturn = _isCreditOrReturnType(entryType);
    final paidVal = isReturn
        ? 0.0
        : (paymentsSum > 0
            ? paymentsSum
            : (double.tryParse(entry['paid_amount']?.toString() ?? '') ?? 0.0));
    final balanceVal = amountVal - paidVal;

    entries.add({
      'id': entry['id'] ?? entry['supplierbillid'],
      'bill_no': billNo,
      'date': entry['date'] ?? '',
      'due_date': entry['extended_due_date'] ??
          entry['current_due_date'] ??
          entry['due_date'] ??
          entry['supplierbillduedate'] ??
          entry['dueDate'] ??
          '',
      'supplier_id': entry['supplier_id'] ?? entry['supplierid'] ?? supplierId,
      'company_id': entry['company_id'] ?? fallbackCompanyId,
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
      'raw': entry,
    });
  }

  return entries;
}

/// Page 3 of the Liquid Glass design: "Total Payables" supplier overview screen.
class CompanyPayablesScreen extends StatefulWidget {
  final String companyName;
  final int? userId;
  final List<Map<String, dynamic>> suppliers;
  final List<Map<String, dynamic>> supplierBills;
  final List<Map<String, dynamic>> supplierNotes;
  final List<Map<String, dynamic>> supplierPayments;
  final VoidCallback? onDataUpdated;

  const CompanyPayablesScreen({
    super.key,
    required this.companyName,
    this.userId,
    required this.suppliers,
    this.supplierBills = const [],
    this.supplierNotes = const [],
    this.supplierPayments = const [],
    this.onDataUpdated,
  });

  @override
  State<CompanyPayablesScreen> createState() => _CompanyPayablesScreenState();
}

class _CompanyPayablesScreenState extends State<CompanyPayablesScreen> {
  final TextEditingController _searchController = TextEditingController();

  late List<Map<String, dynamic>> _suppliers;
  late List<Map<String, dynamic>> _supplierBills;
  late List<Map<String, dynamic>> _supplierNotes;
  late List<Map<String, dynamic>> _supplierPayments;
  List<CommitmentItem> _commitments = [];

  String _searchText = '';
  _PayableSort _sortMode = _PayableSort.highestBalance;

  @override
  void initState() {
    super.initState();
    _suppliers = List<Map<String, dynamic>>.from(widget.suppliers);
    _supplierBills = List<Map<String, dynamic>>.from(widget.supplierBills);
    _supplierNotes = List<Map<String, dynamic>>.from(widget.supplierNotes);
    _supplierPayments = List<Map<String, dynamic>>.from(widget.supplierPayments);
    _refreshData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshData() async {
    if (widget.userId == null) return;
    try {
      final results = await Future.wait([
        ApiService.fetchCustomerSupplierOverview(widget.userId!),
        CommitmentService.fetchAggregatedCommitments(
          userId: widget.userId!,
          mode: CommitmentMode.company,
          initialBills: _supplierBills,
        ),
      ]);
      final overviewData = results[0] as Map<String, dynamic>;
      final commitments = results[1] as List<CommitmentItem>;

      if (!mounted) return;
      setState(() {
        final supData =
            overviewData['supplier_list'] ?? overviewData['suppliers'];
        if (supData is List) {
          _suppliers = List<Map<String, dynamic>>.from(supData);
        } else if (supData is Map) {
          _suppliers = List<Map<String, dynamic>>.from(
            supData.values.map((e) => Map<String, dynamic>.from(e as Map)),
          );
        }
        _supplierBills = List<Map<String, dynamic>>.from(
          overviewData['supplier_bills'] ?? [],
        );
        _supplierNotes = List<Map<String, dynamic>>.from(
          overviewData['supplier_notes'] ?? [],
        );
        _supplierPayments = List<Map<String, dynamic>>.from(
          overviewData['supplier_payments'] ?? [],
        );
        _commitments = commitments;
      });
      widget.onDataUpdated?.call();
    } catch (_) {}
  }

  List<Map<String, dynamic>> _txnsFor(Map<String, dynamic> supplier) =>
      buildSupplierTransactions(
        supplier: supplier,
        supplierBills: _supplierBills,
        supplierNotes: _supplierNotes,
        supplierPayments: _supplierPayments,
        fallbackCompanyId: widget.userId,
      );

  double _supplierOutstanding(Map<String, dynamic> supplier) {
    final txns = _txnsFor(supplier);
    final purchaseTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return !(t.contains('return') || t.contains('debit') || t.contains('refund'));
    }).toList();
    final billsAmount = purchaseTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final debitNoteTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return t.contains('return') || t.contains('debit') || t.contains('refund');
    }).toList();
    final debitNotesAmount = debitNoteTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final paidAmount = purchaseTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['paid_amount'] as num).toDouble()),
    );
    return (billsAmount - debitNotesAmount) - paidAmount;
  }

  DateTime? _earliestOpenDueDate(Map<String, dynamic> supplier) {
    final supplierId = supplier['id']?.toString();
    final supplierName = (supplier['name'] ?? '').toString().toLowerCase();

    DateTime? earliest;
    for (final c in _commitments) {
      if (c.isSettled || isAdjustmentNoteCommitment(c)) continue;
      final matchId = supplierId != null &&
          supplierId.isNotEmpty &&
          c.partyId?.toString() == supplierId;
      final matchName =
          supplierName.isNotEmpty && c.partyName.toLowerCase() == supplierName;
      if (matchId || matchName) {
        if (earliest == null || c.currentDueDate.isBefore(earliest)) {
          earliest = c.currentDueDate;
        }
      }
    }
    if (earliest != null) return earliest;

    for (final txn in _txnsFor(supplier)) {
      if (((txn['balance'] as num).toDouble()) <= 0.01) continue;
      final parsed = _tryParseFlexDate(txn['due_date']);
      if (parsed != null && (earliest == null || parsed.isBefore(earliest))) {
        earliest = parsed;
      }
    }
    return earliest;
  }

  List<Map<String, dynamic>> get _filteredSuppliers {
    final query = _searchText.trim().toLowerCase();
    final list = _suppliers.where((supplier) {
      if (query.isEmpty) return true;
      final name = (supplier['name'] ?? '').toString().toLowerCase();
      final phone = (supplier['phone'] ?? '').toString().toLowerCase();
      final email = (supplier['email'] ?? '').toString().toLowerCase();
      return name.contains(query) || phone.contains(query) || email.contains(query);
    }).toList();

    list.sort((a, b) {
      switch (_sortMode) {
        case _PayableSort.highestBalance:
          return _supplierOutstanding(b).compareTo(_supplierOutstanding(a));
        case _PayableSort.lowestBalance:
          return _supplierOutstanding(a).compareTo(_supplierOutstanding(b));
        case _PayableSort.dueSoonest:
          final da = _earliestOpenDueDate(a) ?? DateTime(2099);
          final db = _earliestOpenDueDate(b) ?? DateTime(2099);
          return da.compareTo(db);
        case _PayableSort.nameAz:
          return (a['name'] ?? '')
              .toString()
              .toLowerCase()
              .compareTo((b['name'] ?? '').toString().toLowerCase());
        case _PayableSort.nameZa:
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
      case _PayableSort.highestBalance:
      case _PayableSort.lowestBalance:
        return 'Sort';
      case _PayableSort.dueSoonest:
        return 'Due';
      case _PayableSort.nameAz:
        return 'A–Z';
      case _PayableSort.nameZa:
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
              'Sort suppliers',
              style: CompanyGlassTokens.textStyle(size: 18, weight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _sortOption(modalCtx, _PayableSort.highestBalance, 'Highest balance first'),
            _sortOption(modalCtx, _PayableSort.lowestBalance, 'Lowest balance first'),
            _sortOption(modalCtx, _PayableSort.dueSoonest, 'Earliest due date first'),
            _sortOption(modalCtx, _PayableSort.nameAz, 'Name (A–Z)'),
            _sortOption(modalCtx, _PayableSort.nameZa, 'Name (Z–A)'),
          ],
        ),
      ),
    );
  }

  Widget _sortOption(BuildContext modalCtx, _PayableSort mode, String title) {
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

  void _openDueBills() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanyBillDueScreen(
          userId: widget.userId,
          companyId: widget.userId,
          partyTitle: widget.companyName,
          initialBills: _supplierBills,
          showBackButton: true,
          onBillsChanged: _refreshData,
        ),
      ),
    ).then((_) => _refreshData());
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final filtered = _filteredSuppliers;

    final double totalPayable = _suppliers.fold<double>(
      0.0,
      (sum, s) => sum + _supplierOutstanding(s),
    );
    final dueTodayItems =
        _commitments.where((c) => c.isDueToday && !c.isSettled).toList();
    final String dueTodaySub = dueTodayItems.isEmpty
        ? ''
        : dueTodayItems.length == 1
            ? dueTodayItems.first.partyName
            : '${dueTodayItems.first.partyName} and ${dueTodayItems.length - 1} more';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: RefreshIndicator(
            onRefresh: _refreshData,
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
                                'Total Payables',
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
                          hintText: 'Search Suppliers',
                          sortLabel: _sortLabel,
                          onSortTap: _showSortMenu,
                          onChanged: (v) => setState(() => _searchText = v),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _searchText = '');
                          },
                        ),
                        if (dueTodayItems.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          GlassPulsingAlertBanner(
                            title:
                                '${dueTodayItems.length} bill${dueTodayItems.length == 1 ? '' : 's'} due today',
                            subtitle: dueTodaySub,
                            accentColor: CompanyGlassTokens.red,
                            onTap: _openDueBills,
                          ),
                        ],
                        const SizedBox(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    totalPayable < 0
                                        ? 'EXCEEDING ADVANCE'
                                        : 'TOTAL PAYABLE',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11.5,
                                      weight: FontWeight.w800,
                                      color: CompanyGlassTokens.blue,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatInr(totalPayable.abs()),
                                    style: CompanyGlassTokens.textStyle(
                                      size: 31,
                                      weight: FontWeight.w800,
                                      color: totalPayable <= 0
                                          ? CompanyGlassTokens.green
                                          : CompanyGlassTokens.red,
                                      letterSpacing: -0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Across ${_suppliers.length} supplier${_suppliers.length == 1 ? '' : 's'}',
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
                              onTap: _openDueBills,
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
                          _suppliers.isEmpty
                              ? 'No suppliers added yet.'
                              : 'No matching suppliers found.',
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
                          final supplier = filtered[index];
                          final txns = _txnsFor(supplier);
                          final outstanding = _supplierOutstanding(supplier);
                          final earliestDue = _earliestOpenDueDate(supplier);
                          final name = (supplier['name'] ?? 'Supplier').toString();
                          final phone = (supplier['phone'] ?? '').toString().trim();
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
                                      builder: (_) => CompanySupplierInvoicesScreen(
                                        companyName: widget.companyName,
                                        userId: widget.userId,
                                        supplier: supplier,
                                        supplierBills: _supplierBills,
                                        supplierNotes: _supplierNotes,
                                        supplierPayments: _supplierPayments,
                                        commitments: _commitments,
                                        onUpdated: _refreshData,
                                      ),
                                    ),
                                  ).then((_) => _refreshData());
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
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
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            formatInr(outstanding.abs()),
                                            style: CompanyGlassTokens.textStyle(
                                              size: 15.5,
                                              weight: FontWeight.w700,
                                              color: outstanding <= 0.01
                                                  ? CompanyGlassTokens.green
                                                  : CompanyGlassTokens.red,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            outstanding <= 0.01
                                                ? (outstanding < -0.01
                                                    ? 'Advance'
                                                    : 'Settled')
                                                : (earliestDue != null
                                                    ? 'Due ${formatShortDayMonth(earliestDue)}'
                                                    : 'Open'),
                                            style: CompanyGlassTokens.textStyle(
                                              size: 12,
                                              weight: FontWeight.w500,
                                              color: CompanyGlassTokens.muted,
                                            ),
                                          ),
                                        ],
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

/// Page 4 of the Liquid Glass design: Per-supplier invoice breakdown with
/// expandable PREVIOUS PAYMENTS timeline and "Extend Date" action.
class CompanySupplierInvoicesScreen extends StatefulWidget {
  final String companyName;
  final int? userId;
  final Map<String, dynamic> supplier;
  final List<Map<String, dynamic>> supplierBills;
  final List<Map<String, dynamic>> supplierNotes;
  final List<Map<String, dynamic>> supplierPayments;
  final List<CommitmentItem> commitments;
  final VoidCallback? onUpdated;

  const CompanySupplierInvoicesScreen({
    super.key,
    required this.companyName,
    this.userId,
    required this.supplier,
    required this.supplierBills,
    required this.supplierNotes,
    required this.supplierPayments,
    this.commitments = const [],
    this.onUpdated,
  });

  @override
  State<CompanySupplierInvoicesScreen> createState() =>
      _CompanySupplierInvoicesScreenState();
}

class _CompanySupplierInvoicesScreenState
    extends State<CompanySupplierInvoicesScreen> {
  final TextEditingController _searchController = TextEditingController();

  late List<Map<String, dynamic>> _supplierBills;
  late List<Map<String, dynamic>> _supplierNotes;
  late List<Map<String, dynamic>> _supplierPayments;
  late List<CommitmentItem> _commitments;

  final Set<int> _expandedIndices = {};
  String _searchText = '';
  _InvoiceSort _sortMode = _InvoiceSort.dueSoonest;

  @override
  void initState() {
    super.initState();
    _supplierBills = List<Map<String, dynamic>>.from(widget.supplierBills);
    _supplierNotes = List<Map<String, dynamic>>.from(widget.supplierNotes);
    _supplierPayments = List<Map<String, dynamic>>.from(widget.supplierPayments);
    _commitments = List<CommitmentItem>.from(widget.commitments);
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
      final bills = List<Map<String, dynamic>>.from(
        overviewData['supplier_bills'] ?? [],
      );
      final commitments = await CommitmentService.fetchAggregatedCommitments(
        userId: widget.userId!,
        mode: CommitmentMode.company,
        initialBills: bills,
      );
      if (!mounted) return;
      setState(() {
        _supplierBills = bills;
        _supplierNotes = List<Map<String, dynamic>>.from(
          overviewData['supplier_notes'] ?? [],
        );
        _supplierPayments = List<Map<String, dynamic>>.from(
          overviewData['supplier_payments'] ?? [],
        );
        _commitments = commitments;
      });
      widget.onUpdated?.call();
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _allTransactions {
    final txns = buildSupplierTransactions(
      supplier: widget.supplier,
      supplierBills: _supplierBills,
      supplierNotes: _supplierNotes,
      supplierPayments: _supplierPayments,
      fallbackCompanyId: widget.userId,
    );
    return txns;
  }

  double get _totalOutstanding {
    final txns = _allTransactions;
    final purchaseTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return !(t.contains('return') || t.contains('debit') || t.contains('refund'));
    }).toList();
    final billsAmount = purchaseTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final debitNoteTxns = txns.where((entry) {
      final t = (entry['type'] ?? '').toString().toLowerCase();
      return t.contains('return') || t.contains('debit') || t.contains('refund');
    }).toList();
    final debitNotesAmount = debitNoteTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['amount'] as num).toDouble()),
    );

    final paidAmount = purchaseTxns.fold<double>(
      0.0,
      (sum, entry) => sum + ((entry['paid_amount'] as num).toDouble()),
    );
    return (billsAmount - debitNotesAmount) - paidAmount;
  }

  CommitmentItem? _findCommitmentForTxn(Map<String, dynamic> txn) {
    final txnId = txn['id']?.toString();
    final billNo = (txn['bill_no'] ?? '').toString().trim().toLowerCase();
    for (final c in _commitments) {
      if (txnId != null &&
          c.billId != null &&
          c.billId.toString() == txnId) {
        return c;
      }
      if (billNo.isNotEmpty && c.billNo.trim().toLowerCase() == billNo) {
        return c;
      }
    }
    return null;
  }

  CommitmentItem _toCommitmentItem(Map<String, dynamic> txn) {
    final existing = _findCommitmentForTxn(txn);
    if (existing != null) return existing;

    final raw = (txn['raw'] is Map<String, dynamic>)
        ? Map<String, dynamic>.from(txn['raw'] as Map<String, dynamic>)
        : Map<String, dynamic>.from(txn);
    final dueDate =
        _tryParseFlexDate(txn['due_date']) ?? _tryParseFlexDate(txn['date']) ?? DateTime.now();
    return CommitmentItem(
      billId: int.tryParse(txn['id']?.toString() ?? ''),
      billNo: (txn['bill_no'] ?? '').toString(),
      partyId: int.tryParse(
        (txn['supplier_id'] ?? widget.supplier['id'] ?? '').toString(),
      ),
      partyName: (widget.supplier['name'] ?? 'Supplier').toString(),
      partyPhone: widget.supplier['phone']?.toString(),
      totalAmount: (txn['amount'] as num).toDouble(),
      paidAmount: (txn['paid_amount'] as num).toDouble(),
      balance: (txn['balance'] as num).toDouble(),
      originalDueDate: dueDate,
      currentDueDate: dueDate,
      history: const [],
      rawBill: raw,
    );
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
        case _InvoiceSort.dueSoonest:
          final da = _findCommitmentForTxn(a)?.currentDueDate ??
              _tryParseFlexDate(a['due_date']) ??
              DateTime(2099);
          final db = _findCommitmentForTxn(b)?.currentDueDate ??
              _tryParseFlexDate(b['due_date']) ??
              DateTime(2099);
          return da.compareTo(db);
        case _InvoiceSort.dateNewest:
          final da = _tryParseFlexDate(a['date']) ?? DateTime(1970);
          final db = _tryParseFlexDate(b['date']) ?? DateTime(1970);
          return db.compareTo(da);
        case _InvoiceSort.amountHigh:
          return ((b['balance'] as num).toDouble())
              .compareTo((a['balance'] as num).toDouble());
        case _InvoiceSort.amountLow:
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
            _sortOpt(modalCtx, _InvoiceSort.dueSoonest, 'Due date (earliest first)'),
            _sortOpt(modalCtx, _InvoiceSort.dateNewest, 'Invoice date (newest first)'),
            _sortOpt(modalCtx, _InvoiceSort.amountHigh, 'Balance (highest first)'),
            _sortOpt(modalCtx, _InvoiceSort.amountLow, 'Balance (lowest first)'),
          ],
        ),
      ),
    );
  }

  Widget _sortOpt(BuildContext modalCtx, _InvoiceSort mode, String title) {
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

  Future<void> _extendInvoice(Map<String, dynamic> txn) async {
    final item = _toCommitmentItem(txn);
    final ok = await showCompanyExtendDueDateSheet(
      context,
      item: item,
      companyId: widget.userId,
    );
    if (ok && mounted) {
      await _reloadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final supplierName = (widget.supplier['name'] ?? 'Supplier').toString();
    final phone = (widget.supplier['phone'] ?? '').toString().trim();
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
                                    supplierName,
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
                                          ? 'EXCEEDING ADVANCE'
                                          : 'TOTAL PAYABLE',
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
                                        color: totalOut <= 0
                                            ? CompanyGlassTokens.green
                                            : CompanyGlassTokens.red,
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
                          'No matching supplier invoices found.',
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
    final isNote = _isCreditOrReturnType(typeLower);
    final amount = (txn['amount'] as num).toDouble();
    final paidAmount = (txn['paid_amount'] as num).toDouble();
    final balance = (txn['balance'] as num).toDouble();
    final commitment = _findCommitmentForTxn(txn);
    final issuedDate = _tryParseFlexDate(txn['date']);
    final dueDate = commitment?.currentDueDate ?? _tryParseFlexDate(txn['due_date']);
    final isSettled = !isNote && balance <= 0.01;
    final canExtend = !isNote && !isSettled;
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
                            isNote ? 'Note $billNo' : 'Invoice $billNo',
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
                                    ? 'Debit / Return Note'
                                    : dueDate != null
                                        ? 'Due ${formatShortDayMonth(dueDate)}'
                                        : 'Open balance',
                            style: CompanyGlassTokens.textStyle(
                              size: 13,
                              weight: FontWeight.w600,
                              color: isSettled
                                  ? CompanyGlassTokens.green
                                  : CompanyGlassTokens.red,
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
                            color: isSettled || isNote
                                ? CompanyGlassTokens.green
                                : CompanyGlassTokens.red,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canExtend)
                              GestureDetector(
                                onTap: () => _extendInvoice(txn),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [Color(0xFFFFFFFF), Color(0xFFF1F5FD)],
                                    ),
                                    border: Border.all(color: Colors.white, width: 1.2),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x16141E3C),
                                        blurRadius: 12,
                                        offset: Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    'Extend Date',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 12.5,
                                      weight: FontWeight.w700,
                                      color: CompanyGlassTokens.blue,
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(width: 6),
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
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                              if (!isNote)
                                GestureDetector(
                                  onTap: () {
                                    final item = _toCommitmentItem(txn);
                                    showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (modalCtx) =>
                                          CommitmentRoadmapBottomSheet(
                                        item: item,
                                        mode: CommitmentMode.company,
                                        onOpenExtend: canExtend
                                            ? () {
                                                Navigator.pop(modalCtx);
                                                _extendInvoice(txn);
                                              }
                                            : null,
                                      ),
                                    );
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Roadmap',
                                        style: CompanyGlassTokens.textStyle(
                                          size: 12,
                                          weight: FontWeight.w700,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                    ],
                                  ),
                                ),
                            ],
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
    final parsedDate = _tryParseFlexDate(payment['date']);
    final dateStr = parsedDate != null
        ? formatShortDayMonth(parsedDate)
        : (payment['date'] ?? '-').toString();
    final mode = (payment['type'] ?? 'Payment').toString();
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
