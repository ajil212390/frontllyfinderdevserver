import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/frontlly_coin_badge.dart';
import 'package:flutter/services.dart';
import '../../widgets/custom_snackbar.dart';

class SupplierDetailScreen extends StatefulWidget {
  final String companyName;
  final int? userId;
  final List<Map<String, dynamic>> suppliers;
  final List<Map<String, dynamic>> supplierBills;
  final List<Map<String, dynamic>> supplierNotes;
  final List<Map<String, dynamic>> supplierPayments;

  const SupplierDetailScreen({
    super.key,
    required this.companyName,
    this.userId,
    required this.suppliers,
    this.supplierBills = const [],
    this.supplierNotes = const [],
    this.supplierPayments = const [],
  });

  @override
  State<SupplierDetailScreen> createState() => _SupplierDetailScreenState();
}

class _SupplierDetailScreenState extends State<SupplierDetailScreen> {
  String _searchText = '';
  String _sortOption = 'Name (A-Z)';
  late List<Map<String, dynamic>> _suppliers;
  late List<Map<String, dynamic>> _supplierBills;
  late List<Map<String, dynamic>> _supplierNotes;
  late List<Map<String, dynamic>> _supplierPayments;

  @override
  void initState() {
    super.initState();
    _suppliers = widget.suppliers;
    _supplierBills = widget.supplierBills;
    _supplierNotes = widget.supplierNotes;
    _supplierPayments = widget.supplierPayments;
  }

  String _formatCurrency(double amount) {
    return amount.toStringAsFixed(2);
  }

  Future<void> _refreshSuppliers() async {
    if (widget.userId == null) {
      setState(() {});
      return;
    }
    try {
      final overviewData = await ApiService.fetchCustomerSupplierOverview(widget.userId!);
      if (mounted) {
        setState(() {
          final suppData = overviewData['supplier_list'] ?? overviewData['suppliers'];
          if (suppData is List) {
            _suppliers = List<Map<String, dynamic>>.from(suppData);
          } else if (suppData is Map) {
            _suppliers = List<Map<String, dynamic>>.from(suppData.values);
          }
          _supplierBills = List<Map<String, dynamic>>.from(overviewData['supplier_bills'] ?? []);
          _supplierNotes = List<Map<String, dynamic>>.from(overviewData['supplier_notes'] ?? []);
          _supplierPayments = List<Map<String, dynamic>>.from(overviewData['supplier_payments'] ?? []);
        });
      }
    } catch (e) {
      // ignore
    }
  }

  double _getSupplierOutstanding(Map<String, dynamic> supplier) {
    final supplierTransactions = _transactionsForSupplier(supplier);
    final purchaseTransactions = supplierTransactions.where((entry) {
      final lowerType = (entry['type'] ?? '').toString().toLowerCase();
      return !(lowerType.contains('return') || lowerType.contains('debit') || lowerType.contains('refund'));
    }).toList();
    final billsAmount = purchaseTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    
    final debitNoteTransactions = supplierTransactions.where((entry) {
      final lowerType = (entry['type'] ?? '').toString().toLowerCase();
      return lowerType.contains('return') || lowerType.contains('debit') || lowerType.contains('refund');
    }).toList();
    final debitNotesAmount = debitNoteTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    
    final grossBillAmount = billsAmount - debitNotesAmount;
    final paidAmount = purchaseTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['paid_amount'] as num).toDouble());
    return grossBillAmount - paidAmount;
  }

  List<Map<String, dynamic>> get _filteredSuppliers {
    var list = _suppliers;
    if (_searchText.trim().isNotEmpty) {
      final query = _searchText.toLowerCase();
      list = list.where((supplier) {
        final name = (supplier['name'] ?? '').toString().toLowerCase();
        final phone = (supplier['phone'] ?? '').toString().toLowerCase();
        final email = (supplier['email'] ?? '').toString().toLowerCase();
        return name.contains(query) || phone.contains(query) || email.contains(query);
      }).toList();
    } else {
      list = List.from(list);
    }
    
    list.sort((a, b) {
      final nameA = (a['name'] ?? '').toString().toLowerCase();
      final nameB = (b['name'] ?? '').toString().toLowerCase();
      
      if (_sortOption == 'Highest Balance' || _sortOption == 'Lowest Balance') {
        final balA = _getSupplierOutstanding(a);
        final balB = _getSupplierOutstanding(b);
        if (_sortOption == 'Highest Balance') return balB.compareTo(balA);
        return balA.compareTo(balB);
      }
      
      if (_sortOption == 'Name (Z-A)') return nameB.compareTo(nameA);
      return nameA.compareTo(nameB);
    });
    
    return list;
  }

  List<Map<String, dynamic>> _transactionsForSupplier(Map<String, dynamic> supplier) {
    final supplierId = supplier['id']?.toString();
    final supplierName = (supplier['name'] ?? '').toString();
    final entries = <Map<String, dynamic>>[];
    final bills = [..._supplierBills, ..._supplierNotes];
    final paymentSources = [..._supplierPayments, ...bills];

    for (final entry in bills) {
      final entrySupplierId = entry['supplier_id']?.toString() ?? entry['id']?.toString();
      final entrySupplierName = (entry['supplier_name'] ?? '').toString();
      final matches = (supplierId != null && supplierId.isNotEmpty && entrySupplierId != null && entrySupplierId == supplierId) ||
          (supplierName.isNotEmpty && entrySupplierName == supplierName);

      if (!matches) continue;

      final billNo = entry['bill_no'] ?? entry['id']?.toString() ?? '';
      final entryType = (entry['type'] ?? '').toString().toLowerCase();
      final billNoLower = billNo.toString().toLowerCase();

      if (entryType.contains('receipt') || entryType.contains('payment') || entryType.contains('payments') || billNoLower.startsWith('rcpt') || billNoLower.contains('rcpt-') || billNoLower.startsWith('pay') || billNoLower.contains('pay-')) {
        continue;
      }

      final paymentCandidates = paymentSources.where((p) {
        final pt = (p['type'] ?? '').toString().toLowerCase();
        final pno = (p['bill_no'] ?? p['id']?.toString() ?? '').toString().toLowerCase();
        final isPaymentLike = pt.contains('payment') || pt.contains('payments') || pt.contains('receipt') || pno.startsWith('pay') || pno.startsWith('rcpt') || pno.contains('pay-') || pno.contains('rcpt-');
        if (!isPaymentLike) return false;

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
        ].where((value) => value != null).map((value) => value.toString().trim().toLowerCase()).toList();

        final normalizedBillNo = billNo.toString().trim().toLowerCase();
        final billIdStr = entry['id']?.toString().trim().toLowerCase() ?? '';

        if (normalizedBillNo.isNotEmpty && candidateRefs.contains(normalizedBillNo)) {
          return true;
        }
        if (billIdStr.isNotEmpty && candidateRefs.contains(billIdStr)) {
          return true;
        }

        final normNo = normalizedBillNo.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        final normPno = pno.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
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
              'payment_id': p['bill_no'] ?? p['payment_no'] ?? p['payment_id'] ?? p['receipt_no'] ?? p['rcpt_id'] ?? p['id'] ?? p['id']?.toString() ?? '',
              'date': p['date'] ?? p['payment_date'] ?? p['receipt_date'] ?? p['bill_date'] ?? '',
              'amount': double.tryParse(p['amount']?.toString() ?? p['paid_amount']?.toString() ?? p['paid']?.toString() ?? p['payment_amount']?.toString() ?? p['receipt_amount']?.toString() ?? p['supplierbillamount']?.toString() ?? '') ?? 0.0,
              'type': p['type'] ?? p['supplierbilltype'] ?? '',
              'narration': p['narration'] ?? p['description'] ?? p['notes'] ?? p['remarks'] ?? '',
            }).toList();
      }

      final paymentsSum = matchedPayments.fold<double>(0.0, (sum, item) => sum + ((item['amount'] as num).toDouble()));
      final amountVal = double.tryParse(entry['amount']?.toString() ?? '') ?? 0.0;
      final isReturn = entryType.contains('return') ||
          entryType.contains('credit') ||
          entryType.contains('refund') ||
          entryType.contains('debit');
      final paidVal = isReturn
          ? 0.0
          : (paymentsSum > 0 ? paymentsSum : (double.tryParse(entry['paid_amount']?.toString() ?? '') ?? 0.0));
      final balanceVal = amountVal - paidVal;

      entries.add({
        'id': entry['id'] ?? entry['supplierbillid'],
        'bill_no': billNo,
        'date': entry['date'] ?? '',
        'due_date': entry['due_date'] ?? entry['supplierbillduedate'] ?? entry['dueDate'] ?? '',
        'supplier_id': entry['supplier_id'] ?? entry['supplierid'] ?? supplierId,
        'company_id': entry['company_id'] ?? widget.userId,
        'amount': amountVal,
        'paid_amount': paidVal,
        'balance': balanceVal,
        'type': entry['type'] ?? '',
        'narration': entry['narration'] ?? entry['description'] ?? entry['notes'] ?? entry['remarks'] ?? '',
        'payments': matchedPayments,
      });
    }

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
    final suppliers = _filteredSuppliers;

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
                              'Suppliers',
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
                              'Manage suppliers and track balances',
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
                        hintText: 'Search supplier...',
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
              onRefresh: _refreshSuppliers,
              color: const Color(0xFF0EA5E9),
              child: suppliers.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        const SizedBox(height: 50),
                        Center(
                          child: Text(
                            'No suppliers found for ${widget.companyName}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: suppliers.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                      final supplier = suppliers[index];
                      final supplierTransactions = _transactionsForSupplier(supplier);
                      final purchaseTransactions = supplierTransactions.where((entry) {
                        final lowerType = (entry['type'] ?? '').toString().toLowerCase();
                        return !(lowerType.contains('return') || lowerType.contains('debit') || lowerType.contains('refund'));
                      }).toList();
                      final billCount = purchaseTransactions.length;
                      final billsAmount = purchaseTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
                      final debitNoteTransactions = supplierTransactions.where((entry) {
                        final lowerType = (entry['type'] ?? '').toString().toLowerCase();
                        return lowerType.contains('return') || lowerType.contains('debit') || lowerType.contains('refund');
                      }).toList();
                      final debitNotesCount = debitNoteTransactions.length;
                      final debitNotesAmount = debitNoteTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
                      
                      final grossBillAmount = billsAmount - debitNotesAmount;
                      final totalPaidAmount = purchaseTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['paid_amount'] as num).toDouble());
                      final balanceAmount = grossBillAmount - totalPaidAmount;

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
                                    builder: (_) => SupplierLedgerScreen(
                                      supplier: supplier,
                                      transactions: _transactionsForSupplier(supplier),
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
                                                  const Icon(Icons.storefront_rounded, color: Color(0xFF0284C7), size: 16),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: Text(
                                                      supplier['name'] ?? 'Supplier',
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
                                    // Right Action Icons
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8.0, right: 4.0),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.open_in_new_rounded,
                                            color: Color(0xFF0284C7),
                                            size: 22,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if ((supplier['gst_number'] ?? '').toString().isNotEmpty) _infoRow('GST No', supplier['gst_number'] ?? ''),
                                  if ((supplier['phone'] ?? '').toString().isNotEmpty) _infoRow('Phone', supplier['phone'] ?? ''),
                                  if ((supplier['email'] ?? '').toString().isNotEmpty) _infoRow('Email', supplier['email'] ?? ''),
                                  if ((supplier['address'] ?? '').toString().isNotEmpty) _infoRow('Address', supplier['address'] ?? ''),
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
                                         _twoColumnRow('Total bills ($billCount)', _formatCurrency(billsAmount)),
                                         const SizedBox(height: 8),
                                         _twoColumnRow('Total debit notes ($debitNotesCount)', _formatCurrency(debitNotesAmount)),
                                         const SizedBox(height: 8),
                                         _twoColumnRow('Gross bill amount', _formatCurrency(grossBillAmount)),
                                         const SizedBox(height: 8),
                                         _twoColumnRow('Paid', _formatCurrency(totalPaidAmount)),
                                         const SizedBox(height: 8),
                                         const Divider(thickness: 1.2, color: Color(0xFFCBD5E1)),
                                         const SizedBox(height: 8),
                                          Builder(
                                            builder: (context) {
                                              final isPositive = balanceAmount > 0.0001;
                                              final isNegative = balanceAmount < -0.0001;
                                              final displayColor = isPositive
                                                  ? const Color(0xFFDC2626)
                                                  : isNegative
                                                      ? const Color(0xFF16A34A)
                                                      : const Color(0xFF0EA5E9);

                                              return _twoColumnRow(
                                                isNegative ? 'Exceeding Amount' : 'Total Outstanding',
                                                '',
                                                valueWidget: Text(
                                                  _formatCurrency(isNegative ? balanceAmount.abs() : balanceAmount),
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

  Widget _infoRow(String label, String value, {bool isPhone = false, bool isLocation = false}) {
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
          if (isLocation && value.trim().isNotEmpty) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                HapticFeedback.selectionClick();
                final parts = value.split(',');
                if (parts.length == 2) {
                  final lat = parts[0].trim();
                  final lng = parts[1].trim();
                  final Uri mapsUrl = Uri.parse(
                    'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
                  );
                  if (await canLaunchUrl(mapsUrl)) {
                    await launchUrl(mapsUrl, mode: LaunchMode.externalApplication);
                  } else {
                    final Uri webMapsUrl = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
                    if (await canLaunchUrl(webMapsUrl)) {
                      await launchUrl(webMapsUrl, mode: LaunchMode.externalApplication);
                    }
                  }
                }
              },
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFBBF7D0), width: 1),
                ),
                child: const Icon(
                  Icons.directions_rounded,
                  size: 15,
                  color: Color(0xFF16A34A),
                ),
              ),
            ),
          ],
        ],
      ),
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

class SupplierLedgerScreen extends StatefulWidget {
  final Map<String, dynamic> supplier;
  final List<Map<String, dynamic>> transactions;

  const SupplierLedgerScreen({super.key, required this.supplier, required this.transactions});

  @override
  State<SupplierLedgerScreen> createState() => _SupplierLedgerScreenState();
}

class _SupplierLedgerScreenState extends State<SupplierLedgerScreen> {
  late List<bool> _expanded;
  String _searchText = '';
  String _sortOption = 'Date (Newest)';
  final ScrollController _scrollController = ScrollController();
  bool _showOutstandingInHeader = false;

  @override
  void initState() {
    super.initState();
    _expanded = const [];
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

  void _showEditDueDateModal(BuildContext context, Map<String, dynamic> txn, Map<String, dynamic> supplier) {
    final billNo = (txn['bill_no'] ?? '').toString();
    final billId = txn['id'] is int ? txn['id'] as int : int.tryParse(txn['id']?.toString() ?? '');
    final currentDueStr = (txn['due_date'] ?? txn['date'] ?? '').toString();
    final amt = (txn['amount'] as num?)?.toDouble() ?? 0.0;
    final paid = (txn['paid_amount'] as num?)?.toDouble() ?? 0.0;
    final balance = (txn['balance'] as num?)?.toDouble() ?? (amt - paid);
    final isSettled = balance <= 0 || (amt > 0 && paid >= amt);
    
    DateTime rawBase = DateTime.tryParse(currentDueStr) ?? DateTime.now();
    DateTime baseDate = DateTime(rawBase.year, rawBase.month, rawBase.day);
    DateTime selectedDate = baseDate.add(const Duration(days: 10));
    int selectedExtensionDays = 10;

    final narrationController = TextEditingController();
    bool isSubmitting = false;

    // Coin system - load existing extension count from bill history
    final existingExtensionCount = (txn['extension_count'] as int?) ??
        (txn['commitments'] is List ? (txn['commitments'] as List).length : 0);
    int companyCoinsBalance = 0;

    final int? resolvedCompId = supplier['company_id'] is int
        ? supplier['company_id'] as int
        : (int.tryParse(supplier['company_id']?.toString() ?? '') ??
           (supplier['companyid'] is int
               ? supplier['companyid'] as int
               : int.tryParse(supplier['companyid']?.toString() ?? '')));

    void Function(void Function())? modalSetState;

    // Load wallet balance asynchronously and rebuild modal once loaded
    CommitmentService.getCompanyCoinBalance(
      companyId: resolvedCompId,
      tokenType: TokenType.premium,
    ).then((bal) {
      if (modalSetState != null) {
        modalSetState!(() {
          companyCoinsBalance = bal;
        });
      } else {
        companyCoinsBalance = bal;
      }
    });

    final quickReasons = [
      'Awaiting client collection',
      'Stock under verification',
      'Payment scheduled next week',
      'Bank clearance pending',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          modalSetState = setModalState;
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          final navBarPadding = MediaQuery.of(ctx).padding.bottom;
          final billAmt = balance > 0 ? balance : amt;
          final coinCost = CommitmentService.calcExtensionCoinCost(
            selectedExtensionDays,
            existingExtensionCount,
            billAmount: billAmt,
          );
          final extensionNumber = existingExtensionCount + 1;
          final hasEnoughCoins = companyCoinsBalance >= coinCost;

          String formatPickedDate(DateTime dt) {
            return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';
          }

          String formatApiDate(DateTime dt) {
            return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
          }

          return Container(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              (navBarPadding > 0 ? navBarPadding : 16.0) + bottomInset + 16.0,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4)),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header bar
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isSettled ? const Color(0xFFDCFCE7) : const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSettled ? const Color(0xFF86EFAC) : const Color(0xFFBAE6FD),
                            width: 1.2,
                          ),
                        ),
                        child: Icon(
                          isSettled ? Icons.check_circle_rounded : Icons.event_repeat_rounded,
                          color: isSettled ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  isSettled ? 'Bill Status' : 'Extend Due Date',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                if (isSettled) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFF86EFAC)),
                                    ),
                                    child: const Text(
                                      'SETTLED',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF15803D),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isSettled
                                  ? 'Bill #$billNo • Outstanding: ₹0.00'
                                  : 'Bill #$billNo • Current Due: ${_formatDate(currentDueStr)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(modalCtx),
                        icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  if (isSettled) ...[
                    // Settled Celebration Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              color: Color(0xFFDCFCE7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 32),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Bill Fully Settled',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF14532D),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF86EFAC)),
                            ),
                            child: const Text(
                              'OUTSTANDING: ₹0.00 • NO EXTENSIONS REQUIRED',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w900,
                                fontSize: 11,
                                color: Color(0xFF15803D),
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(modalCtx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF475569),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      ),
                    ),
                  ] else ...[

                  // Days Quick Selection Chips
                  const Text(
                    'EXTEND BY',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF64748B),
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (int i = 0; i < [5, 10, 15].length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setModalState(() {
                                final days = [5, 10, 15][i];
                                selectedExtensionDays = days;
                                selectedDate = baseDate.add(Duration(days: days));
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeInOut,
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: selectedExtensionDays == [5, 10, 15][i]
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFFF8FAFC), Color(0xFFF1F5F9)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selectedExtensionDays == [5, 10, 15][i]
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFFCBD5E1),
                                  width: 1.2,
                                ),
                                boxShadow: selectedExtensionDays == [5, 10, 15][i]
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : [],
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '+${[5, 10, 15][i]} Days',
                                    maxLines: 1,
                                    style: GoogleFonts.outfit(
                                      color: selectedExtensionDays == [5, 10, 15][i]
                                          ? Colors.white
                                          : const Color(0xFF334155),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      // Custom date picker button
                      Expanded(
                        child: Builder(builder: (c) {
                          final isCustom = ![5, 10, 15].contains(selectedExtensionDays);
                          return GestureDetector(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: selectedDate.isAfter(baseDate)
                                    ? selectedDate
                                    : baseDate.add(const Duration(days: 1)),
                                firstDate: baseDate.add(const Duration(days: 1)),
                                lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  selectedDate = picked;
                                  final pickedDay = DateTime(picked.year, picked.month, picked.day);
                                  final diff = pickedDay.difference(baseDate).inDays;
                                  selectedExtensionDays = diff > 0 ? diff : 1;
                                });
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeInOut,
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isCustom
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFFF8FAFC), Color(0xFFF1F5F9)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isCustom ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                                  width: 1.2,
                                ),
                                boxShadow: isCustom
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : [],
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isCustom ? Icons.check_rounded : Icons.calendar_month_rounded,
                                        size: 13,
                                        color: isCustom ? Colors.white : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        isCustom ? '+$selectedExtensionDays d' : 'Custom',
                                        maxLines: 1,
                                        style: GoogleFonts.outfit(
                                          color: isCustom ? Colors.white : const Color(0xFF334155),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // New Promised Date Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF0F9FF), Color(0xFFE0F2FE)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBAE6FD), width: 1.5),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'New Promised Due Date',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0369A1),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatPickedDate(selectedDate),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0C4A6E),
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0284C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+$selectedExtensionDays Days',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Reason / Narration Section
                  const Text(
                    'REASON / NARRATION',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF64748B),
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Quick Reasons Chips (Theme UI colors)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: quickReasons.map((reason) {
                      final isSelected = narrationController.text == reason;
                      return InkWell(
                        onTap: () {
                          setModalState(() {
                            if (isSelected) {
                              narrationController.clear();
                            } else {
                              narrationController.text = reason;
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeInOut,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isSelected
                                  ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                  : const [Colors.white, Colors.white],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSize(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeInOut,
                                child: isSelected
                                    ? const Padding(
                                        padding: EdgeInsets.only(right: 5),
                                        child: Icon(Icons.check_rounded, size: 14, color: Colors.white),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeInOut,
                                style: GoogleFonts.outfit(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  color: isSelected ? Colors.white : const Color(0xFF334155),
                                ),
                                child: Text(reason),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),

                  TextField(
                    controller: narrationController,
                    maxLines: 2,
                    style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                    decoration: InputDecoration(
                      hintText: 'Enter reason or notes for extension...',
                      hintStyle: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF94A3B8)),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFBAE6FD), width: 1.5),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFBAE6FD), width: 1.5),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Frontlly Coin Extension Cost Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: hasEnoughCoins ? const Color(0xFFF0F9FF) : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: hasEnoughCoins ? const Color(0xFFBAE6FD) : const Color(0xFFFCA5A5),
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const FrontllyCoinIcon(size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Extension #$extensionNumber Commitment',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: hasEnoughCoins ? const Color(0xFF0369A1) : const Color(0xFF991B1B),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: hasEnoughCoins ? const Color(0xFF0284C7) : const Color(0xFFDC2626),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '$coinCost Coins',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Wallet: $companyCoinsBalance Coins',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                            ),
                            Text(
                              hasEnoughCoins
                                  ? 'After: ${companyCoinsBalance - coinCost} Coins'
                                  : 'Insufficient Balance!',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: hasEnoughCoins ? const Color(0xFF059669) : const Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        ),
                        if (extensionNumber > 1) ...[
                          const SizedBox(height: 4),
                          Text(
                            '⚠️ Cost multiplier: x${extensionNumber.clamp(1, 5)} applied for repeated extensions.',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFFD97706)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Save Commitment Button
                  Container(
                    width: double.infinity,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: isSubmitting || !hasEnoughCoins
                          ? null
                          : const LinearGradient(
                              colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                      color: isSubmitting || !hasEnoughCoins ? const Color(0xFF94A3B8) : null,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: isSubmitting || !hasEnoughCoins
                          ? null
                          : [
                              BoxShadow(
                                color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                    ),
                    child: ElevatedButton(
                      onPressed: isSubmitting || !hasEnoughCoins
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              setModalState(() => isSubmitting = true);
                              final apiDateStr = formatApiDate(selectedDate);
                              final narrationText = narrationController.text.trim();

                              try {
                                final savedCommitment = await ApiService.saveCommitment(
                                  billNo: billNo,
                                  billId: billId,
                                  supplierId: supplier['id'] is int ? supplier['id'] : int.tryParse(supplier['id']?.toString() ?? ''),
                                  companyId: resolvedCompId,
                                  chargeCompanyWallet: true,
                                  previousDueDate: currentDueStr,
                                  newDueDate: apiDateStr,
                                  extensionDays: selectedExtensionDays,
                                  narration: narrationText.isNotEmpty ? narrationText : 'Extended by $selectedExtensionDays days',
                                );

                                final actualCoins = savedCommitment.coinsDeducted ?? coinCost;
                                final newBal = savedCommitment.coinsBalance ?? (companyCoinsBalance - actualCoins);

                                if (resolvedCompId != null && savedCommitment.coinsBalance != null) {
                                  await WalletService.setBalance(
                                    role: UserRole.company,
                                    id: resolvedCompId,
                                    balance: savedCommitment.coinsBalance!,
                                    tokenType: TokenType.premium,
                                  );
                                }

                                if (mounted) {
                                  setState(() {
                                    txn['due_date'] = apiDateStr;
                                    txn['extension_count'] = existingExtensionCount + 1;
                                    txn['extensions_count'] = existingExtensionCount + 1;
                                  });
                                }

                                if (modalCtx.mounted) {
                                  Navigator.pop(modalCtx);
                                }

                                if (context.mounted) {
                                  CustomSnackBar.show(
                                    context: context,
                                    message: 'Due date extended by +$selectedExtensionDays days! $actualCoins Premium Tokens transferred to supplier. Balance: $newBal',
                                    isError: false,
                                  );
                                }
                              } catch (e) {
                                setModalState(() => isSubmitting = false);
                                if (context.mounted) {
                                  CustomSnackBar.show(
                                    context: context,
                                    message: 'Failed to save commitment: $e',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shadowColor: Colors.transparent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.bookmark_added_rounded, size: 20, color: Colors.white),
                                const SizedBox(width: 8),
                                Text(
                                  hasEnoughCoins
                                      ? 'Confirm & Spend $coinCost Frontlly Coins'
                                      : 'Insufficient Coins ($coinCost required)',
                                  style: GoogleFonts.outfit(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
                ],

              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final transactions = widget.transactions;
    final purchaseTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      return !(typeText.contains('return') || typeText.contains('debit') || typeText.contains('refund'));
    }).toList();
    final returnTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      return typeText.contains('return') || typeText.contains('debit') || typeText.contains('refund');
    }).toList();

    final totalBillsAmount = purchaseTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    final totalDebitNotes = returnTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['amount'] as num).toDouble());
    final grossBillAmount = totalBillsAmount - totalDebitNotes;
    final totalPaidAmount = purchaseTransactions.fold<double>(0.0, (sum, entry) => sum + (entry['paid_amount'] as num).toDouble());
    final outstandingAmount = grossBillAmount - totalPaidAmount;
    final purchaseTxnCount = purchaseTransactions.length;
    final debitNoteTxnCount = returnTransactions.length;

    var filteredTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      final isReturn = typeText.contains('debit') || typeText.contains('return') || typeText.contains('credit') || typeText.contains('refund');
      if (_sortOption == 'Purchase Only' && isReturn) return false;
      if (_sortOption == 'Debit Note Only' && !isReturn) return false;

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
      final idA = int.tryParse((a['id'] ?? a['bill_id'] ?? a['supplierbillid'] ?? '').toString()) ?? 0;
      final idB = int.tryParse((b['id'] ?? b['bill_id'] ?? b['supplierbillid'] ?? '').toString()) ?? 0;
      final noA = (a['bill_no'] ?? a['billno'] ?? a['supplierbillno'] ?? '').toString();
      final noB = (b['bill_no'] ?? b['billno'] ?? b['supplierbillno'] ?? '').toString();

      switch (_sortOption) {
        case 'Date (Newest)':
        case 'Purchase Only':
        case 'Debit Note Only':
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

    if (_expanded.length != filteredTransactions.length) {
      _expanded = List<bool>.filled(filteredTransactions.length, false, growable: true);
    }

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
                                  widget.supplier['name'] ?? 'Supplier',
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
                                            _formatCurrency(outstandingAmount),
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
              onRefresh: () async {
                await Future.delayed(const Duration(milliseconds: 300));
              },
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
                          _totalRow('Total bills ($purchaseTxnCount)', _formatCurrency(totalBillsAmount)),
                          const SizedBox(height: 10),
                          _totalRow('Total debit notes ($debitNoteTxnCount)', _formatCurrency(totalDebitNotes)),
                          const SizedBox(height: 10),
                          _totalRow('Gross bill amount', _formatCurrency(grossBillAmount)),
                          const SizedBox(height: 10),
                          _totalRow('Paid', _formatCurrency(totalPaidAmount)),
                          const SizedBox(height: 10),
                          const Divider(height: 1, color: Color(0xFFE5E7EB)),
                          const SizedBox(height: 10),
                          Builder(
                            builder: (context) {
                              final isPositive = outstandingAmount > 0.0001;
                              final isNegative = outstandingAmount < -0.0001;
                              final displayColor = isPositive
                                  ? const Color(0xFFDC2626)
                                  : isNegative
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFF0EA5E9);
                              return _totalRow(
                                isNegative ? 'Exceeding Amount' : 'Total outstanding',
                                _formatCurrency(isNegative ? outstandingAmount.abs() : outstandingAmount),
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
                                  _buildSortMenuItem('Purchase Only', Icons.filter_alt_rounded, _sortOption == 'Purchase Only'),
                                  _buildSortMenuItem('Debit Note Only', Icons.filter_alt_rounded, _sortOption == 'Debit Note Only'),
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
                          child: Text('No transaction data found for this supplier.', style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF64748B))),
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
                                  children: filteredTransactions.asMap().entries.map((entry) {
                                    final index = entry.key;
                                    final txn = entry.value;
                                    final typeText = txn['type']?.toString() ?? '-';
                                    final lowerType = typeText.toLowerCase();
                                    final amt = (txn['amount'] as num).toDouble();
                                    final paid = (txn['paid_amount'] as num?)?.toDouble() ?? 0.0;
                                    final balance = amt - paid;
                                    final isSettled = balance <= 0 || (amt > 0 && paid >= amt);
                                    final isReturn = lowerType.contains('return') || lowerType.contains('debit') || lowerType.contains('refund');
                                    final badgeLabel = isReturn ? 'DEBIT NOTES' : 'PURCHASE';
                                    final badgeColor = isReturn ? const Color(0xFFFFE7E7) : const Color(0xFFE0F7FF);
                                    final badgeTextColor = isReturn ? const Color(0xFFDC2626) : const Color(0xFF0277BD);
                                    final payments = (txn['payments'] as List<dynamic>?) ?? <dynamic>[];
                                    final isExpanded = _expanded[index];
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
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                  decoration: BoxDecoration(
                                                    color: badgeColor,
                                                    border: Border.all(color: badgeTextColor, width: 1),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    badgeLabel,
                                                    style: TextStyle(
                                                      fontFamily: 'monospace',
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w900,
                                                      color: badgeTextColor,
                                                    ),
                                                  ),
                                                ),
                                                Text(_formatDate(txn['date']), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569))),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              txn['bill_no']?.toString() ?? '-',
                                              style: const TextStyle(fontFamily: 'monospace', fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              children: [
                                                Expanded(child: Text('Amount', style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569)))),
                                                Text(_formatCurrency((txn['amount'] as num).toDouble()), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w800)),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            if (!isReturn) ...[
                                            GestureDetector(
                                              behavior: HitTestBehavior.translucent,
                                              onTap: () => setState(() => _expanded[index] = !isExpanded),
                                              child: Row(
                                                children: [
                                                  Row(children: [
                                                    Text('Paid', style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569))),
                                                    Icon(isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18, color: const Color(0xFF475569)),
                                                  ]),
                                                  const Spacer(),
                                                  Text(_formatCurrency((txn['paid_amount'] as num).toDouble()), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w800)),
                                                ],
                                              ),
                                            ),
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
                                                                  Container(height: 36, padding: const EdgeInsets.only(left: 12), alignment: Alignment.centerLeft, child: const Text('Payment', style: TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black))),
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
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment: Alignment.centerLeft,
                                                    child: Row(
                                                      children: [
                                                        Text('Due Date', style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569))),
                                                        const SizedBox(width: 8),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: isSettled
                                                                ? const Color(0xFFF0FDF4)
                                                                : ((txn['due_date'] != null && txn['due_date'].toString().isNotEmpty)
                                                                    ? const Color(0xFFEFF6FF)
                                                                    : const Color(0xFFF1F5F9)),
                                                            borderRadius: BorderRadius.circular(6),
                                                            border: Border.all(
                                                              color: isSettled
                                                                  ? const Color(0xFF86EFAC)
                                                                  : ((txn['due_date'] != null && txn['due_date'].toString().isNotEmpty)
                                                                      ? const Color(0xFFBFDBFE)
                                                                      : const Color(0xFFE2E8F0)),
                                                            ),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              if (isSettled) ...[
                                                                const Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF16A34A)),
                                                                const SizedBox(width: 4),
                                                              ],
                                                              Text(
                                                                isSettled ? 'Closed' : _formatDate(txn['due_date']),
                                                                style: TextStyle(
                                                                  fontFamily: 'monospace',
                                                                  fontSize: 12,
                                                                  fontWeight: FontWeight.w800,
                                                                  color: isSettled
                                                                      ? const Color(0xFF15803D)
                                                                      : ((txn['due_date'] != null && txn['due_date'].toString().isNotEmpty)
                                                                          ? const Color(0xFF1D4ED8)
                                                                          : const Color(0xFF64748B)),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                Material(
                                                  color: Colors.transparent,
                                                  child: InkWell(
                                                    borderRadius: BorderRadius.circular(8),
                                                    onTap: () => _showEditDueDateModal(context, txn, widget.supplier),
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: isSettled
                                                            ? const Color(0xFF16A34A).withValues(alpha: 0.1)
                                                            : const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                                                        borderRadius: BorderRadius.circular(8),
                                                        border: Border.all(
                                                          color: isSettled
                                                              ? const Color(0xFF16A34A).withValues(alpha: 0.3)
                                                              : const Color(0xFF0EA5E9).withValues(alpha: 0.3),
                                                        ),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Icon(
                                                            isSettled ? Icons.check_circle_rounded : Icons.edit_calendar_rounded,
                                                            size: 14,
                                                            color: isSettled ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
                                                          ),
                                                          const SizedBox(width: 4),
                                                          Text(
                                                            isSettled ? 'Settled' : 'Extend',
                                                            style: TextStyle(
                                                              fontFamily: 'monospace',
                                                              fontSize: 11.5,
                                                              fontWeight: FontWeight.w800,
                                                              color: isSettled ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            ],
                                            const Divider(thickness: 1, color: Color(0xFFE5E7EB)),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    isReturn ? 'Debit Note' : 'Outstanding',
                                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569), fontWeight: FontWeight.w700),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Text(
                                                  _formatCurrency(isReturn ? (txn['amount'] as num).toDouble() : balance),
                                                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0EA5E9)),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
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
      crossAxisAlignment: CrossAxisAlignment.center,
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