import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/frontlly_coin_badge.dart';

class CompanyDetailScreen extends StatefulWidget {
  final int companyId;
  final String companyName;
  final int supplierUserId;

  const CompanyDetailScreen({
    super.key,
    required this.companyId,
    required this.companyName,
    required this.supplierUserId,
  });

  @override
  State<CompanyDetailScreen> createState() => _CompanyDetailScreenState();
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

class _CompanyDetailScreenState extends State<CompanyDetailScreen> {
  List<Map<String, dynamic>> _companyBills = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchText = '';
  String _sortOption = 'Date (Newest)';
  late List<bool> _expanded;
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
    _loadBills();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  Future<void> _loadBills() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final allBills = await ApiService.fetchSupplierBills(widget.supplierUserId);
      if (mounted) {
        setState(() {
          _companyBills = allBills.where((b) => _parseInt(b['company_id'] ?? b['companyid']) == widget.companyId).toList();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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

  void _showCommitmentRoadmapModal(BuildContext context, Map<String, dynamic> txn) async {
    final billNo = (txn['bill_no'] ?? '').toString();
    final billId = txn['id'] is int ? txn['id'] as int : int.tryParse(txn['id']?.toString() ?? '');
    final currentDueStr = (txn['due_date'] ?? txn['date'] ?? '').toString();

    final amt = (txn['amount'] as num?)?.toDouble() ?? 0.0;
    final paid = (txn['paid_amount'] as num?)?.toDouble() ?? 0.0;
    final balance = (txn['balance'] as num?)?.toDouble() ?? (amt - paid);
    final isSettled = balance <= 0 || (amt > 0 && paid >= amt);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final bottomInset = MediaQuery.of(ctx).padding.bottom;

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.75,
            ),
            padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle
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
                const SizedBox(height: 16),
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Commitment Roadmap',
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: -0.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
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
                                    'CLOSED',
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
                                ? 'Bill #$billNo • Outstanding: ₹0.00 (Settled)'
                                : 'Bill #$billNo • Current Due: ${_formatDate(currentDueStr)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isSettled ? const Color(0xFF15803D) : const Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => Navigator.pop(modalCtx),
                      icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Settlement Banner if balance is 0
                if (isSettled)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Commitment Cycle Closed',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: Color(0xFF14532D),
                                ),
                              ),
                              Text(
                                'Receipts match bill total. All dues cleared.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF166534),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'PAID',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w900,
                              fontSize: 10.5,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Commitments List / Timeline
                Expanded(
                  child: FutureBuilder<List<dynamic>>(
                    future: ApiService.fetchBillCommitments(billNo, billId: billId),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(color: Color(0xFF0EA5E9)),
                        );
                      }

                      final commitments = snapshot.data ?? [];

                      if (commitments.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 60,
                                  height: 60,
                                  decoration: BoxDecoration(
                                    color: isSettled
                                        ? const Color(0xFFDCFCE7)
                                        : const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    isSettled ? Icons.check_circle_rounded : Icons.event_available_rounded,
                                    size: 32,
                                    color: isSettled ? const Color(0xFF16A34A) : const Color(0xFF0EA5E9),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  isSettled ? 'Bill Fully Settled' : 'No Extension History',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final int totalCount = isSettled ? commitments.length + 1 : commitments.length;

                      final int totalTokensGained = commitments.asMap().entries.fold<int>(0, (sum, entry) {
                        final idx = entry.key;
                        final c = entry.value;
                        final int t = (c.coinsDeducted != null && c.coinsDeducted! > 0)
                            ? c.coinsDeducted!
                            : CommitmentService.calcPremiumExtensionTokens(billAmount: amt, existingExtensionCount: idx);
                        return sum + t;
                      });

                      return Column(
                        children: [
                          // Top Summary Box showing Tokens Gained
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Column(
                                  children: [
                                    Text(
                                      '₹ ${balance.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text('Balance Due', style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                  ],
                                ),
                                Container(width: 1, height: 26, color: const Color(0xFFE2E8F0)),
                                Column(
                                  children: [
                                    Text(
                                      '${commitments.length}',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text('Extensions', style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                  ],
                                ),
                                Container(width: 1, height: 26, color: const Color(0xFFE2E8F0)),
                                Column(
                                  children: [
                                    Text(
                                      '+$totalTokensGained',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF15803D)),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text('Tokens Gained', style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView.builder(
                              itemCount: totalCount,
                              itemBuilder: (context, index) {
                          // If settled, the 0th item is the "Bill Settled" closing milestone
                          if (isSettled && index == 0) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Column(
                                  children: [
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF16A34A),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFFBBF7D0),
                                          width: 3,
                                        ),
                                      ),
                                      child: const Center(
                                        child: Icon(Icons.check_rounded, size: 12, color: Colors.white),
                                      ),
                                    ),
                                    if (commitments.isNotEmpty)
                                      Container(
                                        width: 2,
                                        height: 90,
                                        color: const Color(0xFFBBF7D0),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 14),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0FDF4),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFF86EFAC),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF16A34A),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'SETTLED • CLOSED',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                            ),
                                            const Text(
                                              'Outstanding: ₹0.00',
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 11.5,
                                                color: Color(0xFF15803D),
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        const Text(
                                          'Bill Fully Cleared',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF14532D),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'All receipts received against this bill. Commitment closed.',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF166534),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }

                          final actualIndex = isSettled ? index - 1 : index;
                          final c = commitments[actualIndex];
                          final isFirst = index == 0;
                          final isLast = index == totalCount - 1;
                          final extDays = c.extensionDays > 0 ? c.extensionDays : 0;
                          final newDue = _formatDate(c.newDueDate);
                          final createdAt = _formatDate(c.createdAt);
                          final narration = c.narration.isNotEmpty ? c.narration : 'Extension requested';

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Timeline axis
                              Column(
                                children: [
                                  Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: isFirst ? const Color(0xFF0EA5E9) : const Color(0xFFE2E8F0),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isFirst ? const Color(0xFFBAE6FD) : Colors.white,
                                        width: 3,
                                      ),
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: isFirst ? Colors.white : const Color(0xFF64748B),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!isLast)
                                    Container(
                                      width: 2,
                                      height: 90,
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 14),

                              // Content Card
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 14),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: isFirst ? const Color(0xFFF0F9FF) : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isFirst ? const Color(0xFFBAE6FD) : const Color(0xFFE2E8F0),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0284C7),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '+$extDays Days Extension',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            createdAt,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFF64748B),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      // Tokens Gained Badge for Supplier
                                      Builder(
                                        builder: (context) {
                                          final int gainedTokens = (c.coinsDeducted != null && c.coinsDeducted! > 0)
                                              ? c.coinsDeducted!
                                              : CommitmentService.calcPremiumExtensionTokens(billAmount: amt, existingExtensionCount: actualIndex);
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 6),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                              decoration: BoxDecoration(
                                                color: gainedTokens > 0 ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: gainedTokens > 0 ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const FrontllyCoinIcon(size: 14, isPremium: true),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    '+$gainedTokens Premium Tokens Gained',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w800,
                                                      color: gainedTokens > 0 ? const Color(0xFF15803D) : const Color(0xFF64748B),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          const Text(
                                            'Promised Date: ',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF475569),
                                            ),
                                          ),
                                          Text(
                                            newDue,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFE2E8F0)),
                                        ),
                                        child: Text(
                                          '"$narration"',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                            color: Color(0xFF334155),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  },
),
);
    _loadBills();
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

  Widget _buildHeader(double topInset, {double? totalOutstanding}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, topInset + 14, 20, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        border: Border(
          bottom: BorderSide(
            color: (_showOutstandingInHeader && totalOutstanding != null)
                ? const Color(0xFFE2E8F0)
                : Colors.transparent,
            width: 1.2,
          ),
        ),
      ),
      child: Row(
        children: [
          const AppBackButton(),
          const SizedBox(width: 14),
          Expanded(
            child: SizedBox(
              height: 54,
              child: Stack(
                alignment: Alignment.centerRight,
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'COMPANY DETAILS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF64748B),
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.only(right: _showOutstandingInHeader ? 125 : 0),
                            child: Text(
                              widget.companyName,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1E293B),
                                letterSpacing: -0.8,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (totalOutstanding != null)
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    if (_isLoading) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          body: Column(
            children: [
              _buildHeader(topInset),
              const Expanded(child: Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9))))),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          body: Column(
            children: [
              _buildHeader(topInset),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.cloud_off_rounded, color: Colors.redAccent, size: 40),
                      const SizedBox(height: 12),
                      Text(_errorMessage!, style: const TextStyle(fontSize: 15, color: Color(0xFF475569))),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(onPressed: _loadBills, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final transactions = <Map<String, dynamic>>[];
    final paymentSources = _companyBills;
    for (final entry in _companyBills) {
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
      final isReturn = entryType.contains('return') || entryType.contains('credit') || entryType.contains('refund') || entryType.contains('debit');
      final paidVal = isReturn ? 0.0 : (paymentsSum > 0 ? paymentsSum : (double.tryParse(entry['paid_amount']?.toString() ?? '') ?? 0.0));
      final balanceVal = amountVal - paidVal;

      transactions.add({
        ...entry,
        'amount': amountVal,
        'paid_amount': paidVal,
        'balance': balanceVal,
        'payments': matchedPayments,
      });
    }
    final saleTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      return !(typeText.contains('debit') || typeText.contains('return') || typeText.contains('credit') || typeText.contains('refund'));
    }).toList();
    final returnTransactions = transactions.where((entry) {
      final typeText = (entry['type'] ?? '').toString().toLowerCase();
      return typeText.contains('debit') || typeText.contains('return') || typeText.contains('credit') || typeText.contains('refund');
    }).toList();

    final totalBillsAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (double.tryParse(entry['amount']?.toString() ?? '') ?? 0.0));
    final totalCreditNotes = returnTransactions.fold<double>(0.0, (sum, entry) => sum + (double.tryParse(entry['amount']?.toString() ?? '') ?? 0.0));
    final grossBillAmount = totalBillsAmount - totalCreditNotes;
    final totalPaidAmount = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (double.tryParse(entry['paid_amount']?.toString() ?? '') ?? 0.0));
    final totalBillsBalance = saleTransactions.fold<double>(0.0, (sum, entry) => sum + (double.tryParse(entry['balance']?.toString() ?? '') ?? 0.0));
    final totalOutstanding = totalBillsBalance - totalCreditNotes;
    final saleTxnCount = saleTransactions.length;
    final creditNoteTxnCount = returnTransactions.length;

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
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          body: Column(
          children: [
            _buildHeader(topInset, totalOutstanding: totalOutstanding),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadBills,
                color: const Color(0xFF0EA5E9),
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    // Totals & Calculations Card (scrolls upward)
                    SliverToBoxAdapter(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 16),
                        margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 4))],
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
                            _totalRow('Total debit notes ($creditNoteTxnCount)', _formatCurrency(totalCreditNotes)),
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
                                // Supplier login perspective:
                                // Outstanding (positive) = GREEN (company owes the supplier — good for supplier)
                                // Exceeding (negative) = RED (company overpaid the supplier)
                                final displayColor = isPositive
                                    ? const Color(0xFF16A34A)   // GREEN: company owes supplier
                                    : isNegative
                                        ? const Color(0xFFDC2626) // RED: supplier was overpaid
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

                    // Search & Filter Bar (sticky / fixed to top when scrolled)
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
                                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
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
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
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

                    // Transactions Sliver
                    SliverToBoxAdapter(
                    child: filteredTransactions.isEmpty
                        ? Column(
                            children: const [
                        SizedBox(height: 80),
                        Center(child: Text('No transaction data found for this company.', style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF64748B)))),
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
                                    final lowerType = typeText.toLowerCase();
                                    final amount = double.tryParse(txn['amount']?.toString() ?? '') ?? 0.0;
                                    final paid = double.tryParse(txn['paid_amount']?.toString() ?? '') ?? 0.0;
                                    final balance = amount - paid;
                                    final isReturn = lowerType.contains('debit') || lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund');
                                    final payments = (txn['payments'] as List<dynamic>?) ?? <dynamic>[];
                                    final isExpanded = _expanded[index];

                                    String badgeLabel = '';
                                    Color badgeColor = const Color(0xFFE0F7FF);       
                                    Color badgeTextColor = const Color(0xFF0277BD);   
                                    if (lowerType.contains('debit') || lowerType.contains('return') || lowerType.contains('credit') || lowerType.contains('refund')) {
                                      badgeLabel = 'DEBIT NOTE';
                                      badgeColor = const Color(0xFFFEF2F2);
                                      badgeTextColor = const Color(0xFFB91C1C);
                                    } else {
                                      badgeLabel = 'BILL';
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
                                            Row(
                                              children: [
                                                Expanded(child: Text('Amount', style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569)))),
                                                Text(_formatCurrency(amount), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w800)),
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
                                                  Text(_formatCurrency(paid), style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w800)),
                                                ],
                                              ),
                                            ),
                                            AnimatedCrossFade(
                                              firstChild: const SizedBox.shrink(),
                                              secondChild: Container(
                                                margin: const EdgeInsets.only(top: 12, bottom: 8),
                                                decoration: BoxDecoration(
                                                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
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
                                                              }),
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
                                                                _formatCurrency((double.tryParse(r['amount']?.toString() ?? '') ?? 0.0)),
                                                                style: const TextStyle(fontFamily: 'monospace'),
                                                              ),
                                                            ),
                                                          );
                                                        }),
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
                                            Builder(
                                              builder: (context) {
                                                final amt = (txn['amount'] as num?)?.toDouble() ?? 0.0;
                                                final paid = (txn['paid_amount'] as num?)?.toDouble() ?? 0.0;
                                                final balance = (txn['balance'] as num?)?.toDouble() ?? (amt - paid);
                                                final isSettled = balance <= 0 || (amt > 0 && paid >= amt);

                                                final rawDue = txn['due_date'] ?? txn['duedate'] ?? txn['bill_due_date'];
                                                final hasDue = rawDue != null && rawDue.toString().trim().isNotEmpty && rawDue.toString().trim() != '-';
                                                final dueStr = isSettled
                                                    ? 'Closed'
                                                    : (hasDue ? _formatDate(rawDue) : _formatDate(txn['date']));
                                                final isExtended = !isSettled && hasDue && rawDue.toString().trim() != (txn['date'] ?? '').toString().trim();

                                                return Row(
                                                  children: [
                                                    Expanded(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment.centerLeft,
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            const Text('Due Date', style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFF475569))),
                                                            const SizedBox(width: 8),
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                              decoration: BoxDecoration(
                                                                color: isSettled
                                                                    ? const Color(0xFFF0FDF4)
                                                                    : (isExtended ? const Color(0xFFF0FDF4) : const Color(0xFFEFF6FF)),
                                                                borderRadius: BorderRadius.circular(6),
                                                                border: Border.all(
                                                                  color: isSettled
                                                                      ? const Color(0xFF86EFAC)
                                                                      : (isExtended ? const Color(0xFFBBF7D0) : const Color(0xFFBFDBFE)),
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
                                                                    dueStr,
                                                                    style: TextStyle(
                                                                      fontFamily: 'monospace',
                                                                      fontSize: 12,
                                                                      fontWeight: FontWeight.w800,
                                                                      color: (isSettled || isExtended)
                                                                          ? const Color(0xFF15803D)
                                                                          : const Color(0xFF1D4ED8),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Material(
                                                      color: Colors.transparent,
                                                      child: InkWell(
                                                        borderRadius: BorderRadius.circular(8),
                                                        onTap: () => _showCommitmentRoadmapModal(context, txn),
                                                        child: Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                                                          decoration: BoxDecoration(
                                                            color: isSettled
                                                                ? const Color(0xFF10B981).withValues(alpha: 0.1)
                                                                : const Color(0xFF0284C7).withValues(alpha: 0.1),
                                                            borderRadius: BorderRadius.circular(8),
                                                            border: Border.all(
                                                              color: isSettled
                                                                  ? const Color(0xFF10B981).withValues(alpha: 0.3)
                                                                  : const Color(0xFF0284C7).withValues(alpha: 0.3),
                                                            ),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              Icon(
                                                                isSettled ? Icons.verified_rounded : Icons.timeline_rounded,
                                                                size: 13,
                                                                color: isSettled ? const Color(0xFF059669) : const Color(0xFF0284C7),
                                                              ),
                                                              const SizedBox(width: 4),
                                                              Text(
                                                                'History',
                                                                style: TextStyle(
                                                                  fontFamily: 'monospace',
                                                                  fontSize: 11,
                                                                  fontWeight: FontWeight.w800,
                                                                  color: isSettled ? const Color(0xFF059669) : const Color(0xFF0284C7),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                );
                                              },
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
                                                  _formatCurrency(isReturn ? amount : balance),
                                                  style: TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w900,
                                                    // Supplier perspective: balance > 0 = GREEN (company owes supplier), balance <= 0 = RED or blue
                                                    color: isReturn
                                                        ? const Color(0xFF0EA5E9)
                                                        : (balance > 0.0001
                                                            ? const Color(0xFF16A34A)   // GREEN: company owes supplier
                                                            : (balance < -0.0001
                                                                ? const Color(0xFFDC2626) // RED: supplier overpaid
                                                                : const Color(0xFF0EA5E9))),
                                                  ),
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
