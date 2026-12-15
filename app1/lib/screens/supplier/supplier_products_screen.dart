import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/searchable_picker.dart';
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
      final cat = (p['categoryname'] ?? '').toString().trim();
      if (cat.isNotEmpty) set.add(cat);
    }
    final list = set.toList()..sort();
    return ['All', ...list];
  }

  List<Map<String, dynamic>> get _filteredProducts {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = _products.where((p) {
      final cat = (p['categoryname'] ?? '').toString().trim();
      if (_selectedCategory != 'All' &&
          cat.toLowerCase() != _selectedCategory.toLowerCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (p['productname'] ?? '').toString().toLowerCase();
      final unit = (p['unitname'] ?? '').toString().toLowerCase();
      return name.contains(q) ||
          cat.toLowerCase().contains(q) ||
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
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SupplierProductEditorSheet(existingCatalogEntry: item),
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
                                final cat = (item['categoryname'] ?? '')
                                    .toString();
                                final unit = (item['unitname'] ?? '')
                                    .toString();
                                final meta = [
                                  if (cat.isNotEmpty) cat,
                                  if (unit.isNotEmpty) unit,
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
                                              const SizedBox(height: 3),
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
  List<String> _taxonomyCategories = [];
  bool _isLoading = true;
  bool _isAddingSelected = false;
  String _query = '';
  String _selectedCategory = 'All';
  final Map<int, Map<String, dynamic>> _selectedGlobalProducts = {};

  @override
  void initState() {
    super.initState();
    _fetchGlobal('');
    _fetchCategories();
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
      final list = await SupplierService.searchGlobalProducts(query: q);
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

  Future<void> _fetchCategories() async {
    try {
      final categories = await ApiService.fetchCategoriesMap();
      if (!mounted) return;
      setState(() {
        _taxonomyCategories =
            categories
                .map(
                  (category) =>
                      (category['productcategoryname'] ?? '').toString().trim(),
                )
                .where((category) => category.isNotEmpty)
                .toSet()
                .toList()
              ..sort();
      });
    } catch (_) {}
  }

  List<String> get _availableCategories {
    final set = <String>{..._taxonomyCategories};
    for (final p in _results) {
      final cat = (p['categoryname'] ?? '').toString().trim();
      if (cat.isNotEmpty) set.add(cat);
    }
    final list = set.toList()..sort();
    return ['All', ...list];
  }

  List<Map<String, dynamic>> get _sortedResults {
    return _results.where((item) {
      if (_selectedCategory == 'All') return true;
      final cat = (item['categoryname'] ?? '').toString().trim();
      return cat.toLowerCase() == _selectedCategory.toLowerCase();
    }).toList();
  }

  List<Map<String, dynamic>> get _selectableResults => _sortedResults
      .where(
        (item) =>
            item['already_in_my_catalog'] != true &&
            _globalProductId(item) != null,
      )
      .toList();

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
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SupplierProductEditorSheet(
        existingGlobalProduct: existingGlobalProduct,
        initialNewName: initialName,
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
          categoryId: _optionalInt(item['categoryid']),
          categoryName: (item['categoryname'] ?? '').toString(),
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
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () =>
                            _SupplierProductsScreenState._openCategoryFilterPicker(
                              context: context,
                              categories: _availableCategories
                                  .where((category) => category != 'All')
                                  .toList(),
                              currentCategory: _selectedCategory,
                              onSelected: (category) =>
                                  setState(() => _selectedCategory = category),
                            ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedCategory != 'All'
                                ? CompanyGlassTokens.blue
                                : CompanyGlassTokens.softBlue,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.filter_alt_outlined,
                                size: 16,
                                color: _selectedCategory != 'All'
                                    ? Colors.white
                                    : CompanyGlassTokens.blue,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _selectedCategory == 'All'
                                    ? 'Filter'
                                    : _selectedCategory,
                                style: CompanyGlassTokens.textStyle(
                                  size: 12.5,
                                  weight: FontWeight.w700,
                                  color: _selectedCategory != 'All'
                                      ? Colors.white
                                      : CompanyGlassTokens.blue,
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
              const SizedBox(height: 10),
              if (_availableCategories.length > 1) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      for (final cat in _availableCategories) ...[
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedCategory = cat);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6.5,
                            ),
                            decoration: BoxDecoration(
                              color: _selectedCategory == cat
                                  ? CompanyGlassTokens.blue
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: _selectedCategory == cat
                                    ? CompanyGlassTokens.blue
                                    : const Color(0xFFE5EAF4),
                              ),
                            ),
                            child: Text(
                              cat,
                              style: CompanyGlassTokens.textStyle(
                                size: 12,
                                weight: FontWeight.w700,
                                color: _selectedCategory == cat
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
                          final cat = (item['categoryname'] ?? '').toString();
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
                            onTap: inCatalog || _isAddingSelected
                                ? null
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
                                            errorBuilder: (_, __, ___) => Icon(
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
                                else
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

/// Editor sheet for customizing an existing global pool product (saved strictly as
/// supplier-only overrides in `supplier_product`) or creating a new global product.
class _SupplierProductEditorSheet extends StatefulWidget {
  final Map<String, dynamic>? existingGlobalProduct;
  final Map<String, dynamic>? existingCatalogEntry;
  final String? initialNewName;

  const _SupplierProductEditorSheet({
    this.existingGlobalProduct,
    this.existingCatalogEntry,
    this.initialNewName,
  });

  @override
  State<_SupplierProductEditorSheet> createState() =>
      _SupplierProductEditorSheetState();
}

class _SupplierProductEditorSheetState
    extends State<_SupplierProductEditorSheet> {
  final TextEditingController _nameController = TextEditingController();
  List<Map<String, dynamic>> _categoriesMap = [];
  List<Map<String, dynamic>> _unitsMap = [];
  String? _selectedCategory;
  int? _selectedCategoryId;
  String? _selectedUnit;
  int? _selectedUnitId;
  bool _loadingTaxonomies = true;
  bool _saving = false;

  final List<XFile> _newPhotos = [];
  List<String> _existingPhotoUrls = [];

  bool get _isEditingExistingCatalog => widget.existingCatalogEntry != null;
  bool get _isAdoptingGlobal => widget.existingGlobalProduct != null;

  @override
  void initState() {
    super.initState();
    final src = widget.existingCatalogEntry ?? widget.existingGlobalProduct;
    if (src != null) {
      _nameController.text =
          (src['productname'] ?? src['global_product_name'] ?? '').toString();
      _selectedCategory = (src['categoryname'] ?? '').toString().trim();
      if (_selectedCategory!.isEmpty) _selectedCategory = null;
      _selectedCategoryId = (src['categoryid'] as num?)?.toInt();
      _selectedUnit = (src['unitname'] ?? '').toString().trim();
      if (_selectedUnit!.isEmpty) _selectedUnit = null;
      _selectedUnitId = (src['unitid'] as num?)?.toInt();
      final photos = src['productphotourl'];
      if (photos is List) {
        _existingPhotoUrls = photos
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    } else if (widget.initialNewName != null) {
      _nameController.text = widget.initialNewName!;
    }
    _loadTaxonomies();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadTaxonomies() async {
    try {
      final cats = await ApiService.fetchCategoriesMap();
      final units = await ApiService.fetchUnitsMap();
      if (!mounted) return;
      setState(() {
        _categoriesMap = cats;
        _unitsMap = units;
        _loadingTaxonomies = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingTaxonomies = false);
    }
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
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      CustomSnackBar.show(
        context: context,
        message: 'Please enter a product name.',
        isError: true,
      );
      return;
    }
    if (_selectedCategory == null || _selectedCategory!.isEmpty) {
      CustomSnackBar.show(
        context: context,
        message: 'Please select a category.',
        isError: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      if (_isEditingExistingCatalog) {
        final spId =
            ((widget.existingCatalogEntry!['supplier_product_id'] ??
                        widget.existingCatalogEntry!['id'])
                    as num)
                .toInt();
        await SupplierService.updateSupplierMyProduct(
          spId: spId,
          name: name,
          categoryId: _selectedCategoryId,
          categoryName: _selectedCategory,
          unitId: _selectedUnitId,
          unitName: _selectedUnit,
          photos: _newPhotos,
          retainedImages: _existingPhotoUrls,
        );
      } else {
        final existingPid =
            ((widget.existingGlobalProduct?['global_product_id'] ??
                        widget.existingGlobalProduct?['productid'])
                    as num?)
                ?.toInt();
        await SupplierService.addSupplierMyProduct(
          existingProductId: existingPid,
          name: name,
          categoryId: _selectedCategoryId,
          categoryName: _selectedCategory,
          unitId: _selectedUnitId,
          unitName: _selectedUnit,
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

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;
    final categoryNames = _categoriesMap
        .map((e) => (e['productcategoryname'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();
    final unitNames = _unitsMap
        .map((e) => (e['productunitname'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();

    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD5DCE8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _isEditingExistingCatalog
                  ? 'Edit Catalog Item'
                  : (_isAdoptingGlobal
                        ? 'Customize & Add Product'
                        : 'Create New Product'),
              style: CompanyGlassTokens.textStyle(
                size: 20,
                weight: FontWeight.w800,
              ),
            ),
            if (_isAdoptingGlobal || _isEditingExistingCatalog) ...[
              const SizedBox(height: 4),
              Text(
                'Any edits here apply only to your supplier catalog without modifying the global pool entry.',
                style: CompanyGlassTokens.textStyle(
                  size: 12.5,
                  color: CompanyGlassTokens.muted,
                ),
              ),
            ],
            const SizedBox(height: 18),

            Text(
              'Product Name',
              style: CompanyGlassTokens.textStyle(
                size: 13,
                weight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFAFBFD),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE4E9F2)),
              ),
              child: TextField(
                controller: _nameController,
                style: CompanyGlassTokens.textStyle(
                  size: 15,
                  weight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Enter product name',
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
            const SizedBox(height: 14),

            if (_loadingTaxonomies)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: CircularProgressIndicator(
                    color: CompanyGlassTokens.blue,
                  ),
                ),
              )
            else ...[
              Text(
                'Category',
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  weight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SearchablePicker(
                title: 'Select Category',
                hintText: 'Choose category',
                selectedValue: _selectedCategory,
                items: categoryNames,
                onChanged: (val) {
                  setState(() {
                    _selectedCategory = val;
                    final match = _categoriesMap.firstWhere(
                      (c) => c['productcategoryname'] == val,
                      orElse: () => {},
                    );
                    _selectedCategoryId = (match['productcategoryid'] as num?)
                        ?.toInt();
                  });
                },
              ),
              const SizedBox(height: 14),

              Text(
                'Unit (Optional)',
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  weight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SearchablePicker(
                title: 'Select Unit',
                hintText: 'Choose unit (e.g. Kg, Pcs)',
                selectedValue: _selectedUnit,
                items: unitNames,
                onChanged: (val) {
                  setState(() {
                    _selectedUnit = val;
                    final match = _unitsMap.firstWhere(
                      (u) => u['productunitname'] == val,
                      orElse: () => {},
                    );
                    _selectedUnitId = (match['productunitid'] as num?)?.toInt();
                  });
                },
              ),
            ],

            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Product Photo (Optional)',
                  style: CompanyGlassTokens.textStyle(
                    size: 13,
                    weight: FontWeight.w700,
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
            if (_existingPhotoUrls.isNotEmpty || _newPhotos.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < _existingPhotoUrls.length; i++)
                    Stack(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAFBFD),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Image.network(
                            _existingPhotoUrls[i],
                            fit: BoxFit.contain,
                          ),
                        ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _existingPhotoUrls.removeAt(i)),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  for (int i = 0; i < _newPhotos.length; i++)
                    Stack(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAFBFD),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: kIsWeb
                              ? Image.network(
                                  _newPhotos[i].path,
                                  fit: BoxFit.contain,
                                )
                              : Image.file(
                                  File(_newPhotos[i].path),
                                  fit: BoxFit.contain,
                                ),
                        ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: GestureDetector(
                            onTap: () => setState(() => _newPhotos.removeAt(i)),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],

            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CompanyGlassTokens.blue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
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
          ],
        ),
      ),
    );
  }
}
