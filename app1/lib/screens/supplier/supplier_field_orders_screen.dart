import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/custom_snackbar.dart';

class SupplierFieldOrdersScreen extends StatefulWidget {
  final int? supplierUserId;
  final int? managerId;
  final String supplierName;

  const SupplierFieldOrdersScreen({
    super.key,
    this.supplierUserId,
    this.managerId,
    required this.supplierName,
  });

  @override
  State<SupplierFieldOrdersScreen> createState() => _SupplierFieldOrdersScreenState();
}

class _SupplierFieldOrdersScreenState extends State<SupplierFieldOrdersScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _allOrders = [];
  String _orderSearchQuery = '';

  int? _selectedCompanyIdForOrders;
  String? _selectedCompanyNameForOrders;
  String _companyOrdersFilter = 'All';

  static const Color _bgScreen = Color(0xFFF8FAFC);
  static const Color _tileBorderColor = Color(0xFFCBD5E1);
  static const Color _primarySky = Color(0xFF0EA5E9);
  static const Color _primarySkyDark = Color(0xFF0284C7);

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      List<dynamic> rawOrders = [];
      if (widget.managerId != null) {
        rawOrders = await ApiService.fetchSupplierManagerOrders(widget.managerId!);
      } else if (widget.supplierUserId != null) {
        rawOrders = await ApiService.fetchAllSupplierFieldOrders(widget.supplierUserId!);
      }
      if (mounted) {
        setState(() {
          _allOrders = rawOrders.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _allOrders.sort((a, b) {
            final aDate = a['created_at'] ?? a['date'] ?? '';
            final bDate = b['created_at'] ?? b['date'] ?? '';
            return bDate.toString().compareTo(aDate.toString());
          });
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? 0;
  }

  String _formatOrderDate(dynamic dateVal) {
    if (dateVal == null) return '';
    try {
      final dt = DateTime.parse(dateVal.toString()).toLocal();
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final day = dt.day;
      final month = months[dt.month - 1];
      final year = dt.year;
      final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '$day $month $year, $hour:$minute $period';
    } catch (_) {
      return dateVal.toString();
    }
  }

  void _openCompanyOrders(int compId, String compName) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCompanyIdForOrders = compId;
      _selectedCompanyNameForOrders = compName;
      _companyOrdersFilter = 'All';
    });
  }

  void _closeCompanyOrders() {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCompanyIdForOrders = null;
      _selectedCompanyNameForOrders = null;
      _companyOrdersFilter = 'All';
    });
  }

  Future<void> _confirmDeleteSingleOrder(int orderId, String compName) async {
    HapticFeedback.mediumImpact();
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Delete Order #$orderId?',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Are you sure you want to delete this order for "$compName"? This action cannot be undone.',
                style: const TextStyle(
                  fontSize: 15,
                  color: Color(0xFF475569),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Delete', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirm != true) return;

    try {
      final success = await ApiService.deleteExecutiveOrder(orderId);
      if (success) {
        if (mounted) {
          setState(() {
            _allOrders.removeWhere((o) {
              final id = _parseInt(o['order_id'] ?? o['id'] ?? o['orderid']);
              return id == orderId;
            });
          });
          CustomSnackBar.show(
            context: context,
            message: 'Order #$orderId deleted successfully',
            isError: false,
          );
        }
      } else {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Failed to delete Order #$orderId',
            isError: true,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Error deleting order: $e',
          isError: true,
        );
      }
    }
  }

  Map<int, Map<String, dynamic>> get _groupedOrdersByCompany {
    final Map<int, Map<String, dynamic>> map = {};
    for (final order in _allOrders) {
      final compId = _parseInt(order['company_id'] ?? order['companyid']);
      final compName = (order['company_name'] ?? order['companyname'] ?? order['name'] ?? 'Unknown Company').toString();
      final key = compId > 0 ? compId : compName.hashCode;
      if (!map.containsKey(key)) {
        map[key] = {
          'company_id': compId,
          'company_name': compName,
          'key': key,
          'orders': <dynamic>[],
        };
      }
      (map[key]!['orders'] as List<dynamic>).add(order);
    }
    return map;
  }

  List<Map<String, dynamic>> get _filteredCompanyOrderGroups {
    final groups = _groupedOrdersByCompany.values.toList();
    if (_orderSearchQuery.trim().isEmpty) return groups;
    final q = _orderSearchQuery.toLowerCase().trim();
    return groups.where((group) {
      final cName = group['company_name'].toString().toLowerCase();
      if (cName.contains(q)) return true;
      final orders = group['orders'] as List<dynamic>;
      return orders.any((o) {
        final orderId = (o['order_id'] ?? o['id'] ?? '').toString().toLowerCase();
        final execName = (o['executive_name'] ?? o['executivename'] ?? '').toString().toLowerCase();
        final items = o['items'] as List<dynamic>? ?? [];
        return orderId.contains(q) ||
            execName.contains(q) ||
            items.any((i) => (i['product_name'] ?? '').toString().toLowerCase().contains(q));
      });
    }).toList();
  }

  List<dynamic> _getOrdersForCompany(int compKey) {
    final group = _groupedOrdersByCompany[compKey];
    if (group == null) return [];
    return group['orders'] as List<dynamic>;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedCompanyIdForOrders == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _selectedCompanyIdForOrders != null) {
          _closeCompanyOrders();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: _bgScreen,
          body: SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(_primarySky),
                          ),
                        )
                      : _errorMessage != null
                          ? _buildErrorView()
                          : _selectedCompanyIdForOrders == null
                              ? _buildCompanyGroupsView()
                              : _buildDedicatedCompanyOrdersView(_selectedCompanyIdForOrders!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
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
              children: [
                const Text(
                  'Field Orders',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.6,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.supplierName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _loadOrders,
            tooltip: 'Refresh orders',
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 48),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Failed to load field orders',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadOrders,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primarySky,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompanyGroupsView() {
    return Column(
      children: [
        // Search Bar (Exact duplicate of executive My Orders tab)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _tileBorderColor, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: TextField(
              textAlignVertical: TextAlignVertical.center,
              onChanged: (val) => setState(() => _orderSearchQuery = val),
              decoration: const InputDecoration(
                hintText: 'Search companies...',
                hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
                prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),

        // Company Groups List
        Expanded(
          child: _filteredCompanyOrderGroups.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 56, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      Text(
                        _allOrders.isEmpty
                            ? 'No field orders submitted yet.'
                            : 'No companies match your search.',
                        style: const TextStyle(fontSize: 14, color: Colors.black54, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: _filteredCompanyOrderGroups.length,
                  itemBuilder: (context, index) {
                    final group = _filteredCompanyOrderGroups[index];
                    final compName = group['company_name'] as String;
                    final key = group['key'] as int;
                    final orders = group['orders'] as List<dynamic>;
                    final latestOrder = orders.isNotEmpty ? orders.first : null;
                    final latestDate = latestOrder != null ? _formatOrderDate(latestOrder['created_at']) : '';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _tileBorderColor, width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _openCompanyOrders(key, compName),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Container(
                                  width: 50,
                                  height: 50,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE0F2FE),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    compName.isNotEmpty ? compName[0].toUpperCase() : 'C',
                                    style: const TextStyle(
                                      color: _primarySkyDark,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 20,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        compName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: Color(0xFF1E293B),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: _primarySky.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '${orders.length} ${orders.length == 1 ? "Order" : "Orders"}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: _primarySkyDark,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (latestDate.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          'Latest: $latestDate',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF94A3B8),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: _primarySkyDark),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDedicatedCompanyOrdersView(int compKey) {
    final companyOrders = _getOrdersForCompany(compKey);
    final compName = _selectedCompanyNameForOrders ?? 'Company Orders';

    final filteredOrders = companyOrders.where((o) {
      final bool isStore = o['is_company_order'] == true ||
          o['order_source'] == 'company' ||
          (o['source_label'] != null &&
              o['source_label'].toString().toLowerCase().contains('company'));
      if (_companyOrdersFilter == 'Store') return isStore;
      if (_companyOrdersFilter == 'Field') return !isStore;
      return true;
    }).toList();

    return Column(
      children: [
        // Header Card with Back Button & Company Title
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _tileBorderColor, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _closeCompanyOrders,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.arrow_back_rounded, size: 18, color: Color(0xFF1E293B)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        compName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${companyOrders.length} ${companyOrders.length == 1 ? "order" : "orders"} submitted',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Filter Selector (All / Order from Store / Taken by Executive)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildCompanyOrderFilterChip(
                  label: 'All',
                  isSelected: _companyOrdersFilter == 'All',
                  onTap: () => setState(() => _companyOrdersFilter = 'All'),
                ),
                const SizedBox(width: 8),
                _buildCompanyOrderFilterChip(
                  label: 'Order from Store',
                  isSelected: _companyOrdersFilter == 'Store',
                  onTap: () => setState(() => _companyOrdersFilter = 'Store'),
                ),
                const SizedBox(width: 8),
                _buildCompanyOrderFilterChip(
                  label: 'Taken by Executive',
                  isSelected: _companyOrdersFilter == 'Field',
                  onTap: () => setState(() => _companyOrdersFilter = 'Field'),
                ),
              ],
            ),
          ),
        ),

        // Orders List
        Expanded(
          child: filteredOrders.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 10),
                      Text(
                        _companyOrdersFilter == 'Store'
                            ? 'No orders from store for this company.'
                            : (_companyOrdersFilter == 'Field'
                                ? 'No executive-taken orders for this company.'
                                : 'No orders found for this company.'),
                        style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: filteredOrders.length,
                  itemBuilder: (context, index) {
                    final order = filteredOrders[index];
                    final parsedId = _parseInt(order['order_id'] ?? order['id'] ?? order['orderid']);
                    final int orderId = parsedId != 0 ? parsedId : (index + 1);
                    final items = order['items'] as List<dynamic>? ?? [];
                    final bool isVerified = order['is_location_verified'] == true;
                    final bool isCompanyOrder = order['is_company_order'] == true ||
                        order['order_source'] == 'company' ||
                        (order['source_label'] != null &&
                            order['source_label'].toString().toLowerCase().contains('company'));
                    final formattedDate = _formatOrderDate(order['created_at']);
                    final execName = (order['executive_name'] ?? order['executivename'] ?? 'Executive').toString();
                    final managerName = (order['manager_name'] ?? order['managername'] ?? '').toString();
                    final status = (order['status'] ?? '').toString();

                    return GestureDetector(
                      onLongPress: () => _confirmDeleteSingleOrder(orderId, compName),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _tileBorderColor, width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Order Header: Order ID & Date on top
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: const BoxDecoration(
                                color: Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.only(
                                  topLeft: Radius.circular(19),
                                  topRight: Radius.circular(19),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                    decoration: BoxDecoration(
                                      color: _primarySky.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: _primarySky.withValues(alpha: 0.25)),
                                    ),
                                    child: Text(
                                      'Order #$orderId',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: _primarySkyDark,
                                        fontSize: 13,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF64748B)),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            formattedDate.isNotEmpty ? formattedDate : 'Just now',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF64748B),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Tooltip(
                                    message: 'Delete Order',
                                    child: InkWell(
                                      onTap: () => _confirmDeleteSingleOrder(orderId, compName),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.all(5),
                                        decoration: BoxDecoration(
                                          color: Colors.red.shade50,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red.shade600),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // Sub-header with Executive Name & Order Source / Location
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // Executive Info or Store Source
                                Flexible(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isCompanyOrder) ...[
                                        const Text(
                                          'Order from Store',
                                          style: TextStyle(
                                            color: Color(0xFF0284C7),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'Assigned: $execName',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFF64748B),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ] else ...[
                                        Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE0F2FE),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Icon(Icons.person_rounded, size: 14, color: _primarySkyDark),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'By: $execName',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFF0F172A),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (managerName.isNotEmpty) ...[
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              '($managerName)',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF64748B),
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Location or Status badge
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: status == 'Approved'
                                        ? const Color(0xFFDCFCE7)
                                        : (status == 'Declined'
                                            ? const Color(0xFFFEE2E2)
                                            : (isCompanyOrder
                                                ? const Color(0xFFFEF3C7)
                                                : (isVerified ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9)))),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    status.isNotEmpty
                                        ? status
                                        : (isCompanyOrder ? 'Chat Order' : (isVerified ? 'On Site' : 'Off Site')),
                                    style: TextStyle(
                                      color: status == 'Approved'
                                          ? const Color(0xFF15803D)
                                          : (status == 'Declined'
                                              ? const Color(0xFFB91C1C)
                                              : (isCompanyOrder
                                                  ? const Color(0xFFB45309)
                                                  : (isVerified ? const Color(0xFF059669) : const Color(0xFF64748B)))),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const Divider(height: 10, color: Color(0xFFF1F5F9)),

                          // Products list
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PRODUCTS (${items.length})',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF64748B),
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...items.map<Widget>((item) {
                                  final qty = item['quantity'] ?? 1;
                                  final unit = (item['unit'] ?? '').toString().trim();
                                  final qtyLabel = unit.isNotEmpty ? 'Qty: $qty $unit' : 'Qty: $qty';
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            (item['product_name'] ?? item['name'] ?? 'Product').toString(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                              color: Color(0xFF1E293B),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(colors: [_primarySky, _primarySkyDark]),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            qtyLabel,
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
                      ),
                    ),
                  );
                },
                ),
        ),
      ],
    );
  }

  Widget _buildCompanyOrderFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
        decoration: BoxDecoration(
          color: isSelected ? _primarySkyDark : Colors.white,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: isSelected ? _primarySkyDark : _tileBorderColor,
            width: 1.2,
          ),
          boxShadow: isSelected
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

}
