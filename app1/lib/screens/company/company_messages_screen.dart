import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../chat/chat_screen.dart';
import 'company_glass_theme.dart';

class CompanyMessagesScreen extends StatefulWidget {
  final int enduserId;
  final String userName;
  final String userEmail;
  final bool showBackButton;

  const CompanyMessagesScreen({
    super.key,
    required this.enduserId,
    required this.userName,
    required this.userEmail,
    this.showBackButton = true,
  });

  @override
  State<CompanyMessagesScreen> createState() => _CompanyMessagesScreenState();
}

class _CompanyMessagesScreenState extends State<CompanyMessagesScreen> {
  List<dynamic> _conversations = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _pollingTimer;


  @override
  void initState() {
    super.initState();
    _loadConversations();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) {
        _loadConversations(isPolling: true);
      }
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadConversations({bool isPolling = false}) async {
    if (!isPolling && _conversations.isEmpty) {
      if (mounted) setState(() => _isLoading = true);
    }
    try {
      final convs = await ApiService.getEndUserConversations(widget.enduserId);
      if (mounted) {
        setState(() {
          _conversations = convs;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<dynamic> get _filteredConversations {
    if (_searchQuery.trim().isEmpty) return _conversations;
    final q = _searchQuery.toLowerCase();
    return _conversations.where((c) {
      final name = (c['company_name'] ?? c['companyname'] ?? 'Store').toString().toLowerCase();
      final lastMsg = (c['last_message'] ?? '').toString().toLowerCase();
      return name.contains(q) || lastMsg.contains(q);
    }).toList();
  }

  String _formatTimestamp(dynamic timestampStr) {
    if (timestampStr == null) return '';
    try {
      final dt = DateTime.parse(timestampStr.toString()).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);

      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24 && dt.day == now.day) {
        final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
        final minute = dt.minute.toString().padLeft(2, '0');
        final period = dt.hour >= 12 ? 'PM' : 'AM';
        return '$hour:$minute $period';
      }
      if (diff.inDays < 7) {
        const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return days[dt.weekday - 1];
      }
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return '';
    }
  }

  void _openChat(Map<String, dynamic> conv) {
    HapticFeedback.selectionClick();
    final companyId = conv['company_id'] is int ? conv['company_id'] : int.tryParse(conv['company_id'].toString()) ?? 0;
    final conversationId = conv['conversation_id'] is int ? conv['conversation_id'] : int.tryParse(conv['conversation_id'].toString()) ?? 0;
    final companyName = (conv['company_name'] ?? 'Store').toString();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          conversationId: conversationId,
          companyId: companyId,
          enduserId: widget.enduserId,
          titleName: companyName,
          senderType: 'enduser',
          targetPhone: (conv['phone'] ?? conv['company_phone'])?.toString(),
        ),
      ),
    ).then((_) => _loadConversations());
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredConversations;
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header Bar matching Company Dashboard Messages
              Padding(
                padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 12),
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
                          size: 29,
                          weight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Liquid Glass Search Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(24),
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
                          onChanged: (val) => setState(() => _searchQuery = val),
                          style: CompanyGlassTokens.textStyle(
                            size: 14.5,
                            weight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search chats or stores',
                            hintStyle: CompanyGlassTokens.textStyle(
                              size: 14,
                              color: const Color(0xFF8C94A6),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_searchController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: CompanyGlassTokens.muted,
                            size: 18,
                          ),
                          onPressed: () {
                            setState(() {
                              _searchController.clear();
                              _searchQuery = '';
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ),

              // Conversation List / Content
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: CompanyGlassTokens.blue,
                        ),
                      )
                    : filtered.isEmpty
                        ? _buildEmptyState()
                        : RefreshIndicator(
                            onRefresh: _loadConversations,
                            color: CompanyGlassTokens.blue,
                            child: ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                widget.showBackButton ? 28 : 115,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (ctx, index) {
                                final conv = filtered[index];
                                return _buildConversationTile(conv);
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: CompanyGlassTokens.softBlue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.forum_outlined,
                color: CompanyGlassTokens.blue,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No matching stores'
                  : 'No store conversations yet',
              style: CompanyGlassTokens.textStyle(
                size: 18,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Try searching with a different store name or keyword.'
                  : 'Start a chat with any store on the Home screen to ask about products or place orders.',
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                color: CompanyGlassTokens.muted,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            if (_searchQuery.isEmpty && widget.showBackButton) ...[
              const SizedBox(height: 22),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: CompanyGlassTokens.blue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                icon: const Icon(Icons.storefront_rounded, size: 18),
                label: Text(
                  'Explore Stores',
                  style: CompanyGlassTokens.textStyle(
                    size: 14,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConversationTile(dynamic conv) {
    final companyName =
        (conv['company_name'] ?? conv['companyname'] ?? 'Store')
            .toString()
            .trim();
    final companyLogoUrl =
        (conv['company_logo_url'] ?? conv['companylogourl'] ?? '')
            .toString()
            .trim();
    final lastMessage = (conv['last_message'] ?? '').toString().trim();
    final timestamp = _formatTimestamp(conv['updated_at']);
    final bool hasUnread = conv['has_unread'] == true;
    final bool hasAudio = conv['has_audio'] == true;
    final String lastSender = (conv['last_message_sender'] ?? '').toString();
    final bool isLastMsgRead = conv['is_read'] == true;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        borderRadius: 24,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: () => _openChat(conv),
        child: Row(
          children: [
            GlassAvatarCircle(
              name: companyName.isNotEmpty ? companyName : 'Store',
              imageUrl: companyLogoUrl,
              size: 48,
              fontSize: 16,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          companyName,
                          style: CompanyGlassTokens.textStyle(
                            size: 16,
                            weight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (timestamp.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          timestamp,
                          style: CompanyGlassTokens.textStyle(
                            size: 12,
                            weight: hasUnread ? FontWeight.w700 : FontWeight.w500,
                            color: hasUnread
                                ? CompanyGlassTokens.blue
                                : CompanyGlassTokens.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (lastSender == 'enduser')
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: Icon(
                            Icons.done_all_rounded,
                            size: 16,
                            color: isLastMsgRead
                                ? CompanyGlassTokens.blue
                                : CompanyGlassTokens.subtle,
                          ),
                        ),
                      if (hasAudio) ...[
                        const Icon(
                          Icons.mic_rounded,
                          size: 15,
                          color: CompanyGlassTokens.blue,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Voice message',
                          style: CompanyGlassTokens.textStyle(
                            size: 13.5,
                            color: CompanyGlassTokens.muted,
                          ),
                        ),
                      ] else
                        Expanded(
                          child: Text(
                            lastMessage.isNotEmpty
                                ? lastMessage
                                : 'Tap to message store',
                            style: CompanyGlassTokens.textStyle(
                              size: 13.5,
                              weight:
                                  hasUnread ? FontWeight.w600 : FontWeight.w400,
                              color: hasUnread
                                  ? CompanyGlassTokens.ink
                                  : CompanyGlassTokens.muted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (hasUnread)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: CompanyGlassTokens.blue,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                HapticFeedback.selectionClick();
                final phone = (conv['phone'] ?? conv['company_phone'] ?? '')
                    .toString()
                    .trim();
                if (phone.isNotEmpty) {
                  final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
                  final url = Uri.parse('tel:$cleanPhone');
                  if (await canLaunchUrl(url)) {
                    await launchUrl(url);
                    return;
                  }
                }
                final compId = conv['company_id'] is int
                    ? conv['company_id']
                    : int.tryParse(conv['company_id']?.toString() ?? '') ?? 0;
                final details = await ApiService.getConversationDetails(
                  conversationId: conv['conversation_id'] is int
                      ? conv['conversation_id']
                      : int.tryParse(conv['conversation_id']?.toString() ?? '') ??
                          0,
                  companyId: compId,
                  enduserId: widget.enduserId,
                );
                final fallbackPhone = details?['company_phone']?.toString().trim();
                if (fallbackPhone != null && fallbackPhone.isNotEmpty) {
                  final cleanPhone =
                      fallbackPhone.replaceAll(RegExp(r'[^0-9+]'), '');
                  final url = Uri.parse('tel:$cleanPhone');
                  if (await canLaunchUrl(url)) {
                    await launchUrl(url);
                    return;
                  }
                }
                if (mounted) {
                  CustomSnackBar.show(
                    context: context,
                    message: 'Phone number not available for $companyName',
                    isError: true,
                  );
                }
              },
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: CompanyGlassTokens.softBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.call_rounded,
                  size: 17,
                  color: CompanyGlassTokens.blue,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
