import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/product.dart';
import '../services/api_service.dart';
import '../widgets/custom_snackbar.dart';
import 'chat/chat_screen.dart';
import 'company/company_glass_theme.dart';

class OrderHistoryScreen extends StatefulWidget {
  final bool showBackButton;

  const OrderHistoryScreen({
    super.key,
    this.showBackButton = true,
  });

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  bool _isLoading = true;
  List<dynamic> _orders = [];
  bool _isCompany = false;
  int? _endUserId;
  int? _companyId;
  String _selectedFilter = 'All';
  String _searchQuery = '';
  bool _sortOldestFirst = false;
  final TextEditingController _searchController = TextEditingController();

  // Cached company logos & product catalogs so order cards show real store & product photos.
  final Map<int, String> _companyLogosById = {};
  final Map<int, List<Product>> _productsByCompany = {};
  final Set<int> _loadingProductCompanies = {};

  final List<String> _filters = [
    'All',
    'Pending',
    'Accepted',
    'Delivered',
    'Declined',
  ];

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    if (mounted) setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final endUserId = prefs.getInt('endUserId');
    final companyId = prefs.getInt('companyId');
    final isCompanyLoggedIn = prefs.getBool('isLoggedIn') ?? false;

    _endUserId = endUserId;
    _companyId = companyId;

    List<dynamic> fetchedOrders = [];
    bool compMode = false;

    if (isCompanyLoggedIn && companyId != null) {
      fetchedOrders = await ApiService.fetchCompanyOrders(companyId);
      compMode = true;
    } else if (endUserId != null) {
      fetchedOrders = await ApiService.fetchEnduserOrders(endUserId);
      compMode = false;
    }

    if (mounted) {
      setState(() {
        _orders = fetchedOrders;
        _isCompany = compMode;
        _isLoading = false;
      });
    }

    _preloadCompanyMediaForOrders(fetchedOrders);
  }

  Future<void> _preloadCompanyMediaForOrders(List<dynamic> orders) async {
    if (orders.isEmpty) return;

    // Fetch store logos once if end-user
    if (!_isCompany && _companyLogosById.isEmpty) {
      try {
        final companies = await CompanyService.fetchCompanies();
        final logoMap = <int, String>{};
        for (final c in companies) {
          final rawId = c['companyid'] ?? c['company_id'] ?? c['id'];
          final cid =
              rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
          final url = (c['companylogourl'] ?? c['company_logo_url'] ?? '')
              .toString()
              .trim();
          if (cid != null && cid > 0 && url.isNotEmpty) {
            logoMap[cid] = url;
          }
        }
        if (mounted && logoMap.isNotEmpty) {
          setState(() => _companyLogosById.addAll(logoMap));
        }
      } catch (_) {}
    }

    // Preload product catalogs per companyId present in orders
    final companyIds = <int>{};
    for (final order in orders) {
      final rawCid = order['company_id'];
      final cid = rawCid is int
          ? rawCid
          : int.tryParse(rawCid?.toString() ?? '') ?? (_companyId ?? 0);
      if (cid > 0) companyIds.add(cid);
    }
    if (_isCompany && _companyId != null && _companyId! > 0) {
      companyIds.add(_companyId!);
    }

    for (final cid in companyIds) {
      if (_productsByCompany.containsKey(cid) ||
          _loadingProductCompanies.contains(cid)) {
        continue;
      }
      _loadingProductCompanies.add(cid);
      unawaited(
        ApiService.fetchProducts(companyId: cid).then((prods) {
          _loadingProductCompanies.remove(cid);
          if (mounted && prods.isNotEmpty) {
            setState(() => _productsByCompany[cid] = prods);
          }
        }).catchError((_) {
          _loadingProductCompanies.remove(cid);
        }),
      );
    }
  }

  int _countForFilter(String filter) {
    if (filter == 'All') return _orders.length;
    return _orders
        .where(
          (o) =>
              (o['order_status'] ?? 'pending').toString().toLowerCase() ==
              filter.toLowerCase(),
        )
        .length;
  }

  List<dynamic> get _filteredOrders {
    var list = List<dynamic>.from(_orders);

    if (_selectedFilter != 'All') {
      list = list
          .where(
            (o) =>
                (o['order_status'] ?? 'pending').toString().toLowerCase() ==
                _selectedFilter.toLowerCase(),
          )
          .toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      list = list.where((o) {
        final title = _isCompany
            ? (o['enduser_name'] ?? '').toString().toLowerCase()
            : (o['company_name'] ?? '').toString().toLowerCase();
        final text = (o['text_content'] ?? '').toString().toLowerCase();
        final status = (o['order_status'] ?? '').toString().toLowerCase();
        final idStr = (o['id'] ?? '').toString();
        return title.contains(q) ||
            text.contains(q) ||
            status.contains(q) ||
            idStr.contains(q);
      }).toList();
    }

    list.sort((a, b) {
      final da = DateTime.tryParse((a['timestamp'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final db = DateTime.tryParse((b['timestamp'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return _sortOldestFirst ? da.compareTo(db) : db.compareTo(da);
    });

    return list;
  }

  void _openChatWithCompany(dynamic order) {
    HapticFeedback.selectionClick();
    final parsedCompId = order['company_id'] is int
        ? order['company_id']
        : int.tryParse(order['company_id']?.toString() ?? '') ?? 0;
    final compId = parsedCompId > 0 ? parsedCompId : (_companyId ?? 0);
    final convId = order['conversation_id'] is int
        ? order['conversation_id']
        : int.tryParse(order['conversation_id']?.toString() ?? '') ?? 0;
    final targetEnduserId = order['enduser_id'] is int
        ? order['enduser_id']
        : (int.tryParse(order['enduser_id']?.toString() ?? '') ?? _endUserId);
    final title = _isCompany
        ? (order['enduser_name'] ?? 'Customer').toString()
        : (order['company_name'] ?? 'Store').toString();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          conversationId: convId,
          companyId: compId,
          enduserId: targetEnduserId,
          titleName: title,
          senderType: _isCompany ? 'company' : 'enduser',
          targetPhone: (order['phone'] ??
                  order['company_phone'] ??
                  order['enduser_phone'])
              ?.toString(),
        ),
      ),
    ).then((_) => _loadOrders());
  }

  ({List<Map<String, String>> items, String? note}) _parseOrderContent(
    String rawText,
  ) {
    String cleanText = rawText;
    cleanText =
        cleanText.replaceFirst(RegExp(r'^(🛍️|🛒|🛍)\s*New Order'), '').trim();
    if (cleanText.startsWith(':')) {
      cleanText = cleanText.substring(1).trim();
    }

    final lines = cleanText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final List<Map<String, String>> items = [];
    String? noteText;
    final RegExp qtyRegex = RegExp(r'\(?(x?\d+)\)?$', caseSensitive: false);

    for (var line in lines) {
      final lower = line.toLowerCase();
      if (lower.startsWith('note:')) {
        final extracted = line.substring(5).trim();
        if (extracted.isNotEmpty) noteText = extracted;
        continue;
      }
      if (lower.contains('new order') ||
          lower.startsWith('from:') ||
          lower.startsWith('buyer:')) {
        continue;
      }

      String cleanLine =
          line.replaceFirst(RegExp(r'^[^a-zA-Z0-9]+'), '').trim();
      cleanLine = cleanLine
          .replaceAll(
            RegExp(r'(\s*-\s*)?(₹|Rs\.?)\s*[0-9,.]+', caseSensitive: false),
            '',
          )
          .trim();

      String name = cleanLine;
      String qty = 'x1';

      final match = qtyRegex.firstMatch(cleanLine);
      if (match != null) {
        final rawQty = match.group(1) ?? '1';
        qty = rawQty.toLowerCase().startsWith('x')
            ? rawQty.toLowerCase()
            : 'x$rawQty';
        name = cleanLine.substring(0, match.start).trim();
      }

      name = name.replaceAll(RegExp(r'[,:\-–]+$'), '').trim();
      if (name.isNotEmpty) {
        items.add({'name': name, 'qty': qty});
      }
    }

    return (items: items, note: noteText);
  }

  Product? _findProductForCompany(int compId, String rawName) {
    final list = _productsByCompany[compId];
    if (list == null || list.isEmpty) return null;
    final target = rawName.trim().toLowerCase();
    for (final p in list) {
      if (p.name.trim().toLowerCase() == target) return p;
    }
    for (final p in list) {
      final candidate = p.name.trim().toLowerCase();
      if (candidate.contains(target) || target.contains(candidate)) {
        return p;
      }
    }
    return null;
  }

  String _resolveMediaUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('blob:') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final baseUrl =
        ApiService.baseUrl.replaceAll('/api', '').replaceAll(RegExp(r'/+$'), '');
    if (trimmed.startsWith('/media/')) return '$baseUrl$trimmed';
    if (trimmed.startsWith('media/')) return '$baseUrl/$trimmed';
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/media/$trimmed';
  }

  Widget _buildProductThumb(int compId, String itemName) {
    final matched = _findProductForCompany(compId, itemName);
    final fallback = Center(
      child: Icon(
        Product.getCategoryIcon(
          matched != null && matched.category.trim().isNotEmpty
              ? matched.category
              : itemName,
        ),
        size: 18,
        color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
      ),
    );

    Widget content = fallback;
    if (matched != null && matched.images.isNotEmpty) {
      final rawPath = matched.images.first.path.trim();
      if (rawPath.startsWith('http') ||
          rawPath.startsWith('blob:') ||
          rawPath.startsWith('data:') ||
          rawPath.startsWith('media/') ||
          rawPath.startsWith('/media/')) {
        content = Padding(
          padding: const EdgeInsets.all(3),
          child: Image.network(
            _resolveMediaUrl(rawPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        );
      } else if (!kIsWeb && rawPath.isNotEmpty) {
        content = Padding(
          padding: const EdgeInsets.all(3),
          child: Image.file(
            File(rawPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        );
      }
    }

    return Container(
      width: 36,
      height: 36,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: content,
    );
  }

  String _formatDateTime(dynamic timestampStr) {
    if (timestampStr == null) return '';
    try {
      final dt = DateTime.parse(timestampStr.toString()).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);

      final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final amPm = dt.hour >= 12 ? 'PM' : 'AM';
      final timeStr = '$hour:$minute $amPm';

      if (diff.inDays == 0 && dt.day == now.day) {
        return 'Today, $timeStr';
      } else if (diff.inDays == 1 || (diff.inDays == 0 && dt.day != now.day)) {
        return 'Yesterday, $timeStr';
      }

      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final year = dt.year;
      return '$day/$month/$year · $timeStr';
    } catch (_) {
      return timestampStr.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final orders = _filteredOrders;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: RefreshIndicator(
              onRefresh: _loadOrders,
              color: CompanyGlassTokens.blue,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  0,
                  topInset + 14,
                  0,
                  widget.showBackButton ? 34 : 115,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 14),
                    _buildSearchBar(),
                    const SizedBox(height: 12),
                    _buildFilterPills(),
                    const SizedBox(height: 16),
                    _buildOrdersSection(orders),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.showBackButton) ...[
            const GlassBackButton(),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isCompany ? 'CUSTOMER ORDERS' : 'ORDER TRACKER',
                  style: CompanyGlassTokens.textStyle(
                    color: CompanyGlassTokens.blue,
                    size: 11.5,
                    weight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Orders',
                  style: CompanyGlassTokens.textStyle(
                    color: CompanyGlassTokens.ink,
                    size: 29,
                    weight: FontWeight.w800,
                    height: 1.1,
                    letterSpacing: -0.7,
                  ),
                ),
              ],
            ),
          ),
          if (!_isLoading && _orders.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white, width: 1.2),
                boxShadow: const [
                  BoxShadow(
                    color: CompanyGlassTokens.shadowColor,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                '${_orders.length} total',
                style: CompanyGlassTokens.textStyle(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: CompanyGlassTokens.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(26),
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
                style: CompanyGlassTokens.textStyle(
                  color: CompanyGlassTokens.ink,
                  size: 14.5,
                  weight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Search stores, products, order ID...',
                  hintStyle: CompanyGlassTokens.textStyle(
                    size: 14,
                    color: const Color(0xFF8C94A6),
                  ),
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
            ),
            if (_searchQuery.isNotEmpty)
              IconButton(
                icon: const Icon(
                  Icons.clear_rounded,
                  color: CompanyGlassTokens.muted,
                  size: 18,
                ),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _sortOldestFirst = !_sortOldestFirst);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _sortOldestFirst
                        ? CompanyGlassTokens.blue
                        : CompanyGlassTokens.softBlue,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_vert_rounded,
                        color: _sortOldestFirst
                            ? Colors.white
                            : CompanyGlassTokens.blue,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _sortOldestFirst ? 'Oldest' : 'Latest',
                        style: CompanyGlassTokens.textStyle(
                          color: _sortOldestFirst
                              ? Colors.white
                              : CompanyGlassTokens.blue,
                          size: 12.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForFilter(String filter) {
    return switch (filter) {
      'Pending' => Icons.schedule_rounded,
      'Accepted' => Icons.check_circle_outline_rounded,
      'Delivered' => Icons.task_alt_rounded,
      'Declined' => Icons.cancel_outlined,
      _ => Icons.grid_view_rounded,
    };
  }

  Widget _buildFilterPills() {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: CompanyGlassTokens.divider, width: 1),
        ),
      ),
      child: SizedBox(
        height: 44,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _filters.length,
          itemBuilder: (context, i) {
            final filter = _filters[i];
            final isSelected = _selectedFilter == filter;
            final count = _countForFilter(filter);
            final tabColor =
                isSelected ? CompanyGlassTokens.blue : CompanyGlassTokens.muted;

            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedFilter = filter);
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                margin: EdgeInsets.only(right: i == _filters.length - 1 ? 4 : 20),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected
                          ? CompanyGlassTokens.blue
                          : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (filter == 'All')
                      AllCategoriesGridIcon(size: 16, color: tabColor)
                    else
                      Icon(_iconForFilter(filter), size: 16, color: tabColor),
                    const SizedBox(width: 6),
                    Text(
                      filter,
                      style: CompanyGlassTokens.textStyle(
                        size: 13.5,
                        weight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: tabColor,
                      ),
                    ),
                    if (_orders.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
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
          },
        ),
      ),
    );
  }

  Widget _buildOrdersSection(List<dynamic> orders) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 64),
              child: Center(
                child: CircularProgressIndicator(
                  valueColor:
                      AlwaysStoppedAnimation<Color>(CompanyGlassTokens.blue),
                ),
              ),
            )
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: child,
              ),
              child: orders.isEmpty
                  ? KeyedSubtree(
                      key: ValueKey('empty-$_selectedFilter-$_searchQuery'),
                      child: _buildEmptyState(),
                    )
                  : ListView.builder(
                      key: ValueKey(
                        'orders-$_selectedFilter-$_searchQuery-$_sortOldestFirst',
                      ),
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: orders.length,
                      itemBuilder: (context, index) {
                        final order = orders[index];
                        final itemKey = order['id'] != null
                            ? ValueKey('order-${order['id']}')
                            : ValueKey('order-idx-$index');
                        final staggerMs = (index.clamp(0, 5)) * 40;
                        return TweenAnimationBuilder<double>(
                          key: ValueKey(
                            'anim-$_selectedFilter-$_sortOldestFirst-${order['id'] ?? index}',
                          ),
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: Duration(milliseconds: 260 + staggerMs),
                          curve: Curves.easeOutCubic,
                          builder: (context, val, child) {
                            return Opacity(
                              opacity: val,
                              child: Transform.translate(
                                offset: Offset(0, 14 * (1 - val)),
                                child: child,
                              ),
                            );
                          },
                          child: _buildOrderCard(order, key: itemKey),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final bool isFiltering = _selectedFilter != 'All' || _searchQuery.isNotEmpty;
    final String title = isFiltering
        ? (_selectedFilter != 'All'
            ? 'No $_selectedFilter orders'
            : 'No orders found')
        : 'No orders placed yet';

    return GlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.symmetric(vertical: 46, horizontal: 22),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: const BoxDecoration(
                color: CompanyGlassTokens.softBlue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                color: CompanyGlassTokens.blue,
                size: 32,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: CompanyGlassTokens.textStyle(
                size: 19,
                weight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isFiltering
                  ? 'Try searching another keyword or switch status filter above.'
                  : 'Orders you place with stores will appear here with live tracking and quick chat access.',
              textAlign: TextAlign.center,
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                color: CompanyGlassTokens.muted,
                height: 1.4,
              ),
            ),
            if (isFiltering) ...[
              const SizedBox(height: 20),
              GestureDetector(
                onTap: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _selectedFilter = 'All';
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: CompanyGlassTokens.blue,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Clear Filters',
                    style: CompanyGlassTokens.textStyle(
                      size: 14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _callOrderParty(dynamic order, String titleName) async {
    HapticFeedback.selectionClick();
    final phone =
        (order['phone'] ?? order['company_phone'] ?? order['enduser_phone'] ?? '')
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

    final orderCompId = order['company_id'] is int
        ? order['company_id']
        : int.tryParse(order['company_id']?.toString() ?? '') ??
            (_companyId ?? 0);
    final orderEnduserId = order['enduser_id'] is int
        ? order['enduser_id']
        : int.tryParse(order['enduser_id']?.toString() ?? '') ?? _endUserId;
    final details = await ApiService.getConversationDetails(
      conversationId:
          int.tryParse(order['conversation_id']?.toString() ?? '') ?? 0,
      companyId: orderCompId,
      enduserId: orderEnduserId,
    );
    final fallbackPhone = details != null
        ? (_isCompany ? details['enduser_phone'] : details['company_phone'])
            ?.toString()
            .trim()
        : null;
    if (fallbackPhone != null && fallbackPhone.isNotEmpty) {
      final cleanPhone = fallbackPhone.replaceAll(RegExp(r'[^0-9+]'), '');
      final url = Uri.parse('tel:$cleanPhone');
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
        return;
      }
    }
    if (mounted) {
      CustomSnackBar.show(
        context: context,
        message: 'Phone number not available for $titleName',
        isError: true,
      );
    }
  }

  Widget _buildOrderCard(dynamic order, {Key? key}) {
    final titleName = _isCompany
        ? (order['enduser_name'] ?? 'Customer').toString()
        : (order['company_name'] ?? 'Store').toString();
    final parsedCompId = order['company_id'] is int
        ? order['company_id']
        : int.tryParse(order['company_id']?.toString() ?? '') ??
            (_companyId ?? 0);
    final logoUrl = !_isCompany ? _companyLogosById[parsedCompId] : null;
    final timestamp = order['timestamp'] ?? '';
    final orderStatus =
        (order['order_status'] ?? 'pending').toString().toLowerCase();
    final rawText = (order['text_content'] ?? '').toString();
    final orderId = order['id']?.toString() ?? '';

    final parsed = _parseOrderContent(rawText);
    final parsedItems = parsed.items;
    final noteText = parsed.note;
    final formattedDate = _formatDateTime(timestamp);

    final (
      IconData statusIcon,
      Color statusColor,
      Color statusBg,
      String statusLabel,
    ) = switch (orderStatus) {
      'accepted' => (
          Icons.check_circle_rounded,
          CompanyGlassTokens.green,
          CompanyGlassTokens.greenSoft,
          'Accepted',
        ),
      'confirmed' => (
          Icons.lock_rounded,
          CompanyGlassTokens.blue,
          CompanyGlassTokens.softBlue,
          'Secured',
        ),
      'packed' => (
          Icons.inventory_2_rounded,
          const Color(0xFFC25710),
          const Color(0xFFFFF3E6),
          'Packed',
        ),
      'delivered' => (
          Icons.task_alt_rounded,
          CompanyGlassTokens.green,
          CompanyGlassTokens.greenSoft,
          'Delivered',
        ),
      'declined' => (
          Icons.cancel_rounded,
          CompanyGlassTokens.red,
          CompanyGlassTokens.redSoft,
          'Declined',
        ),
      'cancelled' => (
          Icons.block_rounded,
          CompanyGlassTokens.red,
          CompanyGlassTokens.redSoft,
          'Cancelled',
        ),
      _ => (
          Icons.schedule_rounded,
          const Color(0xFFC25710),
          const Color(0xFFFFF3E6),
          'Pending',
        ),
    };

    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(16),
        onTap: () => _openChatWithCompany(order),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Store / Customer Header Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GlassAvatarCircle(
                  name: titleName.isNotEmpty ? titleName : 'Store',
                  imageUrl: logoUrl,
                  size: 46,
                  fontSize: 16,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 17,
                          weight: FontWeight.w800,
                          letterSpacing: -0.35,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (orderId.isNotEmpty) 'Order #$orderId',
                          if (formattedDate.isNotEmpty) formattedDate,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 12,
                          weight: FontWeight.w500,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _callOrderParty(order, titleName),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: CompanyGlassTokens.softBlue,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.call_outlined,
                      size: 18,
                      color: CompanyGlassTokens.blue,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Neutral Ordered Items Container matching redesigned Order Details card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFBFD),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFFEBEEF3),
                  width: 1,
                ),
              ),
              child: parsedItems.isNotEmpty
                  ? Column(
                      children: List.generate(parsedItems.length, (i) {
                        final item = parsedItems[i];
                        final name = item['name'] ?? '';
                        final qty = item['qty'] ?? 'x1';
                        final matched =
                            _findProductForCompany(parsedCompId, name);
                        final unitText = matched?.unit?.trim() ?? '';
                        final catText = matched?.category.trim() ?? '';
                        final metaText = [
                          if (catText.isNotEmpty) catText,
                          if (unitText.isNotEmpty) unitText,
                        ].join(' · ');

                        return Column(
                          children: [
                            if (i > 0)
                              const Divider(
                                height: 1,
                                thickness: 1,
                                color: Color(0xFFEDEFF4),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                children: [
                                  _buildProductThumb(parsedCompId, name),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 13.8,
                                            weight: FontWeight.w700,
                                            color: CompanyGlassTokens.ink,
                                          ),
                                        ),
                                        if (metaText.isNotEmpty) ...[
                                          const SizedBox(height: 1.5),
                                          Text(
                                            metaText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: CompanyGlassTokens.textStyle(
                                              size: 11,
                                              weight: FontWeight.w500,
                                              color: CompanyGlassTokens.muted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9.5,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: const Color(0xFFE5E8EE),
                                        width: 1,
                                      ),
                                    ),
                                    child: Text(
                                      qty,
                                      style: CompanyGlassTokens.textStyle(
                                        size: 12.5,
                                        weight: FontWeight.w800,
                                        color: CompanyGlassTokens.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Text(
                        rawText.isNotEmpty
                            ? rawText
                            : 'Items information unavailable',
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          color: CompanyGlassTokens.muted,
                          height: 1.35,
                        ),
                      ),
                    ),
            ),

            if (noteText != null && noteText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFBFD),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFEBEEF3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      size: 16,
                      color: CompanyGlassTokens.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        noteText,
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Bottom Status Pill + Chat CTA
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFBFD),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFEBEEF3),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: statusBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(statusIcon, size: 13.5, color: statusColor),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        statusLabel,
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          weight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9.5,
                  ),
                  decoration: BoxDecoration(
                    color: CompanyGlassTokens.blue,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const MessagesChatBubblesIcon(
                        size: 15,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isCompany ? 'Open Chat' : 'Message Store',
                        style: CompanyGlassTokens.textStyle(
                          color: Colors.white,
                          size: 13,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
