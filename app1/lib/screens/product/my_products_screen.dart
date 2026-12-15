import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';
import '../supplier/supplier_onboarding_screen.dart';
import 'product_detail_screen.dart';

/// Company My Products screen styled to match the End-User Storefront (`HomeScreen`):
/// floating search bar, left Liquid Glass category rail, smooth AnimatedSwitcher
/// product feed, and `Edit` + `Delete` pills on each card instead of `Add`.
class MyProductsScreen extends StatefulWidget {
  const MyProductsScreen({super.key});

  @override
  State<MyProductsScreen> createState() => _MyProductsScreenState();
}

class _MyProductsScreenState extends State<MyProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  List<Product> _myProducts = [];
  List<String> _categoryFilters = ['All'];
  String _selectedCategoryFilter = 'All';
  int _categoryTransitionDir = 1;
  bool _isLoading = true;
  bool _isSearchFocused = false;
  String? _error;
  String _searchQuery = '';
  String _sortBy = 'newest';
  String _companyName = 'Company';
  int? _userId;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      if (mounted) {
        setState(() => _isSearchFocused = _searchFocusNode.hasFocus);
      }
    });
    _loadMyProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadMyProducts() async {
    try {
      if (mounted) {
        setState(() {
          _isLoading = true;
          _error = null;
        });
      }
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('loggedInUserId');
      final compId = prefs.getInt('companyId') ??
          prefs.getInt('companyid') ??
          prefs.getInt('loggedInCompanyId') ??
          userId;
      final compName = prefs.getString('companyName') ??
          prefs.getString('loggedInUserName') ??
          'Company';

      final fetched = await ApiService.fetchProducts(companyId: compId);
      final categories = await ApiService.fetchCategories();

      final availableLower = fetched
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
      for (final p in fetched) {
        final trimmed = p.category.trim();
        final lower = trimmed.toLowerCase();
        if (trimmed.isNotEmpty && lower != 'all' && seenLower.add(lower)) {
          orderedAvailable.add(trimmed);
        }
      }

      if (mounted) {
        setState(() {
          _userId = userId;
          _companyName = compName;
          _myProducts = fetched;
          _categoryFilters = ['All', ...orderedAvailable];
          if (!_categoryFilters.contains(_selectedCategoryFilter)) {
            _selectedCategoryFilter = 'All';
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load products. Please try again.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _openImportSuppliers() async {
    HapticFeedback.selectionClick();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SupplierOnboardingScreen(
          companyName: _companyName,
          userId: _userId,
        ),
      ),
    );
    _loadMyProducts();
  }

  IconData _getCategoryIcon(String? name) {
    if (name == null) return Icons.category_rounded;
    final lower = name.toLowerCase();
    if (lower.contains('grocer') || lower.contains('supermarket')) {
      return Icons.shopping_basket_rounded;
    }
    if (lower.contains('fmcg') || lower.contains('retail')) {
      return Icons.shopping_cart_rounded;
    }
    if (lower.contains('bakery') ||
        lower.contains('bread') ||
        lower.contains('cake')) {
      return Icons.cake_rounded;
    }
    if (lower.contains('dairy') || lower.contains('milk')) {
      return Icons.icecream_rounded;
    }
    if (lower.contains('packet')) {
      return Icons.local_shipping_rounded;
    }
    return Icons.category_rounded;
  }

  Future<void> _showUiEditSheet(Product product) async {
    HapticFeedback.selectionClick();
    final nameCtrl = TextEditingController(text: product.name);
    final catCtrl = TextEditingController(text: product.category);
    final unitCtrl = TextEditingController(text: product.unit ?? '');

    final updated = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottomInset =
            MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom;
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
                'Edit Product',
                style: CompanyGlassTokens.textStyle(
                  size: 19,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              _buildSheetField(label: 'Product Name', controller: nameCtrl),
              const SizedBox(height: 12),
              _buildSheetField(label: 'Category', controller: catCtrl),
              const SizedBox(height: 12),
              _buildSheetField(label: 'Unit', controller: unitCtrl),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: CompanyGlassTokens.muted,
                        side: const BorderSide(color: Color(0xFFDCE3EF)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: CompanyGlassTokens.textStyle(
                          size: 14,
                          weight: FontWeight.w700,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        final newName = nameCtrl.text.trim();
                        if (newName.isEmpty) return;
                        Navigator.pop(
                          ctx,
                          Product(
                            id: product.id,
                            customerProductId: product.customerProductId,
                            supplierProductId: product.supplierProductId,
                            mapId: product.mapId,
                            globalProductId: product.globalProductId,
                            name: newName,
                            category: catCtrl.text.trim().isNotEmpty
                                ? catCtrl.text.trim()
                                : product.category,
                            price: product.price,
                            unit: unitCtrl.text.trim().isNotEmpty
                                ? unitCtrl.text.trim()
                                : null,
                            date: product.date,
                            companyName: product.companyName,
                            companyPhone: product.companyPhone,
                            supplierName: product.supplierName,
                            userId: product.userId,
                            images: product.images,
                            createdAt: product.createdAt,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CompanyGlassTokens.blue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(
                        'Save',
                        style: CompanyGlassTokens.textStyle(
                          size: 14,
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
        );
      },
    );

    nameCtrl.dispose();
    catCtrl.dispose();
    unitCtrl.dispose();

    if (updated != null && mounted) {
      setState(() {
        final idx = _myProducts.indexWhere((p) => p == product || (p.id != null && p.id == product.id));
        if (idx != -1) {
          _myProducts[idx] = updated;
        }
      });
      CustomSnackBar.show(
        context: context,
        message: 'Updated "${updated.name}".',
        isError: false,
      );
    }
  }

  Widget _buildSheetField({
    required String label,
    required TextEditingController controller,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: CompanyGlassTokens.textStyle(
            size: 12.5,
            weight: FontWeight.w700,
            color: CompanyGlassTokens.muted,
          ),
        ),
        const SizedBox(height: 5),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFAFBFD),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE4E9F2)),
          ),
          child: TextField(
            controller: controller,
            style: CompanyGlassTokens.textStyle(
              size: 14.5,
              weight: FontWeight.w600,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              isDense: true,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteProduct(Product product) async {
    HapticFeedback.lightImpact();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Delete Product?',
          style: CompanyGlassTokens.textStyle(
            size: 18,
            weight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Remove "${product.name}" from your catalog?',
          style: CompanyGlassTokens.textStyle(
            size: 14,
            color: CompanyGlassTokens.muted,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: CompanyGlassTokens.textStyle(
                size: 14,
                weight: FontWeight.w700,
                color: CompanyGlassTokens.muted,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: CompanyGlassTokens.red,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              'Delete',
              style: CompanyGlassTokens.textStyle(
                size: 14,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      _myProducts.removeWhere(
        (p) => p == product || (product.id != null && p.id == product.id),
      );
    });
    CustomSnackBar.show(
      context: context,
      message: 'Removed "${product.name}".',
      isError: false,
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

    if (product.images.isEmpty) return placeholder;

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
            errorBuilder: (_, _, _) => placeholder,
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
            errorBuilder: (_, _, _) => placeholder,
          ),
        ),
      );
    }

    return placeholder;
  }

  Widget _buildProductCard(Product product) {
    final categoryText = product.category.trim().isNotEmpty
        ? product.category.trim()
        : 'General';
    final unitText = product.unit?.trim() ?? '';
    final subtitleText =
        unitText.isNotEmpty ? '$categoryText · $unitText' : categoryText;
    final hasPhoto = product.images.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(12),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProductDetailScreen(
                product: product,
                showEditActions: true,
                onDelete: () {
                  setState(() {
                    _myProducts.removeWhere((p) => p.id == product.id);
                  });
                },
                onEdit: (_) {},
              ),
            ),
          );
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Clean borderless photo container matching EndUser HomeScreen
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
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _showUiEditSheet(product),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.edit_outlined,
                            color: CompanyGlassTokens.blue,
                            size: 19,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _confirmDeleteProduct(product),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: CompanyGlassTokens.red,
                            size: 19,
                          ),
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
    );
  }

  Widget _buildTitleSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const GlassBackButton(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'My Products',
                  style: CompanyGlassTokens.textStyle(
                    size: 24,
                    weight: FontWeight.w800,
                    letterSpacing: -0.5,
                    height: 1.08,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${_myProducts.length} product${_myProducts.length == 1 ? '' : 's'}',
                  style: CompanyGlassTokens.textStyle(
                    size: 12.5,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _openImportSuppliers,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: CompanyGlassTokens.blue,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.download_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Import',
                    style: CompanyGlassTokens.textStyle(
                      size: 13,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
                onChanged: (v) => setState(() => _searchQuery = v),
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
    const double bottomClearance = 24.0;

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

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 48),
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
                _error!,
                style: CompanyGlassTokens.textStyle(
                  size: 14,
                  weight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadMyProducts,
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
        padding: const EdgeInsets.fromLTRB(16, 52, 16, 48),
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
                  Icons.inventory_2_outlined,
                  size: 32,
                  color: CompanyGlassTokens.blue,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _myProducts.isEmpty
                    ? 'No products found'
                    : 'No matching products',
                style: CompanyGlassTokens.textStyle(
                  size: 18,
                  weight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _myProducts.isEmpty
                    ? 'Import products from a connected supplier.'
                    : 'Try another category or clear your search.',
                textAlign: TextAlign.center,
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  color: CompanyGlassTokens.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              GestureDetector(
                onTap: _myProducts.isEmpty
                    ? _openImportSuppliers
                    : () {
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
                    _myProducts.isEmpty ? 'Import Products' : 'Clear Filters',
                    style: CompanyGlassTokens.textStyle(
                      color: Colors.white,
                      size: 13.5,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final listKey = ValueKey('company-products-$_selectedCategoryFilter-$_sortBy');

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
          padding: EdgeInsets.fromLTRB(
            12,
            10,
            14,
            MediaQuery.of(context).padding.bottom + 36,
          ),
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
                'company-card-$_selectedCategoryFilter-${product.id ?? product.name}',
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

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final filteredProducts = _myProducts.where((p) {
      final nameMatches =
          p.name.toLowerCase().contains(_searchQuery.toLowerCase());
      final categoryMatches =
          p.category.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCategory = _selectedCategoryFilter == 'All' ||
          p.category.toLowerCase() == _selectedCategoryFilter.toLowerCase();
      return (nameMatches || categoryMatches) && matchesCategory;
    }).toList();

    if (_sortBy == 'name_desc') {
      filteredProducts
          .sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
    } else if (_sortBy == 'name_asc') {
      filteredProducts
          .sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else {
      filteredProducts.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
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
                          _buildLeftCategorySidebar(constraints.maxHeight),
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: _loadMyProducts,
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
        ),
      ),
    );
  }
}
