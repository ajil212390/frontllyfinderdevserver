import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../commitments/commitments_screen.dart';
import '../company/company_bill_due_screen.dart';
import '../company/company_glass_theme.dart';
import '../company/company_store_profile_screen.dart';
import '../profile_screen.dart';
import 'manage_supplier_managers_screen.dart';
import 'supplier_field_orders_screen.dart';
import 'supplier_messages_screen.dart';
import 'supplier_products_screen.dart';
import 'supplier_upload_bills_screen.dart';

class SupplierDashboardScreen extends StatefulWidget {
  final String userName;

  const SupplierDashboardScreen({super.key, required this.userName});

  @override
  State<SupplierDashboardScreen> createState() =>
      _SupplierDashboardScreenState();
}

class _SupplierDashboardScreenState extends State<SupplierDashboardScreen> {
  final GlobalKey _menuButtonKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _dashboardData;
  String _supplierName = '';
  int? _supplierUserId;
  int _managersCount = 0;
  int _totalProducts = 0;
  int _pendingRequestsCount = 0;
  int _unreadMessagesCount = 0;
  List<GlassProductPreviewItem> _productPreviewItems = [];
  String _searchText = '';
  String _sortOption = 'Name (A-Z)';
  int _billsRefreshVersion = 0;
  final Map<int, String> _companyAvatarCache = {};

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
  Timer? _badgePollingTimer;

  @override
  void initState() {
    super.initState();
    ApiService.syncFcmToken();
    _loadSupplierData();
    _badgePollingTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && _supplierUserId != null && _selectedNavIndex == 0) {
        _refreshLightweightBadges();
      }
    });
  }

  @override
  void dispose() {
    _badgePollingTimer?.cancel();
    _navVisibilityController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshLightweightBadges() async {
    if (_supplierUserId == null) return;
    try {
      final data = await ApiService.fetchSupplierDashboard(_supplierUserId!);
      final overview = Map<String, dynamic>.from(data['overview'] ?? {});
      final pendingReqs =
          (overview['pending_connection_requests_count'] as num?)?.toInt() ?? 0;
      final unreadMsgs =
          (overview['unread_supplier_messages_count'] as num?)?.toInt() ?? 0;
      if (mounted &&
          (pendingReqs != _pendingRequestsCount ||
              unreadMsgs != _unreadMessagesCount)) {
        setState(() {
          _pendingRequestsCount = pendingReqs;
          _unreadMessagesCount = unreadMsgs;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadSupplierData() async {
    if (_dashboardData == null && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final prefs = await SharedPreferences.getInstance();
    _supplierUserId =
        prefs.getInt('supplierUserId') ?? prefs.getInt('supplieruserid');
    _supplierName =
        prefs.getString('supplierName') ??
        prefs.getString('suppliername') ??
        widget.userName;

    if (_supplierUserId == null) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'No supplier session found. Please sign in as a supplier.';
          _isLoading = false;
        });
      }
      return;
    }

    try {
      final results = await Future.wait([
        ApiService.fetchSupplierDashboard(_supplierUserId!),
        ApiService.fetchSupplierManagers(
          _supplierUserId!,
        ).catchError((_) => []),
      ]);

      final dash = results[0] as Map<String, dynamic>;
      final overview = Map<String, dynamic>.from(dash['overview'] ?? {});
      final mgrs = results[1] as List<dynamic>;

      final logoUrl = (overview['supplierlogourl'] ?? '').toString().trim();
      if (logoUrl.isNotEmpty) {
        await prefs.setString('supplierLogoUrl', logoUrl);
      }

      final rawPreviews = dash['product_previews'] is List
          ? List<Map<String, dynamic>>.from(
              (dash['product_previews'] as List).whereType<Map>(),
            )
          : <Map<String, dynamic>>[];

      final previews = rawPreviews.map((item) {
        final rawImg = (item['image_url'] ?? '').toString().trim();
        final resolvedUrl = _resolveMediaUrl(rawImg);
        final cat = (item['category'] ?? '').toString();
        final name = (item['name'] ?? '').toString();
        return GlassProductPreviewItem(
          imageUrl: resolvedUrl.isNotEmpty ? resolvedUrl : null,
          fallbackIcon: Product.getCategoryIcon(cat.isNotEmpty ? cat : name),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _dashboardData = dash;
        _managersCount = mgrs.length;
        _totalProducts = (overview['total_products'] as num?)?.toInt() ?? 0;
        _pendingRequestsCount =
            (overview['pending_connection_requests_count'] as num?)?.toInt() ??
            0;
        _unreadMessagesCount =
            (overview['unread_supplier_messages_count'] as num?)?.toInt() ?? 0;
        _productPreviewItems = previews;
        _errorMessage = null;
      });
      final rawCompaniesList = dash['companies'] is List
          ? dash['companies'] as List<dynamic>
          : const <dynamic>[];
      _hydrateMissingCompanyAvatars(rawCompaniesList);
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

  String _resolveMediaUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('blob:') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final baseUrl = ApiService.baseUrl
        .replaceAll('/api', '')
        .replaceAll(RegExp(r'/+$'), '');
    if (trimmed.startsWith('/media/')) return '$baseUrl$trimmed';
    if (trimmed.startsWith('media/')) return '$baseUrl/$trimmed';
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/media/$trimmed';
  }

  double _parseDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  void _selectTab(int index) {
    if (index == _selectedNavIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedNavIndex = index;
      _visitedTabs.add(index);
      _isNavBarVisible = true;
    });
    if (index == 0) {
      _loadSupplierData();
    }
  }

  void _openProductsScreen(String supplierName) {
    final supplierUserId = _supplierUserId;
    if (supplierUserId == null) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => SupplierProductsScreen(
          supplierUserId: supplierUserId,
          supplierName: supplierName,
        ),
      ),
    ).then((_) => _loadSupplierData());
  }

  void _openMenuPopover(String displaySupplierName) {
    HapticFeedback.selectionClick();
    final renderBox =
        _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final topOffset = renderBox != null
        ? renderBox.localToGlobal(Offset.zero).dy + renderBox.size.height + 8
        : MediaQuery.of(context).padding.top + 66;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Menu',
      barrierColor: Colors.black.withValues(alpha: 0.14),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogCtx, animation, secondaryAnimation) {
        return Stack(
          children: [
            Positioned(
              top: topOffset,
              right: 16,
              width: 230,
              child: Material(
                color: Colors.transparent,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.96),
                          width: 1.2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1E141E3C),
                            blurRadius: 28,
                            offset: Offset(0, 12),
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
                            label: 'My products',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              _openProductsScreen(displaySupplierName);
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
                            icon: Icons.event_note_outlined,
                            label: 'Commitments',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CommitmentsScreen(
                                    mode: CommitmentMode.supplier,
                                    userId: _supplierUserId,
                                    partyTitle: displaySupplierName,
                                  ),
                                ),
                              ).then((_) => _loadSupplierData());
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
                            icon: Icons.groups_outlined,
                            label: 'Managers ($_managersCount)',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              if (_supplierUserId == null) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ManageSupplierManagersScreen(
                                    supplierUserId: _supplierUserId!,
                                    supplierName: displaySupplierName,
                                  ),
                                ),
                              ).then((_) => _loadSupplierData());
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
                            icon: Icons.assignment_outlined,
                            label: 'Field orders',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              if (_supplierUserId == null) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SupplierFieldOrdersScreen(
                                    supplierUserId: _supplierUserId!,
                                    supplierName: displaySupplierName,
                                  ),
                                ),
                              ).then((_) => _loadSupplierData());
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
                            icon: Icons.upload_file_outlined,
                            label: 'Upload bills (Excel)',
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SupplierUploadBillsScreen(
                                    supplierName: displaySupplierName,
                                  ),
                                ),
                              ).then((changed) {
                                if (changed == true && mounted) {
                                  setState(() => _billsRefreshVersion++);
                                  _loadSupplierData();
                                }
                              });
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
                              _loadSupplierData();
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
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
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
            Icon(icon, size: 19, color: CompanyGlassTokens.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: CompanyGlassTokens.textStyle(
                  size: 14,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCompanySortSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).padding.bottom;
        final options = [
          'Name (A-Z)',
          'Name (Z-A)',
          'Highest Balance',
          'Lowest Balance',
        ];
        return Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
          decoration: const BoxDecoration(
            color: Colors.white,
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
                    color: const Color(0xFFD5DCE8),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Sort Companies',
                style: CompanyGlassTokens.textStyle(
                  size: 18,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              for (final opt in options)
                ListTile(
                  title: Text(
                    opt,
                    style: CompanyGlassTokens.textStyle(
                      size: 15,
                      weight: _sortOption == opt
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: _sortOption == opt
                          ? CompanyGlassTokens.blue
                          : CompanyGlassTokens.ink,
                    ),
                  ),
                  trailing: _sortOption == opt
                      ? const Icon(
                          Icons.check_rounded,
                          color: CompanyGlassTokens.blue,
                        )
                      : null,
                  onTap: () {
                    setState(() => _sortOption = opt);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRequestAlertBanner() {
    final bool hasRequests = _pendingRequestsCount > 0;
    final headline = hasRequests
        ? '$_pendingRequestsCount connection request${_pendingRequestsCount == 1 ? '' : 's'}'
        : '$_unreadMessagesCount unread message${_unreadMessagesCount == 1 ? '' : 's'}';
    const subline = 'Check in the Messages section';

    return GlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: () => _selectTab(1),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: CompanyGlassTokens.blue,
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasRequests
                  ? Icons.person_add_alt_1_rounded
                  : Icons.notifications_none_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: CompanyGlassTokens.textStyle(
                    size: 15,
                    weight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subline,
                  style: CompanyGlassTokens.textStyle(
                    size: 12.5,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: CompanyGlassTokens.blue,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'View',
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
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
                  Text(
                    valueText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 29,
                      weight: FontWeight.w800,
                      color: valueColor,
                      letterSpacing: -0.9,
                      height: 1.05,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: CompanyGlassTokens.textStyle(
                        size: 13,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            trailing,
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: CompanyGlassTokens.ink,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hydrateMissingCompanyAvatars(List<dynamic> companies) async {
    final missingIds = <int>[];
    for (final raw in companies) {
      if (raw is! Map) continue;
      final cid = raw['company_id'] is int
          ? raw['company_id'] as int
          : int.tryParse(raw['company_id']?.toString() ?? '') ?? 0;
      if (cid <= 0) continue;
      final directLogo =
          (raw['company_logo_url'] ?? raw['companylogourl'] ?? '')
              .toString()
              .trim();
      if (directLogo.isNotEmpty) {
        _companyAvatarCache[cid] = _resolveMediaUrl(directLogo);
        continue;
      }
      if (!_companyAvatarCache.containsKey(cid)) {
        missingIds.add(cid);
      }
    }
    if (missingIds.isEmpty) return;

    final updates = <int, String>{};
    await Future.wait(
      missingIds.map((cid) async {
        try {
          final details = await CompanyService.fetchCompanyById(cid);
          if (details == null) return;
          String resolved = _resolveMediaUrl(
            (details['companylogourl'] ?? details['company_logo_url'] ?? '')
                .toString(),
          );
          if (resolved.isEmpty && details['company_images'] is List) {
            final imgs = details['company_images'] as List;
            if (imgs.isNotEmpty) {
              resolved = _resolveMediaUrl(imgs.first.toString());
            }
          }
          if (resolved.isEmpty && details['companyphotourls'] is List) {
            final imgs = details['companyphotourls'] as List;
            if (imgs.isNotEmpty) {
              resolved = _resolveMediaUrl(imgs.first.toString());
            }
          }
          if (resolved.isNotEmpty) {
            updates[cid] = resolved;
          }
        } catch (_) {}
      }),
    );

    if (updates.isNotEmpty && mounted) {
      setState(() {
        _companyAvatarCache.addAll(updates);
      });
    }
  }

  Widget _buildConnectedCompanyAvatar(String name, String logoUrl) {
    if (logoUrl.isEmpty) {
      return GlassAvatarCircle(
        name: name,
        color: CompanyGlassTokens.blue,
        size: 46,
        fontSize: 16,
      );
    }
    return ClipOval(
      child: Image.network(
        logoUrl,
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => GlassAvatarCircle(
          name: name,
          color: CompanyGlassTokens.blue,
          size: 46,
          fontSize: 16,
        ),
      ),
    );
  }

  void _openCompanyProfile({
    required int companyId,
    required String companyName,
    String? companyPhone,
    String? companyAddress,
    String? companyLogoUrl,
  }) {
    if (companyId <= 0) return;
    HapticFeedback.selectionClick();
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CompanyStoreProfileScreen(
          companyId: companyId,
          companyName: companyName,
          companyPhone: companyPhone,
          companyAddress: companyAddress,
          companyLogoUrl: companyLogoUrl,
          onMessageTap: () {
            Navigator.of(context).popUntil((route) => route.isFirst);
            _selectTab(1);
          },
        ),
      ),
    ).then((_) => _loadSupplierData());
  }

  void _openCompanyProfileFromParty(
    int partyId,
    String partyName,
    String? partyPhone,
  ) {
    final companies =
        (_dashboardData?['companies'] as List<dynamic>?) ?? const [];
    Map<String, dynamic>? matched;
    for (final raw in companies) {
      if (raw is! Map) continue;
      final cid = raw['company_id'] is int
          ? raw['company_id'] as int
          : int.tryParse(raw['company_id']?.toString() ?? '') ?? 0;
      if (cid == partyId) {
        matched = Map<String, dynamic>.from(raw);
        break;
      }
    }
    final directLogo =
        (matched?['company_logo_url'] ?? matched?['companylogourl'] ?? '')
            .toString()
            .trim();
    final logoUrl = directLogo.isNotEmpty
        ? _resolveMediaUrl(directLogo)
        : (_companyAvatarCache[partyId] ?? '');
    _openCompanyProfile(
      companyId: partyId,
      companyName: (matched?['company_name'] ?? partyName).toString(),
      companyPhone:
          (matched?['company_phone'] ?? partyPhone ?? '').toString(),
      companyAddress: (matched?['company_address'] ?? '').toString(),
      companyLogoUrl: logoUrl,
    );
  }

  void _openReceivableBills({
    String? companyName,
    required String displaySupplierName,
  }) {
    final trimmedCompany = companyName?.trim() ?? '';
    HapticFeedback.selectionClick();
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CompanyBillDueScreen(
          userId: _supplierUserId,
          partyTitle: displaySupplierName,
          mode: CommitmentMode.supplier,
          allowExtend: false,
          showBackButton: true,
          screenTitle:
              trimmedCompany.isNotEmpty ? trimmedCompany : 'Total receivable',
          summaryKpiLabel: 'TOTAL RECEIVABLE',
          initialPartyFilterKey:
              trimmedCompany.isNotEmpty ? trimmedCompany.toLowerCase() : null,
          initialPartyFilterLabel:
              trimmedCompany.isNotEmpty ? trimmedCompany : null,
          onOpenPartyProfile: _openCompanyProfileFromParty,
          onBillsChanged: _loadSupplierData,
        ),
      ),
    ).then((_) {
      if (mounted) {
        setState(() => _billsRefreshVersion++);
      }
      _loadSupplierData();
    });
  }

  Widget _buildConnectedCompanyCard(Map<String, dynamic> c) {
    final companyId = c['company_id'] is int
        ? c['company_id'] as int
        : int.tryParse(c['company_id']?.toString() ?? '') ?? 0;
    final name = (c['company_name'] ?? 'Company').toString();
    final phone = (c['company_phone'] ?? '').toString();
    final address = (c['company_address'] ?? '').toString();
    final rawLogo =
        (c['company_logo_url'] ?? c['companylogourl'] ?? '').toString().trim();
    final logoUrl = rawLogo.isNotEmpty
        ? _resolveMediaUrl(rawLogo)
        : (_companyAvatarCache[companyId] ?? '');
    final summary = c['summary'] is Map
        ? Map<String, dynamic>.from(c['summary'] as Map)
        : <String, dynamic>{};
    final billsCount = summary['bills_count'] ?? 0;
    final billsAmount = _parseDouble(summary['total_amount']);
    final debitNotesAmount = _parseDouble(summary['debit_notes_amount']);
    final paidAmount = _parseDouble(summary['paid_amount']);
    final balance = (billsAmount - debitNotesAmount) - paidAmount;
    final isPositive = balance > 0.0001;
    final isNegative = balance < -0.0001;
    final displaySupplierName =
        _supplierName.isNotEmpty ? _supplierName : 'Supplier';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(16),
        onTap: () => _openReceivableBills(
          companyName: name,
          displaySupplierName: displaySupplierName,
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => _openCompanyProfile(
                companyId: companyId,
                companyName: name,
                companyPhone: phone,
                companyAddress: address,
                companyLogoUrl: logoUrl,
              ),
              child: _buildConnectedCompanyAvatar(name, logoUrl),
            ),
            const SizedBox(width: 12),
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
                      weight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$billsCount bill${billsCount == 1 ? '' : 's'} · Paid ${formatInr(paidAmount)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatInr(balance.abs()),
                  style: CompanyGlassTokens.textStyle(
                    size: 16,
                    weight: FontWeight.w800,
                    color: isNegative
                        ? CompanyGlassTokens.red
                        : (isPositive
                              ? CompanyGlassTokens.green
                              : CompanyGlassTokens.ink),
                  ),
                ),
                Text(
                  isNegative ? 'Advance' : 'Receivable',
                  style: CompanyGlassTokens.textStyle(
                    size: 11,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: CompanyGlassTokens.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeTab(String displaySupplierName) {
    final topInset = MediaQuery.of(context).padding.top;
    final overview = _dashboardData?['overview'] is Map
        ? Map<String, dynamic>.from(_dashboardData!['overview'] as Map)
        : <String, dynamic>{};
    final rawCompanies = _dashboardData?['companies'] as List<dynamic>? ?? [];
    final totalCompanies =
        (overview['total_companies'] as num?)?.toInt() ?? rawCompanies.length;
    final totalAmount = _parseDouble(overview['total_amount']);
    final totalDebitAmount = _parseDouble(overview['total_debit_amount']);
    final totalPaid = _parseDouble(overview['total_paid']);
    final totalReceivable = (totalAmount - totalDebitAmount) - totalPaid;

    final companyNames = rawCompanies
        .whereType<Map>()
        .map((c) => (c['company_name'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();

    var filteredCompanies = rawCompanies
        .whereType<Map>()
        .map((c) {
          return Map<String, dynamic>.from(c);
        })
        .where((c) {
          final q = _searchText.trim().toLowerCase();
          if (q.isEmpty) return true;
          return (c['company_name'] ?? '').toString().toLowerCase().contains(q);
        })
        .toList();

    filteredCompanies.sort((a, b) {
      final nameA = (a['company_name'] ?? '').toString().toLowerCase();
      final nameB = (b['company_name'] ?? '').toString().toLowerCase();
      final balA = _parseDouble(a['summary']?['balance']);
      final balB = _parseDouble(b['summary']?['balance']);
      switch (_sortOption) {
        case 'Name (Z-A)':
          return nameB.compareTo(nameA);
        case 'Highest Balance':
          return balB.compareTo(balA);
        case 'Lowest Balance':
          return balA.compareTo(balB);
        default:
          return nameA.compareTo(nameB);
      }
    });

    return CompanyGlassScaffoldBackground(
      child: RefreshIndicator(
        onRefresh: _loadSupplierData,
        color: CompanyGlassTokens.blue,
        child: CustomScrollView(
          controller: _scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 115),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Top Greeting + Liquid Glass Menu Pill
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Hii,',
                              style: CompanyGlassTokens.textStyle(
                                size: 22,
                                weight: FontWeight.w400,
                                color: CompanyGlassTokens.muted,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              displaySupplierName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 28,
                                weight: FontWeight.w800,
                                letterSpacing: -0.7,
                                height: 1.12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: GestureDetector(
                          key: _menuButtonKey,
                          onTap: () => _openMenuPopover(displaySupplierName),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.94),
                                    width: 1.2,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: CompanyGlassTokens.shadowColor,
                                      blurRadius: 14,
                                      offset: Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Menu',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 13.5,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: const BoxDecoration(
                                        color: CompanyGlassTokens.softBlue,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (_isLoading && _dashboardData == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 80),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: CompanyGlassTokens.blue,
                        ),
                      ),
                    )
                  else if (_errorMessage != null && _dashboardData == null)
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
                            onPressed: _loadSupplierData,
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
                    if (_pendingRequestsCount > 0 ||
                        _unreadMessagesCount > 0) ...[
                      _buildRequestAlertBanner(),
                      const SizedBox(height: 12),
                    ],

                    // Card 1: Total Receivable
                    _buildHomeKpiCard(
                      title: totalReceivable < 0
                          ? 'Exceeding balance'
                          : 'Total receivable',
                      valueText: formatInr(totalReceivable.abs()),
                      valueColor: totalReceivable < 0
                          ? CompanyGlassTokens.red
                          : CompanyGlassTokens.green,
                      subtitle:
                          '$totalCompanies compan${totalCompanies == 1 ? 'y' : 'ies'}',
                      trailing: OverlappingInitialsStack(
                        names: companyNames,
                        totalCount: totalCompanies,
                        circleColor: CompanyGlassTokens.green,
                        chipBgColor: CompanyGlassTokens.greenSoft,
                      ),
                      onTap: () => _openReceivableBills(
                        displaySupplierName: displaySupplierName,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Card 2: Total Products
                    _buildHomeKpiCard(
                      title: 'Total products',
                      valueText: '$_totalProducts',
                      valueColor: CompanyGlassTokens.ink,
                      subtitle: 'Tap to manage or add products',
                      trailing: OverlappingProductImagesStack(
                        items: _productPreviewItems,
                        totalCount: _totalProducts,
                      ),
                      onTap: () => _openProductsScreen(displaySupplierName),
                    ),
                    const SizedBox(height: 18),

                    if (rawCompanies.isNotEmpty) ...[
                      GlassSearchAndSortBar(
                        controller: _searchController,
                        hintText: 'Search companies...',
                        sortLabel: 'Sort',
                        onSortTap: _showCompanySortSheet,
                        onChanged: (v) => setState(() => _searchText = v),
                        onClear: () => setState(() {
                          _searchController.clear();
                          _searchText = '';
                        }),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'CONNECTED COMPANIES (${filteredCompanies.length})',
                        style: CompanyGlassTokens.textStyle(
                          size: 11.5,
                          weight: FontWeight.w800,
                          color: CompanyGlassTokens.muted,
                          letterSpacing: 0.9,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (filteredCompanies.isEmpty)
                        GlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(20),
                          child: Center(
                            child: Text(
                              'No matching companies found.',
                              style: CompanyGlassTokens.textStyle(
                                size: 13.5,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          ),
                        )
                      else
                        ...filteredCompanies.map(_buildConnectedCompanyCard),
                    ],
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent(int index, String displaySupplierName) {
    final suId = _supplierUserId ?? 0;
    switch (index) {
      case 0:
        return _buildHomeTab(displaySupplierName);
      case 1:
        return SupplierMessagesScreen(
          supplierUserId: suId,
          supplierName: displaySupplierName,
          showBackButton: false,
          onUpdated: _loadSupplierData,
        );
      case 2:
        return CompanyBillDueScreen(
          key: ValueKey<int>(_billsRefreshVersion),
          userId: suId,
          partyTitle: displaySupplierName,
          mode: CommitmentMode.supplier,
          allowExtend: false,
          showBackButton: false,
          screenTitle: 'Buyer Bills',
          summaryKpiLabel: 'TOTAL RECEIVABLE',
          onOpenPartyProfile: _openCompanyProfileFromParty,
          onBillsChanged: _loadSupplierData,
          headerTrailingAction: GlassCard(
            borderRadius: 20,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onTap: () {
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => SupplierUploadBillsScreen(
                    supplierName: displaySupplierName,
                    showBackButton: true,
                  ),
                ),
              ).then((_) {
                if (mounted) {
                  setState(() => _billsRefreshVersion++);
                }
                _loadSupplierData();
              });
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.upload_file_rounded,
                  size: 16,
                  color: CompanyGlassTokens.blue,
                ),
                const SizedBox(width: 5),
                Text(
                  'Upload Excel',
                  style: CompanyGlassTokens.textStyle(
                    size: 12.5,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
              ],
            ),
          ),
        );
      case 3:
      default:
        return ProfileScreen(
          userName: displaySupplierName,
          userEmail: 'Supplier Account',
          fromHomeScreen: false,
          showBackButton: false,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final displaySupplierName = _supplierName.isNotEmpty
        ? _supplierName
        : 'Supplier';
    final totalBadge = _pendingRequestsCount + _unreadMessagesCount;

    return PopScope(
      canPop: _selectedNavIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _selectedNavIndex != 0) {
          _selectTab(0);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              _navVisibilityController.handleNotification(
                notification,
                isCurrentlyVisible: _isNavBarVisible,
              );
              return false;
            },
            child: Stack(
              children: [
                IndexedStack(
                  index: _selectedNavIndex,
                  children: List.generate(4, (index) {
                    if (!_visitedTabs.contains(index)) {
                      return const SizedBox.shrink();
                    }
                    return _buildTabContent(index, displaySupplierName);
                  }),
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  right: 0,
                  bottom: _isNavBarVisible ? 0 : -110,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _isNavBarVisible ? 1.0 : 0.0,
                    child: FloatingLiquidGlassNavBar(
                      currentIndex: _selectedNavIndex,
                      unreadMessagesCount: totalBadge,
                      thirdTabLabel: 'Buyer Bills',
                      thirdTabIcon: Icons.receipt_long_outlined,
                      thirdTabActiveIcon: Icons.receipt_long_rounded,
                      onTap: _selectTab,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
