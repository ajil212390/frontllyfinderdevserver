import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../chat/conversation_list_screen.dart';
import '../product/my_products_screen.dart';
import '../supplier/supplier_onboarding_screen.dart';
import 'company_bill_due_screen.dart';
import 'company_finder_screen.dart';
import 'company_glass_theme.dart';
import 'company_payables_screen.dart';
import 'company_profile_screen.dart';
import 'company_receivables_screen.dart';

class CompanyDashboardScreen extends StatefulWidget {
  final String userName;
  final String userEmail;
  final int? userId;
  final String companyName;

  const CompanyDashboardScreen({
    super.key,
    required this.userName,
    required this.userEmail,
    this.userId,
    this.companyName = '',
  });

  @override
  State<CompanyDashboardScreen> createState() => _CompanyDashboardScreenState();
}

class _CompanyDashboardScreenState extends State<CompanyDashboardScreen> {
  final GlobalKey _menuButtonKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = true;
  String? _errorMessage;

  int _totalProducts = 0;
  int _totalCustomers = 0;
  int _totalSuppliers = 0;
  double _customerReceivableTotal = 0.0;
  double _supplierPayableTotal = 0.0;

  List<Map<String, dynamic>> _customerList = [];
  List<Map<String, dynamic>> _supplierList = [];
  List<Map<String, dynamic>> _customerBills = [];
  List<Map<String, dynamic>> _customerNotes = [];
  List<Map<String, dynamic>> _customerPayments = [];
  List<Map<String, dynamic>> _supplierBills = [];
  List<Map<String, dynamic>> _supplierNotes = [];
  List<Map<String, dynamic>> _supplierPayments = [];

  int? _resolvedCompanyId;
  int _unreadMessagesCount = 0;
  int _pendingOrdersCount = 0;
  CommitmentItem? _nextBillItem;
  List<GlassProductPreviewItem> _productPreviewItems = [];

  int _selectedNavIndex = 0;
  bool _isNavBarVisible = true;
  late final ScrollNavVisibilityController _navVisibilityController =
      ScrollNavVisibilityController(
    onShouldShow: () {
      if (mounted && !_isNavBarVisible) {
        setState(() => _isNavBarVisible = true);
      }
    },
    onShouldHide: () {
      if (mounted && _isNavBarVisible) {
        setState(() => _isNavBarVisible = false);
      }
    },
  );
  final Set<int> _visitedTabs = {0};
  final Map<int, bool> _tabHasChildRoute = {1: false};
  final Map<int, GlobalKey<NavigatorState>> _tabNavKeys = {
    1: GlobalKey<NavigatorState>(),
  };

  bool get _isSubRouteActive => _tabHasChildRoute[_selectedNavIndex] ?? false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  @override
  void dispose() {
    _navVisibilityController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    if (widget.userId == null) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'No user ID found for this session.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final productData =
          await ApiService.fetchAdminUserProducts(widget.userId!);
      final overviewData =
          await ApiService.fetchCustomerSupplierOverview(widget.userId!);

      final dynamic rawCid =
          overviewData['companyid'] ?? productData['companyid'];
      if (rawCid != null) {
        _resolvedCompanyId =
            rawCid is int ? rawCid : int.tryParse(rawCid.toString());
      }
      if (_resolvedCompanyId != null && _resolvedCompanyId! > 0) {
        unawaited(ApiService.syncFcmToken());
      }

      final products =
          List<Map<String, dynamic>>.from(productData['products'] ?? []);
      List<Product> catalogProducts = [];
      try {
        catalogProducts = await ApiService.fetchProducts(
          companyId: _resolvedCompanyId,
        );
      } catch (_) {}
      final productPreviews = _buildProductPreviews(catalogProducts, products);
      final customerSummary =
          Map<String, dynamic>.from(overviewData['customers'] ?? {});
      final supplierSummary =
          Map<String, dynamic>.from(overviewData['suppliers'] ?? {});

      final customerBills =
          List<Map<String, dynamic>>.from(overviewData['customer_bills'] ?? []);
      final customerNotes =
          List<Map<String, dynamic>>.from(overviewData['customer_notes'] ?? []);
      final customerPayments = List<Map<String, dynamic>>.from(
        overviewData['customer_payments'] ?? [],
      );
      final supplierBills =
          List<Map<String, dynamic>>.from(overviewData['supplier_bills'] ?? []);
      final supplierNotes =
          List<Map<String, dynamic>>.from(overviewData['supplier_notes'] ?? []);
      final supplierPayments = List<Map<String, dynamic>>.from(
        overviewData['supplier_payments'] ?? [],
      );

      final customerList = _parsePartyList(
        overviewData['customer_list'] ?? overviewData['customers'],
      );
      final supplierList = _parsePartyList(
        overviewData['supplier_list'] ?? overviewData['suppliers'],
      );

      final double receivableTotal = customerList.isNotEmpty
          ? customerList.fold<double>(0.0, (sum, c) {
              final txns = buildCustomerTransactions(
                customer: c,
                customerBills: customerBills,
                customerNotes: customerNotes,
                customerPayments: customerPayments,
              );
              final sales = txns.where((e) {
                final t = (e['type'] ?? '').toString().toLowerCase();
                return !(t.contains('return') ||
                    t.contains('credit') ||
                    t.contains('refund'));
              }).toList();
              final notes = txns.where((e) {
                final t = (e['type'] ?? '').toString().toLowerCase();
                return t.contains('return') ||
                    t.contains('credit') ||
                    t.contains('refund');
              }).toList();
              final bAmt = sales.fold<double>(
                0.0,
                (s, e) => s + ((e['amount'] as num).toDouble()),
              );
              final nAmt = notes.fold<double>(
                0.0,
                (s, e) => s + ((e['amount'] as num).toDouble()),
              );
              final pAmt = sales.fold<double>(
                0.0,
                (s, e) => s + ((e['paid_amount'] as num).toDouble()),
              );
              return sum + ((bAmt - nAmt) - pAmt);
            })
          : ((_computeOverviewTotals(
              bills: customerBills,
              notes: customerNotes,
              payments: customerPayments,
            )['balance_amount']) as double);

      final double payableTotal = supplierList.isNotEmpty
          ? supplierList.fold<double>(0.0, (sum, s) {
              final txns = buildSupplierTransactions(
                supplier: s,
                supplierBills: supplierBills,
                supplierNotes: supplierNotes,
                supplierPayments: supplierPayments,
                fallbackCompanyId: widget.userId,
              );
              final purchases = txns.where((e) {
                final t = (e['type'] ?? '').toString().toLowerCase();
                return !(t.contains('return') ||
                    t.contains('debit') ||
                    t.contains('refund'));
              }).toList();
              final notes = txns.where((e) {
                final t = (e['type'] ?? '').toString().toLowerCase();
                return t.contains('return') ||
                    t.contains('debit') ||
                    t.contains('refund');
              }).toList();
              final bAmt = purchases.fold<double>(
                0.0,
                (acc, e) => acc + ((e['amount'] as num).toDouble()),
              );
              final nAmt = notes.fold<double>(
                0.0,
                (acc, e) => acc + ((e['amount'] as num).toDouble()),
              );
              final pAmt = purchases.fold<double>(
                0.0,
                (acc, e) => acc + ((e['paid_amount'] as num).toDouble()),
              );
              return sum + ((bAmt - nAmt) - pAmt);
            })
          : ((_computeOverviewTotals(
              bills: supplierBills,
              notes: supplierNotes,
              payments: supplierPayments,
            )['balance_amount']) as double);

      CommitmentItem? nextBill;
      try {
        final commitments = await CommitmentService.fetchAggregatedCommitments(
          userId: widget.userId!,
          mode: CommitmentMode.company,
          initialBills: supplierBills,
        );
        final openBills = commitments
            .where((c) => !c.isSettled && !isAdjustmentNoteCommitment(c))
            .toList()
          ..sort((a, b) => a.currentDueDate.compareTo(b.currentDueDate));
        final nonOverdue = openBills.where((c) => !c.isOverdue).toList();
        if (nonOverdue.isNotEmpty) {
          nextBill = nonOverdue.first;
        } else if (openBills.isNotEmpty) {
          nextBill = openBills.first;
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _totalProducts = productData['total'] ?? products.length;
        _totalCustomers = customerList.isNotEmpty
            ? customerList.length
            : (overviewData['totalCustomers'] ?? customerSummary['count'] ?? 0);
        _totalSuppliers = supplierList.isNotEmpty
            ? supplierList.length
            : (overviewData['totalSuppliers'] ?? supplierSummary['count'] ?? 0);
        _customerReceivableTotal = receivableTotal;
        _supplierPayableTotal = payableTotal;
        _customerList = customerList;
        _supplierList = supplierList;
        _customerBills = customerBills;
        _customerNotes = customerNotes;
        _customerPayments = customerPayments;
        _supplierBills = supplierBills;
        _supplierNotes = supplierNotes;
        _supplierPayments = supplierPayments;
        _nextBillItem = nextBill;
        _productPreviewItems = productPreviews;
      });

      final targetCompanyId = _resolvedCompanyId ?? widget.userId!;
      await _loadNotificationBadges(targetCompanyId);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<GlassProductPreviewItem> _buildProductPreviews(
    List<Product> catalogProducts,
    List<Map<String, dynamic>> rawProducts,
  ) {
    final withImage = <GlassProductPreviewItem>[];
    final withoutImage = <GlassProductPreviewItem>[];

    if (catalogProducts.isNotEmpty) {
      for (final p in catalogProducts) {
        final rawPath = p.images.isNotEmpty ? p.images.first.path.trim() : '';
        final resolvedUrl = _resolveMediaUrl(rawPath);
        final icon = Product.getCategoryIcon(
          p.category.trim().isNotEmpty ? p.category : p.name,
        );
        final item = GlassProductPreviewItem(
          imageUrl: resolvedUrl.isNotEmpty ? resolvedUrl : null,
          fallbackIcon: icon,
        );
        if (resolvedUrl.isNotEmpty) {
          withImage.add(item);
        } else {
          withoutImage.add(item);
        }
      }
      return [...withImage, ...withoutImage];
    }

    for (final p in rawProducts) {
      final cat = (p['category'] ?? p['categoryname'] ?? '').toString();
      final name = (p['productname'] ?? p['name'] ?? '').toString();
      withoutImage.add(
        GlassProductPreviewItem(
          fallbackIcon: Product.getCategoryIcon(
            cat.trim().isNotEmpty ? cat : name,
          ),
        ),
      );
    }
    return withoutImage;
  }

  String _resolveMediaUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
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

  List<Map<String, dynamic>> _parsePartyList(dynamic raw) {
    if (raw is List) {
      return List<Map<String, dynamic>>.from(
        raw.map((e) => Map<String, dynamic>.from(e as Map)),
      );
    }
    if (raw is Map) {
      return List<Map<String, dynamic>>.from(
        raw.values.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
      );
    }
    return [];
  }

  Future<void> _loadNotificationBadges(int companyId) async {
    int unreadTotal = 0;
    int pendingOrders = 0;

    try {
      final convs = await ApiService.getCompanyConversations(companyId);
      for (final c in convs) {
        final cnt = (c['unread_count'] is num)
            ? (c['unread_count'] as num).toInt()
            : ((c['has_unread'] == true) ? 1 : 0);
        unreadTotal += cnt;
      }
      try {
        final exeConvs =
            await ApiService.getCompanyExecutiveConversations(companyId);
        for (final c in exeConvs) {
          final cnt = (c['unread_count'] is num)
              ? (c['unread_count'] as num).toInt()
              : ((c['has_unread'] == true) ? 1 : 0);
          unreadTotal += cnt;
        }
      } catch (_) {}
    } catch (_) {}

    try {
      final orders = await ApiService.fetchCompanyOrders(companyId);
      for (final o in orders) {
        if (o is Map) {
          final st = (o['status'] ?? o['order_status'] ?? '')
              .toString()
              .toLowerCase();
          if (st.isEmpty ||
              st == 'pending' ||
              st == 'new' ||
              st == 'placed' ||
              st == 'confirmation_pending') {
            pendingOrders++;
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _unreadMessagesCount = unreadTotal;
        _pendingOrdersCount = pendingOrders;
      });
    }
  }

  Map<String, dynamic> _computeOverviewTotals({
    required List<Map<String, dynamic>> bills,
    required List<Map<String, dynamic>> notes,
    required List<Map<String, dynamic>> payments,
  }) {
    final billRecords = bills.where((entry) {
      final type = (entry['type'] ?? '').toString().toLowerCase();
      return !type.contains('receipt') && !type.contains('payment');
    }).toList();

    final noteRecords = notes.where((entry) {
      final type = (entry['type'] ?? '').toString().toLowerCase();
      return type.contains('credit') ||
          type.contains('debit') ||
          type.contains('return') ||
          type.contains('note');
    }).toList();

    final totalBillsAmount = billRecords.fold<double>(
      0.0,
      (sum, entry) => sum + _getAmountValue(entry),
    );

    final paymentSources = [...payments, ...bills];
    double totalPaidAmount = 0.0;
    for (final entry in billRecords) {
      final billNo = entry['bill_no'] ?? entry['id']?.toString() ?? '';
      final paymentCandidates = paymentSources.where((b) {
        final bt = (b['type'] ?? '').toString().toLowerCase();
        final bno = (b['bill_no'] ?? b['id']?.toString() ?? '')
            .toString()
            .toLowerCase();
        final isPaymentLike = bt.contains('receipt') ||
            bt.contains('payment') ||
            bt.contains('payments') ||
            bno.startsWith('rcpt') ||
            bno.startsWith('pay') ||
            bno.contains('rcpt-') ||
            bno.contains('pay-');
        if (!isPaymentLike) return false;

        final candidateRefs = [
          b['bill_id'],
          b['customer_bill_id'],
          b['customerbillid'],
          b['reference'],
          b['against'],
          b['bill_no'],
          b['id'],
          b['payment_id'],
          b['payment_no'],
          b['receipt_no'],
          b['receipt_id'],
        ]
            .where((v) => v != null)
            .map((v) => v.toString().trim().toLowerCase())
            .toList();

        final normalizedBillNo = billNo.toString().trim().toLowerCase();
        final billIdStr = entry['id']?.toString().trim().toLowerCase() ?? '';
        return (normalizedBillNo.isNotEmpty &&
                candidateRefs.contains(normalizedBillNo)) ||
            (billIdStr.isNotEmpty && candidateRefs.contains(billIdStr));
      }).toList();

      final paymentsSum = paymentCandidates.fold<double>(0.0, (s, p) {
        final amt = _parseDouble(
          p['amount'] ??
              p['paid_amount'] ??
              p['paid'] ??
              p['payment_amount'] ??
              p['receipt_amount'] ??
              p['customerbillamount'],
        );
        return s + amt;
      });

      final paidVal = paymentsSum > 0 ? paymentsSum : _getPaidValue(entry);
      totalPaidAmount += paidVal;
    }

    final notesAmount = noteRecords.fold<double>(
      0.0,
      (sum, entry) => sum + _getAmountValue(entry),
    );

    return {
      'bills_count': billRecords.length,
      'bills_amount': totalBillsAmount,
      'notes_count': noteRecords.length,
      'notes_amount': notesAmount,
      'paid_amount': totalPaidAmount,
      'balance_amount': totalBillsAmount - notesAmount - totalPaidAmount,
    };
  }

  double _getAmountValue(Map<String, dynamic> entry) => _parseDouble(
        entry['amount'] ??
            entry['total_amount'] ??
            entry['bill_amount'] ??
            entry['grand_total'] ??
            entry['total'] ??
            entry['net_amount'] ??
            entry['invoice_amount'],
      );

  double _getPaidValue(Map<String, dynamic> entry) => _parseDouble(
        entry['paid_amount'] ??
            entry['paid'] ??
            entry['payment_amount'] ??
            entry['receipt_amount'] ??
            entry['amount_paid'],
      );

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  Future<void> _confirmSwitchToProductFinder() async {
    HapticFeedback.selectionClick();
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          22,
          16,
          22,
          MediaQuery.of(ctx).padding.bottom + 20,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Open Frontlly Finder?',
              style: CompanyGlassTokens.textStyle(size: 20, weight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Browse connected products and suppliers in Frontlly Finder.',
              style: CompanyGlassTokens.textStyle(
                size: 14.5,
                color: CompanyGlassTokens.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CompanyGlassTokens.muted,
                      side: const BorderSide(color: Color(0xFFD0D7E6)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CompanyGlassTokens.blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Open',
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CompanyFinderScreen(
            userName: widget.userName,
            userEmail: widget.userEmail,
          ),
        ),
      );
    }
  }

  void _openQuickActionsMenu(String displayCompanyName) {
    final RenderBox? renderBox =
        _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final topInset = MediaQuery.of(context).padding.top;
    double topOffset = topInset + 64;
    double rightOffset = 16;

    if (renderBox != null) {
      final pos = renderBox.localToGlobal(Offset.zero);
      topOffset = pos.dy + renderBox.size.height + 10;
      rightOffset =
          MediaQuery.of(context).size.width - (pos.dx + renderBox.size.width);
      if (rightOffset < 12) rightOffset = 12;
    }

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close Menu',
      barrierColor: Colors.black.withValues(alpha: 0.12),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogCtx, _, _) {
        return Stack(
          children: [
            Positioned(
              top: topOffset,
              right: rightOffset,
              child: Material(
                color: Colors.transparent,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Container(
                      width: 240,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xEBFFFFFF),
                            Color(0xD1FFFFFF),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.95),
                          width: 1.3,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x38141E3C),
                            blurRadius: 42,
                            offset: Offset(0, 18),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: Text(
                              'QUICK ACTIONS',
                              style: CompanyGlassTokens.textStyle(
                                size: 10.5,
                                weight: FontWeight.w800,
                                color: CompanyGlassTokens.subtle,
                                letterSpacing: 0.9,
                              ),
                            ),
                          ),
                          _menuActionRow(
                            icon: Icons.inventory_2_outlined,
                            label: 'Import products',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SupplierOnboardingScreen(
                                    companyName: displayCompanyName,
                                    userId: widget.userId,
                                  ),
                                ),
                              ).then((_) => _loadStats());
                            },
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: Divider(
                              height: 1,
                              color: CompanyGlassTokens.divider,
                            ),
                          ),
                          _menuActionRow(
                            icon: Icons.search_rounded,
                            label: 'Frontlly finder',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              _confirmSwitchToProductFinder();
                            },
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: Divider(
                              height: 1,
                              color: CompanyGlassTokens.divider,
                            ),
                          ),
                          _menuActionRow(
                            icon: Icons.refresh_rounded,
                            label: 'Refresh stats',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              _loadStats();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
            ),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );
  }

  Widget _menuActionRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: CompanyGlassTokens.softBlue,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: CompanyGlassTokens.blue, size: 17),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: CompanyGlassTokens.textStyle(
                  size: 14.5,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onNavTap(int index) {
    if (_selectedNavIndex == index) {
      final nav = _tabNavKeys[index]?.currentState;
      if (nav != null && nav.canPop()) {
        nav.popUntil((route) => route.isFirst || route.settings.name == '/tab-root');
        setState(() {
          _tabHasChildRoute[index] = false;
          _isNavBarVisible = true;
        });
      }
      return;
    }

    setState(() {
      _selectedNavIndex = index;
      _visitedTabs.add(index);
      _isNavBarVisible = true;
    });

    if (index == 0 || index == 1) {
      final targetCid = _resolvedCompanyId ?? widget.userId;
      if (targetCid != null) {
        unawaited(_loadNotificationBadges(targetCid));
      }
    }
  }

  Widget _buildNestedTab(int index, Widget Function() builder) {
    if (!_visitedTabs.contains(index)) {
      return const SizedBox.shrink();
    }
    final navKey = _tabNavKeys[index]!;
    return TickerMode(
      enabled: _selectedNavIndex == index,
      child: Navigator(
        key: navKey,
        observers: [
          _TabPopObserver(
            onRootPopped: () => _handleTabRootPopped(index),
            onHasChildRouteChanged: (hasChild) {
              if (!mounted) return;
              if (_tabHasChildRoute[index] != hasChild ||
                  (!hasChild && !_isNavBarVisible)) {
                setState(() {
                  _tabHasChildRoute[index] = hasChild;
                  if (!hasChild) {
                    _isNavBarVisible = true;
                  }
                });
              }
            },
          ),
        ],
        onGenerateInitialRoutes: (navigator, initialRoute) {
          return [
            PageRouteBuilder<void>(
              pageBuilder: (context, animation, secondaryAnimation) =>
                  const SizedBox.shrink(),
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
            ),
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/tab-root'),
              builder: (_) => builder(),
            ),
          ];
        },
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  void _handleTabRootPopped(int index) {
    if (!mounted) return;
    setState(() {
      _selectedNavIndex = 0;
      _isNavBarVisible = true;
      _tabHasChildRoute[index] = false;
      _visitedTabs.remove(index);
      _tabNavKeys[index] = GlobalKey<NavigatorState>();
    });
    _loadStats();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    return _navVisibilityController.handleNotification(
      notification,
      isCurrentlyVisible: _isNavBarVisible,
      disabled: _isSubRouteActive,
    );
  }

  Widget _buildAnimatedBottomNavBar() {
    return IgnorePointer(
      ignoring: !_isNavBarVisible,
      child: AnimatedSlide(
        offset: _isNavBarVisible ? Offset.zero : const Offset(0, 1.35),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _isNavBarVisible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: FloatingLiquidGlassNavBar(
            currentIndex: _selectedNavIndex,
            unreadMessagesCount: _unreadMessagesCount,
            onTap: (idx) {
              HapticFeedback.selectionClick();
              _onNavTap(idx);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayCompanyName =
        widget.companyName.isNotEmpty ? widget.companyName : 'Your Company';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: _selectedNavIndex == 0,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final activeNav = _tabNavKeys[_selectedNavIndex]?.currentState;
          if (activeNav != null) {
            final popped = await activeNav.maybePop();
            if (popped) return;
          }
          if (mounted) {
            setState(() {
              _selectedNavIndex = 0;
              _isNavBarVisible = true;
            });
          }
        },
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          extendBody: true,
          bottomNavigationBar:
              _isSubRouteActive ? null : _buildAnimatedBottomNavBar(),
          body: NotificationListener<ScrollNotification>(
            onNotification: _handleScrollNotification,
            child: IndexedStack(
              index: _selectedNavIndex,
              children: [
                _buildHomeTab(displayCompanyName),
                _buildNestedTab(
                  1,
                  () => ConversationListScreen(
                    companyId: _resolvedCompanyId ?? widget.userId ?? 0,
                    currentCompanyName: displayCompanyName,
                    connectedSuppliers: _supplierList,
                    showBackButton: false,
                  ),
                ),
                _visitedTabs.contains(2)
                    ? CompanyBillDueScreen(
                        userId: widget.userId,
                        companyId: _resolvedCompanyId ?? widget.userId,
                        partyTitle: displayCompanyName,
                        initialBills: _supplierBills,
                        showBackButton: false,
                        onBillsChanged: _loadStats,
                      )
                    : const SizedBox.shrink(),
                _visitedTabs.contains(3)
                    ? CompanyProfileScreen(
                        userName: widget.userName,
                        userEmail: widget.userEmail,
                        companyName: displayCompanyName,
                        showBackButton: false,
                      )
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeTab(String displayCompanyName) {
    final topInset = MediaQuery.of(context).padding.top;
    final customerNames = _customerList
        .map((c) => (c['name'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();
    final supplierNames = _supplierList
        .map((s) => (s['name'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();

    return CompanyGlassScaffoldBackground(
      child: RefreshIndicator(
        onRefresh: _loadStats,
        color: CompanyGlassTokens.blue,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 115),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Top Greeting + Liquid Glass Menu Pill
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Hii,',
                              style: CompanyGlassTokens.textStyle(
                                size: 15.5,
                                weight: FontWeight.w500,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              displayCompanyName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 28,
                                weight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        key: _menuButtonKey,
                        onTap: () => _openQuickActionsMenu(displayCompanyName),
                        child: GlassCard(
                          borderRadius: 24,
                          enableBlur: true,
                          padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Menu',
                                style: CompanyGlassTokens.textStyle(
                                  size: 14,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 26,
                                height: 26,
                                decoration: const BoxDecoration(
                                  color: CompanyGlassTokens.softBlue,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: CompanyGlassTokens.blue,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Conditional OTP Approval Banner for Executives
                  _buildPendingOtpBanner(),

                  if (_isLoading &&
                      _customerList.isEmpty &&
                      _supplierList.isEmpty &&
                      _totalProducts == 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 80),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: CompanyGlassTokens.blue,
                        ),
                      ),
                    )
                  else if (_errorMessage != null &&
                      _customerList.isEmpty &&
                      _supplierList.isEmpty)
                    GlassCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: CompanyGlassTokens.textStyle(
                              size: 14,
                              color: CompanyGlassTokens.muted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _loadStats,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Retry'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: CompanyGlassTokens.blue,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // Orders / Unread Messages Notification Banner
                    if (_pendingOrdersCount > 0 || _unreadMessagesCount > 0) ...[
                      _buildMessagesAlertBanner(),
                      const SizedBox(height: 12),
                    ],

                    // Card 1: Total receivable
                    _buildHomeKpiCard(
                      title: _customerReceivableTotal < 0
                          ? 'Customer exceeding balance'
                          : 'Total receivable',
                      valueText: formatInr(_customerReceivableTotal.abs()),
                      valueColor: _customerReceivableTotal < 0
                          ? CompanyGlassTokens.red
                          : CompanyGlassTokens.green,
                      subtitle:
                          '$_totalCustomers customer${_totalCustomers == 1 ? '' : 's'}',
                      trailing: OverlappingInitialsStack(
                        names: customerNames,
                        totalCount: _totalCustomers,
                        circleColor: CompanyGlassTokens.green,
                        chipBgColor: CompanyGlassTokens.greenSoft,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CompanyReceivablesScreen(
                              companyName: displayCompanyName,
                              userId: widget.userId,
                              customers: _customerList,
                              customerBills: _customerBills,
                              customerNotes: _customerNotes,
                              customerPayments: _customerPayments,
                              onDataUpdated: _loadStats,
                            ),
                          ),
                        ).then((_) => _loadStats());
                      },
                    ),
                    const SizedBox(height: 12),

                    // Card 2: Supplier payables
                    _buildHomeKpiCard(
                      title: _supplierPayableTotal < 0
                          ? 'Supplier advance balance'
                          : 'Supplier payables',
                      valueText: formatInr(_supplierPayableTotal.abs()),
                      valueColor: _supplierPayableTotal <= 0
                          ? CompanyGlassTokens.green
                          : CompanyGlassTokens.red,
                      subtitle:
                          '$_totalSuppliers supplier${_totalSuppliers == 1 ? '' : 's'}',
                      trailing: OverlappingInitialsStack(
                        names: supplierNames,
                        totalCount: _totalSuppliers,
                        circleColor: CompanyGlassTokens.red,
                        chipBgColor: CompanyGlassTokens.redSoft,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CompanyPayablesScreen(
                              companyName: displayCompanyName,
                              userId: widget.userId,
                              suppliers: _supplierList,
                              supplierBills: _supplierBills,
                              supplierNotes: _supplierNotes,
                              supplierPayments: _supplierPayments,
                              onDataUpdated: _loadStats,
                            ),
                          ),
                        ).then((_) => _loadStats());
                      },
                    ),
                    const SizedBox(height: 12),

                    // Card 3: Total products
                    _buildHomeKpiCard(
                      title: 'Total products',
                      valueText: '$_totalProducts',
                      valueColor: CompanyGlassTokens.ink,
                      trailing: OverlappingProductImagesStack(
                        items: _productPreviewItems,
                        totalCount: _totalProducts,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MyProductsScreen(),
                          ),
                        ).then((_) => _loadStats());
                      },
                    ),
                    const SizedBox(height: 14),

                    // Footer Card: Next bill
                    _buildNextBillCard(),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeKpiCard({
    required String title,
    required String valueText,
    required Color valueColor,
    String? subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return GlassCard(
      borderRadius: 28,
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 82),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: CompanyGlassTokens.textStyle(
                      size: 15.5,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      valueText,
                      style: CompanyGlassTokens.textStyle(
                        size: 30,
                        weight: FontWeight.w800,
                        color: valueColor,
                        height: 1.08,
                        letterSpacing: -0.7,
                      ),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: CompanyGlassTokens.textStyle(
                        size: 13,
                        weight: FontWeight.w500,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            trailing,
            const SizedBox(width: 10),
            const Icon(
              Icons.chevron_right_rounded,
              color: CompanyGlassTokens.ink,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingOtpBanner() {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: FcmService.pendingOtpNotifier,
      builder: (context, pendingOtp, _) {
        if (pendingOtp == null) return const SizedBox.shrink();
        final otp = (pendingOtp['otp'] ?? '').toString();
        final billNo =
            (pendingOtp['bill_no'] ?? pendingOtp['bill_id'] ?? '').toString();
        final extensionDays =
            (pendingOtp['extension_days'] ?? '7').toString();
        final tokenCost = (pendingOtp['token_cost'] ?? '0').toString();
        final newDueDate = (pendingOtp['new_due_date'] ?? '').toString();

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: GlassCard(
            borderRadius: 24,
            borderColor: const Color(0xFFF59E0B),
            gradientColors: const [Color(0xFFFDF3D7), Color(0xFFFCE6A8)],
            padding: const EdgeInsets.all(14),
            onTap: () {
              FcmService.showDueDateOtpDialog(
                context,
                otp: otp,
                billNo: billNo,
                extensionDays: extensionDays,
                tokenCost: tokenCost,
                newDueDate: newDueDate,
              );
            },
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD97706),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.shield_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Executive Requested Extension',
                        style: CompanyGlassTokens.textStyle(
                          size: 14,
                          weight: FontWeight.w800,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'OTP: $otp · Bill #$billNo (+$extensionDays d)',
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          weight: FontWeight.w600,
                          color: const Color(0xFF78350F),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF92400E),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Show',
                    style: CompanyGlassTokens.textStyle(
                      size: 12,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessagesAlertBanner() {
    final String titleText;
    final String subtitleText;

    if (_pendingOrdersCount > 0) {
      titleText =
          '$_pendingOrdersCount order${_pendingOrdersCount == 1 ? '' : 's'} placed';
      subtitleText = _unreadMessagesCount > 0
          ? '$_unreadMessagesCount unread in Messages'
          : 'Check in the Messages section';
    } else {
      titleText =
          '$_unreadMessagesCount unread message${_unreadMessagesCount == 1 ? '' : 's'}';
      subtitleText = 'Check in the Messages section';
    }

    return GlassPulsingAlertBanner(
      title: titleText,
      subtitle: subtitleText,
      accentColor: CompanyGlassTokens.blue,
      onTap: () => _onNavTap(1),
    );
  }

  Widget _buildNextBillCard() {
    final next = _nextBillItem;

    return GlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      onTap: () => _onNavTap(2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Next bill',
                  style: CompanyGlassTokens.textStyle(
                    size: 12.5,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
                const SizedBox(height: 3),
                if (next == null)
                  Text(
                    'No upcoming bills due',
                    style: CompanyGlassTokens.textStyle(
                      size: 14.5,
                      weight: FontWeight.w700,
                    ),
                  )
                else
                  RichText(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w700,
                      ),
                      children: [
                        TextSpan(text: '${next.partyName} - '),
                        TextSpan(
                          text: formatInr(next.balance),
                          style: CompanyGlassTokens.textStyle(
                            size: 15,
                            weight: FontWeight.w700,
                            color: CompanyGlassTokens.red,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: CompanyGlassTokens.softBlue,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              next == null
                  ? 'Bills Dues'
                  : (next.isOverdue
                      ? 'Overdue'
                      : (next.isDueToday
                          ? 'Due today'
                          : 'Due ${formatShortDayMonth(next.currentDueDate)}')),
              style: CompanyGlassTokens.textStyle(
                size: 13,
                weight: FontWeight.w700,
                color: next != null && next.isOverdue
                    ? CompanyGlassTokens.red
                    : CompanyGlassTokens.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPopObserver extends NavigatorObserver {
  final VoidCallback onRootPopped;
  final ValueChanged<bool> onHasChildRouteChanged;
  int _childPageDepth = 0;

  _TabPopObserver({
    required this.onRootPopped,
    required this.onHasChildRouteChanged,
  });

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route is PageRoute &&
        previousRoute != null &&
        route.settings.name != '/tab-root') {
      _childPageDepth++;
      final hasChild = _childPageDepth > 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onHasChildRouteChanged(hasChild);
      });
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute?.isFirst == true) {
      _childPageDepth = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onHasChildRouteChanged(false);
        onRootPopped();
      });
      return;
    }
    if (route is PageRoute && route.settings.name != '/tab-root') {
      _childPageDepth = (_childPageDepth - 1).clamp(0, 999);
      final hasChild = _childPageDepth > 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onHasChildRouteChanged(hasChild);
      });
    }
  }
}
