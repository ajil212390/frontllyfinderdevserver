import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/app_back_button.dart';
import '../chat/chat_screen.dart';

class ExecutiveMessagesScreen extends StatefulWidget {
  final int executiveId;
  final String executiveName;
  final List<dynamic> allocatedCompanies;

  const ExecutiveMessagesScreen({
    super.key,
    required this.executiveId,
    required this.executiveName,
    required this.allocatedCompanies,
  });

  @override
  State<ExecutiveMessagesScreen> createState() => _ExecutiveMessagesScreenState();
}

class _ExecutiveMessagesScreenState extends State<ExecutiveMessagesScreen> {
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
      final convs = await ApiService.getExecutiveConversations(widget.executiveId);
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

  int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  List<Map<String, dynamic>> get _mergedStoreList {
    final List<Map<String, dynamic>> result = [];
    final Set<int> seenCompanyIds = {};

    // 1. Add all active conversations from backend
    for (var c in _conversations) {
      if (c is Map) {
        final map = Map<String, dynamic>.from(c);
        final compId = _parseInt(map['company_id']);
        if (compId != null) {
          seenCompanyIds.add(compId);
        }
        result.add(map);
      }
    }

    // 2. Add any allocated store that doesn't have an active conversation yet
    for (var store in widget.allocatedCompanies) {
      if (store is Map) {
        final compId = _parseInt(store['company_id'] ?? store['id']);
        if (compId != null && !seenCompanyIds.contains(compId)) {
          seenCompanyIds.add(compId);
          result.add({
            'company_id': compId,
            'company_name': store['company_name'] ?? store['companyname'] ?? store['name'] ?? 'Store',
            'conversation_id': 0,
            'last_message': '',
            'updated_at': null,
            'has_unread': false,
            'address': store['address'] ?? store['companyaddress'] ?? '',
            'phone': store['phone'] ?? store['companyphone'] ?? '',
          });
        }
      }
    }

    // Filter by search query
    if (_searchQuery.trim().isEmpty) return result;
    final q = _searchQuery.toLowerCase();
    return result.where((item) {
      final name = (item['company_name'] ?? item['companyname'] ?? item['name'] ?? '').toString().toLowerCase();
      final lastMsg = (item['last_message'] ?? '').toString().toLowerCase();
      final addr = (item['address'] ?? '').toString().toLowerCase();
      return name.contains(q) || lastMsg.contains(q) || addr.contains(q);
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

  void _openChat(Map<String, dynamic> item) {
    HapticFeedback.selectionClick();
    final companyId = _parseInt(item['company_id']) ?? 0;
    final conversationId = _parseInt(item['conversation_id']) ?? 0;
    final companyName = (item['company_name'] ?? item['companyname'] ?? item['name'] ?? 'Store').toString();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          conversationId: conversationId,
          companyId: companyId,
          executiveId: widget.executiveId,
          titleName: companyName,
          senderType: 'executive',
          targetPhone: (item['phone'] ?? item['company_phone'])?.toString(),
        ),
      ),
    ).then((_) => _loadConversations());
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _mergedStoreList;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    const AppBackButton(),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Store Messages',
                            style: TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.8,
                              height: 1.1,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Your chats and orders with allocated stores',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // WhatsApp Style Search Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) => setState(() => _searchQuery = val),
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Search chats or stores...',
                            hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13, fontWeight: FontWeight.w500),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_searchController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8), size: 18),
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
                          color: Color(0xFF0EA5E9),
                        ),
                      )
                    : filtered.isEmpty
                        ? _buildEmptyState()
                        : RefreshIndicator(
                            onRefresh: _loadConversations,
                            color: const Color(0xFF0EA5E9),
                            child: ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                              padding: const EdgeInsets.only(top: 4, bottom: 20),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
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
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.forum_outlined,
                color: Color(0xFF0284C7),
                size: 40,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _searchQuery.isNotEmpty ? 'No matching stores' : 'No store conversations yet',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Try searching with a different store name or keyword.'
                  : 'Stores allocated to you by your manager will appear here for chats and orders.',
              style: const TextStyle(
                fontSize: 13.5,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConversationTile(Map<String, dynamic> item) {
    final companyName = (item['company_name'] ?? item['companyname'] ?? item['name'] ?? 'Store').toString().trim();
    final lastMessage = (item['last_message'] ?? '').toString().trim();
    final timestamp = _formatTimestamp(item['updated_at']);
    final bool hasUnread = item['has_unread'] == true;
    final bool hasAudio = item['has_audio'] == true;
    final String lastSender = (item['last_message_sender'] ?? '').toString();
    final bool isLastMsgRead = item['is_read'] == true;
    final bool isOrder = lastMessage.startsWith('🛍️ New Order') ||
        lastMessage.startsWith('🛒 New Order') ||
        lastMessage.startsWith('🛍 New Order') ||
        (lastMessage.contains('New Order') && !lastMessage.contains('Order Bill') && !lastMessage.contains('🧾'));

    return Column(
      children: [
        Material(
          color: Colors.white,
          child: InkWell(
            onTap: () => _openChat(item),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  // WhatsApp Style Store Avatar
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFE0F2FE),
                      border: Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      companyName.isNotEmpty ? companyName[0].toUpperCase() : 'S',
                      style: const TextStyle(
                        color: Color(0xFF0284C7),
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Store Info & Last Message
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                companyName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (timestamp.isNotEmpty)
                              Text(
                                timestamp,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w500,
                                  color: hasUnread ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            if (lastSender == 'executive')
                              Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: Icon(
                                  isLastMsgRead ? Icons.done_all_rounded : Icons.done_all_rounded,
                                  size: 16,
                                  color: isLastMsgRead ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                ),
                              ),
                            if (isOrder) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Order',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              ),
                            ],
                            if (hasAudio) ...[
                              const Icon(Icons.mic_rounded, size: 15, color: Color(0xFF0284C7)),
                              const SizedBox(width: 4),
                              const Text(
                                'Voice message',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xFF64748B),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ] else ...[
                              Expanded(
                                child: Text(
                                  lastMessage.isNotEmpty ? lastMessage : 'Tap to message store',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w400,
                                    color: hasUnread ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            if (hasUnread)
                              Container(
                                margin: const EdgeInsets.only(left: 8),
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF0284C7),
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
                      final phone = (item['phone'] ?? item['company_phone'] ?? '').toString().trim();
                      if (phone.isNotEmpty) {
                        final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
                        final url = Uri.parse('tel:$cleanPhone');
                        if (await canLaunchUrl(url)) {
                          await launchUrl(url);
                          return;
                        }
                      }
                      final details = await ApiService.getConversationDetails(
                        conversationId: _parseInt(item['conversation_id']),
                        companyId: _parseInt(item['company_id']),
                        executiveId: widget.executiveId,
                      );
                      final fallbackPhone = details?['company_phone']?.toString().trim();
                      if (fallbackPhone != null && fallbackPhone.isNotEmpty) {
                        final cleanPhone = fallbackPhone.replaceAll(RegExp(r'[^0-9+]'), '');
                        final url = Uri.parse('tel:$cleanPhone');
                        if (await canLaunchUrl(url)) {
                          await launchUrl(url);
                          return;
                        }
                      }
                      if (context.mounted) {
                        CustomSnackBar.show(
                          context: context,
                          message: 'Phone number not available for $companyName',
                          isError: true,
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.call_rounded,
                        size: 16,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, thickness: 0.8, indent: 82, endIndent: 16, color: Color(0xFFF1F5F9)),
      ],
    );
  }
}
