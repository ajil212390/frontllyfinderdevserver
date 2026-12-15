import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import '../commitments/commitments_screen.dart';
import 'quick_extension_sheet.dart';

enum _BillFilter { all, today, upcoming, overdue, settled }

class CompanyBillsScreen extends StatefulWidget {
  final int companyId;
  final String companyName;
  final int supplierId;
  final String? supplierName;
  final int? executiveId;
  final int? managerId;

  const CompanyBillsScreen({
    super.key,
    required this.companyId,
    required this.companyName,
    required this.supplierId,
    this.supplierName,
    this.executiveId,
    this.managerId,
  });

  @override
  State<CompanyBillsScreen> createState() => _CompanyBillsScreenState();
}

class _CompanyBillsScreenState extends State<CompanyBillsScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<CommitmentItem> _allCommitments = [];
  List<Map<String, dynamic>> _rawBills = [];

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _BillFilter _activeFilter = _BillFilter.all;

  static const Color _bgScreen = Color(0xFFF8FAFC);
  static const Color _primarySkyDark = Color(0xFF0284C7);
  static const Color _borderSky = Color(0xFFBAE6FD);

  @override
  void initState() {
    super.initState();
    _loadBills();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  Future<void> _loadBills() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Fetch bills from SupplierService for this supplier
      final allSupplierBills = await ApiService.fetchSupplierBills(widget.supplierId);

      // STRICT filter: ONLY bills belonging to this specific company
      final compBills = allSupplierBills.where((b) {
        final cid = _parseInt(b['company_id'] ?? b['companyid']);
        return cid == widget.companyId;
      }).toList();

      // Aggregate commitments & extension history for each of this company's bills
      final items = await CommitmentService.fetchAggregatedCommitments(
        userId: widget.companyId,
        mode: CommitmentMode.company,
        initialBills: compBills,
      );

      if (mounted) {
        setState(() {
          _rawBills = compBills;
          _allCommitments = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  List<CommitmentItem> get _filteredCommitments {
    List<CommitmentItem> list = _allCommitments;

    // Apply Filter Tab
    switch (_activeFilter) {
      case _BillFilter.all:
        break;
      case _BillFilter.today:
        list = list.where((item) => item.isDueToday && !item.isSettled).toList();
        break;
      case _BillFilter.upcoming:
        list = list.where((item) => !item.isDueToday && !item.isOverdue && !item.isSettled).toList();
        break;
      case _BillFilter.overdue:
        list = list.where((item) => item.isOverdue && !item.isSettled).toList();
        break;
      case _BillFilter.settled:
        list = list.where((item) => item.isSettled).toList();
        break;
    }

    // Apply Search Query
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      list = list.where((item) {
        final bNo = item.billNo.toLowerCase();
        final narration = item.narration.toLowerCase();
        final party = item.partyName.toLowerCase();
        final amt = item.balance.toStringAsFixed(2);
        final total = item.totalAmount.toStringAsFixed(2);
        return bNo.contains(q) ||
            narration.contains(q) ||
            party.contains(q) ||
            amt.contains(q) ||
            total.contains(q);
      }).toList();
    }

    return list;
  }

  String _formatCurrency(double amount) {
    if (amount == 0) return '0.00';
    final parts = amount.toStringAsFixed(2).split('.');
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final intPart = parts[0].replaceAllMapped(reg, (Match m) => '${m[1]},');
    return '$intPart.${parts[1]}';
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '-';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  Map<String, dynamic>? _findRawBill(CommitmentItem item) {
    for (final b in _rawBills) {
      final bNo = (b['bill_no'] ?? b['supplierbillno'] ?? b['billno'] ?? '').toString().trim();
      final id = b['id'] ?? b['supplierbillid'];
      if ((item.billId != null && id == item.billId) || bNo == item.billNo) {
        return b;
      }
    }
    return null;
  }

  void _showRoadmap(CommitmentItem item) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => CommitmentRoadmapBottomSheet(
        item: item,
        mode: CommitmentMode.company,
        onOpenExtend: !item.isSettled
            ? () {
                Navigator.pop(modalCtx);
                _openQuickExtension(item);
              }
            : null,
      ),
    );
  }

  void _openQuickExtension(CommitmentItem item) {
    HapticFeedback.selectionClick();
    final rawBill = Map<String, dynamic>.from(_findRawBill(item) ?? {
      'id': item.billId,
      'bill_no': item.billNo,
      'amount': item.totalAmount,
      'balance': item.balance,
      'due_date': item.currentDueDate.toIso8601String().split('T').first,
      'company_id': widget.companyId,
    });
    rawBill['extension_count'] = item.history.length;
    rawBill['extensions_count'] = item.history.length;
    rawBill['commitment_count'] = item.history.length;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuickExtensionSheet(
        companyId: widget.companyId,
        companyName: widget.companyName,
        supplierId: widget.supplierId,
        bill: rawBill,
        allPendingBills: _rawBills,
        onExtensionSuccess: () {
          _loadBills();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final displayedList = _filteredCommitments;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _bgScreen,
        body: Column(
          children: [
            // ── Top Navigation Bar ──
            Container(
              padding: EdgeInsets.fromLTRB(16, topInset + 8, 16, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  const AppBackButton(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.companyName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                            letterSpacing: -0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          widget.supplierName != null && widget.supplierName!.isNotEmpty
                              ? '${widget.supplierName!} • Supplier Invoices'
                              : 'Supplier Invoices & Commitments',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  // Refresh button
                  IconButton(
                    onPressed: _loadBills,
                    icon: const Icon(Icons.refresh_rounded, color: _primarySkyDark, size: 22),
                    tooltip: 'Refresh Bills',
                  ),
                ],
              ),
            ),

            // ── Main Content Area ──
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(strokeWidth: 2.5, color: _primarySkyDark),
                          SizedBox(height: 14),
                          Text(
                            'Loading store bills & commitments...',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    )
                  : _errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 48),
                                const SizedBox(height: 12),
                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  onPressed: _loadBills,
                                  icon: const Icon(Icons.refresh_rounded, size: 16),
                                  label: const Text('Retry'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _primarySkyDark,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _loadBills,
                          color: _primarySkyDark,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                            children: [
                              // ── 1. Search Bar ──
                              _buildSearchBar(),
                              const SizedBox(height: 12),

                              // ── 3. Filter Pills (Like Message Screen) ──
                              _buildFilterPills(),
                              const SizedBox(height: 16),

                              // ── 4. Bills List ──
                              if (displayedList.isEmpty)
                                _buildEmptyState()
                              else
                                ...displayedList.map((item) => _buildBillCard(item)),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Search Bar ──
  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A),
        ),
        onChanged: (val) {
          setState(() => _searchQuery = val);
        },
        decoration: InputDecoration(
          hintText: 'Search by bill #, amount, narration...',
          hintStyle: const TextStyle(
            fontSize: 13,
            color: Color(0xFF94A3B8),
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF94A3B8)),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
    );
  }

  // ── Filter Pills (Without Counts) ──
  Widget _buildFilterPills() {
    final pills = [
      ('All', _BillFilter.all),
      ('Due Today', _BillFilter.today),
      ('Upcoming', _BillFilter.upcoming),
      ('Overdue', _BillFilter.overdue),
      ('Settled', _BillFilter.settled),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: pills.map((p) {
          final isSelected = _activeFilter == p.$2;
          final label = p.$1;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _activeFilter = p.$2);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8.5),
                decoration: BoxDecoration(
                  color: isSelected ? _primarySkyDark : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? _primarySkyDark : const Color(0xFFE2E8F0),
                    width: 1.2,
                  ),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: _primarySkyDark.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                  ],
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Bill Card (Roadmap + Extension Button) ──
  Widget _buildBillCard(CommitmentItem item) {
    final bool isSettled = item.isSettled;
    final bool isDueToday = item.isDueToday;
    final bool isOverdue = item.isOverdue;

    Color badgeBg;
    Color badgeBorder;
    Color badgeText;
    String badgeLabel;
    IconData badgeIcon;

    if (isSettled) {
      badgeBg = const Color(0xFFECFDF5);
      badgeBorder = const Color(0xFFA7F3D0);
      badgeText = const Color(0xFF059669);
      badgeLabel = 'Settled';
      badgeIcon = Icons.check_circle_outline_rounded;
    } else if (isDueToday) {
      badgeBg = const Color(0xFFFFFBEB);
      badgeBorder = const Color(0xFFFDE68A);
      badgeText = const Color(0xFFD97706);
      badgeLabel = 'Due Today';
      badgeIcon = Icons.schedule_rounded;
    } else if (isOverdue) {
      final days = item.daysDifference.abs();
      badgeBg = const Color(0xFFFEF2F2);
      badgeBorder = const Color(0xFFFECACA);
      badgeText = const Color(0xFFDC2626);
      badgeLabel = 'Overdue ($days d)';
      badgeIcon = Icons.warning_amber_rounded;
    } else {
      final days = item.daysDifference;
      badgeBg = const Color(0xFFF0F9FF);
      badgeBorder = const Color(0xFFBAE6FD);
      badgeText = const Color(0xFF0284C7);
      badgeLabel = 'In $days d';
      badgeIcon = Icons.event_available_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Row ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Bill No Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Bill #${item.billNo}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                // Status Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: badgeBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(badgeIcon, size: 13, color: badgeText),
                      const SizedBox(width: 4),
                      Text(
                        badgeLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: badgeText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: Color(0xFFF1F5F9)),

          // ── Financial Breakdown Row ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                // Balance Column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BALANCE DUE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '₹${_formatCurrency(item.balance)}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: item.balance > 0 ? const Color(0xFF0F172A) : const Color(0xFF16A34A),
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                // Total Bill
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'TOTAL BILL',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '₹${_formatCurrency(item.totalAmount)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Due Date & Milestones Block ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_note_rounded, size: 16, color: _primarySkyDark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        children: [
                          const TextSpan(
                            text: 'Due: ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                          TextSpan(
                            text: _formatDate(item.currentDueDate),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          if (item.hasCommitmentExtension && item.originalDueDate != null) ...[
                            TextSpan(
                              text: ' (Was: ${_formatDate(item.originalDueDate)})',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF94A3B8),
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (item.hasCommitmentExtension)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${item.history.length} extended',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: _primarySkyDark,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Narration if available
          if (item.narration.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Text(
                'Note: ${item.narration}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                  fontStyle: FontStyle.italic,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),

          // ── Action Footer (Roadmap + Extend Button) ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                // 1. Roadmap Button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showRoadmap(item),
                    icon: const Icon(Icons.timeline_rounded, size: 16),
                    label: const Text('Roadmap', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primarySkyDark,
                      side: const BorderSide(color: _borderSky, width: 1.2),
                      backgroundColor: const Color(0xFFF0F9FF),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // 2. Extend Due Date or Settled Badge
                if (!isSettled)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _openQuickExtension(item),
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: _primarySkyDark.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.edit_calendar_rounded, size: 15, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              'Extend Due Date',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: Container(
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFA7F3D0), width: 1.2),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_rounded, size: 15, color: Color(0xFF059669)),
                          SizedBox(width: 6),
                          Text(
                            'Fully Settled',
                            style: TextStyle(
                              color: Color(0xFF059669),
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Icon(Icons.receipt_long_outlined, size: 30, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 14),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No bills match "$_searchQuery"'
                  : _activeFilter == _BillFilter.all
                      ? 'No bills found for ${widget.companyName}'
                      : 'No ${_activeFilter.name} bills found',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Try searching with a different bill number or keyword'
                  : 'All transactions with this supplier will appear here.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
