import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';
import 'supplier_profile_screen.dart';

/// Full-screen Liquid Glass product importer opened from the Company <-> Supplier
/// accepted chat. All supplier products start pre-checked; the company can search,
/// sort (by Name or Category — no price), uncheck unwanted items, inspect the
/// supplier's profile, and import selected products into `supplier_product`.
class ImportSupplierProductsScreen extends StatefulWidget {
  final int supplierIdentifier; // supplier_user_id or supplier_id
  final String supplierName;
  final String? supplierLogoUrl;

  const ImportSupplierProductsScreen({
    super.key,
    required this.supplierIdentifier,
    required this.supplierName,
    this.supplierLogoUrl,
  });

  @override
  State<ImportSupplierProductsScreen> createState() =>
      _ImportSupplierProductsScreenState();
}

class _ImportSupplierProductsScreenState
    extends State<ImportSupplierProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  Map<String, dynamic> _supplier = {};
  List<Map<String, dynamic>> _products = [];
  Set<int> _selectedProductIds = {};
  String _searchQuery = '';
  String _sortBy = 'name_asc'; // 'name_asc', 'name_desc', 'category'
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final resp =
          await ApiService.fetchSupplierCatalogForImport(widget.supplierIdentifier);
      if (!mounted) return;
      final suppInfo = resp['supplier'] is Map
          ? Map<String, dynamic>.from(resp['supplier'] as Map)
          : <String, dynamic>{};
      final rawProducts = resp['products'] is List
          ? List<Map<String, dynamic>>.from(
              (resp['products'] as List).whereType<Map>(),
            )
          : <Map<String, dynamic>>[];

      // Pre-check every supplier product by default (Table 2 supplier_product_id)
      final allChecked = rawProducts
          .map((p) =>
              ((p['supplier_product_id'] ?? p['id'] ?? p['productid']) as num?)
                  ?.toInt())
          .whereType<int>()
          .toSet();

      setState(() {
        _supplier = suppInfo;
        _products = rawProducts;
        _selectedProductIds = allChecked;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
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
    final list = _products.where((p) {
      final cat = (p['categoryname'] ?? '').toString().trim();
      if (_selectedCategory != 'All' &&
          cat.toLowerCase() != _selectedCategory.toLowerCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (p['productname'] ?? '').toString().toLowerCase();
      final unit = (p['unitname'] ?? '').toString().toLowerCase();
      return name.contains(q) || cat.toLowerCase().contains(q) || unit.contains(q);
    }).toList();

    switch (_sortBy) {
      case 'name_desc':
        list.sort(
          (a, b) => (b['productname'] ?? '')
              .toString()
              .toLowerCase()
              .compareTo((a['productname'] ?? '').toString().toLowerCase()),
        );
        break;
      case 'category':
        list.sort(
          (a, b) => (a['categoryname'] ?? '')
              .toString()
              .toLowerCase()
              .compareTo((b['categoryname'] ?? '').toString().toLowerCase()),
        );
        break;
      default:
        list.sort(
          (a, b) => (a['productname'] ?? '')
              .toString()
              .toLowerCase()
              .compareTo((b['productname'] ?? '').toString().toLowerCase()),
        );
        break;
    }
    return list;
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

  Future<void> _importSelected() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final resp = await ApiService.importSupplierProducts(
        supplierIdentifier: widget.supplierIdentifier,
        productIds: _selectedProductIds.toList(),
      );
      if (!mounted) return;
      final count = (resp['imported_count'] as num?)?.toInt() ??
          _selectedProductIds.length;
      CustomSnackBar.show(
        context: context,
        message: '$count product${count == 1 ? '' : 's'} imported from ${widget.supplierName}.',
        isError: false,
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  void _showSortSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).padding.bottom;
        final options = [
          ('name_asc', 'Name (A–Z)', Icons.sort_by_alpha_rounded),
          ('name_desc', 'Name (Z–A)', Icons.sort_by_alpha_rounded),
          ('category', 'Category', Icons.category_outlined),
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
                'Sort Products',
                style: CompanyGlassTokens.textStyle(
                  size: 18,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              for (final opt in options)
                ListTile(
                  leading: Icon(
                    opt.$3,
                    color: _sortBy == opt.$1
                        ? CompanyGlassTokens.blue
                        : CompanyGlassTokens.muted,
                  ),
                  title: Text(
                    opt.$2,
                    style: CompanyGlassTokens.textStyle(
                      size: 15,
                      weight: _sortBy == opt.$1
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: _sortBy == opt.$1
                          ? CompanyGlassTokens.blue
                          : CompanyGlassTokens.ink,
                    ),
                  ),
                  trailing: _sortBy == opt.$1
                      ? const Icon(
                          Icons.check_rounded,
                          color: CompanyGlassTokens.blue,
                        )
                      : null,
                  onTap: () {
                    setState(() => _sortBy = opt.$1);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openSupplierProfile() async {
    final name = (_supplier['name'] ?? widget.supplierName).toString();
    final logo = (_supplier['supplierlogourl'] ?? widget.supplierLogoUrl ?? '')
        .toString();
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => SupplierProfileScreen(
          supplierIdentifier: widget.supplierIdentifier,
          initialName: name,
          initialLogoUrl: logo.isNotEmpty ? logo : null,
          initialPhone: (_supplier['phone'] ?? '').toString(),
          initialEmail: (_supplier['email'] ?? '').toString(),
          initialAddress: (_supplier['address'] ?? '').toString(),
          initialGst: (_supplier['gst_number'] ?? '').toString(),
        ),
      ),
    );
    if (result == 'disconnected' && mounted) {
      Navigator.pop(context, true);
    }
  }

  Widget _buildThumb(Map<String, dynamic> p) {
    final photos = p['productphotourl'];
    String url = '';
    if (photos is List && photos.isNotEmpty) {
      url = _resolveMediaUrl(photos.first.toString());
    }
    final cat = (p['categoryname'] ?? '').toString();
    final name = (p['productname'] ?? '').toString();
    final fallback = Icon(
      Product.getCategoryIcon(cat.isNotEmpty ? cat : name),
      size: 22,
      color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
    );
    return Container(
      width: 50,
      height: 50,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: url.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.all(3),
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => fallback,
              ),
            )
          : fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final visible = _filteredProducts;
    final suppName = (_supplier['name'] ?? widget.supplierName).toString();
    final suppLogo =
        (_supplier['supplierlogourl'] ?? widget.supplierLogoUrl ?? '').toString();
    final allSelected =
        _products.isNotEmpty && _selectedProductIds.length == _products.length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Row with Supplier Profile shortcut
                      Row(
                        children: [
                          const GlassBackButton(),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: _openSupplierProfile,
                              behavior: HitTestBehavior.opaque,
                              child: Row(
                                children: [
                                  GlassAvatarCircle(
                                    name: suppName,
                                    imageUrl:
                                        suppLogo.isNotEmpty ? suppLogo : null,
                                    size: 40,
                                    fontSize: 15,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          suppName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 18,
                                            weight: FontWeight.w800,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        Text(
                                          '${_selectedProductIds.length} of ${_products.length} selected · Tap for profile',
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
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _openSupplierProfile,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                size: 20,
                                color: CompanyGlassTokens.blue,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Search + Sort Bar
                      Container(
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
                                  hintText: 'Search products to import...',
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
                                onTap: _showSortSheet,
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
                                        Icons.swap_vert_rounded,
                                        size: 16,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Sort',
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

                      if (!_isLoading && _products.isNotEmpty) ...[
                        if (_categories.length > 1) ...[
                          const SizedBox(height: 10),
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
                                        horizontal: 12,
                                        vertical: 7,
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
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'SUPPLIER PRODUCTS (${visible.length})',
                              style: CompanyGlassTokens.textStyle(
                                size: 11.5,
                                weight: FontWeight.w800,
                                color: CompanyGlassTokens.muted,
                                letterSpacing: 0.9,
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  if (allSelected) {
                                    _selectedProductIds.clear();
                                  } else {
                                    _selectedProductIds = _products
                                        .map((p) => ((p['supplier_product_id'] ?? p['id'] ?? p['productid']) as num?)?.toInt())
                                        .whereType<int>()
                                        .toSet();
                                  }
                                });
                              },
                              child: Text(
                                allSelected ? 'Uncheck all' : 'Check all',
                                style: CompanyGlassTokens.textStyle(
                                  size: 12.5,
                                  weight: FontWeight.w700,
                                  color: CompanyGlassTokens.blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // Product List
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: CompanyGlassTokens.blue,
                          ),
                        )
                      : _error != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: CompanyGlassTokens.textStyle(
                                    size: 14,
                                    color: CompanyGlassTokens.muted,
                                  ),
                                ),
                              ),
                            )
                          : visible.isEmpty
                              ? Center(
                                  child: Text(
                                    _products.isEmpty
                                        ? 'This supplier has not added any products yet.'
                                        : 'No matching products found.',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    2,
                                    16,
                                    16,
                                  ),
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: visible.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, idx) {
                                    final item = visible[idx];
                                    final pid = ((item['supplier_product_id'] ??
                                            item['id'] ??
                                            item['productid']) as num?)
                                        ?.toInt();
                                    final isChecked = pid != null &&
                                        _selectedProductIds.contains(pid);
                                    final name =
                                        (item['productname'] ?? '').toString();
                                    final cat =
                                        (item['categoryname'] ?? '').toString();
                                    final unit =
                                        (item['unitname'] ?? '').toString();
                                    final meta = [
                                      if (cat.isNotEmpty) cat,
                                      if (unit.isNotEmpty) unit,
                                    ].join(' · ');

                                    return GlassCard(
                                      borderRadius: 22,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      onTap: pid == null
                                          ? null
                                          : () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                if (isChecked) {
                                                  _selectedProductIds.remove(pid);
                                                } else {
                                                  _selectedProductIds.add(pid);
                                                }
                                              });
                                            },
                                      child: Row(
                                        children: [
                                          _buildThumb(item),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  name,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: CompanyGlassTokens
                                                      .textStyle(
                                                    size: 14.5,
                                                    weight: FontWeight.w700,
                                                  ),
                                                ),
                                                if (meta.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    meta,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: CompanyGlassTokens
                                                        .textStyle(
                                                      size: 12,
                                                      color: CompanyGlassTokens
                                                          .muted,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 180,
                                            ),
                                            width: 24,
                                            height: 24,
                                            decoration: BoxDecoration(
                                              color: isChecked
                                                  ? CompanyGlassTokens.blue
                                                  : const Color(0xFFF1F4F9),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: isChecked
                                                    ? CompanyGlassTokens.blue
                                                    : const Color(0xFFD0D8E4),
                                                width: 1.5,
                                              ),
                                            ),
                                            child: isChecked
                                                ? const Icon(
                                                    Icons.check_rounded,
                                                    size: 15,
                                                    color: Colors.white,
                                                  )
                                                : null,
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                ),

                // Bottom Import CTA Bar
                if (!_isLoading && _products.isNotEmpty)
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      bottomInset + 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      border: const Border(
                        top: BorderSide(
                          color: CompanyGlassTokens.divider,
                          width: 1,
                        ),
                      ),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isSaving ? null : _importSelected,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CompanyGlassTokens.blue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _selectedProductIds.isEmpty
                                    ? 'Save Selection (0)'
                                    : 'Add ${_selectedProductIds.length} Product${_selectedProductIds.length == 1 ? '' : 's'} to Catalog',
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
