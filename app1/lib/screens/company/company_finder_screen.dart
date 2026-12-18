import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/glass_skeleton.dart';
import '../home_screen.dart';
import '../order_history_screen.dart';
import '../profile_screen.dart';
import 'company_glass_theme.dart';
import 'company_messages_screen.dart';
import 'company_map_screen.dart';

class CompanyFinderScreen extends StatefulWidget {
  final String userName;
  final String userEmail;

  const CompanyFinderScreen({
    super.key,
    required this.userName,
    required this.userEmail,
  });

  @override
  State<CompanyFinderScreen> createState() => _CompanyFinderScreenState();
}

class _CompanyFinderScreenState extends State<CompanyFinderScreen> {
  bool _isLoading = true;
  bool _isNearestSortSelected = false;
  bool _isLocationLoading = false;
  Position? _currentPosition; // Stores last updated location coordinates

  List<Map<String, dynamic>> _companies = [];
  List<Map<String, dynamic>> _categories = [];
  final Map<int, List<Product>> _productsByCompanyId = {};

  final _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  int? _selectedCategoryId;

  bool _isEndUser = false;
  String? _companyName;
  int? _endUserId;
  int? _loggedInUserId;
  int? _companyBuyerEndUserId;
  int _unreadMessagesCount = 0;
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
  Timer? _unreadTimer;

  @override
  void initState() {
    super.initState();
    ApiService.syncFcmToken();
    _initializeApp();
    _unreadTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        _checkUnreadMessages();
      }
    });
  }

  @override
  void dispose() {
    _unreadTimer?.cancel();
    _navVisibilityController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _initializeApp() async {
    await Future.wait([
      _fetchData(),
      _loadUserInfo(),
    ]);
  }

  Future<void> _loadUserInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool isEndUser = prefs.getBool('isEndUserLoggedIn') ?? false;
      final int? endUserId = prefs.getInt('endUserId');
      final int? compId = prefs.getInt('companyId') ?? prefs.getInt('loggedInUserId');
      final String? compName = prefs.getString('companyName');

      int? buyerEndUserId = prefs.getInt('company_buyer_enduser_id');
      if (buyerEndUserId == null && compName != null && compName.isNotEmpty) {
        buyerEndUserId = prefs.getInt('company_enduser_id_${compName.toLowerCase().trim()}');
      }

      if (mounted) {
        setState(() {
          _isEndUser = isEndUser;
          _companyName = compName ?? widget.userName;
          _endUserId = endUserId;
          _loggedInUserId = isEndUser ? (endUserId ?? compId) : (compId ?? endUserId);
          _companyBuyerEndUserId = buyerEndUserId;
        });
        _checkUnreadMessages();
      }

      // If logged in as company, proactively resolve buyer profile if not cached yet
      if (!isEndUser && compId != null) {
        AuthService.getOrCreateEndUserForCompany(
          companyId: compId,
          companyName: compName ?? widget.userName,
          companyPhone: prefs.getString('companyPhone') ?? '',
          companyEmail: widget.userEmail,
        ).then((resolvedId) {
          if (resolvedId != null && mounted) {
            setState(() {
              _companyBuyerEndUserId = resolvedId;
            });
            _checkUnreadMessages();
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _checkUnreadMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final effectiveBuyerEndUserId = _isEndUser
          ? (_endUserId ?? _loggedInUserId)
          : (_companyBuyerEndUserId ?? prefs.getInt('company_buyer_enduser_id'));

      if (effectiveBuyerEndUserId != null && effectiveBuyerEndUserId > 0) {
        final convs = await ApiService.getEndUserConversations(effectiveBuyerEndUserId);
        final unreadCount = convs.where((c) => c['has_unread'] == true).length;
        if (mounted) {
          setState(() {
            _unreadMessagesCount = unreadCount;
          });
        }
      } else {
        if (mounted && _unreadMessagesCount != 0) {
          setState(() {
            _unreadMessagesCount = 0;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleNearestSorting() async {
    if (_isNearestSortSelected) {
      // Turn off nearest sorting
      setState(() {
        _isNearestSortSelected = false;
      });
      return;
    }

    // Attempting to turn ON nearest sorting -> Request/Check Location
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showLocationAlert('Location services are turned off on your device. Please turn on GPS to enable nearby sorting.');
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _showLocationAlert('Location permission was denied. Please allow location access to sort by nearest stores.');
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      _showLocationAlert('Location permission is permanently denied in your app settings. Please enable location permissions in settings.');
      return;
    }

    // Location is enabled and permitted
    setState(() {
      _isLocationLoading = true;
    });
    try {
      Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) {
        setState(() {
          _currentPosition = pos;
          _isNearestSortSelected = true;
        });
      }
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Nearest stores sorting activated!',
          isError: false,
        );
      }
    } catch (e) {
      _showLocationAlert('Could not fetch your current GPS coordinates. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isLocationLoading = false;
        });
      }
    }
  }

  void _showLocationAlert(String message) {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.location_off_rounded, color: Colors.redAccent, size: 26),
                  SizedBox(width: 10),
                  Text(
                    'Location Required',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: const TextStyle(fontSize: 15, color: Color(0xFF475569), height: 1.4),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569), fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await Geolocator.openLocationSettings();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0EA5E9),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Enable', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _fetchData() async {
    try {
      final companies = await ApiService.fetchCompanies();
      final categories = await ApiService.fetchCompanyCategories();

      if (mounted) {
        setState(() {
          _companies = companies;
          _categories = categories;
          _isLoading = false;
        });
        unawaited(_loadProductsForCompanies(companies));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  double? _calculateDistance(String? locationString) {
    if (_currentPosition == null ||
        locationString == null ||
        locationString.isEmpty) {
      return null;
    }
    try {
      final parts = locationString.split(',');
      if (parts.length == 2) {
        final lat = double.parse(parts[0].trim());
        final lng = double.parse(parts[1].trim());

        double distanceInMeters = Geolocator.distanceBetween(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          lat,
          lng,
        );
        return distanceInMeters / 1000.0;
      }
    } catch (e) {
      return null;
    }
    return null;
  }

  int? _extractCompanyId(Map<String, dynamic> company) {
    final rawCid =
        company['companyid'] ?? company['company_id'] ?? company['id'];
    return rawCid is int ? rawCid : int.tryParse(rawCid?.toString() ?? '');
  }

  String _categoryNameForCompany(Map<String, dynamic> company) {
    final direct =
        (company['categoryname'] ?? company['category_name'] ?? '').toString();
    if (direct.trim().isNotEmpty) return direct.trim();
    final rawCompCatId = company['categoryid'] ?? company['category_id'];
    final categoryId = rawCompCatId is int ? rawCompCatId : int.tryParse(rawCompCatId?.toString() ?? '');
    if (categoryId == null) return '';
    for (final cat in _categories) {
      final rawCatId = cat['company_category_id'] ?? cat['categoryid'] ?? cat['id'];
      final catIdInt = rawCatId is int ? rawCatId : int.tryParse(rawCatId?.toString() ?? '');
      if (catIdInt == categoryId) {
        return (cat['company_category_name'] ?? cat['categoryname'] ?? cat['name'] ?? '').toString().trim();
      }
    }
    return '';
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

  Future<void> _loadProductsForCompanies(
    List<Map<String, dynamic>> companies,
  ) async {
    final cids = companies
        .map(_extractCompanyId)
        .whereType<int>()
        .where((id) => id > 0)
        .toSet()
        .toList();
    if (cids.isEmpty) return;

    final entries = await Future.wait(
      cids.map((cid) async {
        try {
          final prods = await ApiService.fetchProducts(companyId: cid);
          return MapEntry(cid, prods);
        } catch (_) {
          return MapEntry(cid, <Product>[]);
        }
      }),
    );

    if (!mounted) return;
    setState(() {
      for (final entry in entries) {
        if (entry.value.isNotEmpty || !_productsByCompanyId.containsKey(entry.key)) {
          _productsByCompanyId[entry.key] = entry.value;
        }
      }
    });
  }

  List<Product> _matchingProductsForCompany(int? cid, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || cid == null) return const [];
    final prods = _productsByCompanyId[cid];
    if (prods == null || prods.isEmpty) return const [];
    final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return prods.where((p) {
      final text = '${p.name} ${p.category} ${p.unit ?? ''}'.toLowerCase();
      return text.contains(q) || terms.every((term) => text.contains(term));
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredCompanies {
    final q = _searchQuery.trim().toLowerCase();
    final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    List<Map<String, dynamic>> filtered = _companies.where((company) {
      final cid = _extractCompanyId(company);
      final nameStr = (company['companyname'] ??
              company['company_name'] ??
              company['name'] ??
              '')
          .toString()
          .toLowerCase();
      final categoryStr = _categoryNameForCompany(company).toLowerCase();
      final addressStr =
          (company['companyaddress'] ?? company['address'] ?? '')
              .toString()
              .toLowerCase();
      final locationStr =
          (company['companylocation'] ?? company['location'] ?? '')
              .toString()
              .toLowerCase();
      final storeCombinedStr =
          '$nameStr $categoryStr $addressStr $locationStr';

      bool matchesSearch = q.isEmpty ||
          storeCombinedStr.contains(q) ||
          terms.every((term) => storeCombinedStr.contains(term));

      if (!matchesSearch && cid != null) {
        final companyProducts = _productsByCompanyId[cid] ?? const <Product>[];
        for (final p in companyProducts) {
          final productText =
              '${p.name} ${p.category} ${p.unit ?? ''}'.toLowerCase();
          final combinedWithStore = '$storeCombinedStr $productText';
          if (productText.contains(q) ||
              terms.every((term) => productText.contains(term)) ||
              terms.every((term) => combinedWithStore.contains(term))) {
            matchesSearch = true;
            break;
          }
        }
      }

      final rawCatId = company['categoryid'] ?? company['category_id'];
      final compCatId =
          rawCatId is int ? rawCatId : int.tryParse(rawCatId?.toString() ?? '');
      final matchesCategory =
          _selectedCategoryId == null || compCatId == _selectedCategoryId;
      return matchesSearch && matchesCategory;
    }).toList();

    if (_isNearestSortSelected && _currentPosition != null) {
      filtered.sort((a, b) {
        final distA =
            _calculateDistance(a['companylocation']) ?? double.infinity;
        final distB =
            _calculateDistance(b['companylocation']) ?? double.infinity;
        return distA.compareTo(distB);
      });
    }

    return filtered;
  }

  IconData _getCategoryIcon(String? name) {
    if (name == null) return Icons.storefront_rounded;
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
    return Icons.storefront_rounded;
  }

  Future<void> _makeCall(String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanPhone.isEmpty) return;
    final Uri url = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  Future<void> _openGoogleMapsNavigation(String? locationString) async {
    if (locationString == null || locationString.trim().isEmpty) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Location coordinates not set for this store.',
          isError: true,
        );
      }
      return;
    }

    try {
      final parts = locationString.split(',');
      if (parts.length == 2) {
        final lat = parts[0].trim();
        final lng = parts[1].trim();

        final Uri mapsUrl = Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
        );

        if (await canLaunchUrl(mapsUrl)) {
          await launchUrl(mapsUrl, mode: LaunchMode.externalApplication);
        } else {
          final Uri fallbackUrl = Uri.parse('https://maps.google.com/?q=$lat,$lng');
          await launchUrl(fallbackUrl, mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not launch Google Maps navigation.',
          isError: true,
        );
      }
    }
  }

  void _onNavTap(int index) {
    if (index == _selectedNavIndex) {
      if (!_isNavBarVisible) {
        setState(() => _isNavBarVisible = true);
      }
      return;
    }
    setState(() {
      _selectedNavIndex = index;
      _visitedTabs.add(index);
      _isNavBarVisible = true;
    });
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    return _navVisibilityController.handleNotification(
      notification,
      isCurrentlyVisible: _isNavBarVisible,
    );
  }

  Widget _buildTabContent(int index, Widget child) {
    final isActive = _selectedNavIndex == index;
    return IgnorePointer(
      ignoring: !isActive,
      child: AnimatedOpacity(
        opacity: isActive ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: AnimatedScale(
          scale: isActive ? 1.0 : 0.985,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBuyerEndUserId = _isEndUser
        ? (_endUserId ?? _loggedInUserId ?? 0)
        : (_companyBuyerEndUserId ?? 0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: _selectedNavIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (mounted) {
            setState(() {
              _selectedNavIndex = 0;
              _isNavBarVisible = true;
            });
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            backgroundColor: CompanyGlassTokens.canvasBg,
            extendBody: true,
            bottomNavigationBar: IgnorePointer(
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
                    thirdTabLabel: 'Orders',
                    thirdTabIcon: Icons.assignment_outlined,
                    thirdTabActiveIcon: Icons.assignment_rounded,
                    onTap: (idx) {
                      HapticFeedback.selectionClick();
                      _onNavTap(idx);
                    },
                  ),
                ),
              ),
            ),
            body: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildTabContent(0, _buildHomeTab()),
                  if (_visitedTabs.contains(1))
                    _buildTabContent(
                      1,
                      CompanyMessagesScreen(
                        enduserId: effectiveBuyerEndUserId,
                        userName: _companyName ?? widget.userName,
                        userEmail: widget.userEmail,
                        showBackButton: false,
                      ),
                    ),
                  if (_visitedTabs.contains(2))
                    _buildTabContent(
                      2,
                      const OrderHistoryScreen(showBackButton: false),
                    ),
                  if (_visitedTabs.contains(3))
                    _buildTabContent(
                      3,
                      ProfileScreen(
                        userName: widget.userName,
                        userEmail: widget.userEmail,
                        showBackButton: false,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    final topInset = MediaQuery.of(context).padding.top;
    return CompanyGlassScaffoldBackground(
      child: RefreshIndicator(
        onRefresh: _fetchData,
        color: CompanyGlassTokens.blue,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(0, topInset + 14, 0, 115),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopHeader(),
              const SizedBox(height: 14),
              _buildSearchBar(),
              const SizedBox(height: 14),
              _buildCategoryChips(),
              const SizedBox(height: 16),
              _buildStoresSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DISCOVER SHOPS',
            style: CompanyGlassTokens.textStyle(
              color: CompanyGlassTokens.blue,
              size: 11.5,
              weight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Nearby Stores',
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
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(27),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.96),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: CompanyGlassTokens.shadowColor,
              blurRadius: 18,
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
              size: 21,
            ),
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
                  hintText: 'Search stores, categories, products',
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
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CompanyMapScreen(
                        companies: _companies,
                        categories: _categories,
                        currentPosition: _currentPosition,
                        userName: widget.userName,
                        userEmail: widget.userEmail,
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: CompanyGlassTokens.blue,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        color: Colors.white,
                        size: 17,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Map',
                        style: CompanyGlassTokens.textStyle(
                          color: Colors.white,
                          size: 13.5,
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

  Widget _buildCategoryChips() {
    if (_isLoading && _categories.isEmpty) {
      return const StoreCategoryChipsSkeleton();
    }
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
          itemCount: _categories.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return _buildCategoryChip(
                'All Stores',
                null,
                Icons.grid_view_rounded,
              );
            }
            final category = _categories[index - 1];
            final name = category['categoryname'] as String?;
            final rawId = category['categoryid'] ?? category['id'];
            final catId =
                rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
            return _buildCategoryChip(
              name ?? 'Category',
              catId,
              _getCategoryIcon(name),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCategoryChip(String label, int? categoryId, IconData icon) {
    final isSelected = _selectedCategoryId == categoryId;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          if (categoryId == null) {
            _selectedCategoryId = null;
          } else {
            _selectedCategoryId = isSelected ? null : categoryId;
          }
        });
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(right: 20),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color:
                  isSelected ? CompanyGlassTokens.blue : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            buildCompanyCategoryIcon(
              label: label,
              size: 16,
              color: isSelected
                  ? CompanyGlassTokens.blue
                  : CompanyGlassTokens.muted,
              fallbackIcon: icon,
              forceAll: categoryId == null,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: CompanyGlassTokens.textStyle(
                color: isSelected
                    ? CompanyGlassTokens.blue
                    : CompanyGlassTokens.muted,
                size: 13.5,
                weight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoresSection() {
    final companies = _filteredCompanies;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'STORES (${companies.length})',
                style: CompanyGlassTokens.textStyle(
                  size: 11.5,
                  weight: FontWeight.w800,
                  color: CompanyGlassTokens.muted,
                  letterSpacing: 0.9,
                ),
              ),
              GestureDetector(
                onTap: _isLocationLoading ? null : _toggleNearestSorting,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _isNearestSortSelected
                        ? CompanyGlassTokens.blue
                        : Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _isNearestSortSelected
                          ? CompanyGlassTokens.blue
                          : Colors.white,
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x10141E3C),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      if (_isLocationLoading)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              CompanyGlassTokens.blue,
                            ),
                          ),
                        )
                      else
                        Icon(
                          _isNearestSortSelected
                              ? Icons.my_location_rounded
                              : Icons.near_me_outlined,
                          size: 15,
                          color: _isNearestSortSelected
                              ? Colors.white
                              : CompanyGlassTokens.ink,
                        ),
                      const SizedBox(width: 6),
                      Text(
                        _isLocationLoading ? 'Locating...' : 'Nearest First',
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          weight: FontWeight.w700,
                          color: _isNearestSortSelected
                              ? Colors.white
                              : CompanyGlassTokens.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_isLoading)
            const StoreFinderSkeletonList()
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: child,
              ),
              child: companies.isEmpty
                  ? Container(
                      key: ValueKey(
                        'empty-${_selectedCategoryId ?? 'all'}-$_searchQuery',
                      ),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 52,
                        horizontal: 20,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            decoration: const BoxDecoration(
                              color: CompanyGlassTokens.softBlue,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.search_off_rounded,
                              size: 36,
                              color: CompanyGlassTokens.blue,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'No stores found',
                            style: CompanyGlassTokens.textStyle(
                              size: 20,
                              weight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'We couldn\'t find any stores matching your search.\nTry adjusting your filters.',
                            textAlign: TextAlign.center,
                            style: CompanyGlassTokens.textStyle(
                              size: 13.5,
                              color: CompanyGlassTokens.muted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 22),
                          if (_searchQuery.isNotEmpty ||
                              _selectedCategoryId != null)
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _searchQuery = '';
                                  _searchController.clear();
                                  _selectedCategoryId = null;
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
                                    color: Colors.white,
                                    size: 14,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      key: ValueKey(
                        'store-list-${_selectedCategoryId ?? 'all'}-$_searchQuery-$_isNearestSortSelected',
                      ),
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: companies.length,
                      itemBuilder: (context, index) {
                        return _buildStoreCard(companies[index]);
                      },
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildStoreCard(Map<String, dynamic> company) {
    final distance =
        _calculateDistance(company['companylocation'] ?? company['location']);
    final companyName =
        (company['companyname'] ?? company['company_name'] ?? company['name'] ?? 'Unknown Store')
            .toString();
    final companyPhone =
        (company['companyphonenumber'] ?? company['company_phone'] ?? company['phone'])
                ?.toString() ??
            '';
    final companyAddress =
        (company['companyaddress'] ?? company['address'] ?? 'No address listed')
            .toString();
    final companyLogoUrl =
        (company['companylogourl'] ?? company['company_logo_url'] ?? '')
            .toString()
            .trim();
    final cid = _extractCompanyId(company);
    final categoryNameStr = _categoryNameForCompany(company);
    final String? categoryName =
        categoryNameStr.isNotEmpty ? categoryNameStr : null;
    final matchedProducts = _matchingProductsForCompany(cid, _searchQuery);

    String distanceStr = '';
    if (distance != null) {
      if (distance >= 1000) {
        distanceStr = '${(distance / 1000).toStringAsFixed(1)}k km';
      } else if (distance >= 100) {
        distanceStr = '${distance.toStringAsFixed(0)} km';
      } else {
        distanceStr = '${distance.toStringAsFixed(1)} km';
      }
    }

    final hasLocationCoords = company['companylocation'] != null &&
        company['companylocation'].toString().trim().isNotEmpty;

    final storeInitial = Text(
      companyName.isNotEmpty ? companyName[0].toUpperCase() : 'S',
      style: CompanyGlassTokens.textStyle(
        color: CompanyGlassTokens.blue,
        weight: FontWeight.w800,
        size: 20,
      ),
    );

    void openStoreProducts() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HomeScreen(
            userName: widget.userName,
            userEmail: widget.userEmail,
            companyId: cid,
            companyName: companyName,
            companyPhone: companyPhone,
            companyAddress: companyAddress,
            companyLogoUrl: companyLogoUrl.isNotEmpty ? companyLogoUrl : null,
          ),
        ),
      );
    }

    if (companyLogoUrl.isNotEmpty) {
      return Padding(
        key: ValueKey('store-card-${cid ?? companyName}'),
        padding: const EdgeInsets.only(bottom: 14),
        child: GlassCard(
          borderRadius: 24,
          padding: EdgeInsets.zero,
          onTap: openStoreProducts,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Crisp full-width company cover with only a subtle bottom-edge fade
                SizedBox(
                  height: 128,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFFFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0xA6FFFFFF),
                            Color(0x00FFFFFF),
                          ],
                          stops: [0.0, 0.72, 0.88, 1.0],
                        ).createShader(bounds),
                        blendMode: BlendMode.dstIn,
                        child: Image.network(
                          companyLogoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFE9F1FD), Color(0xFFF6F9FF)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (companyPhone.isNotEmpty)
                        Positioned(
                          top: 12,
                          right: 14,
                          child: GestureDetector(
                            onTap: () => _makeCall(companyPhone),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.call_outlined,
                                size: 17,
                                color: CompanyGlassTokens.blue,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              companyName,
                              style: CompanyGlassTokens.textStyle(
                                size: 18,
                                weight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (categoryName != null &&
                              categoryName.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 144),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8.5,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: CompanyGlassTokens.softBlue,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Text(
                                  categoryName,
                                  style: CompanyGlassTokens.textStyle(
                                    size: 10.5,
                                    weight: FontWeight.w700,
                                    color: CompanyGlassTokens.blue,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: CompanyGlassTokens.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              distanceStr.isNotEmpty
                                  ? '$companyAddress · $distanceStr'
                                  : companyAddress,
                              style: CompanyGlassTokens.textStyle(
                                size: 12.5,
                                weight: FontWeight.w600,
                                color: CompanyGlassTokens.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (matchedProducts.isNotEmpty) ...[
                        _buildMatchedProductsChipStrip(matchedProducts),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (hasLocationCoords)
                            GestureDetector(
                              onTap: () => _openGoogleMapsNavigation(
                                company['companylocation'],
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: CompanyGlassTokens.softBlue,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Directions',
                                  style: CompanyGlassTokens.textStyle(
                                    color: CompanyGlassTokens.blue,
                                    size: 13,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: CompanyGlassTokens.blue,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'View Store',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 13,
                                    weight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      key: ValueKey('store-card-${cid ?? companyName}'),
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(16),
        onTap: openStoreProducts,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Store logo or soft-blue rounded square initial tile
                Container(
                  width: 52,
                  height: 52,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFF1F5FD), Color(0xFFE3EBFB)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: companyLogoUrl.isNotEmpty
                      ? Image.network(
                          companyLogoUrl,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              storeInitial,
                        )
                      : storeInitial,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        companyName,
                        style: CompanyGlassTokens.textStyle(
                          size: 17.5,
                          weight: FontWeight.w800,
                          letterSpacing: -0.35,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (categoryName != null && categoryName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          categoryName,
                          style: CompanyGlassTokens.textStyle(
                            size: 13,
                            color: CompanyGlassTokens.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: CompanyGlassTokens.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              distanceStr.isNotEmpty
                                  ? '$companyAddress · $distanceStr'
                                  : companyAddress,
                              style: CompanyGlassTokens.textStyle(
                                size: 12.5,
                                color: CompanyGlassTokens.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (companyPhone.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _makeCall(companyPhone),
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
              ],
            ),
            const SizedBox(height: 16),
            if (matchedProducts.isNotEmpty) ...[
              _buildMatchedProductsChipStrip(matchedProducts),
              const SizedBox(height: 12),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (hasLocationCoords)
                  GestureDetector(
                    onTap: () => _openGoogleMapsNavigation(
                      company['companylocation'],
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: CompanyGlassTokens.softBlue,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Directions',
                        style: CompanyGlassTokens.textStyle(
                          color: CompanyGlassTokens.blue,
                          size: 13,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: CompanyGlassTokens.blue,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View Store',
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 15,
                        color: Colors.white,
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

  Widget _buildMatchedProductsChipStrip(List<Product> matchedProducts) {
    final preview = matchedProducts.take(2).toList();
    final remaining = matchedProducts.length - preview.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EDF5), width: 1),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in preview)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: p.images.isNotEmpty &&
                          _resolveMediaUrl(p.images.first.path).isNotEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(2),
                          child: Image.network(
                            _resolveMediaUrl(p.images.first.path),
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Product.getCategoryIcon(
                                p.category.isNotEmpty ? p.category : p.name,
                              ),
                              size: 13,
                              color: CompanyGlassTokens.blue,
                            ),
                          ),
                        )
                      : Icon(
                          Product.getCategoryIcon(
                            p.category.isNotEmpty ? p.category : p.name,
                          ),
                          size: 13,
                          color: CompanyGlassTokens.blue,
                        ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 12,
                      weight: FontWeight.w700,
                      color: CompanyGlassTokens.ink,
                    ),
                  ),
                ),
              ],
            ),
          if (remaining > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: CompanyGlassTokens.softBlue,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '+$remaining more',
                style: CompanyGlassTokens.textStyle(
                  size: 10.5,
                  weight: FontWeight.w700,
                  color: CompanyGlassTokens.blue,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
