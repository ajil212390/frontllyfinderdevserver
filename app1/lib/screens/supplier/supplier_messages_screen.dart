import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../chat/chat_screen.dart';
import '../chat/monitored_conversations_screen.dart';
import '../company/company_glass_theme.dart';

/// Liquid Glass Messages screen for a logged-in Supplier showing direct Company
/// connection requests and chats (plus access to executive field chats).
class SupplierMessagesScreen extends StatefulWidget {
  final int supplierUserId;
  final String supplierName;
  final bool showBackButton;
  final VoidCallback? onUpdated;

  const SupplierMessagesScreen({
    super.key,
    required this.supplierUserId,
    required this.supplierName,
    this.showBackButton = true,
    this.onUpdated,
  });

  @override
  State<SupplierMessagesScreen> createState() => _SupplierMessagesScreenState();
}

class _SupplierMessagesScreenState extends State<SupplierMessagesScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<dynamic> _conversations = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedTab = 'All'; // 'All', 'Requests', 'Connected'
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _loadConversations();
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) _loadConversations(silent: true);
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadConversations({bool silent = false}) async {
    if (!silent && _conversations.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final list =
          await ApiService.getSupplierDirectConversations(widget.supplierUserId);
      if (mounted) {
        setState(() {
          _conversations = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatPreview(dynamic conv) {
    final raw = (conv['last_message'] ?? '').toString().trim();
    if (conv['has_audio'] == true && raw.isEmpty) return 'Voice message';
    if (raw.startsWith('[SUPPLIER_CONNECTION_REQUEST]')) {
      final status = (conv['connection_status'] ?? 'pending').toString();
      if (status == 'accepted') return 'Connection accepted';
      if (status == 'declined') return 'Request declined';
      return 'Requested to connect & import your products';
    }
    if (raw.startsWith('[SUPPLIER_ACCEPTED]')) {
      return 'Connection accepted';
    }
    if (raw.startsWith('[SUPPLIER_DECLINED]')) {
      return 'Connection declined';
    }
    if (raw.startsWith('[SUPPLIER_DISCONNECTED]')) {
      return 'Disconnected';
    }
    return raw.isNotEmpty ? raw : 'Tap to view conversation';
  }

  String _formatTime(dynamic rawTs) {
    if (rawTs == null) return '';
    try {
      final dt = DateTime.parse(rawTs.toString()).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m';
      if (diff.inHours < 24 && dt.day == now.day) {
        final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
        final m = dt.minute.toString().padLeft(2, '0');
        return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
      }
      return '${dt.day}/${dt.month}';
    } catch (_) {
      return '';
    }
  }

  List<dynamic> get _filteredConversations {
    var list = List<dynamic>.from(_conversations);
    if (_selectedTab == 'Requests') {
      list = list
          .where((c) => (c['connection_status'] ?? '').toString() == 'pending')
          .toList();
    } else if (_selectedTab == 'Connected') {
      list = list
          .where((c) => (c['connection_status'] ?? '').toString() == 'accepted')
          .toList();
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((c) {
        final name = (c['company_name'] ?? '').toString().toLowerCase();
        final addr = (c['company_address'] ?? '').toString().toLowerCase();
        return name.contains(q) || addr.contains(q);
      }).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final visible = _filteredConversations;
    final pendingCount = _conversations
        .where((c) => (c['connection_status'] ?? '').toString() == 'pending')
        .length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: RefreshIndicator(
              onRefresh: _loadConversations,
              color: CompanyGlassTokens.blue,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        0,
                        topInset + 14,
                        0,
                        widget.showBackButton ? 36 : 115,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top Header
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                if (widget.showBackButton) ...[
                                  const GlassBackButton(),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(
                                  child: Text(
                                    'Messages',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 28,
                                      weight: FontWeight.w800,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            MonitoredConversationsScreen(
                                          isSupplier: true,
                                          supplierUserId: widget.supplierUserId,
                                          title: 'Executive Chats',
                                        ),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Text(
                                      'Executives',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 12.5,
                                        weight: FontWeight.w700,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Search Bar
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Container(
                              height: 50,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(25),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.96),
                                  width: 1.2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: CompanyGlassTokens.shadowColor,
                                    blurRadius: 16,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(width: 16),
                                  const Icon(
                                    Icons.search_rounded,
                                    color: CompanyGlassTokens.muted,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _searchController,
                                      onChanged: (v) =>
                                          setState(() => _searchQuery = v),
                                      style: CompanyGlassTokens.textStyle(
                                        size: 14.5,
                                        weight: FontWeight.w600,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Search companies...',
                                        hintStyle: CompanyGlassTokens.textStyle(
                                          size: 14,
                                          color: const Color(0xFF8C94A6),
                                        ),
                                        border: InputBorder.none,
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  if (_searchQuery.isNotEmpty)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: CompanyGlassTokens.muted,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Underline Filter Tabs
                          Container(
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: CompanyGlassTokens.divider,
                                  width: 1,
                                ),
                              ),
                            ),
                            child: SizedBox(
                              height: 44,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                children: [
                                  _buildTab('All', _conversations.length),
                                  _buildTab('Requests', pendingCount),
                                  _buildTab(
                                    'Connected',
                                    _conversations
                                        .where(
                                          (c) =>
                                              (c['connection_status'] ?? '')
                                                  .toString() ==
                                              'accepted',
                                        )
                                        .length,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          if (_isLoading)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 64),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: CompanyGlassTokens.blue,
                                ),
                              ),
                            )
                          else if (visible.isEmpty)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: GlassCard(
                                borderRadius: 26,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 40,
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 64,
                                      height: 64,
                                      decoration: const BoxDecoration(
                                        color: CompanyGlassTokens.softBlue,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.forum_outlined,
                                        size: 28,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      _selectedTab == 'Requests'
                                          ? 'No pending requests'
                                          : 'No company conversations yet',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 17,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'When companies send connection requests to import your products, they appear here.',
                                      textAlign: TextAlign.center,
                                      style: CompanyGlassTokens.textStyle(
                                        size: 13.5,
                                        color: CompanyGlassTokens.muted,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: ListView.separated(
                                padding: EdgeInsets.zero,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: visible.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, idx) {
                                  final conv = visible[idx];
                                  final convId =
                                      (conv['conversation_id'] as num).toInt();
                                  final compId =
                                      (conv['company_id'] as num).toInt();
                                  final compName =
                                      (conv['company_name'] ?? 'Company')
                                          .toString();
                                  final compLogo =
                                      (conv['company_logo_url'] ?? '')
                                          .toString()
                                          .trim();
                                  final status =
                                      (conv['connection_status'] ?? 'none')
                                          .toString();
                                  final unread =
                                      (conv['unread_count'] as num?)?.toInt() ??
                                          0;
                                  final preview = _formatPreview(conv);
                                  final timeStr =
                                      _formatTime(conv['updated_at']);

                                  return GlassCard(
                                    borderRadius: 22,
                                    padding: const EdgeInsets.all(14),
                                    onTap: () async {
                                      HapticFeedback.selectionClick();
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ChatScreen(
                                            conversationId: convId,
                                            companyId: compId,
                                            supplierUserId:
                                                widget.supplierUserId,
                                            titleName: compName,
                                            senderType: 'supplier',
                                            targetPhone:
                                                (conv['company_phone'] ?? '')
                                                    .toString(),
                                            isDirectSupplierConv: true,
                                            initialConnectionStatus: status,
                                          ),
                                        ),
                                      );
                                      await _loadConversations(silent: true);
                                      widget.onUpdated?.call();
                                    },
                                    child: Row(
                                      children: [
                                        GlassAvatarCircle(
                                          name: compName,
                                          imageUrl: compLogo.isNotEmpty
                                              ? compLogo
                                              : null,
                                          size: 50,
                                          fontSize: 17,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      compName,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: CompanyGlassTokens
                                                          .textStyle(
                                                        size: 15.5,
                                                        weight: FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                  if (timeStr.isNotEmpty)
                                                    Text(
                                                      timeStr,
                                                      style: CompanyGlassTokens
                                                          .textStyle(
                                                        size: 11.5,
                                                        color: CompanyGlassTokens
                                                            .subtle,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      preview,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: CompanyGlassTokens
                                                          .textStyle(
                                                        size: 13,
                                                        weight: unread > 0
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                        color: unread > 0
                                                            ? CompanyGlassTokens
                                                                .ink
                                                            : CompanyGlassTokens
                                                                .muted,
                                                      ),
                                                    ),
                                                  ),
                                                  if (status == 'pending') ...[
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 3,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                          0xFFFFF3E6,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      child: Text(
                                                        'Request',
                                                        style:
                                                            CompanyGlassTokens
                                                                .textStyle(
                                                          size: 11,
                                                          weight:
                                                              FontWeight.w700,
                                                          color: const Color(
                                                            0xFFC25710,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ] else if (unread > 0) ...[
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2.5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            CompanyGlassTokens
                                                                .blue,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      child: Text(
                                                        '$unread',
                                                        style:
                                                            CompanyGlassTokens
                                                                .textStyle(
                                                          size: 11,
                                                          weight:
                                                              FontWeight.w700,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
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
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTab(String label, int count) {
    final isSelected = _selectedTab == label;
    final tabColor =
        isSelected ? CompanyGlassTokens.blue : CompanyGlassTokens.muted;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedTab = label);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 22),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color:
                  isSelected ? CompanyGlassTokens.blue : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                weight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: tabColor,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? CompanyGlassTokens.softBlue
                      : const Color(0xFFECEFF5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: CompanyGlassTokens.textStyle(
                    size: 10.5,
                    weight: FontWeight.w700,
                    color: tabColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
