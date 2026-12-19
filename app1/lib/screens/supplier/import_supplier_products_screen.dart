import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/product_filter_sheet.dart';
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
  final bool readOnlyPreview;
  final String initialConnectionStatus;

  const ImportSupplierProductsScreen({
    super.key,
    required this.supplierIdentifier,
    required this.supplierName,
    this.supplierLogoUrl,
    this.readOnlyPreview = false,
    this.initialConnectionStatus = 'accepted',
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
  bool _isRequestingConnection = false;
  String? _error;

  Map<String, dynamic> _supplier = {};
  List<Map<String, dynamic>> _products = [];
  final Set<int> _selectedProductIds = {};
  final Set<int> _initialSelectedProductIds = {};
  String _searchQuery = '';
  String _sortBy = 'name_asc'; // 'name_asc', 'name_desc', 'main_category', 'subcategory'
  String _selectedMainCategory = 'All';
  String _selectedSubCategory = 'All';
  String _catalogFilter = 'all'; // 'all', 'available', 'in_catalog'
  late String _connectionStatus;
  bool _isConnected = true;
  int _catalogPage = 1;
  bool _hasMoreProducts = false;
  bool _isLoadingMore = false;

  bool get _isReadOnlyMode => widget.readOnlyPreview || !_isConnected;

  @override
  void initState() {
    super.initState();
    _connectionStatus = widget.initialConnectionStatus;
    _isConnected =
        !widget.readOnlyPreview && widget.initialConnectionStatus == 'accepted';
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog({bool loadMore = false}) async {
    if (mounted && !loadMore) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    } else if (mounted) {
      setState(() => _isLoadingMore = true);
    }
    try {
      final nextPage = loadMore ? _catalogPage + 1 : 1;
      final resp = await ApiService.fetchSupplierCatalogForImport(
        widget.supplierIdentifier,
        page: nextPage,
        pageSize: 100,
        preview: widget.readOnlyPreview,
      );
      if (!mounted) return;
      final suppInfo = resp['supplier'] is Map
          ? Map<String, dynamic>.from(resp['supplier'] as Map)
          : <String, dynamic>{};
      final rawProducts = resp['products'] is List
          ? List<Map<String, dynamic>>.from(
              (resp['products'] as List).whereType<Map>(),
            )
          : <Map<String, dynamic>>[];

      final pagination = resp['pagination'] is Map
          ? Map<String, dynamic>.from(resp['pagination'] as Map)
          : <String, dynamic>{};
      final totalPages = (pagination['total_pages'] as num?)?.toInt() ?? 1;
      final initialSelectionIds = rawProducts
          .where((product) => product['already_imported'] == true)
          .map(
            (product) =>
                ((product['supplier_product_id'] ?? product['id']) as num?)
                    ?.toInt(),
          )
          .whereType<int>()
          .toSet();

      final suppConnected =
          resp['is_connected'] == true || suppInfo['is_connected'] == true;
      final respConnStatus =
          (resp['connection_status'] ??
                  suppInfo['connection_status'] ??
                  (suppConnected ? 'accepted' : _connectionStatus))
              .toString();

      setState(() {
        _supplier = suppInfo;
        _isConnected = suppConnected || !widget.readOnlyPreview;
        _connectionStatus = respConnStatus;
        if (loadMore) {
          _products.addAll(rawProducts);
        } else {
          _products = rawProducts;
          _selectedProductIds.clear();
          _initialSelectedProductIds.clear();
        }
        _initialSelectedProductIds.addAll(initialSelectionIds);
        _selectedProductIds.addAll(initialSelectionIds);
        _catalogPage = nextPage;
        _hasMoreProducts = nextPage < totalPages;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          if (!loadMore) {
            _error = e.toString().replaceAll('Exception: ', '');
          }
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  bool get _hasSelectionChanges =>
      _selectedProductIds.difference(_initialSelectedProductIds).isNotEmpty ||
      _initialSelectedProductIds.difference(_selectedProductIds).isNotEmpty;

  String _mainCatOf(Map<String, dynamic> p) =>
      (p['maincategoryname'] ?? '').toString().trim();

  String _subCatOf(Map<String, dynamic> p) {
    final sub = (p['subcategoryname'] ?? '').toString().trim();
    if (sub.isNotEmpty) return sub;
    return (p['categoryname'] ?? '').toString().trim();
  }

  List<String> get _mainCategories {
    final set = <String>{};
    for (final p in _products) {
      final main = _mainCatOf(p);
      if (main.isNotEmpty) set.add(main);
    }
    final list = set.toList()..sort();
    return ['All', ...list];
  }

  List<String> _subCategoriesFor(String mainCategory) {
    final set = <String>{};
    final mainLower = mainCategory.trim().toLowerCase();
    for (final p in _products) {
      if (mainCategory != 'All' &&
          _mainCatOf(p).toLowerCase() != mainLower) {
        continue;
      }
      final sub = _subCatOf(p);
      if (sub.isNotEmpty) set.add(sub);
    }
    final list = set.toList()..sort();
    return ['All', ...list];
  }

  int get _activeFilterCount =>
      (_selectedMainCategory != 'All' ? 1 : 0) +
      (_selectedSubCategory != 'All' ? 1 : 0) +
      (_sortBy != 'name_asc' ? 1 : 0);

  bool _isDuplicateGlobal(Map<String, dynamic> item) =>
      item['duplicate_global_product'] == true;

  bool _isAlreadyInCatalog(Map<String, dynamic> item) =>
      item['already_in_company_catalog'] == true ||
      item['already_imported'] == true ||
      _isDuplicateGlobal(item);

  List<Map<String, dynamic>> get _filteredProducts {
    final q = _searchQuery.trim().toLowerCase();
    final selectedMainLower = _selectedMainCategory.trim().toLowerCase();
    final selectedSubLower = _selectedSubCategory.trim().toLowerCase();
    final list = _products.where((p) {
      final inCatalog = _isAlreadyInCatalog(p);
      if (_catalogFilter == 'available' && inCatalog) return false;
      if (_catalogFilter == 'in_catalog' && !inCatalog) return false;
      final mainCat = _mainCatOf(p);
      final subCat = _subCatOf(p);
      final fallbackCat = (p['categoryname'] ?? '').toString().trim();
      if (_selectedMainCategory != 'All' &&
          mainCat.toLowerCase() != selectedMainLower) {
        return false;
      }
      if (_selectedSubCategory != 'All' &&
          subCat.toLowerCase() != selectedSubLower) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (p['productname'] ?? '').toString().toLowerCase();
      final unit = (p['unitname'] ?? '').toString().toLowerCase();
      return name.contains(q) ||
          mainCat.toLowerCase().contains(q) ||
          subCat.toLowerCase().contains(q) ||
          fallbackCat.toLowerCase().contains(q) ||
          unit.contains(q);
    }).toList();

    switch (_sortBy) {
      case 'name_desc':
        list.sort(
          (a, b) => (b['productname'] ?? '').toString().toLowerCase().compareTo(
            (a['productname'] ?? '').toString().toLowerCase(),
          ),
        );
        break;
      case 'main_category':
        list.sort((a, b) {
          final mainCmp = _mainCatOf(a).toLowerCase().compareTo(
            _mainCatOf(b).toLowerCase(),
          );
          if (mainCmp != 0) return mainCmp;
          final subCmp = _subCatOf(a).toLowerCase().compareTo(
            _subCatOf(b).toLowerCase(),
          );
          if (subCmp != 0) return subCmp;
          return (a['productname'] ?? '').toString().toLowerCase().compareTo(
            (b['productname'] ?? '').toString().toLowerCase(),
          );
        });
        break;
      case 'subcategory':
      case 'category':
        list.sort((a, b) {
          final subCmp = _subCatOf(a).toLowerCase().compareTo(
            _subCatOf(b).toLowerCase(),
          );
          if (subCmp != 0) return subCmp;
          return (a['productname'] ?? '').toString().toLowerCase().compareTo(
            (b['productname'] ?? '').toString().toLowerCase(),
          );
        });
        break;
      default:
        list.sort(
          (a, b) => (a['productname'] ?? '').toString().toLowerCase().compareTo(
            (b['productname'] ?? '').toString().toLowerCase(),
          ),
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
    final baseUrl = ApiService.baseUrl
        .replaceAll('/api', '')
        .replaceAll(RegExp(r'/+$'), '');
    if (trimmed.startsWith('/media/')) return '$baseUrl$trimmed';
    if (trimmed.startsWith('media/')) return '$baseUrl/$trimmed';
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/media/$trimmed';
  }

  Future<void> _importSelected() async {
    if (_isSaving || !_hasSelectionChanges) return;
    setState(() => _isSaving = true);
    try {
      final addedIds = _selectedProductIds
          .difference(_initialSelectedProductIds)
          .toList();
      final removedIds = _initialSelectedProductIds.difference(
        _selectedProductIds,
      );
      var addedCount = 0;
      var skippedCount = 0;
      if (addedIds.isNotEmpty) {
        final resp = await ApiService.importSupplierProducts(
          supplierIdentifier: widget.supplierIdentifier,
          productIds: addedIds,
        );
        addedCount =
            (resp['imported_count'] as num?)?.toInt() ?? addedIds.length;
        skippedCount = (resp['skipped_count'] as num?)?.toInt() ?? 0;
      }
      for (final supplierProductId in removedIds) {
        final product = _products.firstWhere(
          (item) =>
              ((item['supplier_product_id'] ?? item['id']) as num?)?.toInt() ==
              supplierProductId,
          orElse: () => <String, dynamic>{},
        );
        final mappingProductId = (product['mapping_product_id'] as num?)
            ?.toInt();
        if (mappingProductId == null) {
          throw Exception(
            'Could not identify an existing selection to remove. Refresh and retry.',
          );
        }
        await ApiService.deactivateMappingProduct(mappingProductId);
      }
      if (!mounted) return;
      final skipNote = skippedCount > 0
          ? ' ($skippedCount skipped: already exists in your product catalogue)'
          : '';
      CustomSnackBar.show(
        context: context,
        message:
            'Selection saved: $addedCount product${addedCount == 1 ? '' : 's'} added, ${removedIds.length} removed.$skipNote',
        isError: addedCount == 0 && skippedCount > 0 && removedIds.isEmpty,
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

  void _showFilterSheet() {
    showProductFilterBottomSheet(
      context: context,
      initialMainCategory: _selectedMainCategory,
      initialSubCategory: _selectedSubCategory,
      initialSortBy: _sortBy,
      mainCategories: _mainCategories,
      subCategoriesFor: _subCategoriesFor,
      onApply: (selection) {
        setState(() {
          _selectedMainCategory = selection.mainCategory;
          _selectedSubCategory = selection.subCategory;
          _sortBy = selection.sortBy;
        });
      },
    );
  }

  Future<void> _sendConnectionRequestFromPreview() async {
    if (_isRequestingConnection || _connectionStatus == 'pending') return;
    HapticFeedback.mediumImpact();
    setState(() => _isRequestingConnection = true);
    try {
      final resp = await ApiService.sendSupplierConnectionRequest(
        widget.supplierIdentifier,
      );
      if (!mounted) return;
      final newStatus = (resp['connection_status'] ?? 'pending').toString();
      setState(() {
        _connectionStatus = newStatus;
        _isRequestingConnection = false;
      });
      CustomSnackBar.show(
        context: context,
        message: 'Connection request sent to ${(_supplier['name'] ?? widget.supplierName).toString()}.',
        isError: false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isRequestingConnection = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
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
          canDisconnect: _isConnected,
          initialIsConnected: _isConnected,
          initialConnectionStatus: _connectionStatus,
          initialTotalProducts:
              (_supplier['total_products'] as num?)?.toInt() ?? _products.length,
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
        (_supplier['supplierlogourl'] ?? widget.supplierLogoUrl ?? '')
            .toString();
    final selectableIds = _products
        .where((p) => p['selectable'] != false && !_isDuplicateGlobal(p))
        .map(
          (p) =>
              ((p['supplier_product_id'] ?? p['id'] ?? p['productid']) as num?)
                  ?.toInt(),
        )
        .whereType<int>()
        .toSet();
    final allSelected =
        selectableIds.isNotEmpty &&
        selectableIds.every(_selectedProductIds.contains);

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
                                    imageUrl: suppLogo.isNotEmpty
                                        ? suppLogo
                                        : null,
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
                                          _isReadOnlyMode
                                              ? '${_products.length} product${_products.length == 1 ? '' : 's'} · Preview only · Tap for profile'
                                              : '${_selectedProductIds.length} of ${_products.length} selected · Tap for profile',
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
                                  hintText: 'Search product or category...',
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
                                onTap: _showFilterSheet,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _activeFilterCount > 0
                                        ? CompanyGlassTokens.blue
                                        : CompanyGlassTokens.softBlue,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.tune_rounded,
                                        size: 16,
                                        color: _activeFilterCount > 0
                                            ? Colors.white
                                            : CompanyGlassTokens.blue,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _activeFilterCount > 0
                                            ? 'Filter ($_activeFilterCount)'
                                            : 'Filter',
                                        style: CompanyGlassTokens.textStyle(
                                          size: 12.5,
                                          weight: FontWeight.w700,
                                          color: _activeFilterCount > 0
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

                      if (_isReadOnlyMode && !_isLoading) ...[
                        const SizedBox(height: 10),
                        GlassCard(
                          borderRadius: 20,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: CompanyGlassTokens.softBlue,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  _connectionStatus == 'pending'
                                      ? Icons.schedule_rounded
                                      : Icons.visibility_outlined,
                                  size: 18,
                                  color: _connectionStatus == 'pending'
                                      ? const Color(0xFFC25710)
                                      : CompanyGlassTokens.blue,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _connectionStatus == 'pending'
                                          ? 'Connection Request Pending'
                                          : 'Viewing Supplier Products',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 13,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      _connectionStatus == 'pending'
                                          ? 'Waiting for supplier to accept before importing'
                                          : 'Send a request to connect and import items',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 11.5,
                                        color: CompanyGlassTokens.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: (_connectionStatus == 'pending' ||
                                        _isRequestingConnection)
                                    ? null
                                    : _sendConnectionRequestFromPreview,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _connectionStatus == 'pending'
                                        ? const Color(0xFFFFF3E6)
                                        : CompanyGlassTokens.blue,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: _isRequestingConnection
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _connectionStatus == 'pending'
                                                  ? 'Pending'
                                                  : 'Send Request',
                                              style:
                                                  CompanyGlassTokens.textStyle(
                                                size: 12,
                                                weight: FontWeight.w700,
                                                color:
                                                    _connectionStatus ==
                                                            'pending'
                                                        ? const Color(
                                                            0xFFC25710,
                                                          )
                                                        : Colors.white,
                                              ),
                                            ),
                                            if (_connectionStatus !=
                                                'pending') ...[
                                              const SizedBox(width: 4),
                                              const Icon(
                                                Icons.arrow_forward_rounded,
                                                size: 14,
                                                color: Colors.white,
                                              ),
                                            ],
                                          ],
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      if (!_isLoading && _products.isNotEmpty) ...[
                        const SizedBox(height: 10),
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
                                      borderRadius: BorderRadius.circular(18),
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
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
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
                            if (!_isReadOnlyMode)
                              GestureDetector(
                                onTap: selectableIds.isEmpty
                                    ? null
                                    : () {
                                        HapticFeedback.selectionClick();
                                        setState(() {
                                          if (allSelected) {
                                            _selectedProductIds.removeAll(
                                              selectableIds,
                                            );
                                          } else {
                                            _selectedProductIds.addAll(
                                              selectableIds,
                                            );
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
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                          physics: const BouncingScrollPhysics(),
                          itemCount:
                              visible.length + (_hasMoreProducts ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            if (idx == visible.length) {
                              return Center(
                                child: TextButton(
                                  onPressed: _isLoadingMore
                                      ? null
                                      : () => _loadCatalog(loadMore: true),
                                  child: _isLoadingMore
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('Load more products'),
                                ),
                              );
                            }
                            final item = visible[idx];
                            final pid =
                                ((item['supplier_product_id'] ??
                                            item['id'] ??
                                            item['productid'])
                                        as num?)
                                    ?.toInt();
                            final isChecked =
                                pid != null &&
                                _selectedProductIds.contains(pid);
                            final isDuplicateGlobal = _isDuplicateGlobal(item);
                            final alreadyImportedHere =
                                item['already_imported'] == true;
                            final isSelectable =
                                item['selectable'] != false &&
                                !isDuplicateGlobal;
                            final existingSupplierName =
                                (item['existing_supplier_name'] ?? '')
                                    .toString()
                                    .trim();
                            final name = (item['productname'] ?? '').toString();
                            final mainCat = _mainCatOf(item);
                            final subCat = _subCatOf(item);
                            final unit = (item['unitname'] ?? '').toString();
                            final meta = [
                              if (mainCat.isNotEmpty) mainCat,
                              if (subCat.isNotEmpty &&
                                  subCat.toLowerCase() != mainCat.toLowerCase())
                                subCat,
                              if (unit.isNotEmpty) unit,
                            ].join(' · ');

                            return GlassCard(
                              borderRadius: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              onTap: _isReadOnlyMode || pid == null
                                  ? null
                                  : isDuplicateGlobal
                                  ? () => CustomSnackBar.show(
                                      context: context,
                                      message:
                                          'Already exists in your product catalogue.',
                                      isError: true,
                                    )
                                  : (!isSelectable && !isChecked)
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
                                          overflow: TextOverflow.ellipsis,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 14.5,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                        if (meta.isNotEmpty) ...[
                                          const SizedBox(height: 2),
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
                                        const SizedBox(height: 4),
                                          Text(
                                            _isReadOnlyMode
                                                ? (alreadyImportedHere ||
                                                          isDuplicateGlobal
                                                      ? 'Already in your product catalogue'
                                                      : 'Available in supplier catalog')
                                                : isDuplicateGlobal
                                                ? (existingSupplierName.isNotEmpty
                                                      ? 'Already exists in your product catalogue · via $existingSupplierName'
                                                      : 'Already exists in your product catalogue')
                                                : alreadyImportedHere
                                                ? 'Already exists in your product catalogue'
                                                : !isSelectable
                                                ? 'Discontinued'
                                                : item['catalog_status_confirmed'] ==
                                                      true
                                                ? 'Supplier confirmed'
                                                : 'Awaiting supplier confirmation',
                                            style: CompanyGlassTokens.textStyle(
                                              size: 11,
                                              weight: FontWeight.w600,
                                              color: _isReadOnlyMode
                                                  ? (alreadyImportedHere ||
                                                            isDuplicateGlobal
                                                        ? CompanyGlassTokens
                                                              .green
                                                        : CompanyGlassTokens
                                                              .blue)
                                                  : isDuplicateGlobal
                                                  ? CompanyGlassTokens.red
                                                  : alreadyImportedHere
                                                  ? CompanyGlassTokens.green
                                                  : !isSelectable
                                                  ? CompanyGlassTokens.red
                                                  : item['catalog_status_confirmed'] ==
                                                        true
                                                  ? CompanyGlassTokens.green
                                                  : CompanyGlassTokens.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    if (!_isReadOnlyMode) ...[
                                      if (isDuplicateGlobal)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF3F6FA),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Text(
                                            'In Catalog',
                                            style: CompanyGlassTokens.textStyle(
                                              size: 11,
                                              weight: FontWeight.w700,
                                              color: CompanyGlassTokens.muted,
                                            ),
                                          ),
                                        )
                                      else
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
                                ],
                              ),
                            );
                          },
                        ),
                ),

                // Bottom Import CTA Bar
                if (!_isLoading && _products.isNotEmpty && !_isReadOnlyMode)
                  Container(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 14),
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
                        onPressed: _isSaving || !_hasSelectionChanges
                            ? null
                            : _importSelected,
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
                                !_hasSelectionChanges
                                    ? 'No Selection Changes'
                                    : 'Save Selection (${_selectedProductIds.length})',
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
