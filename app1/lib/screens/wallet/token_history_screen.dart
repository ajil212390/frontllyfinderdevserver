import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/wallet_service.dart';
import '../../widgets/app_back_button.dart';

/// Official Frontlly Token History & Passbook Screen
/// Built strictly to match COLOR_PALETTE.md with a clean, direct header and no bulky cards.
class TokenHistoryScreen extends StatefulWidget {
  final UserRole role;
  final int userId;
  final String userName;
  final TokenType? initialTokenType;

  const TokenHistoryScreen({
    super.key,
    required this.role,
    required this.userId,
    required this.userName,
    this.initialTokenType,
  });

  @override
  State<TokenHistoryScreen> createState() => _TokenHistoryScreenState();
}

enum _TxFilter { all, credit, debit }

class _TokenHistoryScreenState extends State<TokenHistoryScreen> {
  // Theme Tokens strictly from COLOR_PALETTE.md
  static const Color _bg = Color(0xFFF8FAFC); // Slate 50
  static const Color _cardBorder = Color(0xFFCBD5E1); // Slate 300
  static const Color _subtleBorder = Color(0xFFE2E8F0); // Slate 200
  static const Color _textPrimary = Color(0xFF0F172A); // Slate 900
  static const Color _textSecondary = Color(0xFF64748B); // Slate 500
  static const Color _textMuted = Color(0xFF94A3B8); // Slate 400
  static const Color _successGreen = Color(0xFF16A34A); // Success Text
  static const Color _successBg = Color(0xFFDCFCE7); // Success Soft Fill
  static const Color _primarySky = Color(0xFF0EA5E9); // Sky 500
  static const Color _primarySkyDark = Color(0xFF0284C7); // Sky 600

  late TokenType _selectedTokenType;
  _TxFilter _selectedFilter = _TxFilter.all;
  bool _isLoading = true;
  List<WalletTransaction> _transactions = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialTokenType != null) {
      _selectedTokenType = widget.initialTokenType!;
    } else if (widget.role == UserRole.supplier) {
      _selectedTokenType = TokenType.premium;
    } else {
      _selectedTokenType = TokenType.standard;
    }
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final txList = await WalletService.getTransactions(
        role: widget.role,
        id: widget.userId,
      );

      if (mounted) {
        setState(() {
          _transactions = txList;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<WalletTransaction> get _filteredTransactions {
    return _transactions.where((tx) {
      if (widget.role == UserRole.enduser && tx.tokenType == TokenType.premium) {
        return false;
      }
      if (widget.role == UserRole.company && tx.tokenType != _selectedTokenType) {
        return false;
      }
      if (widget.role == UserRole.supplier && tx.tokenType != _selectedTokenType) {
        return false;
      }

      switch (_selectedFilter) {
        case _TxFilter.all:
          return true;
        case _TxFilter.credit:
          return tx.amount > 0;
        case _TxFilter.debit:
          return tx.amount < 0;
      }
    }).toList();
  }

  String _formatNumber(int n) {
    return n.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
  }

  @override
  Widget build(BuildContext context) {
    final bool isCompany = widget.role == UserRole.company;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Sleek Top Navigation Header with Integrated Balance
            _buildTopAppBar(),

            // 2. Scrollable Body
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: _primarySky))
                  : RefreshIndicator(
                      onRefresh: _loadData,
                      color: _primarySky,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        slivers: [
                          // A. Company Dual-Token Tabs (Segmented Capsule without icons)
                          if (isCompany)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9), // Slate 100
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _subtleBorder,
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      _buildCapsuleTab(
                                        label: 'Standard Tokens',
                                        tokenType: TokenType.standard,
                                      ),
                                      const SizedBox(width: 4),
                                      _buildCapsuleTab(
                                        label: 'Premium Tokens (B2B)',
                                        tokenType: TokenType.premium,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                          // B. Activity Stream Header & Filter Chips
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(16, isCompany ? 4 : 12, 16, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Text(
                                            'TRANSACTIONS',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569),
                                              letterSpacing: 1.1,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF1F5F9),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: _subtleBorder),
                                            ),
                                            child: Text(
                                              '${_filteredTransactions.length}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: _textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        isCompany
                                            ? (_selectedTokenType == TokenType.premium ? 'B2B Passbook' : 'B2C Passbook')
                                            : 'Passbook',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: _textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    height: 42,
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9), // Slate 100
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: _subtleBorder, width: 1.2),
                                    ),
                                    child: Row(
                                      children: [
                                        _buildFilterTab(
                                          label: 'All',
                                          filter: _TxFilter.all,
                                          icon: Icons.layers_outlined,
                                        ),
                                        const SizedBox(width: 3),
                                        _buildFilterTab(
                                          label: 'Incoming',
                                          filter: _TxFilter.credit,
                                          icon: Icons.arrow_downward_rounded,
                                        ),
                                        const SizedBox(width: 3),
                                        _buildFilterTab(
                                          label: 'Outgoing',
                                          filter: _TxFilter.debit,
                                          icon: Icons.arrow_upward_rounded,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // C. Transaction List or Empty State (Smooth fade transition without layout jitter)
                          SliverToBoxAdapter(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              switchInCurve: Curves.easeOut,
                              switchOutCurve: Curves.easeIn,
                              child: KeyedSubtree(
                                key: ValueKey('${_selectedTokenType.name}_${_selectedFilter.name}_${_filteredTransactions.length}'),
                                child: _filteredTransactions.isEmpty
                                    ? Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 40),
                                        child: _buildEmptyState(),
                                      )
                                    : Padding(
                                        padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + MediaQuery.of(context).padding.bottom),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(color: _cardBorder, width: 1.2),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(alpha: 0.03),
                                                blurRadius: 10,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(16),
                                            child: ListView.separated(
                                              shrinkWrap: true,
                                              physics: const NeverScrollableScrollPhysics(),
                                              padding: const EdgeInsets.symmetric(vertical: 4),
                                              itemCount: _filteredTransactions.length,
                                              separatorBuilder: (context, index) => const Divider(
                                                height: 1,
                                                thickness: 1,
                                                color: _subtleBorder,
                                                indent: 68,
                                              ),
                                              itemBuilder: (context, index) {
                                                final tx = _filteredTransactions[index];
                                                return _buildTransactionTile(tx);
                                              },
                                            ),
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
    );
  }

  // --- Top App Bar ---
  Widget _buildTopAppBar() {
    return Container(
      color: _bg,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const AppBackButton(),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: const [
                Text(
                  'PASSBOOK',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: _primarySkyDark,
                    letterSpacing: 1.3,
                  ),
                ),
                SizedBox(height: 1),
                Text(
                  'Token History',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: _textPrimary,
                    letterSpacing: -0.5,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- Capsule Tab Builder (Segmented Dual-Token Control) ---
  Widget _buildCapsuleTab({
    required String label,
    required TokenType tokenType,
  }) {
    final isSelected = _selectedTokenType == tokenType;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_selectedTokenType != tokenType) {
            HapticFeedback.selectionClick();
            setState(() => _selectedTokenType = tokenType);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? const Color(0xFFCBD5E1).withValues(alpha: 0.8) : Colors.transparent,
              width: 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 5,
                      offset: const Offset(0, 1.5),
                    )
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? _textPrimary : _textSecondary,
              letterSpacing: -0.1,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  // --- Filter Tab (Seamless Segmented Pill Control without Jitter) ---
  Widget _buildFilterTab({
    required String label,
    required _TxFilter filter,
    required IconData icon,
  }) {
    final isSelected = _selectedFilter == filter;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_selectedFilter != filter) {
            HapticFeedback.selectionClick();
            setState(() => _selectedFilter = filter);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? _primarySkyDark : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: isSelected ? _primarySkyDark : Colors.transparent,
              width: 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: _primarySkyDark.withOpacity(0.22),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    )
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected ? Colors.white : const Color(0xFF64748B),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? Colors.white : const Color(0xFF475569),
                  letterSpacing: -0.1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Modern Fintech Transaction Tile ---
  Widget _buildTransactionTile(WalletTransaction tx) {
    final bool isCredit = tx.amount > 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Circular Direction Indicator
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isCredit ? _successBg : const Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isCredit ? Icons.call_received_rounded : Icons.call_made_rounded,
              size: 18,
              color: isCredit ? _successGreen : const Color(0xFF475569),
            ),
          ),
          const SizedBox(width: 12),

          // Transaction Narration & Meta
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.reason.isNotEmpty
                      ? tx.reason
                      : (isCredit ? 'Tokens Added' : 'Tokens Used'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (tx.referenceId != null && tx.referenceId!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: _subtleBorder, width: 0.8),
                        ),
                        child: Text(
                          tx.referenceId!,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                    Text(
                      _formatTxDate(tx.timestamp),
                      style: const TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Amount & Status
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                isCredit ? '+ ${_formatNumber(tx.amount)}' : '- ${_formatNumber(tx.amount.abs())}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: isCredit ? _successGreen : _textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Completed',
                style: TextStyle(
                  fontSize: 11,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Empty State ---
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(color: _subtleBorder, width: 1.2),
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                size: 28,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'No transactions recorded yet',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your incoming and outgoing token activity will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: _textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTxDate(DateTime dt) {
    final now = DateTime.now();
    final difference = now.difference(dt);

    final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final period = dt.hour >= 12 ? 'pm' : 'am';
    final minute = dt.minute.toString().padLeft(2, '0');
    final timeStr = '$hour:$minute $period';

    if (difference.inDays == 0 && dt.day == now.day) {
      return 'Today, $timeStr';
    } else if (difference.inDays <= 1 && dt.day == now.day - 1) {
      return 'Yesterday, $timeStr';
    } else {
      return '${dt.day} ${_monthName(dt.month)}, $timeStr';
    }
  }

  String _monthName(int m) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return (m >= 1 && m <= 12) ? months[m - 1] : '';
  }
}
