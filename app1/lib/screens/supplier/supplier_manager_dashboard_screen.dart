import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../profile_screen.dart';
import 'register_executive_screen.dart';
import 'allocate_companies_screen.dart';
import '../chat/monitored_conversations_screen.dart';
import 'supplier_field_orders_screen.dart';

class SupplierManagerDashboardScreen extends StatefulWidget {
  final String userName;
  const SupplierManagerDashboardScreen({super.key, required this.userName});

  @override
  State<SupplierManagerDashboardScreen> createState() => _SupplierManagerDashboardScreenState();
}

class _SupplierManagerDashboardScreenState extends State<SupplierManagerDashboardScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _dashboardData;
  int? _managerId;
  String _managerName = '';
  String _managerArea = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _isLoading = true; _errorMessage = null; });
    final prefs = await SharedPreferences.getInstance();
    _managerId = prefs.getInt('supplierManagerId');
    _managerName = prefs.getString('supplierManagerName') ?? widget.userName;
    _managerArea = prefs.getString('supplierManagerArea') ?? '';

    if (_managerId == null) {
      if (mounted) {
        setState(() { _errorMessage = 'No manager session found.'; _isLoading = false; });
      }
      return;
    }
    try {
      final data = await ApiService.fetchManagerDashboard(_managerId!);
      if (mounted) {
        setState(() { _dashboardData = data; _isLoading = false; });
      }
    } catch (e) {
      if (mounted) {
        setState(() { _errorMessage = e.toString(); _isLoading = false; });
      }
    }
  }

  Widget _headerIconBtn(IconData icon, String tooltip, VoidCallback onTap, {bool isDestructive = false}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isDestructive ? const Color(0xFFFEE2E2) : const Color(0xFFE0F2FE),
            shape: BoxShape.circle,
            border: Border.all(
              color: isDestructive ? const Color(0xFFFECACA) : const Color(0xFFBAE6FD),
              width: 1.2,
            ),
          ),
          child: Center(
            child: Icon(
              icon,
              color: isDestructive ? Colors.redAccent : const Color(0xFF0284C7),
              size: 21,
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerStatPill(IconData icon, String value, String label, {VoidCallback? onTap}) {
    final card = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
                height: 1.1,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF64748B),
                height: 1.1,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );

    return Expanded(
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(18),
                child: card,
              ),
            )
          : card,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: RefreshIndicator(
          onRefresh: _load,
          color: const Color(0xFF0EA5E9),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _buildAppBar(topInset),
              if (_isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9)),
                    ),
                  ),
                )
              else if (_errorMessage != null)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.cloud_off_rounded, color: Colors.redAccent, size: 48),
                        const SizedBox(height: 12),
                        Text(_errorMessage!, style: const TextStyle(color: Color(0xFF64748B), fontSize: 14)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _load,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0EA5E9),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(child: _buildContent()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(double topInset) {
    final stats = _dashboardData?['stats'] as Map<String, dynamic>? ?? {};
    final executives = (_dashboardData?['executives'] as List?) ?? [];
    final executivesCount = stats['total_executives']?.toString() ?? '${executives.length}';
    final totalOrders = stats['total_orders']?.toString() ?? '0';

    final totalStores = executives.fold<int>(0, (sum, ex) {
      final alloc = ex['allocated_companies'] ?? ex['allocatedcompanies'] ?? 0;
      return sum + ((alloc is int) ? alloc : int.tryParse(alloc.toString()) ?? 0);
    });

    return SliverToBoxAdapter(
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 16),
        decoration: const BoxDecoration(
          color: Color(0xFFF8FAFC),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: Title on left, Profile button on right
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MANAGER DASHBOARD',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0284C7),
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _managerName.isNotEmpty ? _managerName : 'Manager Account',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.8,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _headerIconBtn(Icons.forum_rounded, 'Messages', () {
                      if (_managerId == null) return;
                      HapticFeedback.selectionClick();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => MonitoredConversationsScreen(
                            isSupplier: false,
                            managerId: _managerId,
                            title: 'Executive Chats',
                          ),
                        ),
                      ).then((_) => _load());
                    }),
                    const SizedBox(width: 8),
                    _headerIconBtn(Icons.person_rounded, 'Profile', () {
                      HapticFeedback.selectionClick();
                      final userRoleEmail = _managerArea.isNotEmpty 
                          ? 'Kerala Manager\n$_managerArea' 
                          : 'Kerala Manager';
                      Navigator.push(
                        context, 
                        MaterialPageRoute(
                          builder: (context) => ProfileScreen(
                            userName: _managerName, 
                            userEmail: userRoleEmail, 
                            fromHomeScreen: false,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Stats pills row
            Row(
              children: [
                _headerStatPill(Icons.badge_outlined, executivesCount, 'Executives'),
                const SizedBox(width: 8),
                _headerStatPill(
                  Icons.shopping_bag_outlined,
                  totalOrders,
                  'Orders',
                  onTap: () {
                    if (_managerId == null) return;
                    HapticFeedback.selectionClick();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SupplierFieldOrdersScreen(
                          managerId: _managerId,
                          supplierName: _managerName,
                        ),
                      ),
                    ).then((_) => _load());
                  },
                ),
                const SizedBox(width: 8),
                _headerStatPill(Icons.store_rounded, '$totalStores', 'Stores'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final executives = (_dashboardData?['executives'] as List?) ?? [];
    final recentOrders = (_dashboardData?['recent_orders'] as List?) ?? [];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          // Executives Section Header with Add Executive Button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _sectionTitle('My Executives (${executives.length})'),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: ElevatedButton.icon(
                  onPressed: () async {
                    if (_managerId == null) return;
                    final result = await Navigator.push(context, MaterialPageRoute(
                      builder: (_) => RegisterExecutiveScreen(managerId: _managerId!),
                    ));
                    if (result == true) _load();
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'Add Executive',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (executives.isEmpty)
            _emptyCard('No executives yet. Add your first executive.', Icons.people_outline_rounded)
          else
            ...executives.map((ex) => _executiveCard(ex)),

          const SizedBox(height: 28),

          // Orders Section Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _sectionTitle('Recent Orders (${recentOrders.length})'),
              if (_managerId != null)
                TextButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SupplierFieldOrdersScreen(
                          managerId: _managerId,
                          supplierName: _managerName,
                        ),
                      ),
                    ).then((_) => _load());
                  },
                  child: const Text(
                    'View All',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (recentOrders.isEmpty)
            _emptyCard('No orders placed yet.', Icons.receipt_long_outlined)
          else
            ...recentOrders.map((o) => _ExpandableOrderCard(order: o)),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => Text(
    title,
    style: const TextStyle(
      color: Color(0xFF1E293B),
      fontSize: 16,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.2,
    ),
  );

  Widget _emptyCard(String message, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFF94A3B8), size: 40),
          const SizedBox(height: 10),
          Text(
            message,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, fontWeight: FontWeight.w500),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _executiveCard(Map<String, dynamic> ex) {
    final execName = (ex['name'] ?? ex['executive_name'] ?? ex['executivename'] ?? '').toString();
    final rawExecId = ex['executive_id'] ?? ex['executiveid'] ?? ex['id'];
    final execId = rawExecId is int ? rawExecId : int.tryParse(rawExecId?.toString() ?? '');
    final ordersCount = ex['orders_taken'] ?? 0;
    final storesCount = ex['allocated_companies'] ?? ex['allocatedcompanies'] ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFFE0F2FE),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                execName.isNotEmpty ? execName[0].toUpperCase() : 'E',
                style: const TextStyle(
                  color: Color(0xFF0284C7),
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          // Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  execName.isNotEmpty ? execName : 'Executive',
                  style: const TextStyle(
                    color: Color(0xFF1E293B),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$ordersCount orders  •  $storesCount stores',
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Assign Stores Button
          OutlinedButton(
            onPressed: () async {
              if (execId == null) return;
              await Navigator.push(context, MaterialPageRoute(
                builder: (_) => AllocateCompaniesScreen(executiveId: execId, executiveName: execName, managerId: _managerId ?? 0),
              ));
              _load();
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF0EA5E9),
              side: const BorderSide(color: Color(0xFFBAE6FD), width: 1),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              visualDensity: VisualDensity.compact,
            ),
            child: const Text(
              'Stores',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpandableOrderCard extends StatefulWidget {
  final Map<String, dynamic> order;
  const _ExpandableOrderCard({required this.order});

  @override
  State<_ExpandableOrderCard> createState() => _ExpandableOrderCardState();
}

class _ExpandableOrderCardState extends State<_ExpandableOrderCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final items = (order['items'] as List<dynamic>?) ?? [];
    final compName = (order['company_name'] ?? order['companyname'] ?? order['name'] ?? 'Unknown Company').toString();
    final execName = (order['executive_name'] ?? order['executivename'] ?? 'Executive').toString();
    final totalUnits = items.fold<int>(0, (sum, i) => sum + ((i['quantity'] as int?) ?? 1));
    final bool isCompanyOrder = order['is_company_order'] == true ||
        order['order_source'] == 'company' ||
        (order['source_label'] != null &&
            order['source_label'].toString().toLowerCase().contains('company'));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: items.isEmpty ? null : () => setState(() => _isExpanded = !_isExpanded),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE0F2FE),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          compName.isNotEmpty ? compName[0].toUpperCase() : 'C',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0284C7),
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  compName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: Color(0xFF1E293B),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isCompanyOrder ? 'From Store • Exe: $execName' : 'Taken by: $execName',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (items.isNotEmpty) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${items.length} ${items.length == 1 ? "item" : "items"}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0EA5E9),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            _isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: const Color(0xFF0EA5E9),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_isExpanded && items.isNotEmpty) ...[
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Text(
                            'ORDER ITEMS',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$totalUnits Units Total',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0EA5E9),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...items.map<Widget>((item) {
                      final qty = item['quantity'] ?? 1;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item['product_name'] ?? 'Product',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Color(0xFF1E293B),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0EA5E9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Qty: $qty',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
