import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/api_service.dart';
import '../../models/product.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/app_back_button.dart';
import 'company_bills_screen.dart';


class TakeOrderScreen extends StatefulWidget {
  final int companyId;
  final String companyName;
  final int? supplierId;
  final String? supplierName;
  final int? managerId;
  final int? executiveId;

  const TakeOrderScreen({
    super.key,
    required this.companyId,
    required this.companyName,
    this.supplierId,
    this.supplierName,
    this.managerId,
    this.executiveId,
  });

  @override
  State<TakeOrderScreen> createState() => _TakeOrderScreenState();
}

class _TakeOrderScreenState extends State<TakeOrderScreen> {
  bool _isLoading = true;
  bool _isSubmitting = false;
  List<Product> _products = [];
  final Map<int, int> _supplierProductMap = {}; // productId -> supplierProductId
  final Map<int, int> _cart = {}; // productId -> quantity
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Company Credit & Due Status Banner State
  bool _isLoadingDueStatus = true;
  double _totalPendingDue = 0.0;
  int _overdueBillsCount = 0;
  int _dueTodayBillsCount = 0;
  DateTime? _nearestDueDate;
  int? _resolvedSupplierId;

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _loadCompanyDueStatus();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> get _filteredProducts {
    if (_searchQuery.trim().isEmpty) return _products;
    final q = _searchQuery.toLowerCase().trim();
    return _products.where((p) {
      final name = p.name.toLowerCase();
      final cat = p.category.toLowerCase();
      return name.contains(q) || cat.contains(q);
    }).toList();
  }

  int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  Future<void> _loadProducts() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final effectiveExecutiveId = widget.executiveId ?? prefs.getInt('executiveId');
      final effectiveManagerId = widget.managerId ??
          prefs.getInt('managerId') ??
          prefs.getInt('supplierManagerId');
      final effectiveSupplierId = widget.supplierId ??
          prefs.getInt('supplierUserId') ??
          prefs.getInt('supplierId') ??
          (effectiveManagerId != null && effectiveManagerId > 0 ? effectiveManagerId : null) ??
          0;

      List<Product> loadedProducts = [];
      _supplierProductMap.clear();

      // Tier 1: Try SupplierService.getSupplierProducts
      try {
        final supplierProducts = await SupplierService.getSupplierProducts(
          effectiveSupplierId,
          companyId: widget.companyId,
          executiveId: effectiveExecutiveId,
          managerId: effectiveManagerId,
        );
        for (final p in supplierProducts) {
          final pid = _parseInt(p['product_id'] ?? p['productid'] ?? p['id'] ?? p['productId']) ?? 0;
          final spid = _parseInt(p['supplier_product_id'] ?? p['supplierproductid'] ?? p['id']);
          if (pid > 0 && spid != null) {
            _supplierProductMap[pid] = spid;
          }
          final pname = (p['product_name'] ?? p['productname'] ?? p['name'] ?? p['title'] ?? '').toString();
          final pprice = double.tryParse(p['supplier_price']?.toString() ?? p['product_price']?.toString() ?? p['price']?.toString() ?? '0') ?? 0.0;
          if (pid > 0 && pname.isNotEmpty) {
            loadedProducts.add(Product(
              id: pid,
              name: pname,
              price: pprice,
              category: (p['category_name'] ?? p['categoryname'] ?? p['category'] ?? '').toString(),
              images: [],
            ));
          }
        }
      } catch (e) {
        debugPrint('[TakeOrder] Supplier products error: $e');
      }

      // Tier 2: If empty, fetch company products via ProductService
      if (loadedProducts.isEmpty && widget.companyId > 0) {
        try {
          final prods = await ProductService.fetchProducts(companyId: widget.companyId);
          if (prods.isNotEmpty) {
            loadedProducts = prods;
          }
        } catch (e) {
          debugPrint('[TakeOrder] ProductService(companyId) error: $e');
        }
      }

      // Tier 3: Fetch admin company products
      if (loadedProducts.isEmpty && widget.companyId > 0) {
        try {
          final adminComp = await AdminService.fetchAdminCompanyProducts(widget.companyId);
          final rawList = adminComp['products'] ?? adminComp['items'] ?? adminComp['company_products'] ?? adminComp['data'];
          if (rawList is List) {
            for (final p in rawList) {
              if (p is Map<String, dynamic>) {
                final pid = _parseInt(p['product_id'] ?? p['productid'] ?? p['id']) ?? 0;
                final pname = (p['product_name'] ?? p['productname'] ?? p['name'] ?? '').toString();
                final pprice = double.tryParse(p['price']?.toString() ?? p['product_price']?.toString() ?? '0') ?? 0.0;
                if (pid > 0 && pname.isNotEmpty) {
                  loadedProducts.add(Product(
                    id: pid,
                    name: pname,
                    price: pprice,
                    category: (p['category_name'] ?? p['categoryname'] ?? '').toString(),
                    images: [],
                  ));
                }
              }
            }
          }
        } catch (e) {
          debugPrint('[TakeOrder] AdminService.fetchAdminCompanyProducts error: $e');
        }
      }

      // Tier 4: Fetch admin user products
      if (loadedProducts.isEmpty && widget.companyId > 0) {
        try {
          final adminUser = await AdminService.fetchAdminUserProducts(widget.companyId);
          final rawList = adminUser['products'] ?? adminUser['items'] ?? adminUser['data'];
          if (rawList is List) {
            for (final p in rawList) {
              if (p is Map<String, dynamic>) {
                final pid = _parseInt(p['product_id'] ?? p['productid'] ?? p['id']) ?? 0;
                final pname = (p['product_name'] ?? p['productname'] ?? p['name'] ?? '').toString();
                final pprice = double.tryParse(p['price']?.toString() ?? p['product_price']?.toString() ?? '0') ?? 0.0;
                if (pid > 0 && pname.isNotEmpty) {
                  loadedProducts.add(Product(
                    id: pid,
                    name: pname,
                    price: pprice,
                    category: (p['category_name'] ?? p['categoryname'] ?? '').toString(),
                    images: [],
                  ));
                }
              }
            }
          }
        } catch (e) {
          debugPrint('[TakeOrder] AdminService.fetchAdminUserProducts error: $e');
        }
      }

      // Tier 5: Fetch all global products
      if (loadedProducts.isEmpty) {
        try {
          final allProds = await ProductService.fetchProducts();
          if (allProds.isNotEmpty) {
            loadedProducts = allProds;
          }
        } catch (e) {
          debugPrint('[TakeOrder] ProductService all products error: $e');
        }
      }

      if (mounted) {
        setState(() {
          _products = loadedProducts;
        });
      }
    } catch (e) {
      debugPrint("Error loading products: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _updateCart(int productId, int delta) {
    setState(() {
      int currentQty = _cart[productId] ?? 0;
      int newQty = currentQty + delta;
      if (newQty <= 0) {
        _cart.remove(productId);
      } else {
        _cart[productId] = newQty;
      }
    });
  }

  int get _totalItemsCount {
    return _cart.values.fold(0, (sum, count) => sum + count);
  }

  Future<Position?> _getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return null;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return null;
    } 

    return await Geolocator.getCurrentPosition();
  }

  Future<void> _submitOrder() async {
    if (_cart.isEmpty) {
      CustomSnackBar.show(context: context, message: 'Please add items to cart before submitting', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      Position? position = await _getCurrentLocation();
      
      final prefs = await SharedPreferences.getInstance();
      final executiveId = widget.executiveId ?? prefs.getInt('executiveId') ?? 0;
      final effectiveSupplierId = widget.supplierId ??
          (widget.managerId != null && widget.managerId! > 0 ? widget.managerId : null) ??
          prefs.getInt('supplierUserId') ??
          prefs.getInt('supplierId') ??
          prefs.getInt('managerId') ??
          prefs.getInt('supplierManagerId') ??
          0;

      if (executiveId == 0) {
        if (mounted) {
          CustomSnackBar.show(context: context, message: 'Executive session missing. Please re-login.', isError: true);
        }
        return;
      }

      List<Map<String, dynamic>> items = _cart.entries.map((e) {
        final p = _products.firstWhere((prod) => prod.id == e.key);
        final spId = _supplierProductMap[p.id];
        return {
          'product_id': p.id,
          'supplier_product_id': ?spId,
          'quantity': e.value,
          'price': p.price,
        };
      }).toList();

      final success = await ApiService.placeExecutiveOrder(
        executiveId: executiveId,
        companyId: widget.companyId,
        supplierId: effectiveSupplierId,
        items: items,
        latitude: position?.latitude,
        longitude: position?.longitude,
      );

      if (success && mounted) {
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
          ),
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 36,
                    backgroundColor: Color(0xFFD1FAE5),
                    child: Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 40),
                  ),
                  const SizedBox(height: 20),
                  const Text('Order Submitted!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                  const SizedBox(height: 8),
                  const Text('Your order has been placed successfully.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
                  const SizedBox(height: 28),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        if (mounted) Navigator.pop(context);
      } else if (mounted) {
        CustomSnackBar.show(context: context, message: 'Failed to submit order', isError: true);
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  String _formatCurrency(double amount) {
    if (amount == 0) return '0.00';
    final parts = amount.toStringAsFixed(2).split('.');
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final intPart = parts[0].replaceAllMapped(reg, (Match m) => '${m[1]},');
    return '$intPart.${parts[1]}';
  }

  String _formatDateShort(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]}';
  }

  Future<void> _loadCompanyDueStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final effectiveManagerId = widget.managerId ??
          prefs.getInt('managerId') ??
          prefs.getInt('supplierManagerId');
      final effectiveSupplierId = widget.supplierId ??
          prefs.getInt('supplierUserId') ??
          prefs.getInt('supplierId') ??
          (effectiveManagerId != null && effectiveManagerId > 0 ? effectiveManagerId : null) ??
          0;
      _resolvedSupplierId = effectiveSupplierId;

      if (effectiveSupplierId <= 0) {
        if (mounted) setState(() => _isLoadingDueStatus = false);
        return;
      }

      final allBills = await ApiService.fetchSupplierBills(effectiveSupplierId);
      final compBills = allBills.where((b) {
        final cid = _parseInt(b['company_id'] ?? b['companyid']);
        return cid == widget.companyId;
      }).toList();

      double totalBillsBalance = 0.0;
      double totalDebitNotes = 0.0;
      int overdueCount = 0;
      int dueTodayCount = 0;
      DateTime? nearestDue;

      final now = DateTime.now();
      final todayMidnight = DateTime(now.year, now.month, now.day);

      for (final b in compBills) {
        final type = (b['type'] ?? b['voucher_type'] ?? b['vouchertype'] ?? '').toString().toLowerCase();
        final isDebitNote = type.contains('debit') ||
            type.contains('return') ||
            type.contains('credit') ||
            type.contains('refund') ||
            b['is_return'] == true;

        final amt = (b['amount'] as num?)?.toDouble() ??
            double.tryParse(b['amount']?.toString() ?? '') ??
            0.0;
        final paid = (b['paid_amount'] as num?)?.toDouble() ??
            double.tryParse(b['paid_amount']?.toString() ?? '') ??
            0.0;
        final bal = (b['balance'] as num?)?.toDouble() ?? (amt - paid);

        if (isDebitNote) {
          totalDebitNotes += amt;
        } else {
          if (bal > 0) {
            totalBillsBalance += bal;

            final dueStr = (b['due_date'] ?? b['supplierbillduedate'] ?? b['dueDate'] ?? '').toString();
            final parsedDate = DateTime.tryParse(dueStr);
            if (parsedDate != null) {
              final dueMidnight = DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
              if (dueMidnight.isBefore(todayMidnight)) {
                overdueCount++;
              } else if (dueMidnight.isAtSameMomentAs(todayMidnight)) {
                dueTodayCount++;
              }

              if (nearestDue == null || parsedDate.isBefore(nearestDue)) {
                nearestDue = parsedDate;
              }
            }
          }
        }
      }

      final double pendingTotal = (totalBillsBalance - totalDebitNotes).clamp(0.0, double.infinity);

      if (mounted) {
        setState(() {
          _totalPendingDue = pendingTotal;
          _overdueBillsCount = overdueCount;
          _dueTodayBillsCount = dueTodayCount;
          _nearestDueDate = nearestDue;
          _isLoadingDueStatus = false;
        });
      }
    } catch (e) {
      debugPrint('[TakeOrder] Error loading company due status: $e');
      if (mounted) setState(() => _isLoadingDueStatus = false);
    }
  }

  Future<void> _openCompanyBillsScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanyBillsScreen(
          companyId: widget.companyId,
          companyName: widget.companyName,
          supplierId: _resolvedSupplierId ?? 0,
          supplierName: widget.supplierName,
          executiveId: widget.executiveId,
          managerId: widget.managerId,
        ),
      ),
    );
    if (mounted) {
      _loadCompanyDueStatus();
    }
  }

  Widget _buildCompanyDueBanner() {
    if (_isLoadingDueStatus) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
          ),
          child: const Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0284C7)),
              ),
              SizedBox(width: 12),
              Text(
                'Checking company credit & due status...',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    final bool hasOverdue = _overdueBillsCount > 0;
    final bool hasDueToday = _dueTodayBillsCount > 0;
    final bool hasPending = _totalPendingDue > 0;

    final String statusLabel;
    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeText;

    if (hasOverdue) {
      statusLabel = 'OVERDUE';
      badgeBg = const Color(0xFFFEF2F2);
      badgeBorder = const Color(0xFFFECACA);
      badgeText = const Color(0xFFDC2626);
    } else if (hasDueToday) {
      statusLabel = 'DUE TODAY';
      badgeBg = const Color(0xFFFFFBEB);
      badgeBorder = const Color(0xFFFDE68A);
      badgeText = const Color(0xFFD97706);
    } else if (hasPending) {
      statusLabel = 'PENDING';
      badgeBg = const Color(0xFFF8FAFC);
      badgeBorder = const Color(0xFFCBD5E1);
      badgeText = const Color(0xFF0284C7);
    } else {
      statusLabel = 'ALL CLEAR';
      badgeBg = const Color(0xFFECFDF5);
      badgeBorder = const Color(0xFFA7F3D0);
      badgeText = const Color(0xFF059669);
    }

    final String subtitleText;
    if (hasOverdue) {
      subtitleText = '$_overdueBillsCount bill${_overdueBillsCount > 1 ? 's' : ''} past due';
    } else if (hasDueToday) {
      subtitleText = '$_dueTodayBillsCount bill${_dueTodayBillsCount > 1 ? 's' : ''} due today';
    } else if (hasPending && _nearestDueDate != null) {
      subtitleText = 'Next: ${_formatDateShort(_nearestDueDate!)}';
    } else {
      subtitleText = 'Credit in good standing';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openCompanyBillsScreen(),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Left Icon Container (Clean Primary Blue Squircle)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),

                // Middle Info Column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top Row: Small Kicker & Status Badge
                      Row(
                        children: [
                          const Text(
                            'OUTSTANDING',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0284C7),
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: badgeBorder),
                            ),
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                color: badgeText,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),

                      // Large prominent amount (Zero truncation!)
                      Text(
                        '₹${_formatCurrency(_totalPendingDue)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.4,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 2),

                      // Subtitle
                      Text(
                        '$subtitleText • Tap to view',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                // Right Button: Clean Action Button
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 4,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Bills',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0284C7),
                          letterSpacing: -0.2,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: Color(0xFF0284C7),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Column(
          children: [
            // Header Bar
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 12),
              decoration: const BoxDecoration(color: Colors.transparent),
              child: Row(
                children: [
                  const AppBackButton(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TAKE ORDER',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF64748B),
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.companyName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1E293B),
                            letterSpacing: -0.6,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Company Due & Credit Status Banner
            _buildCompanyDueBanner(),

            // Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    const Icon(Icons.search_rounded, color: Color(0xFF0EA5E9), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search products by name or category...',
                          hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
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

            // Products List
            Expanded(
              child: _isLoading 
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
                  : _products.isEmpty
                      ? Center(
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(32.0),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE0F2FE),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.inventory_2_outlined, color: Color(0xFF0284C7), size: 36),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'No products available',
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'There are no products found for this store.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                                ),
                                const SizedBox(height: 16),
                                OutlinedButton.icon(
                                  onPressed: _loadProducts,
                                  icon: const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF0284C7)),
                                  label: const Text('Retry', style: TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w700)),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFFBAE6FD)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _filteredProducts.isEmpty
                          ? Center(
                              child: SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(32.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(20),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFF1F5F9),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.search_off_rounded, color: Color(0xFF64748B), size: 36),
                                    ),
                                    const SizedBox(height: 16),
                                    const Text(
                                      'No matching products',
                                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'No products match "$_searchQuery".',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                                    ),
                                    const SizedBox(height: 16),
                                    TextButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _searchController.clear();
                                          _searchQuery = '';
                                        });
                                      },
                                      icon: const Icon(Icons.clear_rounded, size: 16),
                                      label: const Text('Clear Search', style: TextStyle(fontWeight: FontWeight.w700)),
                                      style: TextButton.styleFrom(
                                        foregroundColor: const Color(0xFF0EA5E9),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                              itemCount: _filteredProducts.length,
                              itemBuilder: (context, index) {
                                final p = _filteredProducts[index];
                                final qty = _cart[p.id] ?? 0;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: qty > 0 ? const Color(0xFF0EA5E9) : const Color(0xFFCBD5E1),
                                      width: qty > 0 ? 1.8 : 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.04),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                                    title: Text(
                                      p.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1E293B)),
                                    ),
                                    subtitle: p.category.isNotEmpty
                                        ? Padding(
                                            padding: const EdgeInsets.only(top: 4),
                                            child: Text(
                                              p.category,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF64748B),
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          )
                                        : null,
                                    trailing: Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(100),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () => _updateCart(p.id!, -1),
                                            borderRadius: BorderRadius.circular(100),
                                            child: Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle, 
                                                color: Colors.white,
                                              ),
                                              margin: const EdgeInsets.all(4),
                                              child: const Icon(Icons.remove_rounded, color: Color(0xFF64748B), size: 16),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            child: Text(
                                              '$qty',
                                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () => _updateCart(p.id!, 1),
                                            borderRadius: BorderRadius.circular(100),
                                            child: Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle, 
                                                color: Color(0xFF0EA5E9),
                                              ),
                                              margin: const EdgeInsets.all(4),
                                              child: const Icon(Icons.add_rounded, color: Colors.white, size: 16),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
            ),

            // Bottom Order Summary & Submit Bar
            SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 15,
                      offset: const Offset(0, -4),
                    ),
                  ],
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Total Items Selected',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$_totalItemsCount units',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)]),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ElevatedButton.icon(
                        onPressed: _isSubmitting ? null : _submitOrder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: _isSubmitting
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                        label: const Text(
                          'Submit Order',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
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
}

