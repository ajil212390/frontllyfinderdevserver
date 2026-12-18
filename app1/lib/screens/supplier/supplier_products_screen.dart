import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';

/// Liquid Glass screen where a logged-in Supplier views and manages their catalog,
/// adopting existing products from the global pool (with supplier-only edits) or
/// adding brand-new products without duplicate global entries.
class SupplierProductsScreen extends StatefulWidget {
  final int supplierUserId;
  final String supplierName;
  final bool showBackButton;
  final VoidCallback? onProductsChanged;

  const SupplierProductsScreen({
    super.key,
    required this.supplierUserId,
    required this.supplierName,
    this.showBackButton = true,
    this.onProductsChanged,
  });

  @override
  State<SupplierProductsScreen> createState() => _SupplierProductsScreenState();
}

class _SupplierProductsScreenState extends State<SupplierProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final list = await SupplierService.fetchSupplierMyProducts();
      if (!mounted) return;
      setState(() {
        _products = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<String> get _categories {
    final set = <String>{};
    for (final p in _products) {
      final mainCat = (p['maincategoryname'] ?? '').toString().trim();
      final subCat = (p['subcategoryname'] ?? p['categoryname'] ?? '')
          .toString()
          .trim();
      if (mainCat.isNotEmpty) {
        set.add(mainCat);
      } else if (subCat.isNotEmpty) {
        set.add(subCat);
      }
    }
    final list = set.toList()..sort();
    return ['All', ...list];
  }

  List<Map<String, dynamic>> get _filteredProducts {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = _products.where((p) {
      final mainCat = (p['maincategoryname'] ?? '').toString().trim();
      final subCat = (p['subcategoryname'] ?? p['categoryname'] ?? '')
          .toString()
          .trim();
      if (_selectedCategory != 'All' &&
          mainCat.toLowerCase() != _selectedCategory.toLowerCase() &&
          subCat.toLowerCase() != _selectedCategory.toLowerCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (p['productname'] ?? '').toString().toLowerCase();
      final unit = (p['unitname'] ?? '').toString().toLowerCase();
      return name.contains(q) ||
          mainCat.toLowerCase().contains(q) ||
          subCat.toLowerCase().contains(q) ||
          unit.contains(q);
    }).toList();

    return filtered;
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

  Future<void> _openAddProductFlow() async {
    HapticFeedback.mediumImpact();
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const _SupplierAddFromGlobalPoolScreen(),
      ),
    );
    if (added == true) {
      await _loadProducts();
      widget.onProductsChanged?.call();
    }
  }

  Future<void> _openEditProduct(Map<String, dynamic> item) async {
    HapticFeedback.selectionClick();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _SupplierAddProductPage(existingCatalogEntry: item),
      ),
    );
    if (saved == true) {
      await _loadProducts();
      widget.onProductsChanged?.call();
    }
  }

  Future<void> _confirmRemoveProduct(Map<String, dynamic> item) async {
    final spId = (item['id'] as num?)?.toInt();
    if (spId == null) return;
    final name = (item['productname'] ?? 'this product').toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Remove Product',
          style: CompanyGlassTokens.textStyle(
            size: 18,
            weight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Remove "$name" from your supplier catalog?',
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
              'Remove',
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

    if (confirmed != true) return;
    try {
      await SupplierService.deleteSupplierMyProduct(spId);
      if (!mounted) return;
      CustomSnackBar.show(
        context: context,
        message: 'Removed "$name" from your catalog.',
        isError: false,
      );
      await _loadProducts();
      widget.onProductsChanged?.call();
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not remove product: $e',
          isError: true,
        );
      }
    }
  }

  static Future<void> _openCategoryFilterPicker({
    required BuildContext context,
    required List<String> categories,
    required String currentCategory,
    required ValueChanged<String> onSelected,
  }) async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).padding.bottom;
        final options = <String>{'All', ...categories}.toList();
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.72,
          ),
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 16),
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
                'Filter by Category',
                style: CompanyGlassTokens.textStyle(
                  size: 18,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final category in options)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        leading: Icon(
                          category == 'All'
                              ? Icons.grid_view_rounded
                              : Icons.category_outlined,
                          color: currentCategory == category
                              ? CompanyGlassTokens.blue
                              : CompanyGlassTokens.muted,
                        ),
                        title: Text(
                          category == 'All' ? 'All Categories' : category,
                          style: CompanyGlassTokens.textStyle(
                            size: 15,
                            weight: currentCategory == category
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: currentCategory == category
                                ? CompanyGlassTokens.blue
                                : CompanyGlassTokens.ink,
                          ),
                        ),
                        trailing: currentCategory == category
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: CompanyGlassTokens.blue,
                              )
                            : null,
                        onTap: () {
                          onSelected(category);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showCategoryFilterSheet() {
    _openCategoryFilterPicker(
      context: context,
      categories: _categories.where((cat) => cat != 'All').toList(),
      currentCategory: _selectedCategory,
      onSelected: (category) => setState(() => _selectedCategory = category),
    );
  }

  Widget _buildProductThumbnail(Map<String, dynamic> item) {
    final photos = item['productphotourl'];
    String firstUrl = '';
    if (photos is List && photos.isNotEmpty) {
      firstUrl = _resolveMediaUrl(photos.first.toString());
    } else if (photos is String && photos.isNotEmpty) {
      firstUrl = _resolveMediaUrl(photos);
    }

    final cat = (item['categoryname'] ?? '').toString();
    final name = (item['productname'] ?? '').toString();
    final fallback = Center(
      child: Icon(
        Product.getCategoryIcon(cat.isNotEmpty ? cat : name),
        size: 24,
        color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
      ),
    );

    return Container(
      width: 58,
      height: 58,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: firstUrl.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.all(4),
              child: Image.network(
                firstUrl,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
            )
          : fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final visible = _filteredProducts;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: RefreshIndicator(
              onRefresh: _loadProducts,
              color: CompanyGlassTokens.blue,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        topInset + 14,
                        16,
                        widget.showBackButton ? 36 : 115,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top Header
                          Row(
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
                                      'My Products',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 27,
                                        weight: FontWeight.w800,
                                        letterSpacing: -0.6,
                                      ),
                                    ),
                                    Text(
                                      '${_products.length} item${_products.length == 1 ? '' : 's'} in your catalog',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 12.5,
                                        color: CompanyGlassTokens.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: _openAddProductFlow,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CompanyGlassTokens.blue,
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.add_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Add Product',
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
                          const SizedBox(height: 16),

                          // Search & Filter Bar
                          Container(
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
                                    onChanged: (v) =>
                                        setState(() => _searchQuery = v),
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14.5,
                                      weight: FontWeight.w600,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Search your products...',
                                      hintStyle: CompanyGlassTokens.textStyle(
                                        size: 14,
                                        color: const Color(0xFF8C94A6),
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (_searchQuery.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  ),
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: GestureDetector(
                                    onTap: _showCategoryFilterSheet,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CompanyGlassTokens.softBlue,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.filter_alt_outlined,
                                            size: 16,
                                            color: CompanyGlassTokens.blue,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Filter',
                                            style: CompanyGlassTokens.textStyle(
                                              size: 12.5,
                                              weight: FontWeight.w700,
                                              color: CompanyGlassTokens.blue,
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
                          const SizedBox(height: 12),

                          if (_categories.length > 1) ...[
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Row(
                                children: [
                                  for (final cat in _categories) ...[
                                    GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _selectedCategory = cat);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _selectedCategory == cat
                                              ? CompanyGlassTokens.blue
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: _selectedCategory == cat
                                                ? CompanyGlassTokens.blue
                                                : const Color(0xFFE5EAF4),
                                          ),
                                        ),
                                        child: Text(
                                          cat,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 12.5,
                                            weight: FontWeight.w700,
                                            color: _selectedCategory == cat
                                                ? Colors.white
                                                : CompanyGlassTokens.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],

                          const SizedBox(height: 4),

                          if (_isLoading)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 64),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: CompanyGlassTokens.blue,
                                ),
                              ),
                            )
                          else if (_error != null)
                            GlassCard(
                              borderRadius: 24,
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                children: [
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: _loadProducts,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: CompanyGlassTokens.blue,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            )
                          else if (visible.isEmpty)
                            GlassCard(
                              borderRadius: 28,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 40,
                              ),
                              child: Column(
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
                                    _products.isEmpty
                                        ? 'No products in your catalog'
                                        : 'No matching products',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 18,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _products.isEmpty
                                        ? 'Search existing products from the global pool or create new ones for companies to import.'
                                        : 'Try a different search keyword.',
                                    textAlign: TextAlign.center,
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13.5,
                                      color: CompanyGlassTokens.muted,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  GestureDetector(
                                    onTap: _openAddProductFlow,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CompanyGlassTokens.blue,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        'Add Product',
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
                            )
                          else
                            ListView.separated(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: visible.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = visible[index];
                                final name = (item['productname'] ?? '')
                                    .toString();
                                final mainCat =
                                    (item['maincategoryname'] ?? '')
                                        .toString()
                                        .trim();
                                final subCat =
                                    (item['subcategoryname'] ??
                                            item['categoryname'] ??
                                            '')
                                        .toString()
                                        .trim();
                                final catLabel =
                                    (mainCat.isNotEmpty &&
                                        subCat.isNotEmpty &&
                                        mainCat.toLowerCase() !=
                                            subCat.toLowerCase())
                                    ? '$mainCat › $subCat'
                                    : (subCat.isNotEmpty ? subCat : mainCat);
                                final unit = (item['unitname'] ?? '')
                                    .toString()
                                    .trim();
                                final companyName =
                                    (item['company_name'] ?? '').toString().trim();
                                final meta = [
                                  if (catLabel.isNotEmpty) catLabel,
                                  if (unit.isNotEmpty) unit,
                                  if (companyName.isNotEmpty) companyName,
                                ].join(' · ');

                                return GlassCard(
                                  borderRadius: 22,
                                  padding: const EdgeInsets.all(14),
                                  onTap: () => _openEditProduct(item),
                                  child: Row(
                                    children: [
                                      _buildProductThumbnail(item),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  CompanyGlassTokens.textStyle(
                                                    size: 15,
                                                    weight: FontWeight.w700,
                                                  ),
                                            ),
                                            if (meta.isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                meta,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    CompanyGlassTokens.textStyle(
                                                      size: 12.5,
                                                      color: CompanyGlassTokens
                                                          .muted,
                                                    ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        onPressed: () => _openEditProduct(item),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                        tooltip: 'Edit',
                                      ),
                                      IconButton(
                                        onPressed: () =>
                                            _confirmRemoveProduct(item),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 20,
                                          color: CompanyGlassTokens.red,
                                        ),
                                        tooltip: 'Remove',
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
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
}

/// Full-screen flow for finding global products or creating a new catalog item.
class _SupplierAddFromGlobalPoolScreen extends StatefulWidget {
  const _SupplierAddFromGlobalPoolScreen();

  @override
  State<_SupplierAddFromGlobalPoolScreen> createState() =>
      _SupplierAddFromGlobalPoolScreenState();
}

class _SupplierAddFromGlobalPoolScreenState
    extends State<_SupplierAddFromGlobalPoolScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  List<Map<String, dynamic>> _mainCategories = [];
  bool _isLoading = true;
  bool _isAddingSelected = false;
  String _query = '';
  int? _selectedMainCategoryId;
  String _selectedMainCategoryName = 'All';
  int? _selectedSubCategoryId;
  String _selectedSubCategoryName = 'All';
  String _catalogFilter = 'all'; // 'all', 'available', 'in_catalog'
  final Map<int, Map<String, dynamic>> _selectedGlobalProducts = {};

  @override
  void initState() {
    super.initState();
    _fetchGlobal('');
    _fetchTaxonomies();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchGlobal(String q) async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final list = await SupplierService.searchGlobalProducts(
        query: q,
        mainCategoryId: _selectedMainCategoryId,
        subCategoryId: _selectedSubCategoryId,
      );
      if (mounted) {
        setState(() {
          _results = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchTaxonomies() async {
    try {
      final mainCategories = await ApiService.fetchMainCategories();
      if (!mounted) return;
      setState(() {
        _mainCategories = mainCategories;
      });
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _subcategoriesForSelectedMain {
    if (_selectedMainCategoryId == null) return [];
    final match = _mainCategories.firstWhere(
      (m) => _optionalInt(m['maincategoryid'] ?? m['id']) == _selectedMainCategoryId,
      orElse: () => {},
    );
    final rawSubs = match['subcategories'];
    if (rawSubs is List) {
      return List<Map<String, dynamic>>.from(
        rawSubs.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
      );
    }
    return [];
  }

  List<Map<String, dynamic>> get _sortedResults {
    return _results.where((item) {
      final inCatalog = item['already_in_my_catalog'] == true;
      if (_catalogFilter == 'available' && inCatalog) return false;
      if (_catalogFilter == 'in_catalog' && !inCatalog) return false;
      if (_selectedMainCategoryName != 'All') {
        final itemMain = (item['maincategoryname'] ?? '').toString().trim();
        final itemMainId = _optionalInt(item['maincategoryid']);
        final matchesId =
            _selectedMainCategoryId != null && itemMainId == _selectedMainCategoryId;
        final matchesName =
            itemMain.toLowerCase() == _selectedMainCategoryName.toLowerCase();
        if (!matchesId && !matchesName) return false;
      }
      if (_selectedSubCategoryName != 'All') {
        final itemSub =
            (item['subcategoryname'] ?? item['categoryname'] ?? '')
                .toString()
                .trim();
        final itemSubId = _optionalInt(item['subcategoryid'] ?? item['categoryid']);
        final matchesId =
            _selectedSubCategoryId != null && itemSubId == _selectedSubCategoryId;
        final matchesName =
            itemSub.toLowerCase() == _selectedSubCategoryName.toLowerCase();
        if (!matchesId && !matchesName) return false;
      }
      return true;
    }).toList();
  }

  List<Map<String, dynamic>> get _selectableResults => _sortedResults
      .where(
        (item) =>
            item['already_in_my_catalog'] != true &&
            _globalProductId(item) != null,
      )
      .toList();

  void _selectMainCategory({int? id, required String name}) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMainCategoryId = id;
      _selectedMainCategoryName = name;
      _selectedSubCategoryId = null;
      _selectedSubCategoryName = 'All';
    });
    _fetchGlobal(_query.trim());
  }

  void _selectSubCategory({int? id, required String name}) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedSubCategoryId = id;
      _selectedSubCategoryName = name;
    });
    _fetchGlobal(_query.trim());
  }

  void _onSearchChanged(String val) {
    setState(() => _query = val);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 240), () {
      _fetchGlobal(val.trim());
    });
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

  Future<void> _openEditor({
    Map<String, dynamic>? existingGlobalProduct,
    String? initialName,
  }) async {
    HapticFeedback.selectionClick();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _SupplierAddProductPage(
          existingGlobalProduct: existingGlobalProduct,
          initialNewName: initialName,
          initialMainCategoryId: _selectedMainCategoryId,
          initialMainCategoryName: _selectedMainCategoryName == 'All'
              ? null
              : _selectedMainCategoryName,
          initialSubCategoryId: _selectedSubCategoryId,
          initialSubCategoryName: _selectedSubCategoryName == 'All'
              ? null
              : _selectedSubCategoryName,
        ),
      ),
    );
    if (saved == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  int? _globalProductId(Map<String, dynamic> item) {
    final rawId = item['global_product_id'] ?? item['productid'];
    return rawId is num ? rawId.toInt() : int.tryParse(rawId?.toString() ?? '');
  }

  int? _optionalInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  void _toggleGlobalProduct(Map<String, dynamic> item) {
    final productId = _globalProductId(item);
    if (productId == null || item['already_in_my_catalog'] == true) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedGlobalProducts.containsKey(productId)) {
        _selectedGlobalProducts.remove(productId);
      } else {
        _selectedGlobalProducts[productId] = item;
      }
    });
  }

  void _toggleAllVisibleProducts() {
    if (_isAddingSelected || _isLoading) return;
    final visibleProducts = _selectableResults;
    if (visibleProducts.isEmpty) return;

    HapticFeedback.selectionClick();
    final allSelected = visibleProducts.every((item) {
      final id = _globalProductId(item);
      return id != null && _selectedGlobalProducts.containsKey(id);
    });

    setState(() {
      for (final item in visibleProducts) {
        final id = _globalProductId(item);
        if (id == null) continue;
        if (allSelected) {
          _selectedGlobalProducts.remove(id);
        } else {
          _selectedGlobalProducts[id] = item;
        }
      }
    });
  }

  Future<void> _addSelectedProducts() async {
    if (_isAddingSelected || _selectedGlobalProducts.isEmpty) return;

    final selectedItems = _selectedGlobalProducts.values
        .where((item) => item['already_in_my_catalog'] != true)
        .toList();
    if (selectedItems.isEmpty) return;

    setState(() => _isAddingSelected = true);
    var addedCount = 0;
    final failures = <String>[];
    final addedIds = <int>{};
    for (final item in selectedItems) {
      final id = _globalProductId(item);
      final name = (item['global_product_name'] ?? item['productname'] ?? '')
          .toString();
      if (id == null) continue;

      try {
        await SupplierService.addSupplierMyProduct(
          existingProductId: id,
          name: name,
          mainCategoryId: _optionalInt(item['maincategoryid']),
          mainCategoryName: (item['maincategoryname'] ?? '').toString(),
          subCategoryId: _optionalInt(
            item['subcategoryid'] ?? item['categoryid'],
          ),
          subCategoryName: (item['subcategoryname'] ?? item['categoryname'] ?? '')
              .toString(),
          unitId: _optionalInt(item['unitid']),
          unitName: (item['unitname'] ?? '').toString(),
        );
        addedCount++;
        addedIds.add(id);
      } catch (e) {
        failures.add('$name: ${e.toString().replaceAll('Exception: ', '')}');
      }
    }

    if (!mounted) return;
    setState(() {
      _isAddingSelected = false;
      for (final id in addedIds) {
        _selectedGlobalProducts.remove(id);
      }
      for (final item in _results) {
        if (addedIds.contains(_globalProductId(item))) {
          item['already_in_my_catalog'] = true;
        }
      }
    });

    if (failures.isEmpty) {
      CustomSnackBar.show(
        context: context,
        message:
            'Added $addedCount product${addedCount == 1 ? '' : 's'} to your catalog.',
        isError: false,
      );
      Navigator.pop(context, true);
      return;
    }

    CustomSnackBar.show(
      context: context,
      message: addedCount == 0
          ? 'Could not add selected products. ${failures.first}'
          : 'Added $addedCount product${addedCount == 1 ? '' : 's'}; ${failures.length} failed. ${failures.first}',
      isError: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final selectableProducts = _selectableResults;
    final allVisibleSelected =
        selectableProducts.isNotEmpty &&
        selectableProducts.every((item) {
          final id = _globalProductId(item);
          return id != null && _selectedGlobalProducts.containsKey(id);
        });
    final someVisibleSelected = selectableProducts.any((item) {
      final id = _globalProductId(item);
      return id != null && _selectedGlobalProducts.containsKey(id);
    });
    return Scaffold(
      backgroundColor: CompanyGlassTokens.canvasBg,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const GlassBackButton(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add Product',
                          style: CompanyGlassTokens.textStyle(
                            size: 27,
                            weight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Search Box
              Container(
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(
                    color: const Color(0xFFE4E9F2),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    const Icon(
                      Icons.search_rounded,
                      color: CompanyGlassTokens.muted,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        style: CompanyGlassTokens.textStyle(
                          size: 14.5,
                          weight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search similar product name...',
                          hintStyle: CompanyGlassTokens.textStyle(
                            size: 14,
                            color: const Color(0xFF8C94A6),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: CompanyGlassTokens.muted,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      ),
                    if (_selectedMainCategoryName != 'All' ||
                        _selectedSubCategoryName != 'All' ||
                        _catalogFilter != 'all')
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            _catalogFilter = 'all';
                            _selectMainCategory(id: null, name: 'All');
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: CompanyGlassTokens.softBlue,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              'Reset',
                              style: CompanyGlassTokens.textStyle(
                                size: 12.5,
                                weight: FontWeight.w700,
                                color: CompanyGlassTokens.blue,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_mainCategories.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _selectMainCategory(id: null, name: 'All'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedMainCategoryName == 'All'
                                ? CompanyGlassTokens.blue
                                : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: _selectedMainCategoryName == 'All'
                                  ? CompanyGlassTokens.blue
                                  : const Color(0xFFE5EAF4),
                            ),
                          ),
                          child: Text(
                            'All',
                            style: CompanyGlassTokens.textStyle(
                              size: 12,
                              weight: FontWeight.w700,
                              color: _selectedMainCategoryName == 'All'
                                  ? Colors.white
                                  : CompanyGlassTokens.ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      for (final main in _mainCategories) ...[
                        Builder(
                          builder: (_) {
                            final mainId = _optionalInt(
                              main['maincategoryid'] ?? main['id'],
                            );
                            final mainName =
                                (main['maincategoryname'] ??
                                        main['name'] ??
                                        '')
                                    .toString()
                                    .trim();
                            final isSelected =
                                _selectedMainCategoryId != null &&
                                _selectedMainCategoryId == mainId;
                            return GestureDetector(
                              onTap: () => _selectMainCategory(
                                id: mainId,
                                name: mainName,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? CompanyGlassTokens.blue
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isSelected
                                        ? CompanyGlassTokens.blue
                                        : const Color(0xFFE5EAF4),
                                  ),
                                ),
                                child: Text(
                                  mainName,
                                  style: CompanyGlassTokens.textStyle(
                                    size: 12,
                                    weight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : CompanyGlassTokens.ink,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 7),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (_selectedMainCategoryId != null &&
                  _subcategoriesForSelectedMain.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _selectSubCategory(id: null, name: 'All'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedSubCategoryName == 'All'
                                ? CompanyGlassTokens.softBlue
                                : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _selectedSubCategoryName == 'All'
                                  ? CompanyGlassTokens.blue
                                  : const Color(0xFFE5EAF4),
                            ),
                          ),
                          child: Text(
                            'All $_selectedMainCategoryName',
                            style: CompanyGlassTokens.textStyle(
                              size: 11.5,
                              weight: FontWeight.w700,
                              color: _selectedSubCategoryName == 'All'
                                  ? CompanyGlassTokens.blue
                                  : CompanyGlassTokens.muted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      for (final sub in _subcategoriesForSelectedMain) ...[
                        Builder(
                          builder: (_) {
                            final subId = _optionalInt(
                              sub['subcategoryid'] ?? sub['id'],
                            );
                            final subName =
                                (sub['subcategoryname'] ?? sub['name'] ?? '')
                                    .toString()
                                    .trim();
                            final isSelected =
                                _selectedSubCategoryId != null &&
                                _selectedSubCategoryId == subId;
                            return GestureDetector(
                              onTap: () => _selectSubCategory(
                                id: subId,
                                name: subName,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? CompanyGlassTokens.softBlue
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? CompanyGlassTokens.blue
                                        : const Color(0xFFE5EAF4),
                                  ),
                                ),
                                child: Text(
                                  subName,
                                  style: CompanyGlassTokens.textStyle(
                                    size: 11.5,
                                    weight: FontWeight.w700,
                                    color: isSelected
                                        ? CompanyGlassTokens.blue
                                        : CompanyGlassTokens.ink,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 7),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Create New Product Action Card
              GlassCard(
                borderRadius: 20,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onTap: () => _openEditor(
                  initialName: _query.trim().isNotEmpty ? _query.trim() : null,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: CompanyGlassTokens.softBlue,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: CompanyGlassTokens.blue,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _query.trim().isNotEmpty
                                ? 'Create "${_query.trim()}" as new product'
                                : 'Create a new product',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CompanyGlassTokens.textStyle(
                              size: 14,
                              weight: FontWeight.w700,
                              color: CompanyGlassTokens.blue,
                            ),
                          ),
                          Text(
                            'Adds to the global pool & links under your catalog',
                            style: CompanyGlassTokens.textStyle(
                              size: 11.5,
                              color: CompanyGlassTokens.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: CompanyGlassTokens.blue,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Catalog status filter chips ('All Products' / 'Available' / 'In Catalog')
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    for (final entry in const [
                      ('all', 'All Products'),
                      ('available', 'Available'),
                      ('in_catalog', 'In Catalog'),
                    ]) ...[
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _catalogFilter = entry.$1);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _catalogFilter == entry.$1
                                ? CompanyGlassTokens.ink
                                : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _catalogFilter == entry.$1
                                  ? CompanyGlassTokens.ink
                                  : const Color(0xFFE5EAF4),
                            ),
                          ),
                          child: Text(
                            entry.$2,
                            style: CompanyGlassTokens.textStyle(
                              size: 11.5,
                              weight: FontWeight.w700,
                              color: _catalogFilter == entry.$1
                                  ? Colors.white
                                  : CompanyGlassTokens.ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      'SIMILAR PRODUCTS IN GLOBAL POOL',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompanyGlassTokens.textStyle(
                        size: 11,
                        weight: FontWeight.w800,
                        color: CompanyGlassTokens.muted,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Checkbox(
                    value: allVisibleSelected
                        ? true
                        : (someVisibleSelected ? null : false),
                    tristate: true,
                    activeColor: CompanyGlassTokens.blue,
                    onChanged:
                        selectableProducts.isEmpty ||
                            _isLoading ||
                            _isAddingSelected
                        ? null
                        : (_) => _toggleAllVisibleProducts(),
                  ),
                  Text(
                    'Select all',
                    style: CompanyGlassTokens.textStyle(
                      size: 12,
                      weight: FontWeight.w700,
                      color: CompanyGlassTokens.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: CompanyGlassTokens.blue,
                        ),
                      )
                    : _sortedResults.isEmpty
                    ? Center(
                        child: Text(
                          'No matching global products found.\nTap "Create a new product" above.',
                          textAlign: TextAlign.center,
                          style: CompanyGlassTokens.textStyle(
                            size: 13.5,
                            color: CompanyGlassTokens.muted,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _sortedResults.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final item = _sortedResults[idx];
                          final name =
                              (item['global_product_name'] ??
                                      item['productname'] ??
                                      '')
                                  .toString();
                          final mainCat = (item['maincategoryname'] ?? '')
                              .toString()
                              .trim();
                          final subCat =
                              (item['subcategoryname'] ??
                                      item['categoryname'] ??
                                      '')
                                  .toString()
                                  .trim();
                          final cat =
                              (mainCat.isNotEmpty &&
                                  subCat.isNotEmpty &&
                                  mainCat.toLowerCase() != subCat.toLowerCase())
                              ? '$mainCat › $subCat'
                              : (subCat.isNotEmpty ? subCat : mainCat);
                          final unit = (item['unitname'] ?? '').toString();
                          final inCatalog =
                              item['already_in_my_catalog'] == true;
                          final productId = _globalProductId(item);
                          final isSelected =
                              productId != null &&
                              _selectedGlobalProducts.containsKey(productId);
                          final photos = item['productphotourl'];
                          String firstUrl = '';
                          if (photos is List && photos.isNotEmpty) {
                            firstUrl = _resolveMediaUrl(
                              photos.first.toString(),
                            );
                          }
                          final meta = [
                            if (cat.isNotEmpty) cat,
                            if (unit.isNotEmpty) unit,
                          ].join(' · ');

                          return GlassCard(
                            borderRadius: 20,
                            padding: const EdgeInsets.all(12),
                            onTap: _isAddingSelected
                                ? null
                                : inCatalog
                                ? () => CustomSnackBar.show(
                                    context: context,
                                    message:
                                        'Already exists in your product catalogue.',
                                    isError: true,
                                  )
                                : () => _toggleGlobalProduct(item),
                            child: Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: firstUrl.isNotEmpty
                                      ? Padding(
                                          padding: const EdgeInsets.all(3),
                                          child: Image.network(
                                            firstUrl,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, _, _) => Icon(
                                              Product.getCategoryIcon(
                                                cat.isNotEmpty ? cat : name,
                                              ),
                                              size: 20,
                                              color: CompanyGlassTokens.blue,
                                            ),
                                          ),
                                        )
                                      : Icon(
                                          Product.getCategoryIcon(
                                            cat.isNotEmpty ? cat : name,
                                          ),
                                          size: 20,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CompanyGlassTokens.textStyle(
                                          size: 14.5,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      if (meta.isNotEmpty)
                                        Text(
                                          meta,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 12,
                                            color: CompanyGlassTokens.muted,
                                          ),
                                        ),
                                      if (inCatalog) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          (item['catalog_status_message'] ?? '')
                                                  .toString()
                                                  .trim()
                                                  .isNotEmpty
                                              ? item['catalog_status_message']
                                                    .toString()
                                                    .trim()
                                              : 'Already exists in your product catalogue',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 11,
                                            weight: FontWeight.w600,
                                            color: CompanyGlassTokens.green,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (inCatalog)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEAF7EF),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      'Added',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 12,
                                        weight: FontWeight.w700,
                                        color: CompanyGlassTokens.green,
                                      ),
                                    ),
                                  )
                                else ...[
                                  IconButton(
                                    onPressed: _isAddingSelected
                                        ? null
                                        : () => _openEditor(
                                              existingGlobalProduct: item,
                                            ),
                                    icon: const Icon(
                                      Icons.drive_file_rename_outline_outlined,
                                      size: 20,
                                      color: CompanyGlassTokens.blue,
                                    ),
                                    tooltip: 'Customize & Add',
                                    constraints: const BoxConstraints(
                                      minWidth: 34,
                                      minHeight: 34,
                                    ),
                                    padding: EdgeInsets.zero,
                                  ),
                                  Checkbox(
                                    value: isSelected,
                                    activeColor: CompanyGlassTokens.blue,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    onChanged:
                                        productId == null || _isAddingSelected
                                        ? null
                                        : (_) => _toggleGlobalProduct(item),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed:
                      _selectedGlobalProducts.isEmpty || _isAddingSelected
                      ? null
                      : _addSelectedProducts,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CompanyGlassTokens.blue,
                    disabledBackgroundColor: CompanyGlassTokens.blue.withValues(
                      alpha: 0.4,
                    ),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: _isAddingSelected
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Add selected (${_selectedGlobalProducts.length})',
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
        ),
      ),
    );
  }
}

/// Full-page Add / Customize / Edit Supplier Product screen aligned with
/// the Main Category -> Subcategory -> Unit taxonomy and CompanyGlassTokens UI.
class _SupplierAddProductPage extends StatefulWidget {
  final Map<String, dynamic>? existingGlobalProduct;
  final Map<String, dynamic>? existingCatalogEntry;
  final String? initialNewName;
  final int? initialMainCategoryId;
  final String? initialMainCategoryName;
  final int? initialSubCategoryId;
  final String? initialSubCategoryName;

  const _SupplierAddProductPage({
    this.existingGlobalProduct,
    this.existingCatalogEntry,
    this.initialNewName,
    this.initialMainCategoryId,
    this.initialMainCategoryName,
    this.initialSubCategoryId,
    this.initialSubCategoryName,
  });

  @override
  State<_SupplierAddProductPage> createState() =>
      _SupplierAddProductPageState();
}

class _SupplierAddProductPageState extends State<_SupplierAddProductPage> {
  static const List<String> _defaultQuickUnits = [
    'Pcs',
    'Kg',
    'Gram',
    'Litre',
    'Packet',
    'Box',
    'Dozen',
  ];

  final TextEditingController _nameController = TextEditingController();

  List<Map<String, dynamic>> _mainCategories = [];
  List<Map<String, dynamic>> _unitsMap = [];

  int? _selectedMainCategoryId;
  String? _selectedMainCategoryName;
  int? _selectedSubCategoryId;
  String? _selectedSubCategoryName;

  String? _selectedUnitName;
  int? _selectedUnitId;

  bool _loadingTaxonomies = true;
  bool _saving = false;

  final List<XFile> _newPhotos = [];
  List<String> _existingPhotoUrls = [];

  bool get _isEditingExistingCatalog => widget.existingCatalogEntry != null;
  bool get _isAdoptingGlobal => widget.existingGlobalProduct != null;
  bool get _isCreatingNew => !_isEditingExistingCatalog && !_isAdoptingGlobal;

  @override
  void initState() {
    super.initState();
    final src = widget.existingCatalogEntry ?? widget.existingGlobalProduct;
    if (src != null) {
      _nameController.text =
          (src['productname'] ?? src['global_product_name'] ?? '').toString();
      _selectedMainCategoryId = _asInt(src['maincategoryid']);
      final rawMain = (src['maincategoryname'] ?? '').toString().trim();
      _selectedMainCategoryName = rawMain.isEmpty ? null : rawMain;

      _selectedSubCategoryId = _asInt(
        src['subcategoryid'] ?? src['categoryid'],
      );
      final rawSub =
          (src['subcategoryname'] ?? src['categoryname'] ?? '').toString().trim();
      _selectedSubCategoryName = rawSub.isEmpty ? null : rawSub;

      _selectedUnitId = _asInt(src['unitid'] ?? src['unit_id']);
      final rawUnit = (src['unitname'] ?? '').toString().trim();
      _selectedUnitName = rawUnit.isEmpty ? null : rawUnit;

      final photos = src['productphotourl'];
      if (photos is List) {
        _existingPhotoUrls = photos
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      _loadingTaxonomies = false;
    } else {
      if (widget.initialNewName != null) {
        _nameController.text = widget.initialNewName!;
      }
      _selectedMainCategoryId = widget.initialMainCategoryId;
      _selectedMainCategoryName = widget.initialMainCategoryName;
      _selectedSubCategoryId = widget.initialSubCategoryId;
      _selectedSubCategoryName = widget.initialSubCategoryName;
      _loadTaxonomies();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  int? _asInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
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

  Future<void> _loadTaxonomies() async {
    try {
      final results = await Future.wait([
        ApiService.fetchMainCategories(),
        ApiService.fetchUnitsMap(),
      ]);
      if (!mounted) return;
      final mains = results[0];
      final units = results[1];
      setState(() {
        _mainCategories = mains;
        _unitsMap = units;
        _loadingTaxonomies = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingTaxonomies = false);
    }
  }

  List<Map<String, dynamic>> get _subcategoriesForSelectedMain {
    if (_selectedMainCategoryId == null) return [];
    final match = _mainCategories.firstWhere(
      (m) => _asInt(m['maincategoryid'] ?? m['id']) == _selectedMainCategoryId,
      orElse: () => {},
    );
    final raw = match['subcategories'];
    if (raw is List) {
      return List<Map<String, dynamic>>.from(
        raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
      );
    }
    return [];
  }

  List<String> get _unitChipLabels {
    final seen = <String>{};
    final labels = <String>[];
    for (final u in _unitsMap) {
      final name =
          (u['unitname'] ?? u['productunitname'] ?? u['name'] ?? '')
              .toString()
              .trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) {
        labels.add(name);
      }
    }
    for (final fallback in _defaultQuickUnits) {
      if (seen.add(fallback.toLowerCase())) {
        labels.add(fallback);
      }
    }
    return labels;
  }

  List<String> get _mainCategoryNames {
    final seen = <String>{};
    final names = <String>[];
    for (final m in _mainCategories) {
      final name =
          (m['maincategoryname'] ?? m['name'] ?? '').toString().trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) {
        names.add(name);
      }
    }
    return names;
  }

  List<String> get _subCategoryNames {
    final seen = <String>{};
    final names = <String>[];
    for (final s in _subcategoriesForSelectedMain) {
      final name =
          (s['subcategoryname'] ?? s['name'] ?? '').toString().trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) {
        names.add(name);
      }
    }
    return names;
  }

  void _onMainCategorySelected(String? name) {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) {
      setState(() {
        _selectedMainCategoryId = null;
        _selectedMainCategoryName = null;
        _selectedSubCategoryId = null;
        _selectedSubCategoryName = null;
      });
      return;
    }
    final match = _mainCategories.firstWhere(
      (m) =>
          (m['maincategoryname'] ?? m['name'] ?? '')
              .toString()
              .trim()
              .toLowerCase() ==
          trimmed.toLowerCase(),
      orElse: () => {},
    );
    final newId = _asInt(match['maincategoryid'] ?? match['id']);
    final resolvedName =
        (match['maincategoryname'] ?? match['name'] ?? trimmed).toString().trim();
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedMainCategoryId != newId) {
        _selectedMainCategoryId = newId;
        _selectedMainCategoryName = resolvedName;
        _selectedSubCategoryId = null;
        _selectedSubCategoryName = null;
      }
    });
  }

  void _onSubCategorySelected(String? name) {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) {
      setState(() {
        _selectedSubCategoryId = null;
        _selectedSubCategoryName = null;
      });
      return;
    }
    final match = _subcategoriesForSelectedMain.firstWhere(
      (s) =>
          (s['subcategoryname'] ?? s['name'] ?? '')
              .toString()
              .trim()
              .toLowerCase() ==
          trimmed.toLowerCase(),
      orElse: () => {},
    );
    final newId = _asInt(match['subcategoryid'] ?? match['id']);
    final resolvedName =
        (match['subcategoryname'] ?? match['name'] ?? trimmed).toString().trim();
    HapticFeedback.selectionClick();
    setState(() {
      _selectedSubCategoryId = newId;
      _selectedSubCategoryName = resolvedName;
    });
  }

  void _onUnitSelected(String? unitLabel) {
    final trimmed = (unitLabel ?? '').trim();
    if (trimmed.isEmpty) {
      setState(() {
        _selectedUnitName = null;
        _selectedUnitId = null;
      });
      return;
    }
    final match = _unitsMap.firstWhere(
      (u) =>
          (u['unitname'] ?? u['productunitname'] ?? u['name'] ?? '')
              .toString()
              .trim()
              .toLowerCase() ==
          trimmed.toLowerCase(),
      orElse: () => {},
    );
    setState(() {
      _selectedUnitName = trimmed;
      _selectedUnitId = _asInt(
        match['unitid'] ?? match['productunitid'] ?? match['id'],
      );
    });
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (picked != null && mounted) {
      setState(() => _newPhotos.add(picked));
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      CustomSnackBar.show(
        context: context,
        message: 'Please enter a product name.',
        isError: true,
      );
      return;
    }

    final effectiveUnitName = (_selectedUnitName ?? '').trim();

    if (_isCreatingNew) {
      if (_selectedMainCategoryId == null &&
          (_selectedMainCategoryName ?? '').isEmpty) {
        CustomSnackBar.show(
          context: context,
          message: 'Please select a main category.',
          isError: true,
        );
        return;
      }
      if (_selectedSubCategoryId == null &&
          (_selectedSubCategoryName ?? '').isEmpty) {
        CustomSnackBar.show(
          context: context,
          message: 'Please select a subcategory.',
          isError: true,
        );
        return;
      }
      if (_selectedUnitId == null && effectiveUnitName.isEmpty) {
        CustomSnackBar.show(
          context: context,
          message: 'Please select or enter a unit.',
          isError: true,
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      if (_isEditingExistingCatalog) {
        final spId = _asInt(
          widget.existingCatalogEntry!['supplier_product_id'] ??
              widget.existingCatalogEntry!['id'],
        );
        if (spId == null) {
          throw Exception('Missing supplier product id');
        }
        await SupplierService.updateSupplierMyProduct(spId: spId, name: name);
      } else {
        final existingPid = _asInt(
          widget.existingGlobalProduct?['global_product_id'] ??
              widget.existingGlobalProduct?['productid'],
        );
        await SupplierService.addSupplierMyProduct(
          existingProductId: existingPid,
          name: name,
          mainCategoryId: _selectedMainCategoryId,
          mainCategoryName: _selectedMainCategoryName,
          subCategoryId: _selectedSubCategoryId,
          subCategoryName: _selectedSubCategoryName,
          unitId: _selectedUnitId,
          unitName: effectiveUnitName,
          photos: _newPhotos,
          retainedImages: _existingPhotoUrls,
        );
      }
      if (!mounted) return;
      CustomSnackBar.show(
        context: context,
        message: _isEditingExistingCatalog
            ? 'Product updated in your catalog!'
            : 'Product added to your catalog!',
        isError: false,
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  Widget _buildSectionHeader(String label, {String? trailing}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: CompanyGlassTokens.textStyle(
              size: 11.5,
              weight: FontWeight.w800,
              color: CompanyGlassTokens.muted,
              letterSpacing: 0.85,
            ),
          ),
        ),
        if (trailing != null && trailing.isNotEmpty)
          Text(
            trailing,
            style: CompanyGlassTokens.textStyle(
              size: 11.5,
              weight: FontWeight.w700,
              color: CompanyGlassTokens.blue,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final topInset = media.padding.top;
    final bottomInset = media.padding.bottom;
    final mainNames = _mainCategoryNames;
    final subNames = _subCategoryNames;
    final unitOptions = _unitChipLabels;

    final title = _isEditingExistingCatalog
        ? 'Edit Product'
        : (_isAdoptingGlobal ? 'Customize Product' : 'Add New Product');
    final subtitle = _isEditingExistingCatalog
        ? 'Update product name in your supplier catalog'
        : (_isAdoptingGlobal
              ? 'Save under your own supplier display name'
              : 'Select main category, subcategory & unit');

    final existingSrc =
        widget.existingCatalogEntry ?? widget.existingGlobalProduct;
    final existingPhotoUrl = _existingPhotoUrls.isNotEmpty
        ? _resolveMediaUrl(_existingPhotoUrls.first)
        : '';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: Column(
              children: [
                // Full-page Header
                Padding(
                  padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 10),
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
                              title,
                              style: CompanyGlassTokens.textStyle(
                                size: 25,
                                weight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: CompanyGlassTokens.textStyle(
                                size: 12.5,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Form Body
                Expanded(
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    children: [
                      if (!_isCreatingNew && existingSrc != null) ...[
                        GlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF6F8FC),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFE4E9F2),
                                  ),
                                ),
                                child: existingPhotoUrl.isNotEmpty
                                    ? Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: Image.network(
                                          existingPhotoUrl,
                                          fit: BoxFit.contain,
                                          errorBuilder: (_, _, _) =>
                                              const Icon(
                                                Icons.inventory_2_outlined,
                                                color: CompanyGlassTokens.blue,
                                              ),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.inventory_2_outlined,
                                        color: CompanyGlassTokens.blue,
                                      ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (existingSrc['global_product_name'] ??
                                              existingSrc['productname'] ??
                                              '')
                                          .toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: CompanyGlassTokens.textStyle(
                                        size: 14.5,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if ((_selectedMainCategoryName ?? '')
                                            .isNotEmpty)
                                          _ReadOnlyTag(
                                            text: _selectedMainCategoryName!,
                                          ),
                                        if ((_selectedSubCategoryName ?? '')
                                            .isNotEmpty)
                                          _ReadOnlyTag(
                                            text: _selectedSubCategoryName!,
                                          ),
                                        if ((_selectedUnitName ?? '')
                                            .isNotEmpty)
                                          _ReadOnlyTag(
                                            text: _selectedUnitName!,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Card 1: Product Name
                      GlassCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionHeader('PRODUCT NAME', trailing: 'Required'),
                            const SizedBox(height: 10),
                            Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFFF6F8FC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFE4E9F2),
                                ),
                              ),
                              child: TextField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                style: CompanyGlassTokens.textStyle(
                                  size: 15,
                                  weight: FontWeight.w600,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'e.g., Fresh Cream Milk 1Ltr',
                                  hintStyle: CompanyGlassTokens.textStyle(
                                    size: 14,
                                    color: const Color(0xFF94A3B8),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            if (!_isCreatingNew) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Display name changes apply only to your supplier catalog.',
                                style: CompanyGlassTokens.textStyle(
                                  size: 12,
                                  color: CompanyGlassTokens.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      if (_isCreatingNew) ...[
                        const SizedBox(height: 12),

                        // Card 2: Main Category & Subcategory (Searchable Dropdowns)
                        GlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(16),
                          child: _loadingTaxonomies
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 20),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: CompanyGlassTokens.blue,
                                    ),
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildSectionHeader(
                                      'MAIN CATEGORY',
                                      trailing: 'Step 1 of 2',
                                    ),
                                    const SizedBox(height: 10),
                                    _SearchableDropdownField(
                                      hintText: 'Search & select main category',
                                      selectedValue: _selectedMainCategoryName,
                                      items: mainNames,
                                      emptyMessage: 'No main categories found',
                                      onSelected: _onMainCategorySelected,
                                    ),
                                    const SizedBox(height: 16),
                                    _buildSectionHeader(
                                      'SUBCATEGORY',
                                      trailing: 'Step 2 of 2',
                                    ),
                                    const SizedBox(height: 10),
                                    _SearchableDropdownField(
                                      hintText: _selectedMainCategoryId == null
                                          ? 'Select a main category first'
                                          : 'Search & select subcategory',
                                      selectedValue: _selectedSubCategoryName,
                                      items: subNames,
                                      enabled: _selectedMainCategoryId != null,
                                      emptyMessage: subNames.isEmpty
                                          ? 'No subcategories under ${_selectedMainCategoryName ?? 'category'}'
                                          : 'No matching subcategory',
                                      onSelected: _onSubCategorySelected,
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 12),

                        // Card 3: Unit (Searchable Dropdown)
                        GlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader('UNIT', trailing: 'Required'),
                              const SizedBox(height: 10),
                              _SearchableDropdownField(
                                hintText: 'Search or enter unit (e.g., Pcs, Kg)',
                                selectedValue: _selectedUnitName,
                                items: unitOptions,
                                allowCustomValue: true,
                                emptyMessage: 'Type a custom unit name',
                                onSelected: _onUnitSelected,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Card 4: Product Photos
                        GlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'PRODUCT PHOTOS',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11.5,
                                      weight: FontWeight.w800,
                                      color: CompanyGlassTokens.muted,
                                      letterSpacing: 0.85,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: _pickPhoto,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CompanyGlassTokens.softBlue,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        '+ Add Photo',
                                        style: CompanyGlassTokens.textStyle(
                                          size: 12,
                                          weight: FontWeight.w700,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_existingPhotoUrls.isEmpty &&
                                  _newPhotos.isEmpty)
                                GestureDetector(
                                  onTap: _pickPhoto,
                                  child: Container(
                                    width: double.infinity,
                                    height: 86,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF6F8FC),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFFE4E9F2),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.add_photo_alternate_outlined,
                                          size: 22,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Tap to select image from gallery',
                                          style: CompanyGlassTokens.textStyle(
                                            size: 13.5,
                                            weight: FontWeight.w600,
                                            color: CompanyGlassTokens.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (
                                      int i = 0;
                                      i < _existingPhotoUrls.length;
                                      i++
                                    )
                                      _PhotoThumbnailTile(
                                        child: Image.network(
                                          _resolveMediaUrl(
                                            _existingPhotoUrls[i],
                                          ),
                                          fit: BoxFit.contain,
                                        ),
                                        onRemove: () => setState(
                                          () => _existingPhotoUrls.removeAt(i),
                                        ),
                                      ),
                                    for (int i = 0; i < _newPhotos.length; i++)
                                      _PhotoThumbnailTile(
                                        child: kIsWeb
                                            ? Image.network(
                                                _newPhotos[i].path,
                                                fit: BoxFit.contain,
                                              )
                                            : Image.file(
                                                File(_newPhotos[i].path),
                                                fit: BoxFit.contain,
                                              ),
                                        onRemove: () => setState(
                                          () => _newPhotos.removeAt(i),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Sticky Bottom Save Bar
                Container(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 14),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Color(0xFFE4E9F2)),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CompanyGlassTokens.blue,
                        disabledBackgroundColor: CompanyGlassTokens.blue
                            .withValues(alpha: 0.45),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _isEditingExistingCatalog
                                  ? 'Save Changes'
                                  : 'Save to My Products',
                              style: CompanyGlassTokens.textStyle(
                                size: 15,
                                weight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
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

class _ReadOnlyTag extends StatelessWidget {
  final String text;
  const _ReadOnlyTag({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: CompanyGlassTokens.softBlue,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: CompanyGlassTokens.textStyle(
          size: 11.5,
          weight: FontWeight.w700,
          color: CompanyGlassTokens.blue,
        ),
      ),
    );
  }
}

class _PhotoThumbnailTile extends StatelessWidget {
  final Widget child;
  final VoidCallback onRemove;

  const _PhotoThumbnailTile({required this.child, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: 76,
          height: 76,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFF6F8FC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E9F2)),
          ),
          child: Padding(padding: const EdgeInsets.all(4), child: child),
        ),
        Positioned(
          right: 4,
          top: 4,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SearchableDropdownField extends StatefulWidget {
  final String hintText;
  final String? selectedValue;
  final List<String> items;
  final bool enabled;
  final bool allowCustomValue;
  final String emptyMessage;
  final ValueChanged<String?> onSelected;

  const _SearchableDropdownField({
    required this.hintText,
    required this.selectedValue,
    required this.items,
    required this.onSelected,
    this.enabled = true,
    this.allowCustomValue = false,
    this.emptyMessage = 'No matching options',
  });

  @override
  State<_SearchableDropdownField> createState() =>
      _SearchableDropdownFieldState();
}

class _SearchableDropdownFieldState extends State<_SearchableDropdownField> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isOpen = false;
  bool _hasTypedQuery = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.selectedValue ?? '';
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _SearchableDropdownField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _isOpen) {
      _isOpen = false;
      _hasTypedQuery = false;
      _focusNode.unfocus();
    }
    if (widget.selectedValue != oldWidget.selectedValue) {
      final target = widget.selectedValue ?? '';
      if (_controller.text.trim() != target.trim()) {
        _controller.text = target;
      }
      if (target.isEmpty) {
        _hasTypedQuery = false;
      }
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus && widget.enabled) {
      setState(() {
        _isOpen = true;
      });
    }
  }

  void _closeDropdown({bool revertIfUnpicked = true}) {
    if (!_isOpen && !_focusNode.hasFocus) return;
    setState(() {
      _isOpen = false;
      _hasTypedQuery = false;
      if (revertIfUnpicked && !widget.allowCustomValue) {
        _controller.text = widget.selectedValue ?? '';
      }
    });
    _focusNode.unfocus();
  }

  void _pickItem(String value) {
    _controller.text = value;
    _controller.selection = TextSelection.collapsed(offset: value.length);
    setState(() {
      _isOpen = false;
      _hasTypedQuery = false;
    });
    _focusNode.unfocus();
    widget.onSelected(value);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F8FC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE4E9F2)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.subdirectory_arrow_right_rounded,
              size: 18,
              color: Color(0xFF94A3B8),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.hintText,
                style: CompanyGlassTokens.textStyle(
                  size: 14,
                  color: const Color(0xFF94A3B8),
                ),
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: Color(0xFFCBD5E1),
            ),
          ],
        ),
      );
    }

    final rawQuery = _controller.text.trim();
    final queryLower = rawQuery.toLowerCase();
    final filtered = _hasTypedQuery && queryLower.isNotEmpty
        ? widget.items
            .where((item) => item.toLowerCase().contains(queryLower))
            .toList()
        : widget.items;
    final hasExactMatch = widget.items.any(
      (item) => item.toLowerCase() == queryLower,
    );
    final showCustomRow =
        widget.allowCustomValue &&
        _hasTypedQuery &&
        rawQuery.isNotEmpty &&
        !hasExactMatch;

    return TapRegion(
      onTapOutside: (_) => _closeDropdown(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF6F8FC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isOpen
                    ? CompanyGlassTokens.blue
                    : const Color(0xFFE4E9F2),
                width: _isOpen ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 13),
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _isOpen
                      ? CompanyGlassTokens.blue
                      : CompanyGlassTokens.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    onTap: () {
                      setState(() {
                        _isOpen = true;
                        _hasTypedQuery = false;
                      });
                    },
                    onChanged: (val) {
                      setState(() {
                        _isOpen = true;
                        _hasTypedQuery = true;
                      });
                      if (widget.allowCustomValue) {
                        final trimmed = val.trim();
                        widget.onSelected(trimmed.isEmpty ? null : trimmed);
                      }
                    },
                    style: CompanyGlassTokens.textStyle(
                      size: 14.5,
                      weight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintStyle: CompanyGlassTokens.textStyle(
                        size: 14,
                        color: const Color(0xFF94A3B8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                if (_controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: CompanyGlassTokens.muted,
                    ),
                    onPressed: () {
                      _controller.clear();
                      setState(() {
                        _hasTypedQuery = false;
                        _isOpen = true;
                      });
                      widget.onSelected(null);
                      _focusNode.requestFocus();
                    },
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                IconButton(
                  icon: Icon(
                    _isOpen
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: _isOpen
                        ? CompanyGlassTokens.blue
                        : CompanyGlassTokens.muted,
                  ),
                  onPressed: () {
                    if (_isOpen) {
                      _closeDropdown();
                    } else {
                      setState(() {
                        _isOpen = true;
                        _hasTypedQuery = false;
                      });
                      _focusNode.requestFocus();
                    }
                  },
                  constraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          if (_isOpen) ...[
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE4E9F2)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: (filtered.isEmpty && !showCustomRow)
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 16,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 17,
                            color: CompanyGlassTokens.muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.emptyMessage,
                              style: CompanyGlassTokens.textStyle(
                                size: 13,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        children: [
                          for (final item in filtered)
                            Builder(
                              builder: (_) {
                                final isSelected =
                                    (widget.selectedValue ?? '')
                                        .trim()
                                        .toLowerCase() ==
                                    item.toLowerCase();
                                return InkWell(
                                  onTap: () => _pickItem(item),
                                  child: Container(
                                    color: isSelected
                                        ? CompanyGlassTokens.softBlue
                                            .withValues(alpha: 0.65)
                                        : Colors.transparent,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item,
                                            style: CompanyGlassTokens.textStyle(
                                              size: 14,
                                              weight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                              color: isSelected
                                                  ? CompanyGlassTokens.blue
                                                  : CompanyGlassTokens.ink,
                                            ),
                                          ),
                                        ),
                                        if (isSelected)
                                          const Icon(
                                            Icons.check_rounded,
                                            size: 18,
                                            color: CompanyGlassTokens.blue,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          if (showCustomRow)
                            InkWell(
                              onTap: () => _pickItem(rawQuery),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: Color(0xFFF1F5F9)),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.add_circle_outline_rounded,
                                      size: 18,
                                      color: CompanyGlassTokens.blue,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Use "$rawQuery"',
                                        style: CompanyGlassTokens.textStyle(
                                          size: 14,
                                          weight: FontWeight.w700,
                                          color: CompanyGlassTokens.blue,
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
            ),
          ],
        ],
      ),
    );
  }
}
