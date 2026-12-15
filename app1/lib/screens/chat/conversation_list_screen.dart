import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';
import 'chat_screen.dart';
import 'order_requests_screen.dart';

class ConversationListScreen extends StatefulWidget {
  final int companyId;
  final String? currentCompanyName;
  final List<dynamic>? connectedSuppliers;
  final bool showBackButton;

  const ConversationListScreen({
    Key? key,
    required this.companyId,
    this.currentCompanyName,
    this.connectedSuppliers,
    this.showBackButton = true,
  }) : super(key: key);

  @override
  State<ConversationListScreen> createState() => _ConversationListScreenState();
}

class _ConversationListScreenState extends State<ConversationListScreen> {
  List<dynamic> _customerConversations = [];
  List<dynamic> _supplierConversations = [];
  Set<int> _acceptedRequestIds = {};
  bool _isLoading = true;
  bool _isSelectionMode = false;
  final Set<int> _selectedConversations = {};
  Timer? _pollingTimer;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _activeFilter = 'all'; // 'all', 'unread', 'orders', 'suppliers'
  bool _showSearchBar = false;

  int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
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

  @override
  void initState() {
    super.initState();
    _loadAcceptedRequests();
    _loadConversations();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && !_isSelectionMode) {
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

  Set<int> _acceptedCustomerIds = {};
  Set<String> _acceptedCustomerNames = {};

  Future<void> _loadAcceptedRequests() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('accepted_requests_${widget.companyId}') ?? [];
      final custList = prefs.getStringList('accepted_customers_${widget.companyId}') ?? [];
      final namesList = prefs.getStringList('accepted_customer_names_${widget.companyId}') ?? [];
      if (mounted) {
        setState(() {
          _acceptedRequestIds = list.map((e) => int.tryParse(e) ?? 0).where((id) => id > 0).toSet();
          _acceptedCustomerIds = custList.map((e) => int.tryParse(e) ?? 0).where((id) => id > 0).toSet();
          _acceptedCustomerNames = namesList.map((e) => e.trim().toLowerCase()).where((n) => n.isNotEmpty).toSet();
        });
      }
    } catch (_) {}
  }

  Future<void> _acceptRequest(dynamic convOrId) async {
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
        final match = _customerConversations.firstWhere(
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

    // 2. If already marked as established or accepted by backend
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

  List<dynamic> get _orderRequests {
    return _customerConversations.where((c) => _isOrderRequest(c)).toList();
  }

  Future<void> _loadConversations({bool isPolling = false}) async {
    if (!isPolling && _customerConversations.isEmpty && _supplierConversations.isEmpty) {
      if (mounted) setState(() => _isLoading = true);
    }
    try {
      final results = await Future.wait([
        ApiService.getCompanyConversations(widget.companyId).catchError((_) => []),
        ApiService.getCompanyExecutiveConversations(widget.companyId).catchError((_) => []),
      ]);

      final customers = results[0];
      final executiveConvs = results[1];

      // Automatically sync established/accepted customers from server data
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

      List<dynamic> suppList = List<dynamic>.from(widget.connectedSuppliers ?? []);
      try {
        final overview = await ApiService.fetchCustomerSupplierOverview(widget.companyId);
        final suppData = overview['supplier_list'] ?? overview['suppliers'];
        if (suppData is List && suppData.isNotEmpty) {
          suppList = List<dynamic>.from(suppData);
        } else if (suppData is Map && suppData.isNotEmpty) {
          suppList = List<dynamic>.from(suppData.values);
        }
      } catch (_) {}

      final curName = (widget.currentCompanyName ?? '').trim().toLowerCase();

      String normalize(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      bool isNameMatch(String a, String b) {
        final na = normalize(a);
        final nb = normalize(b);
        if (na.isEmpty || nb.isEmpty) return false;
        if (na == nb) return true;
        if (na.length >= 8 && nb.length >= 8) {
          if (na.startsWith(nb) || nb.startsWith(na)) return true;
        }
        return false;
      }

      final suppliers = <dynamic>[];
      final seenSuppIds = <int>{};
      final seenSuppNames = <String>{};

      executiveConvs.sort((a, b) {
        final aHasMsg = (a['has_audio'] == true) || (a['last_message'] != null && a['last_message'].toString().trim().isNotEmpty);
        final bHasMsg = (b['has_audio'] == true) || (b['last_message'] != null && b['last_message'].toString().trim().isNotEmpty);
        if (aHasMsg && !bHasMsg) return -1;
        if (!aHasMsg && bHasMsg) return 1;

        final aTime = DateTime.tryParse(a['updated_at']?.toString() ?? '') ?? DateTime(2000);
        final bTime = DateTime.tryParse(b['updated_at']?.toString() ?? '') ?? DateTime(2000);
        return bTime.compareTo(aTime);
      });

      final seenDirectSuIds = <int>{};
      for (var conv in executiveConvs) {
        final isDirectSupp = conv['is_direct_supplier_conv'] == true ||
            conv['conversation_type'] == 'supplier';
        if (isDirectSupp) {
          final suId = _parseInt(conv['supplier_user_id']);
          if (suId != null && seenDirectSuIds.contains(suId)) continue;
          if (suId != null) seenDirectSuIds.add(suId);
          final directName =
              (conv['supplier_name'] ?? conv['company_name'] ?? 'Supplier')
                  .toString()
                  .trim();
          suppliers.add({
            ...conv,
            'company_name': directName,
            'enduser_name': directName,
            'is_supplier_conv': true,
            'is_outgoing_supplier': true,
            'is_direct_supplier_conv': true,
          });
          continue;
        }

        final sId = _parseInt(conv['supplier_id']);
        final suppName = (conv['company_name'] ?? conv['supplier_name'] ?? conv['enduser_name'] ?? '').toString().trim();
        final hasMessageHistory = (conv['has_audio'] == true) || (conv['last_message'] != null && conv['last_message'].toString().trim().isNotEmpty);

        dynamic matchedSupp;
        for (var s in suppList) {
          final sName = (s['supplier_name'] ?? s['suppliername'] ?? s['name'] ?? '').toString().trim();
          final curSId = _parseInt(s['supplier_id'] ?? s['id'] ?? s['supplierid'] ?? s['company_id']);
          if ((sId != null && curSId != null && sId == curSId) || isNameMatch(suppName, sName)) {
            matchedSupp = s;
            break;
          }
        }

        if (suppList.isNotEmpty && matchedSupp == null && !hasMessageHistory) {
          continue;
        }

        String finalName = suppName.isNotEmpty ? suppName : 'Supplier';
        int? finalSuppId = sId;
        if (matchedSupp != null) {
          final matchedName = (matchedSupp['supplier_name'] ?? matchedSupp['suppliername'] ?? matchedSupp['name'] ?? '').toString().trim();
          final matchedId = _parseInt(matchedSupp['supplier_id'] ?? matchedSupp['id'] ?? matchedSupp['supplierid'] ?? matchedSupp['company_id']);
          if (matchedName.length > finalName.length) finalName = matchedName;
          if (finalSuppId == null && matchedId != null) finalSuppId = matchedId;
        }

        if (finalSuppId != null && seenSuppIds.contains(finalSuppId)) continue;
        if (finalName.isNotEmpty && seenSuppNames.any((name) => isNameMatch(name, finalName))) continue;

        if (finalSuppId != null) seenSuppIds.add(finalSuppId);
        if (finalName.isNotEmpty) seenSuppNames.add(normalize(finalName));

        suppliers.add({
          ...conv,
          'supplier_id': finalSuppId ?? conv['supplier_id'],
          'company_name': finalName,
          'enduser_name': finalName,
          'location_coordinates': conv['location_coordinates'] ?? matchedSupp?['location_coordinates'],
          'is_supplier_conv': true,
          'is_outgoing_supplier': true,
        });
      }

      for (var supp in suppList) {
        final isConn = supp['isconnected'] ?? supp['is_connected'];
        if (isConn != null && (isConn == 0 || isConn == false || isConn == '0')) continue;

        final sId = _parseInt(supp['supplier_id'] ?? supp['id'] ?? supp['supplierid'] ?? supp['company_id']);
        final sName = (supp['supplier_name'] ?? supp['suppliername'] ?? supp['name'] ?? 'Supplier').toString().trim();
        if (sId == null) continue;
        if (curName.isNotEmpty && sName.toLowerCase() == curName) continue;

        if (seenSuppIds.contains(sId)) continue;
        if (seenSuppNames.any((name) => isNameMatch(name, sName))) continue;

        seenSuppIds.add(sId);
        seenSuppNames.add(normalize(sName));
        suppliers.add({
          'conversation_id': 0,
          'company_id': widget.companyId,
          'supplier_id': sId,
          'executive_id': null,
          'company_name': sName,
          'enduser_name': sName,
          'location_coordinates': supp['location_coordinates'],
          'executive_name': '',
          'last_message': null,
          'is_supplier_conv': true,
          'is_outgoing_supplier': true,
        });
      }

      if (mounted) {
        setState(() {
          _customerConversations = customers;
          _supplierConversations = suppliers;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<dynamic> get _unifiedConversations {
    final all = <dynamic>[];

    // Customers (excluding pending requests)
    for (var c in _customerConversations) {
      if (!_isOrderRequest(c)) {
        all.add(c);
      }
    }

    // Suppliers
    all.addAll(_supplierConversations);

    // Sort chronologically by latest message
    all.sort((a, b) {
      final aTime = DateTime.tryParse(a['updated_at']?.toString() ?? '') ?? DateTime(2000);
      final bTime = DateTime.tryParse(b['updated_at']?.toString() ?? '') ?? DateTime(2000);
      return bTime.compareTo(aTime);
    });

    // Search query filter
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      return all.where((c) {
        final isOutgoing = c['is_outgoing_supplier'] == true;
        final name = (isOutgoing ? c['company_name'] : (c['enduser_name'] ?? c['company_name']))?.toString().toLowerCase() ?? '';
        final lastMsg = (c['last_message'] ?? '').toString().toLowerCase();
        return name.contains(q) || lastMsg.contains(q);
      }).toList();
    }

    // Filter chips
    if (_activeFilter == 'unread') {
      return all.where((c) => c['has_unread'] == true || (c['unread_count'] != null && (c['unread_count'] as num) > 0)).toList();
    } else if (_activeFilter == 'orders') {
      return all.where((c) {
        final lastMsg = (c['last_message'] ?? '').toString();
        return lastMsg.contains('New Order') || lastMsg.contains('🛍');
      }).toList();
    } else if (_activeFilter == 'suppliers') {
      return all.where((c) => c['is_supplier_conv'] == true || c['is_outgoing_supplier'] == true).toList();
    }

    return all;
  }

  void _openOrderRequestsPage() {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OrderRequestsScreen(
          companyId: widget.companyId,
          initialRequests: _orderRequests,
          onAccept: (convId) {
            _acceptRequest(convId);
          },
        ),
      ),
    ).then((_) {
      _loadAcceptedRequests();
      _loadConversations();
    });
  }

  Widget _buildFilterChips() {
    final chips = [
      {'id': 'all', 'label': 'All'},
      {'id': 'unread', 'label': 'Unread'},
      {'id': 'orders', 'label': 'Orders'},
      {'id': 'suppliers', 'label': 'Suppliers'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: chips.map((chip) {
          final isSelected = _activeFilter == chip['id'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _activeFilter = chip['id']!);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isSelected
                        ? const [Color(0xFFFFFFFF), Color(0xFFF6F9FF)]
                        : const [Color(0x99FFFFFF), Color(0x5CEBF0FA)],
                  ),
                  border: Border.all(
                    color: isSelected ? Colors.white : const Color(0xB3FFFFFF),
                    width: 1.2,
                  ),
                  boxShadow: isSelected
                      ? const [
                          BoxShadow(
                            color: Color(0x18141E3C),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  chip['label']!,
                  style: CompanyGlassTokens.textStyle(
                    size: 13.5,
                    weight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? CompanyGlassTokens.blue
                        : CompanyGlassTokens.muted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildWhatsAppChatList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: CompanyGlassTokens.blue),
      );
    }

    final list = _unifiedConversations;

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            widget.showBackButton ? 36 : 115,
          ),
          child: GlassCard(
            borderRadius: 26,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(
                    color: CompanyGlassTokens.softBlue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 28,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'No Messages',
                  style: CompanyGlassTokens.textStyle(
                    size: 17,
                    weight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Customer and supplier conversations will appear here.',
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
        ),
      );
    }

    return RefreshIndicator(
      color: CompanyGlassTokens.blue,
      onRefresh: _loadConversations,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          widget.showBackButton ? 28 : 115,
        ),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 11),
        itemBuilder: (context, index) {
          final conv = list[index];
          final isOutgoingSupplier = conv['is_outgoing_supplier'] == true;
          final isSupplier =
              isOutgoingSupplier || conv['is_supplier_conv'] == true;
          final name = (isOutgoingSupplier
                  ? conv['company_name']
                  : conv['enduser_name']) ??
              'Contact';
          final convId = _parseInt(conv['conversation_id']) ?? 0;
          final hasUnread = conv['has_unread'] == true ||
              (conv['unread_count'] != null &&
                  (conv['unread_count'] as num) > 0);
          final isSelected = _selectedConversations.contains(convId);

          final String lastMsgStr = conv['last_message']?.toString() ?? '';
          final bool isOrder = lastMsgStr.startsWith('🛍️ New Order') ||
              lastMsgStr.startsWith('🛒 New Order') ||
              lastMsgStr.startsWith('🛍 New Order') ||
              (lastMsgStr.contains('New Order') &&
                  !lastMsgStr.contains('Order Bill') &&
                  !lastMsgStr.contains('🧾'));
          final bool isVoiceNote = conv['has_audio'] == true &&
              (conv['last_message'] == null ||
                  conv['last_message'].toString().isEmpty);

          String previewText;
          if (isOrder) {
            previewText = 'New order placed';
          } else if (isVoiceNote) {
            previewText = 'Voice message';
          } else if (lastMsgStr.startsWith('[SUPPLIER_CONNECTION_REQUEST]')) {
            final cStatus = (conv['connection_status'] ?? 'pending').toString();
            if (cStatus == 'accepted') {
              previewText = 'Connected · Tap to add products';
            } else if (cStatus == 'declined') {
              previewText = 'Connection request declined';
            } else if (cStatus == 'disconnected') {
              previewText = 'Supplier disconnected';
            } else {
              previewText = 'Connection request pending';
            }
          } else if (lastMsgStr.startsWith('[SUPPLIER_ACCEPTED]')) {
            previewText = 'Connected · Tap to add products';
          } else if (lastMsgStr.startsWith('[SUPPLIER_DECLINED]')) {
            previewText = 'Connection request declined';
          } else if (lastMsgStr.startsWith('[SUPPLIER_DISCONNECTED]')) {
            previewText = 'Supplier disconnected';
          } else if (conv['last_message'] != null &&
              conv['last_message'].toString().isNotEmpty) {
            previewText = conv['last_message'].toString();
          } else if (isSupplier) {
            final execName = (conv['executive_name'] ?? '').toString().trim();
            previewText = execName.isNotEmpty
                ? 'Executive: $execName'
                : 'Tap to message supplier';
          } else {
            previewText = 'No messages yet';
          }

          final timestamp = _formatTimestamp(conv['updated_at']);

          return GestureDetector(
            onLongPress: () {
              HapticFeedback.heavyImpact();
              setState(() {
                _isSelectionMode = true;
                _selectedConversations.add(convId);
              });
            },
            child: GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              borderColor: isSelected ? CompanyGlassTokens.blue : Colors.white,
              onTap: () {
                if (_isSelectionMode && convId > 0) {
                  setState(() {
                    if (isSelected) {
                      _selectedConversations.remove(convId);
                      if (_selectedConversations.isEmpty) {
                        _isSelectionMode = false;
                      }
                    } else {
                      _selectedConversations.add(convId);
                    }
                  });
                } else {
                  HapticFeedback.selectionClick();
                  if (isSupplier) {
                    final isDirectSupp =
                        conv['is_direct_supplier_conv'] == true ||
                            conv['conversation_type'] == 'supplier';
                    if (isDirectSupp) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChatScreen(
                            conversationId: convId,
                            companyId: widget.companyId,
                            supplierId: _parseInt(conv['supplier_id']),
                            supplierUserId:
                                _parseInt(conv['supplier_user_id']),
                            titleName: name,
                            senderType: 'company',
                            targetPhone: (conv['phone'] ?? '').toString(),
                            isDirectSupplierConv: true,
                            initialConnectionStatus:
                                conv['connection_status']?.toString(),
                          ),
                        ),
                      ).then((_) => _loadConversations());
                      return;
                    }
                    final targetExecId = _parseInt(
                      conv['executive_id'] ?? conv['effective_user_id'],
                    );
                    if (targetExecId == null || targetExecId == 0) {
                      CustomSnackBar.show(
                        context: context,
                        message: 'No executive allocated for $name yet.',
                        isError: true,
                      );
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          conversationId: convId,
                          companyId: widget.companyId,
                          executiveId: targetExecId,
                          supplierId: _parseInt(conv['supplier_id']),
                          titleName: name,
                          senderType: 'company',
                          targetPhone:
                              (conv['phone'] ?? conv['executive_phone'])
                                  ?.toString(),
                        ),
                      ),
                    ).then((_) => _loadConversations());
                  } else {
                    final targetEnduserId = _parseInt(conv['enduser_id']) ?? 0;
                    if (targetEnduserId == 0) {
                      CustomSnackBar.show(
                        context: context,
                        message:
                            'Unable to open chat: Customer ID not found.',
                        isError: true,
                      );
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          conversationId: convId,
                          companyId: widget.companyId,
                          enduserId: targetEnduserId,
                          titleName: name,
                          senderType: 'company',
                          targetPhone: (conv['phone'] ?? conv['enduser_phone'])
                              ?.toString(),
                        ),
                      ),
                    ).then((_) => _loadConversations());
                  }
                }
              },
              child: Row(
                children: [
                  GlassAvatarCircle(
                    name: name,
                    imageUrl: (conv['supplier_logo_url'] ?? '')
                            .toString()
                            .trim()
                            .isNotEmpty
                        ? conv['supplier_logo_url'].toString().trim()
                        : null,
                    size: 46,
                    color: CompanyGlassTokens.blue,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CompanyGlassTokens.textStyle(
                            size: 15.5,
                            weight: hasUnread
                                ? FontWeight.w800
                                : FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (isOrder) ...[
                              const Icon(
                                Icons.shopping_bag_outlined,
                                size: 14,
                                color: CompanyGlassTokens.blue,
                              ),
                              const SizedBox(width: 4),
                            ] else if (isVoiceNote) ...[
                              const Icon(
                                Icons.mic_rounded,
                                size: 14,
                                color: CompanyGlassTokens.blue,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(
                                previewText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CompanyGlassTokens.textStyle(
                                  size: 13.5,
                                  weight: hasUnread
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: hasUnread
                                      ? CompanyGlassTokens.ink
                                      : CompanyGlassTokens.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (_isSelectionMode && convId > 0)
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected
                          ? CompanyGlassTokens.blue
                          : CompanyGlassTokens.subtle,
                      size: 22,
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (timestamp.isNotEmpty)
                          Text(
                            timestamp,
                            style: CompanyGlassTokens.textStyle(
                              size: 12,
                              weight: hasUnread
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: hasUnread
                                  ? CompanyGlassTokens.ink
                                  : CompanyGlassTokens.muted,
                            ),
                          ),
                        const SizedBox(height: 7),
                        if (hasUnread)
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: CompanyGlassTokens.blue,
                              shape: BoxShape.circle,
                            ),
                          )
                        else
                          const SizedBox(height: 9),
                      ],
                    ),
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
    final topInset = MediaQuery.of(context).padding.top;
    final reqCount = _orderRequests.length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (_isSelectionMode) ...[
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _isSelectionMode = false;
                            _selectedConversations.clear();
                          });
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: CompanyGlassTokens.ink,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ] else if (widget.showBackButton) ...[
                      const GlassBackButton(),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        _isSelectionMode
                            ? '${_selectedConversations.length} Selected'
                            : 'Messages',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 29,
                          weight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                    if (_isSelectionMode)
                      GestureDetector(
                        onTap: () async {
                          if (_selectedConversations.isEmpty) return;
                          final confirm = await showModalBottomSheet<bool>(
                            context: context,
                            backgroundColor: Colors.transparent,
                            builder: (ctx) => Container(
                              padding: EdgeInsets.fromLTRB(
                                22,
                                18,
                                22,
                                MediaQuery.of(ctx).padding.bottom + 18,
                              ),
                              decoration: const BoxDecoration(
                                color: Color(0xFFF6F8FD),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(28),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Delete Conversations?',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 19,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Are you sure you want to delete ${_selectedConversations.length} conversation(s)?',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14.5,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                CompanyGlassTokens.muted,
                                            side: const BorderSide(
                                              color: Color(0xFFD0D7E6),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 13,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          child: const Text('Cancel'),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                CompanyGlassTokens.red,
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 13,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          child: const Text('Delete'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );

                          if (confirm == true) {
                            final success =
                                await ApiService.deleteConversations(
                              _selectedConversations.toList(),
                            );
                            if (success && mounted) {
                              setState(() {
                                _isSelectionMode = false;
                                _selectedConversations.clear();
                              });
                              _loadConversations();
                            }
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: CompanyGlassTokens.redSoft,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: CompanyGlassTokens.red,
                            size: 20,
                          ),
                        ),
                      )
                    else ...[
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _showSearchBar = !_showSearchBar;
                            if (!_showSearchBar && _searchQuery.isNotEmpty) {
                              _searchController.clear();
                              _searchQuery = '';
                            }
                          });
                        },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _showSearchBar
                                ? CompanyGlassTokens.softBlue
                                : Colors.white.withValues(alpha: 0.78),
                            border: Border.all(color: Colors.white),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x14141E3C),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: _showSearchBar
                                ? CompanyGlassTokens.blue
                                : CompanyGlassTokens.muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _openOrderRequestsPage,
                          borderRadius: BorderRadius.circular(22),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: CompanyGlassTokens.blue,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Requests',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 13.5,
                                    weight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                if (reqCount > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '$reqCount',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 11,
                                        weight: FontWeight.w800,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_showSearchBar) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: GlassCard(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: CompanyGlassTokens.textStyle(size: 14.5),
                      decoration: InputDecoration(
                        hintText: 'Search chats or orders...',
                        hintStyle: CompanyGlassTokens.textStyle(
                          size: 14,
                          color: CompanyGlassTokens.subtle,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: CompanyGlassTokens.muted,
                          size: 20,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: CompanyGlassTokens.muted,
                                ),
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
                _buildFilterChips(),
                const SizedBox(height: 4),
              ],
              Expanded(child: _buildWhatsAppChatList()),
            ],
          ),
        ),
      ),
    );
  }
}
