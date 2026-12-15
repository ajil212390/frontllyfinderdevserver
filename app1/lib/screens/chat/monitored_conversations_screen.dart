import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import 'chat_screen.dart';

class MonitoredConversationsScreen extends StatefulWidget {
  final bool isSupplier;
  final int? supplierUserId;
  final int? managerId;
  final String title;

  const MonitoredConversationsScreen({
    super.key,
    required this.isSupplier,
    this.supplierUserId,
    this.managerId,
    this.title = 'Messages',
  });

  @override
  State<MonitoredConversationsScreen> createState() => _MonitoredConversationsScreenState();
}

class _MonitoredConversationsScreenState extends State<MonitoredConversationsScreen> {
  List<dynamic> _conversations = [];
  bool _isLoading = true;
  String? _selectedExecutive;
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
      List<dynamic> data = [];
      if (widget.isSupplier) {
        if (widget.supplierUserId != null) {
          data = await ApiService.getSupplierMonitoredConversations(widget.supplierUserId!);
        }
      } else {
        if (widget.managerId != null) {
          data = await ApiService.getManagerMonitoredConversations(widget.managerId!);
        }
      }

      if (mounted) {
        setState(() {
          _conversations = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && !isPolling) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<String> _getUniqueExecutives() {
    final execs = <String>{};
    for (var c in _conversations) {
      final name = (c['executive_name'] ?? '').toString().trim();
      if (name.isNotEmpty) {
        execs.add(name);
      }
    }
    return execs.toList()..sort();
  }

  List<dynamic> _filterList() {
    List<dynamic> filtered = _conversations;
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered.where((c) {
        final companyName = (c['company_name'] ?? '').toString().toLowerCase();
        final executiveName = (c['executive_name'] ?? '').toString().toLowerCase();
        final managerName = (c['manager_name'] ?? '').toString().toLowerCase();
        final lastMsg = (c['last_message'] ?? '').toString().toLowerCase();
        return companyName.contains(q) ||
            executiveName.contains(q) ||
            managerName.contains(q) ||
            lastMsg.contains(q);
      }).toList();
    } else {
      filtered = List.from(filtered);
    }

    if (_selectedExecutive != null) {
      filtered = filtered.where((c) {
        return (c['executive_name'] ?? '').toString().trim() == _selectedExecutive;
      }).toList();
    }

    return filtered;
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

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? Colors.white : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filterList();
    final uniqueExecs = _getUniqueExecutives();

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
              // Header Section
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const AppBackButton(),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.6,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),

              // Search Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    decoration: InputDecoration(
                      hintText: 'Search conversations or messages...',
                      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13, fontWeight: FontWeight.w500),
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),

              // Executive Filter Chips
              if (uniqueExecs.length > 1) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      _buildFilterChip('All', _selectedExecutive == null, () {
                        setState(() => _selectedExecutive = null);
                      }),
                      const SizedBox(width: 8),
                      ...uniqueExecs.map((exec) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _buildFilterChip(exec, _selectedExecutive == exec, () {
                              setState(() {
                                _selectedExecutive = _selectedExecutive == exec ? null : exec;
                              });
                            }),
                          )),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 4),

              // Conversation List
              Expanded(
                child: _buildConversationList(filtered),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConversationList(List<dynamic> list) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)));
    }

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 34,
                  color: Color(0xFF0EA5E9),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _searchQuery.isNotEmpty || _selectedExecutive != null
                    ? 'No Matching Conversations'
                    : 'No Executive Chats Found',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 6),
              Text(
                _searchQuery.isNotEmpty || _selectedExecutive != null
                    ? 'Try clearing your search query or executive filter.'
                    : 'When supplier executives chat with companies, their conversations will appear here.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFF0EA5E9),
      onRefresh: _loadConversations,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.only(top: 4, bottom: 20),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final conv = list[index];
          final companyName = (conv['company_name'] ?? 'Store').toString();
          final executiveName = (conv['executive_name'] ?? 'Executive').toString();
          final firstLetter = companyName.isNotEmpty ? companyName[0].toUpperCase() : 'S';
          final unreadCount = (conv['unread_count'] as int?) ?? 0;
          final hasUnread = unreadCount > 0;

          final String lastMsgStr = conv['last_message']?.toString() ?? '';
          final bool isOrder = lastMsgStr.startsWith('🛍️ New Order') ||
              lastMsgStr.startsWith('🛒 New Order') ||
              lastMsgStr.startsWith('🛍 New Order') ||
              (lastMsgStr.contains('New Order') && !lastMsgStr.contains('Order Bill') && !lastMsgStr.contains('🧾'));
          final bool isVoiceNote = conv['has_audio'] == true &&
              (conv['last_message'] == null || conv['last_message'].toString().isEmpty);

          String previewText;
          if (isOrder) {
            previewText = 'New Order Placed';
          } else if (isVoiceNote) {
            previewText = 'Voice message';
          } else if (conv['last_message'] != null && conv['last_message'].toString().isNotEmpty) {
            previewText = conv['last_message'];
          } else {
            previewText = 'Tap to view conversation';
          }

          final timestamp = _formatTimestamp(conv['updated_at']);

          return Column(
            children: [
              Material(
                color: Colors.white,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      conv['unread_count'] = 0;
                      conv['is_read'] = true;
                    });
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          conversationId: (conv['conversation_id'] as int?) ?? 0,
                          companyId: (conv['company_id'] as int?) ?? 0,
                          executiveId: conv['executive_id'] as int?,
                          titleName: '$companyName ($executiveName)',
                          senderType: widget.isSupplier ? 'supplier' : 'manager',
                          targetPhone: (conv['company_phone']?.toString().isNotEmpty == true)
                              ? conv['company_phone']
                              : conv['executive_phone'],
                          isReadOnly: true,
                        ),
                      ),
                    ).then((_) {
                      if (mounted) {
                        setState(() {
                          conv['unread_count'] = 0;
                          conv['is_read'] = true;
                        });
                        _loadConversations(isPolling: true);
                      }
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        // Circular Avatar matching message screen
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFE0F2FE),
                            border: Border.all(
                              color: const Color(0xFFBAE6FD),
                              width: 1.2,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            firstLetter,
                            style: const TextStyle(
                              color: Color(0xFF0284C7),
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Center content: Company Name + Executive Badge + Preview
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Row 1: Company Name & Time
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      companyName,
                                      style: TextStyle(
                                        fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                                        fontSize: 16,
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
                              const SizedBox(height: 3),

                              // Row 2: Executive Badge Tag
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.person_outline_rounded, size: 12, color: Color(0xFF0284C7)),
                                        const SizedBox(width: 3),
                                        Text(
                                          executiveName,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0284C7),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),

                              // Row 3: Preview text or Order pill / Voice Note / Unread
                              Row(
                                children: [
                                  if (isOrder) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: const [
                                          Icon(
                                            Icons.shopping_bag_outlined,
                                            size: 13,
                                            color: Color(0xFF059669),
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'New Order',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF059669),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else if (isVoiceNote) ...[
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
                                        previewText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: hasUnread ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                          fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w400,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (hasUnread) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0284C7),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      constraints: const BoxConstraints(minWidth: 20),
                                      child: Center(
                                        child: Text(
                                          '$unreadCount',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Right side: Call Button
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () async {
                            HapticFeedback.selectionClick();
                            final phone = (conv['company_phone'] ?? conv['executive_phone'] ?? conv['phone'] ?? '').toString().trim();
                            if (phone.isNotEmpty) {
                              final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
                              final url = Uri.parse('tel:$cleanPhone');
                              if (await canLaunchUrl(url)) {
                                await launchUrl(url);
                                return;
                              }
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
        },
      ),
    );
  }
}
