import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:app1/services/api_service.dart';
import 'package:app1/widgets/app_back_button.dart';
import 'package:app1/widgets/custom_snackbar.dart';
import 'package:app1/screens/chat/chat_screen.dart';

class OrderRequestsScreen extends StatefulWidget {
  final int companyId;
  final List<dynamic>? initialRequests;
  final Function(dynamic convOrId)? onAccept;

  const OrderRequestsScreen({
    super.key,
    required this.companyId,
    this.initialRequests,
    this.onAccept,
  });

  @override
  State<OrderRequestsScreen> createState() => _OrderRequestsScreenState();
}

class _OrderRequestsScreenState extends State<OrderRequestsScreen> {
  bool _isLoading = false;
  List<dynamic> _requests = [];
  Set<int> _acceptedRequestIds = {};
  Set<int> _acceptedCustomerIds = {};
  Set<String> _acceptedCustomerNames = {};

  @override
  void initState() {
    super.initState();
    _loadAcceptedIdsAndData();
  }

  int? _parseInt(dynamic val) {
    if (val == null) return null;
    if (val is int) return val;
    return int.tryParse(val.toString());
  }

  Future<void> _loadAcceptedIdsAndData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('accepted_requests_${widget.companyId}');
      if (list != null) {
        _acceptedRequestIds = list.map((e) => int.tryParse(e) ?? 0).where((id) => id > 0).toSet();
      }
      final custList = prefs.getStringList('accepted_customers_${widget.companyId}');
      if (custList != null) {
        _acceptedCustomerIds = custList.map((e) => int.tryParse(e) ?? 0).where((id) => id > 0).toSet();
      }
      final namesList = prefs.getStringList('accepted_customer_names_${widget.companyId}');
      if (namesList != null) {
        _acceptedCustomerNames = namesList.map((e) => e.trim().toLowerCase()).where((n) => n.isNotEmpty).toSet();
      }
    } catch (_) {}

    if (widget.initialRequests != null && widget.initialRequests!.isNotEmpty) {
      if (mounted) {
        setState(() {
          _requests = widget.initialRequests!.where((c) => _isOrderRequest(c)).toList();
        });
      }
    } else {
      await _fetchRequests();
    }
  }

  bool _isOrderRequest(dynamic conv) {
    if (conv['is_supplier_conv'] == true || conv['is_outgoing_supplier'] == true) {
      return false;
    }

    final convId = _parseInt(conv['conversation_id'] ?? conv['id']) ?? 0;
    final enduserId = _parseInt(conv['enduser_id'] ?? conv['enduserid'] ?? conv['endsuerid'] ?? conv['customer_id']) ?? 0;
    final enduserName = (conv['enduser_name'] ?? conv['username'] ?? conv['name'] ?? '').toString().trim().toLowerCase();

    // 1. Once a conversation, customer ID, or username has been accepted, it is NEVER a request
    if (convId > 0 && _acceptedRequestIds.contains(convId)) {
      return false;
    }
    if (enduserId > 0 && _acceptedCustomerIds.contains(enduserId)) {
      return false;
    }
    if (enduserName.isNotEmpty && _acceptedCustomerNames.contains(enduserName)) {
      return false;
    }

    // 2. If already marked as established or accepted
    if (conv['is_accepted'] == true || conv['is_established'] == true || conv['has_company_replied'] == true) {
      return false;
    }

    // 3. If company was the last sender, it's an established active conversation
    final lastSender = (conv['last_message_sender'] ?? '').toString().toLowerCase();
    if (lastSender == 'company') {
      return false;
    }

    // 4. Must have at least one message
    final String lastMsgStr = (conv['last_message'] ?? '').toString();
    if (lastMsgStr.isEmpty && conv['has_audio'] != true) {
      return false;
    }

    // 5. Established conversation check: If message count > 1 or order count > 1, it's a regular customer
    final msgCount = _parseInt(conv['message_count'] ?? conv['messages_count'] ?? conv['total_messages']);
    final orderCount = _parseInt(conv['order_count'] ?? conv['orders_count'] ?? conv['total_orders']);
    if (msgCount != null && msgCount > 1) {
      return false;
    }
    if (orderCount != null && orderCount > 1) {
      return false;
    }

    // If explicitly marked as existing customer or not first order
    if (conv['is_first_order'] == false || conv['is_new_customer'] == false) {
      return false;
    }

    // 6. Explicit new customer or first order flag from backend
    if (conv['is_first_order'] == true || conv['is_request'] == true || conv['is_new_customer'] == true) {
      return true;
    }

    // 7. Incoming first order from a customer who has never been accepted
    final bool isOrder = lastMsgStr.startsWith('🛍️ New Order') ||
        lastMsgStr.startsWith('🛒 New Order') ||
        lastMsgStr.startsWith('🛍 New Order') ||
        (lastMsgStr.contains('New Order') && !lastMsgStr.contains('Order Bill') && !lastMsgStr.contains('🧾'));

    if (isOrder) {
      if ((msgCount == null || msgCount <= 1) && (orderCount == null || orderCount <= 1) && conv['is_established'] != true) {
        return true;
      }
      return false;
    }

    return false;
  }

  Future<void> _fetchRequests() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final customers = await ApiService.getCompanyConversations(widget.companyId);
      for (var c in customers) {
        final cMsgCount = _parseInt(c['message_count'] ?? c['messages_count'] ?? c['total_messages']);
        final cOrderCount = _parseInt(c['order_count'] ?? c['orders_count'] ?? c['total_orders']);
        if (c['is_accepted'] == true ||
            c['is_established'] == true ||
            c['has_company_replied'] == true ||
            (cMsgCount != null && cMsgCount > 1) ||
            (cOrderCount != null && cOrderCount > 1)) {
          final cConvId = _parseInt(c['conversation_id'] ?? c['id']) ?? 0;
          final cEnduserId = _parseInt(c['enduser_id'] ?? c['enduserid'] ?? c['endsuerid'] ?? c['customer_id']) ?? 0;
          final cName = (c['enduser_name'] ?? c['username'] ?? c['name'] ?? '').toString().trim().toLowerCase();
          if (cConvId > 0) _acceptedRequestIds.add(cConvId);
          if (cEnduserId > 0) _acceptedCustomerIds.add(cEnduserId);
          if (cName.isNotEmpty) _acceptedCustomerNames.add(cName);
        }
      }
      final filtered = customers.where((c) => _isOrderRequest(c)).toList();
      if (mounted) {
        setState(() {
          _requests = filtered;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _acceptRequest(dynamic convOrId, {bool showToast = true}) async {
    int convId = 0;
    int enduserId = 0;
    String enduserName = '';

    if (convOrId is Map) {
      convId = _parseInt(convOrId['conversation_id'] ?? convOrId['id']) ?? 0;
      enduserId = _parseInt(convOrId['enduser_id'] ?? convOrId['enduserid'] ?? convOrId['endsuerid'] ?? convOrId['customer_id']) ?? 0;
      enduserName = (convOrId['enduser_name'] ?? convOrId['username'] ?? convOrId['name'] ?? '').toString().trim().toLowerCase();
    } else if (convOrId is int) {
      convId = convOrId;
      try {
        final match = _requests.firstWhere(
          (c) => (_parseInt(c['conversation_id'] ?? c['id']) ?? 0) == convId,
          orElse: () => null,
        );
        if (match != null) {
          enduserId = _parseInt(match['enduser_id'] ?? match['enduserid'] ?? match['endsuerid'] ?? match['customer_id']) ?? 0;
          enduserName = (match['enduser_name'] ?? match['username'] ?? match['name'] ?? '').toString().trim().toLowerCase();
        }
      } catch (_) {}
    }

    if (convId <= 0 && enduserId <= 0 && enduserName.isEmpty) return;

    setState(() {
      if (convId > 0) _acceptedRequestIds.add(convId);
      if (enduserId > 0) _acceptedCustomerIds.add(enduserId);
      if (enduserName.isNotEmpty) _acceptedCustomerNames.add(enduserName);
      _requests.removeWhere((c) {
        final cid = _parseInt(c['conversation_id'] ?? c['id']) ?? 0;
        final euid = _parseInt(c['enduser_id'] ?? c['enduserid'] ?? c['endsuerid'] ?? c['customer_id']) ?? 0;
        final uname = (c['enduser_name'] ?? c['username'] ?? c['name'] ?? '').toString().trim().toLowerCase();
        return (convId > 0 && cid == convId) ||
            (enduserId > 0 && euid == enduserId) ||
            (enduserName.isNotEmpty && uname == enduserName);
      });
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      if (_acceptedRequestIds.isNotEmpty) {
        await prefs.setStringList(
          'accepted_requests_${widget.companyId}',
          _acceptedRequestIds.map((e) => e.toString()).toList(),
        );
      }
      if (_acceptedCustomerIds.isNotEmpty) {
        await prefs.setStringList(
          'accepted_customers_${widget.companyId}',
          _acceptedCustomerIds.map((e) => e.toString()).toList(),
        );
      }
      if (_acceptedCustomerNames.isNotEmpty) {
        await prefs.setStringList(
          'accepted_customer_names_${widget.companyId}',
          _acceptedCustomerNames.toList(),
        );
      }
    } catch (_) {}

    widget.onAccept?.call(convOrId);

    if (showToast && mounted) {
      CustomSnackBar.show(
        context: context,
        message: 'Request accepted! Moved to Messages.',
        isError: false,
      );
    }
  }


  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return '';
    try {
      final dt = DateTime.parse(timestamp.toString()).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);

      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';

      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
        final minute = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'PM' : 'AM';
        return '$hour:$minute $ampm';
      }
      final yesterday = now.subtract(const Duration(days: 1));
      if (dt.year == yesterday.year && dt.month == yesterday.month && dt.day == yesterday.day) {
        return 'Yesterday';
      }
      return '${dt.day}/${dt.month}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Standard App Header with AppBackButton
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const AppBackButton(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Flexible(
                          child: Text(
                            'Requests',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.6,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_requests.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              shape: _requests.length < 10 ? BoxShape.circle : BoxShape.rectangle,
                              borderRadius: _requests.length >= 10 ? BorderRadius.circular(12) : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${_requests.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Clean Count Status Bar
            if (_requests.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBAE6FD), width: 1),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: Color(0xFF0284C7),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${_requests.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          '${_requests.length} customer request${_requests.length > 1 ? 's' : ''} awaiting response',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0369A1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            Container(
              height: 1,
              color: const Color(0xFFF1F5F9),
            ),

            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: Color(0xFF0284C7)),
                    )
                  : RefreshIndicator(
                      color: const Color(0xFF0284C7),
                      onRefresh: _fetchRequests,
                      child: _requests.isEmpty
                          ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFEFF6FF),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.mark_email_read_outlined,
                                    size: 32,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'No Requests',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'All customer requests have been accepted into your main messages list.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF64748B),
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                OutlinedButton(
                                  onPressed: () => Navigator.pop(context),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                  ),
                                  child: const Text(
                                    'Back to Messages',
                                    style: TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: _requests.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        thickness: 1,
                        indent: 82,
                        color: Color(0xFFF1F5F9),
                      ),
                      itemBuilder: (context, index) {
                        final req = _requests[index];
                        final name = (req['enduser_name'] ?? req['company_name'] ?? 'New Customer').toString();
                        final firstLetter = name.isNotEmpty ? name[0].toUpperCase() : 'C';
                        final convId = _parseInt(req['conversation_id']) ?? 0;
                        final targetEnduserId = _parseInt(req['enduser_id']) ?? 0;
                        final timestamp = _formatTimestamp(req['updated_at']);
                        final phone = (req['phone'] ?? req['enduser_phone'])?.toString().trim();
                        final rawMsg = req['last_message']?.toString() ?? '';
                        final bool isOrder = rawMsg.startsWith('🛍️ New Order') ||
                            rawMsg.startsWith('🛒 New Order') ||
                            rawMsg.startsWith('🛍 New Order') ||
                            (rawMsg.contains('New Order') && !rawMsg.contains('Order Bill') && !rawMsg.contains('🧾'));
                        final bool isVoiceNote = req['has_audio'] == true && rawMsg.isEmpty;

                        String previewText;
                        if (isOrder) {
                          previewText = rawMsg.replaceFirst(RegExp(r'^[🛍️🛒]\s*New Order\s*[:\-]?\s*'), '');
                          if (previewText.isEmpty) previewText = 'New customer order';
                        } else if (isVoiceNote) {
                          previewText = 'Voice message';
                        } else if (rawMsg.isNotEmpty) {
                          previewText = rawMsg;
                        } else {
                          previewText = 'New message request';
                        }

                        return InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _acceptRequest(req, showToast: false);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ChatScreen(
                                  conversationId: convId,
                                  companyId: widget.companyId,
                                  enduserId: targetEnduserId,
                                  titleName: name,
                                  senderType: 'company',
                                  targetPhone: phone,
                                ),
                              ),
                            ).then((_) => _fetchRequests());
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                // 52px Circular Avatar matching Main Screen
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

                                // Name, badge, message snippet
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Top line: Name + Timestamp
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 16,
                                                color: Color(0xFF0F172A),
                                                letterSpacing: -0.2,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (timestamp.isNotEmpty)
                                            Text(
                                              timestamp,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                                color: Color(0xFF94A3B8),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),

                                      // Bottom line: [🛍️ New Order] or [💬 Message] badge + snippet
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
                                                  Icon(Icons.shopping_bag_outlined, size: 13, color: Color(0xFF059669)),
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
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: const [
                                                  Icon(Icons.mic_rounded, size: 13, color: Color(0xFF0284C7)),
                                                  SizedBox(width: 3),
                                                  Text(
                                                    'Voice Note',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF0284C7),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ] else ...[
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: const [
                                                  Icon(Icons.chat_bubble_outline_rounded, size: 13, color: Color(0xFF0284C7)),
                                                  SizedBox(width: 4),
                                                  Text(
                                                    'Message',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF0284C7),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                          if (previewText.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                previewText,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Color(0xFF64748B),
                                                  fontWeight: FontWeight.w400,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(width: 10),

                                // Right Actions: Accept Button + Call Button
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _acceptRequest(req, showToast: false);
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => ChatScreen(
                                              conversationId: convId,
                                              companyId: widget.companyId,
                                              enduserId: targetEnduserId,
                                              titleName: name,
                                              senderType: 'company',
                                              targetPhone: phone,
                                            ),
                                          ),
                                        ).then((_) => _fetchRequests());
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0284C7),
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: const [
                                            Icon(Icons.visibility_rounded, color: Colors.white, size: 13),
                                            SizedBox(width: 4),
                                            Text(
                                              'View',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (phone != null && phone.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      GestureDetector(
                                        onTap: () async {
                                          HapticFeedback.selectionClick();
                                          final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
                                          final url = Uri.parse('tel:$cleanPhone');
                                          if (await canLaunchUrl(url)) {
                                            await launchUrl(url);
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
                                            color: Color(0xFF64748B),
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    ),
  );
}
}


