import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product.dart';
import '../services/api_service.dart';
import 'product/cart_screen.dart';
import '../widgets/custom_snackbar.dart';
import 'chat/chat_screen.dart';
import 'chat/conversation_list_screen.dart';
import 'company/company_glass_theme.dart';
import 'company/company_store_profile_screen.dart';


class HomeScreen extends StatefulWidget {
  final String userName;
  final String userEmail;
  final int? companyId;
  final String? companyName;
  final String? companyPhone;
  final String? companyAddress;
  final String? companyLogoUrl;

  const HomeScreen({
    super.key,
    this.userName = 'Developer',
    this.userEmail = 'developer@example.com',
    this.companyId,
    this.companyName,
    this.companyPhone,
    this.companyAddress,
    this.companyLogoUrl,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<Product> _products = [];
  final _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  bool _isSearchFocused = false;
  bool _isLoading = false;
  String? _errorMessage;
  String _selectedCategoryFilter = 'All';
  int _categoryTransitionDir = 1;
  String _sortBy = 'newest';
  List<String> _categoryFilters = ['All'];
  String _companyName = '';
  String _companyPhone = '';
  String _companyAddress = '';
  bool _isEndUser = false;
  int? _myCompanyId;
  String? _myCompanyName;
  String? _myCompanyPhone;
  int? _endUserId;
  int? _loggedInUserId;
  int? _cachedCompanyEndUserId;
  bool _hasUnreadMessages = false;
  
  Future<void> _checkUnreadMessages() async {
    if (widget.companyId == null) return;

    // Case 1: Logged-in company viewing its own store
    if (!_isEndUser && _myCompanyId != null && widget.companyId == _myCompanyId) {
      try {
        final customerConvs = await ApiService.getCompanyConversations(_myCompanyId!);
        final execConvs = await ApiService.getCompanyExecutiveConversations(_myCompanyId!);
        final hasUnreadCustomer = customerConvs.any((c) => c['has_unread'] == true);
        final hasUnreadExec = execConvs.any((c) => c['has_unread'] == true);
        if (mounted) {
          setState(() {
            _hasUnreadMessages = hasUnreadCustomer || hasUnreadExec;
          });
        }
      } catch (_) {}
      return;
    }

    // Case 2: Logged-in company viewing another store
    if (!_isEndUser) {
      final compEndUserId = _cachedCompanyEndUserId;
      if (compEndUserId != null) {
        try {
          final convs = await ApiService.getEndUserConversations(compEndUserId);
          if (mounted) {
            setState(() {
              _hasUnreadMessages = convs.any((c) => c['company_id'] == widget.companyId && c['has_unread'] == true);
            });
          }
        } catch (_) {}
      }
      return;
    }

    // Case 3: Logged-in end user viewing a store
    final effectiveEndUserId = _endUserId ?? _loggedInUserId;
    if (effectiveEndUserId != null) {
      try {
        final convs = await ApiService.getEndUserConversations(effectiveEndUserId);
        if (mounted) {
          setState(() {
            _hasUnreadMessages = convs.any((c) => c['company_id'] == widget.companyId && c['has_unread'] == true);
          });
        }
      } catch (_) {}
    }
  }

  final Map<Product, int> _cart = {};
  Timer? _unreadTimer;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      setState(() {
        _isSearchFocused = _searchFocusNode.hasFocus;
      });
    });
    _loadCompanyInfo();
    _loadProducts();
    _unreadTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) {
        _checkUnreadMessages();
      }
    });
  }

  Future<void> _loadCompanyInfo() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      final bool isEndUser = prefs.getBool('isEndUserLoggedIn') ?? false;
      final int? endUserId = prefs.getInt('endUserId');
      final int? compId = prefs.getInt('companyId') ?? prefs.getInt('loggedInUserId');
      final String? compName = prefs.getString('companyName');
      final String? compPhone = prefs.getString('companyPhone');

      int? companyEndUserId = prefs.getInt('company_buyer_enduser_id');
      if (companyEndUserId == null && !isEndUser && compName != null && compName.isNotEmpty) {
        companyEndUserId = prefs.getInt('company_enduser_id_${compName.toLowerCase().trim()}');
      }

      setState(() {
        _isEndUser = isEndUser;
        _myCompanyId = compId;
        _myCompanyName = compName;
        _myCompanyPhone = compPhone;
        _endUserId = endUserId;
        _cachedCompanyEndUserId = companyEndUserId;
        _companyName = widget.companyName ?? compName ?? '';
        _companyPhone = widget.companyPhone ?? compPhone ?? '';
        _companyAddress = widget.companyAddress ?? prefs.getString('companyAddress') ?? '';
        _loggedInUserId = isEndUser ? (endUserId ?? compId) : (compId ?? endUserId);
      });
      _checkUnreadMessages();

      // If logged in as company, proactively resolve company buyer ID if missing
      if (!isEndUser && compId != null && companyEndUserId == null) {
        AuthService.getOrCreateEndUserForCompany(
          companyId: compId,
          companyName: compName ?? widget.userName,
          companyPhone: compPhone ?? '',
          companyEmail: widget.userEmail,
        ).then((resolvedId) {
          if (resolvedId != null && mounted) {
            setState(() {
              _cachedCompanyEndUserId = resolvedId;
            });
            _checkUnreadMessages();
          }
        });
      }
    }
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final fetchedProducts = await ApiService.fetchProducts(companyId: widget.companyId);
      final categories = await ApiService.fetchCategories();
      final availableLower = fetchedProducts
          .map((p) => p.category.trim().toLowerCase())
          .where((c) => c.isNotEmpty)
          .toSet();

      final orderedAvailable = <String>[];
      final seenLower = <String>{};
      for (final cat in categories) {
        final trimmed = cat.trim();
        final lower = trimmed.toLowerCase();
        if (trimmed.isNotEmpty &&
            lower != 'all' &&
            availableLower.contains(lower) &&
            seenLower.add(lower)) {
          orderedAvailable.add(trimmed);
        }
      }
      for (final p in fetchedProducts) {
        final trimmed = p.category.trim();
        final lower = trimmed.toLowerCase();
        if (trimmed.isNotEmpty && lower != 'all' && seenLower.add(lower)) {
          orderedAvailable.add(trimmed);
        }
      }

      if (mounted) {
        setState(() {
          _products.clear();
          _products.addAll(fetchedProducts);
          _categoryFilters = ['All', ...orderedAvailable];
          if (!_categoryFilters.contains(_selectedCategoryFilter)) {
            _selectedCategoryFilter = 'All';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _unreadTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  IconData _getCategoryIcon(String? name) {
    if (name == null) return Icons.category_rounded;
    final lower = name.toLowerCase();
    if (lower.contains('grocer') || lower.contains('supermarket') || lower.contains('provision')) return Icons.shopping_basket_rounded;
    if (lower.contains('fmcg') || lower.contains('retail') || lower.contains('mart')) return Icons.shopping_cart_rounded;
    if (lower.contains('grain') || lower.contains('pulse') || lower.contains('rice') || lower.contains('wheat') || lower.contains('flour') || lower.contains('atta')) return Icons.grain_rounded;
    if (lower.contains('fruit') || lower.contains('vegetable') || lower.contains('organic')) return Icons.eco_rounded;
    if (lower.contains('mobile') || lower.contains('phone')) return Icons.phone_android_rounded;
    if (lower.contains('electronic') || lower.contains('appliance')) return Icons.devices_other_rounded;
    if (lower.contains('computer') || lower.contains('laptop') || lower.contains('tech')) return Icons.computer_rounded;
    if (lower.contains('fashion') || lower.contains('cloth') || lower.contains('garment') || lower.contains('textile') || lower.contains('apparel')) return Icons.checkroom_rounded;
    if (lower.contains('shoe') || lower.contains('footwear')) return Icons.roller_skating_rounded;
    if (lower.contains('oil') || lower.contains('ghee') || lower.contains('fat')) return Icons.water_drop_rounded;
    if (lower.contains('beverage') || lower.contains('drink') || lower.contains('juice') || lower.contains('tea') || lower.contains('coffee')) return Icons.local_cafe_rounded;
    if (lower.contains('water')) return Icons.local_drink_rounded;
    if (lower.contains('bakery') || lower.contains('bread') || lower.contains('cake') || lower.contains('sweet')) return Icons.cake_rounded;
    if (lower.contains('restaurant') || lower.contains('food') || lower.contains('hotel') || lower.contains('cafe') || lower.contains('dining')) return Icons.restaurant_rounded;
    if (lower.contains('dairy') || lower.contains('milk') || lower.contains('cheese') || lower.contains('butter')) return Icons.icecream_rounded;
    if (lower.contains('meat') || lower.contains('fish') || lower.contains('seafood') || lower.contains('chicken') || lower.contains('poultry')) return Icons.set_meal_rounded;
    if (lower.contains('spice') || lower.contains('masala')) return Icons.local_fire_department_rounded;
    if (lower.contains('snack') || lower.contains('biscuit') || lower.contains('cookie') || lower.contains('chips')) return Icons.cookie_rounded;
    if (lower.contains('pharmacy') || lower.contains('medicine') || lower.contains('medical') || lower.contains('health')) return Icons.medical_services_rounded;
    if (lower.contains('beauty') || lower.contains('cosmetic') || lower.contains('makeup')) return Icons.auto_fix_high_rounded;
    if (lower.contains('personal care') || lower.contains('skin') || lower.contains('hair') || lower.contains('salon')) return Icons.spa_rounded;
    if (lower.contains('home care') || lower.contains('cleaning') || lower.contains('detergent')) return Icons.cleaning_services_rounded;
    if (lower.contains('hardware') || lower.contains('tool') || lower.contains('construction') || lower.contains('paint')) return Icons.hardware_rounded;
    if (lower.contains('electrical') || lower.contains('light')) return Icons.lightbulb_rounded;
    if (lower.contains('furniture') || lower.contains('decor') || lower.contains('interior')) return Icons.chair_rounded;
    if (lower.contains('stationer') || lower.contains('book') || lower.contains('office') || lower.contains('paper')) return Icons.menu_book_rounded;
    if (lower.contains('toy') || lower.contains('game') || lower.contains('kid') || lower.contains('baby')) return Icons.toys_rounded;
    if (lower.contains('sport') || lower.contains('gym') || lower.contains('fitness')) return Icons.sports_soccer_rounded;
    if (lower.contains('auto') || lower.contains('car') || lower.contains('bike') || lower.contains('vehicle') || lower.contains('spare')) return Icons.directions_car_rounded;
    if (lower.contains('jewelry') || lower.contains('jewel') || lower.contains('gold') || lower.contains('watch')) return Icons.watch_rounded;
    if (lower.contains('pet')) return Icons.pets_rounded;
    if (lower.contains('packet') || lower.contains('courier') || lower.contains('logistics') || lower.contains('transport')) return Icons.local_shipping_rounded;
    if (lower.contains('service') || lower.contains('repair')) return Icons.build_rounded;
    if (lower.contains('wholesale') || lower.contains('supplier') || lower.contains('distributor')) return Icons.warehouse_rounded;
    return Icons.category_rounded;
  }

  Widget _buildProductImage(Product product) {
    final fallbackIcon = Product.getCategoryIcon(
      product.category.trim().isNotEmpty ? product.category : product.name,
    );
    final placeholder = Center(
      child: Icon(
        fallbackIcon,
        color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
        size: 32,
      ),
    );

    if (product.images.isEmpty) {
      return placeholder;
    }

    final imgPath = product.images.first.path;
    if (imgPath.startsWith('http') ||
        imgPath.startsWith('blob:') ||
        imgPath.startsWith('data:')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Image.network(
            imgPath,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
            errorBuilder: (ctx, err, stack) => placeholder,
          ),
        ),
      );
    }

    if (!kIsWeb) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Image.file(
            File(imgPath),
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
            errorBuilder: (ctx, err, stack) => placeholder,
          ),
        ),
      );
    }

    return placeholder;
  }

  Widget _buildProductCard(Product product) {
    final int qtyInCart = _cart[product] ?? 0;
    final categoryText = product.category.trim().isNotEmpty
        ? product.category.trim()
        : 'General';
    final unitText = product.unit?.trim() ?? '';
    final subtitleText =
        unitText.isNotEmpty ? '$categoryText · $unitText' : categoryText;
    final hasPhoto = product.images.isNotEmpty;

    final Widget actionControl = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: qtyInCart > 0
          ? Container(
              key: ValueKey('stepper-${product.id ?? product.name}'),
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: CompanyGlassTokens.blue,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        if (qtyInCart == 1) {
                          _cart.remove(product);
                        } else {
                          _cart[product] = qtyInCart - 1;
                        }
                      });
                    },
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox(
                      width: 28,
                      height: 34,
                      child: Icon(
                        Icons.remove_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 24),
                    alignment: Alignment.center,
                    child: Text(
                      '$qtyInCart',
                      style: CompanyGlassTokens.textStyle(
                        size: 13.5,
                        weight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _cart[product] = qtyInCart + 1;
                      });
                    },
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox(
                      width: 28,
                      height: 34,
                      child: Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : GestureDetector(
              key: ValueKey('add-${product.id ?? product.name}'),
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _cart[product] = 1;
                });
              },
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF1FE),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.add_rounded,
                      color: CompanyGlassTokens.blue,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Add',
                      style: CompanyGlassTokens.textStyle(
                        color: CompanyGlassTokens.blue,
                        weight: FontWeight.w700,
                        size: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Clean photo container without border
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: hasPhoto ? Colors.white : const Color(0xFFEEF4FE),
                borderRadius: BorderRadius.circular(16),
              ),
              child: _buildProductImage(product),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    product.name,
                    style: CompanyGlassTokens.textStyle(
                      color: CompanyGlassTokens.ink,
                      size: 16,
                      weight: FontWeight.w800,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitleText,
                    style: CompanyGlassTokens.textStyle(
                      color: CompanyGlassTokens.muted,
                      size: 12.5,
                      weight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      actionControl,
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSortSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(ctx).padding.bottom + 20,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF4F7FD),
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
              'Sort Products',
              style: CompanyGlassTokens.textStyle(
                size: 19,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ...[
              ('newest', 'Newest first', Icons.schedule_rounded),
              ('name_asc', 'Name A → Z', Icons.sort_by_alpha_rounded),
              ('name_desc', 'Name Z → A', Icons.sort_by_alpha_rounded),
            ].map((opt) {
              final selected = _sortBy == opt.$1;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  borderRadius: 18,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: () {
                    setState(() => _sortBy = opt.$1);
                    Navigator.pop(ctx);
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: selected
                              ? CompanyGlassTokens.blue
                              : CompanyGlassTokens.softBlue,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          opt.$3,
                          size: 17,
                          color: selected
                              ? Colors.white
                              : CompanyGlassTokens.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          opt.$2,
                          style: CompanyGlassTokens.textStyle(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: selected
                                ? CompanyGlassTokens.blue
                                : CompanyGlassTokens.ink,
                          ),
                        ),
                      ),
                      if (selected)
                        const Icon(
                          Icons.check_rounded,
                          color: CompanyGlassTokens.blue,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final filteredProducts = _products.where((p) {
      final nameMatches =
          p.name.toLowerCase().contains(_searchQuery.toLowerCase());
      final categoryMatches =
          p.category.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCategory = _selectedCategoryFilter == 'All' ||
          p.category.toLowerCase() == _selectedCategoryFilter.toLowerCase();
      return (nameMatches || categoryMatches) && matchesCategory;
    }).toList();

    // Sort products
    if (_sortBy == 'name_desc') {
      filteredProducts
          .sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
    } else if (_sortBy == 'name_asc') {
      filteredProducts
          .sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else {
      filteredProducts.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
    }

    final totalCartItems = _cart.values.fold(0, (sum, qty) => sum + qty);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          extendBody: true,
          resizeToAvoidBottomInset: false,
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: topInset + 12),
                if (!_isSearchFocused) ...[
                  _buildTitleSection(),
                  const SizedBox(height: 14),
                ],
                _buildFloatingSearchBar(),
                const SizedBox(height: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Dynamic-height floating Liquid Glass category sidebar
                          _buildLeftCategorySidebar(constraints.maxHeight),

                          // Right product feed with smooth AnimatedSwitcher + RefreshIndicator
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: _loadProducts,
                              color: CompanyGlassTokens.blue,
                              child: _buildProductsSection(filteredProducts),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          floatingActionButton: Container(
            height: 50,
            constraints: const BoxConstraints(minWidth: 184),
            decoration: BoxDecoration(
              color: CompanyGlassTokens.blue,
              borderRadius: BorderRadius.circular(25),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24141E3C),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(25),
                onTap: () async {
                  int? buyerEndUserId = _isEndUser
                      ? (_endUserId ?? _loggedInUserId)
                      : _cachedCompanyEndUserId;
                  if (!_isEndUser && buyerEndUserId == null) {
                    final prefs = await SharedPreferences.getInstance();
                    buyerEndUserId = prefs.getInt('company_buyer_enduser_id');
                    if (buyerEndUserId == null &&
                        _myCompanyName != null &&
                        _myCompanyName!.isNotEmpty) {
                      buyerEndUserId = prefs.getInt(
                        'company_enduser_id_${_myCompanyName!.toLowerCase().trim()}',
                      );
                    }
                    if (buyerEndUserId == null && _myCompanyId != null) {
                      buyerEndUserId =
                          await AuthService.getOrCreateEndUserForCompany(
                        companyId: _myCompanyId,
                        companyName: _myCompanyName ?? widget.userName,
                        companyPhone: _myCompanyPhone ?? '',
                        companyEmail: widget.userEmail,
                      );
                    }
                    if (buyerEndUserId != null && mounted) {
                      setState(() => _cachedCompanyEndUserId = buyerEndUserId);
                    }
                  }

                  if (!context.mounted) return;

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => CartScreen(
                        cartItems: _cart,
                        companyName: _companyName,
                        companyPhone: _companyPhone,
                        companyAddress: _companyAddress,
                        companyId: widget.companyId,
                        enduserId: buyerEndUserId,
                        buyerCompanyId: !_isEndUser ? _myCompanyId : null,
                        buyerCompanyName: !_isEndUser
                            ? (_myCompanyName ?? widget.userName)
                            : null,
                      ),
                    ),
                  ).then((_) => setState(() {}));
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                    const Icon(
                      Icons.shopping_cart_outlined,
                      color: Colors.white,
                      size: 19,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      _cart.isEmpty
                          ? 'View Cart'
                          : 'View Cart · $totalCartItems item${totalCartItems == 1 ? '' : 's'}',
                      style: CompanyGlassTokens.textStyle(
                        color: Colors.white,
                        size: 15.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
        ),
      ),
    );
  }

  Future<void> _openStoreChat() async {
    HapticFeedback.selectionClick();

    // 1. Company viewing its own store -> open company inbox
    if (!_isEndUser &&
        _myCompanyId != null &&
        widget.companyId != null &&
        widget.companyId == _myCompanyId) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ConversationListScreen(
            companyId: _myCompanyId!,
            currentCompanyName: _myCompanyName ?? _companyName,
          ),
        ),
      ).then((_) => _checkUnreadMessages());
      return;
    }

    // 2. Company viewing another store -> store-to-store chat
    if (!_isEndUser && widget.companyId != null) {
      int? compEndUserId = _cachedCompanyEndUserId;
      if (compEndUserId == null) {
        compEndUserId = await AuthService.getOrCreateEndUserForCompany(
          companyId: _myCompanyId,
          companyName: _myCompanyName ?? widget.userName,
          companyPhone: _myCompanyPhone ?? '',
          companyEmail: widget.userEmail,
        );
        if (compEndUserId != null && mounted) {
          setState(() {
            _cachedCompanyEndUserId = compEndUserId;
          });
        }
      }

      if (!mounted) return;

      if (compEndUserId == null) {
        CustomSnackBar.show(
          context: context,
          message: 'Unable to initialize chat with store.',
          isError: true,
        );
        return;
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatScreen(
            conversationId: 0,
            companyId: widget.companyId!,
            enduserId: compEndUserId!,
            titleName: _companyName.isNotEmpty
                ? _companyName
                : (widget.companyName ?? 'Store Chat'),
            senderType: 'enduser',
          ),
        ),
      ).then((_) {
        if (mounted) _checkUnreadMessages();
      });
      return;
    }

    // 3. Regular end-user viewing a store
    final effectiveEndUserId = _endUserId ?? _loggedInUserId;
    if (effectiveEndUserId != null && widget.companyId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatScreen(
            conversationId: 0,
            companyId: widget.companyId!,
            enduserId: effectiveEndUserId,
            titleName: _companyName.isNotEmpty
                ? _companyName
                : (widget.companyName ?? 'Store Chat'),
            senderType: 'enduser',
          ),
        ),
      ).then((_) {
        if (mounted) _checkUnreadMessages();
      });
      return;
    }

    CustomSnackBar.show(
      context: context,
      message: 'Please log in to chat with the store.',
      isError: true,
    );
  }

  void _openCompanyStoreProfile() {
    final cid = widget.companyId;
    if (cid == null) return;
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 360),
        pageBuilder: (context, animation, secondaryAnimation) {
          return CompanyStoreProfileScreen(
            companyId: cid,
            companyName: _companyName.isNotEmpty
                ? _companyName
                : (widget.companyName ?? 'Store'),
            companyPhone:
                _companyPhone.isNotEmpty ? _companyPhone : widget.companyPhone,
            companyAddress: widget.companyAddress,
            companyLogoUrl: widget.companyLogoUrl,
            onMessageTap: _openStoreChat,
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: child,
          );
        },
      ),
    );
  }

  Widget _buildTitleSection() {
    final logoUrl = (widget.companyLogoUrl ?? '').trim();
    final hasStorePhoto = widget.companyId != null && logoUrl.isNotEmpty;
    final storeTitleText = Text(
      widget.companyName ?? 'Products',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: CompanyGlassTokens.textStyle(
        color: CompanyGlassTokens.ink,
        size: 22,
        weight: FontWeight.w800,
        height: 1.15,
        letterSpacing: -0.5,
      ),
    );

    final headerRow = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.companyId != null) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).maybePop(),
              child: const Padding(
                padding: EdgeInsets.fromLTRB(2, 6, 8, 6),
                child: GlassBackButton(),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.companyId != null ? _openCompanyStoreProfile : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STORE',
                      style: CompanyGlassTokens.textStyle(
                        color: CompanyGlassTokens.blue,
                        size: 11,
                        weight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 1),
                    if (widget.companyId != null)
                      Hero(
                        tag: 'company-store-title-${widget.companyId}',
                        child: Material(
                          type: MaterialType.transparency,
                          child: storeTitleText,
                        ),
                      )
                    else
                      storeTitleText,
                  ],
                ),
              ),
            ),
          ),
          if (widget.companyId != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openStoreChat,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.96),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFE5ECF8),
                        width: 1.1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x24141E3C),
                          blurRadius: 14,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: MessagesChatBubblesIcon(
                        size: 22,
                        color: CompanyGlassTokens.blue,
                      ),
                    ),
                  ),
                  if (_hasUnreadMessages)
                    Positioned(
                      top: -1,
                      right: -1,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.badgeRed,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.8),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );

    if (!hasStorePhoto) {
      return headerRow;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GlassCard(
        borderRadius: 24,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: 128,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openCompanyStoreProfile,
                  child: ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        Color(0xFFFFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0x70FFFFFF),
                        Color(0x00FFFFFF),
                      ],
                      stops: [0.0, 0.58, 0.84, 1.0],
                    ).createShader(bounds),
                    blendMode: BlendMode.dstIn,
                    child: Hero(
                      tag: 'company-store-photo-${widget.companyId}',
                      child: Image.network(
                        logoUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: headerRow,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(25),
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
            if (_isSearchFocused)
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: CompanyGlassTokens.ink,
                  size: 21,
                ),
                padding: const EdgeInsets.only(left: 6),
                onPressed: () {
                  _searchFocusNode.unfocus();
                  setState(() {
                    _searchController.clear();
                    _searchQuery = '';
                  });
                },
              )
            else ...[
              const SizedBox(width: 16),
              const Icon(
                Icons.search_rounded,
                color: CompanyGlassTokens.muted,
                size: 20,
              ),
            ],
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                  });
                },
                style: CompanyGlassTokens.textStyle(
                  color: CompanyGlassTokens.ink,
                  size: 14.5,
                  weight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Search products...',
                  hintStyle: CompanyGlassTokens.textStyle(
                    color: const Color(0xFF8C94A6),
                    size: 14,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
            if (_searchController.text.isNotEmpty)
              IconButton(
                icon: const Icon(
                  Icons.clear_rounded,
                  color: CompanyGlassTokens.muted,
                  size: 18,
                ),
                onPressed: () {
                  setState(() {
                    _searchController.clear();
                    _searchQuery = '';
                  });
                },
              ),
            GestureDetector(
              onTap: _showSortSheet,
              child: Container(
                width: 36,
                height: 36,
                margin: const EdgeInsets.only(right: 7),
                decoration: const BoxDecoration(
                  color: CompanyGlassTokens.softBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.filter_list_rounded,
                  color: CompanyGlassTokens.blue,
                  size: 18,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeftCategorySidebar(double availableHeight) {
    const double tileHeight = 72.0;
    const double railVerticalPad = 7.0;
    const double topMargin = 10.0;
    const double bottomClearance = 94.0; // Clear of View Cart pill

    final int count = _categoryFilters.length;
    if (count == 0) return const SizedBox.shrink();

    final double contentHeight = count * tileHeight + railVerticalPad * 2;
    final double maxHeight = math.max(
      tileHeight + railVerticalPad * 2,
      availableHeight - topMargin - bottomClearance,
    );
    final double sidebarHeight = math.min(contentHeight, maxHeight);

    final int rawSelectedIdx = _categoryFilters.indexOf(_selectedCategoryFilter);
    final int selectedIndex = rawSelectedIdx >= 0 ? rawSelectedIdx : 0;

    return Padding(
      padding: const EdgeInsets.only(left: 10, top: topMargin),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: 74,
        height: sidebarHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xD9FFFFFF),
              Color(0xADFFFFFF),
              Color(0xC9F3F7FF),
            ],
          ),
          border: Border.all(
            color: const Color(0xEEFFFFFF),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14141E3C),
              blurRadius: 18,
              offset: Offset(0, 7),
            ),
            BoxShadow(
              color: Color(0x73FFFFFF),
              blurRadius: 4,
              offset: Offset(0, -1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: railVerticalPad),
            child: SizedBox(
              height: count * tileHeight,
              child: Stack(
                children: [
                  // Smooth floating white capsule
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    top: selectedIndex * tileHeight + 2,
                    left: 5,
                    right: 5,
                    height: tileHeight - 4,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFFFFFFF),
                            Color(0xFFF4F8FF),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white,
                          width: 1.2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14141E3C),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Left-side end vertical blue indicator bar
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    top: selectedIndex * tileHeight + (tileHeight - 26) / 2,
                    left: 0,
                    width: 3.5,
                    height: 26,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: CompanyGlassTokens.blue,
                        borderRadius: BorderRadius.horizontal(
                          right: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(count, (index) {
                      final filter = _categoryFilters[index];
                      final isSelected = index == selectedIndex;
                      final lowerFilter = filter.trim().toLowerCase();
                      final String? assetImage = lowerFilter.contains('fmcg')
                          ? 'assets/fmcg_category.jpg'
                          : lowerFilter.contains('packet')
                              ? 'assets/packets_category.jpg'
                              : lowerFilter.contains('bakery')
                                  ? 'assets/bakery_category.jpg'
                                  : null;
                      return GestureDetector(
                        onTap: () {
                          if (_selectedCategoryFilter == filter) return;
                          HapticFeedback.selectionClick();
                          setState(() {
                            _categoryTransitionDir =
                                index >= selectedIndex ? 1 : -1;
                            _selectedCategoryFilter = filter;
                          });
                        },
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          height: tileHeight,
                          width: double.infinity,
                          child: Center(
                            child: AnimatedScale(
                              scale: isSelected ? 1.04 : 1.0,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOutCubic,
                                    width: 38,
                                    height: 38,
                                    clipBehavior: Clip.antiAlias,
                                    decoration: BoxDecoration(
                                      color: assetImage != null
                                          ? Colors.white
                                          : (isSelected
                                              ? CompanyGlassTokens.blue
                                              : const Color(0xFFE9EFFA)),
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: assetImage != null
                                        ? ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(13),
                                            child: Image.asset(
                                              assetImage,
                                              width: 38,
                                              height: 38,
                                              fit: BoxFit.cover,
                                            ),
                                          )
                                        : Center(
                                            child: buildCompanyCategoryIcon(
                                              label: filter,
                                              size: 19,
                                              color: isSelected
                                                  ? Colors.white
                                                  : CompanyGlassTokens.muted,
                                              fallbackIcon:
                                                  _getCategoryIcon(filter),
                                            ),
                                          ),
                                  ),
                                  const SizedBox(height: 5),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: AnimatedDefaultTextStyle(
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      style: CompanyGlassTokens.textStyle(
                                        size: 10.5,
                                        weight: isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: isSelected
                                            ? CompanyGlassTokens.blue
                                            : CompanyGlassTokens.muted,
                                        height: 1.1,
                                      ),
                                      child: Text(
                                        filter,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProductsSection(List<Product> filteredProducts) {
    if (_isLoading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 120),
          Center(
            child: CircularProgressIndicator(
              valueColor:
                  AlwaysStoppedAnimation<Color>(CompanyGlassTokens.blue),
            ),
          ),
        ],
      );
    }

    if (_errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 112),
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 54,
                color: CompanyGlassTokens.red,
              ),
              const SizedBox(height: 14),
              Text(
                'Error loading products:\n$_errorMessage',
                style: CompanyGlassTokens.textStyle(
                  size: 14,
                  weight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadProducts,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: CompanyGlassTokens.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (filteredProducts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 52, 16, 112),
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: CompanyGlassTokens.softBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.search_off_rounded,
                  size: 32,
                  color: CompanyGlassTokens.blue,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'No products found',
                style: CompanyGlassTokens.textStyle(
                  size: 18,
                  weight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Try another category or clear your search.',
                textAlign: TextAlign.center,
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  color: CompanyGlassTokens.muted,
                  height: 1.4,
                ),
              ),
              if (_searchQuery.isNotEmpty ||
                  _selectedCategoryFilter != 'All') ...[
                const SizedBox(height: 18),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _searchQuery = '';
                      _searchController.clear();
                      _selectedCategoryFilter = 'All';
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: CompanyGlassTokens.blue,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Clear Filters',
                      style: CompanyGlassTokens.textStyle(
                        color: Colors.white,
                        size: 13.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      );
    }

    final listKey = ValueKey('products-$_selectedCategoryFilter-$_sortBy');

    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 340),
        reverseDuration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            alignment: Alignment.topCenter,
            children: [
              ...previousChildren,
              ?currentChild,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == listKey;
          final beginOffset = isIncoming
              ? Offset(0, 0.12 * _categoryTransitionDir)
              : Offset(0, -0.08 * _categoryTransitionDir);
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: beginOffset,
                end: Offset.zero,
              ).animate(curved),
              child: ScaleTransition(
                scale: Tween<double>(
                  begin: isIncoming ? 0.96 : 0.98,
                  end: 1.0,
                ).animate(curved),
                child: child,
              ),
            ),
          );
        },
        child: ListView.builder(
          key: listKey,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 112),
          itemCount: filteredProducts.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${filteredProducts.length} Product${filteredProducts.length == 1 ? '' : 's'}',
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (_selectedCategoryFilter != 'All')
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.softBlue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _selectedCategoryFilter,
                          style: CompanyGlassTokens.textStyle(
                            size: 11.5,
                            weight: FontWeight.w700,
                            color: CompanyGlassTokens.blue,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }
            final cardIndex = index - 1;
            final product = filteredProducts[cardIndex];
            final staggerMs = (cardIndex.clamp(0, 5)) * 35;
            return TweenAnimationBuilder<double>(
              key: ValueKey(
                'card-$_selectedCategoryFilter-${product.id ?? product.name}',
              ),
              tween: Tween(begin: 0.0, end: 1.0),
              duration: Duration(milliseconds: 260 + staggerMs),
              curve: Curves.easeOutCubic,
              builder: (ctx, value, child) {
                return Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      (1.0 - value) * 14.0 * _categoryTransitionDir,
                    ),
                    child: child,
                  ),
                );
              },
              child: _buildProductCard(product),
            );
          },
        ),
      ),
    );
  }
}