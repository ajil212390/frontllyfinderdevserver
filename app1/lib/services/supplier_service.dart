import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;
import 'base_service.dart';

class SupplierService {
  static String get _base => BaseService.baseUrl;

  static Future<Map<String, dynamic>?> searchSupplierGlobally({
    String? phone,
    String? gstn,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (phone != null && phone.isNotEmpty) queryParams['phone'] = phone;
      if (gstn != null && gstn.isNotEmpty) queryParams['gstn'] = gstn;
      final uri = Uri.parse(
        '$_base/supplier/search/',
      ).replace(queryParameters: queryParams);
      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> searchLocalSupplier({
    String? phone,
    String? gstn,
    int? companyUserId,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (phone != null && phone.isNotEmpty) queryParams['phone'] = phone;
      if (gstn != null && gstn.isNotEmpty) queryParams['gstn'] = gstn;
      if (companyUserId != null)
        queryParams['user_id'] = companyUserId.toString();
      final uri = Uri.parse(
        '$_base/supplier/search-local/',
      ).replace(queryParameters: queryParams);
      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> getAvailableSuppliers({
    int? companyUserId,
    String? query,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (companyUserId != null) {
        queryParams['user_id'] = companyUserId.toString();
      }
      if (query != null && query.trim().isNotEmpty) {
        queryParams['search'] = query.trim();
      }

      final uri = Uri.parse(
        '$_base/supplier/available/',
      ).replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      final data = BaseService.decodeJson(response);
      if (response.statusCode == 200 && data is List) {
        return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> onboardSupplier(
    Map<String, dynamic> supplierData,
  ) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/onboard/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode(supplierData),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 201) return data;
    throw Exception(data['error'] ?? 'Onboarding failed');
  }

  static Future<Map<String, dynamic>> connectSupplier(
    int supplierId,
    int companyUserId,
  ) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/connect/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({
            'supplier_id': supplierId,
            'supplieruserid': supplierId,
            'userid': companyUserId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(data['error'] ?? 'Failed to connect supplier');
  }

  static Future<List<Map<String, dynamic>>> fetchSupplierBills(
    int supplierUserId,
  ) async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/supplier/$supplierUserId/bills/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
          BaseService.decodeJson(response),
        );
      }
      throw Exception('Server error ${response.statusCode}');
    } on TimeoutException {
      throw Exception(
        'The server is taking too long to respond. Please try again.',
      );
    }
  }

  static Future<Map<String, dynamic>> fetchSupplierDashboard(
    int supplierUserId,
  ) async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/supplier/$supplierUserId/dashboard/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      throw Exception('Failed to fetch supplier dashboard');
    } on TimeoutException {
      throw Exception(
        'The server is taking too long to respond. Please try again.',
      );
    }
  }

  static Future<List<Map<String, dynamic>>> getSupplierProducts(
    int supplierId, {
    int? companyId,
    int? executiveId,
    int? managerId,
  }) async {
    try {
      final queryParams = <String>[];
      if (companyId != null && companyId > 0) {
        queryParams.add('companyid=$companyId');
        queryParams.add('company_id=$companyId');
      }
      if (executiveId != null && executiveId > 0) {
        queryParams.add('executive_id=$executiveId');
        queryParams.add('executiveid=$executiveId');
      }
      if (managerId != null && managerId > 0) {
        queryParams.add('manager_id=$managerId');
        queryParams.add('managerid=$managerId');
      }

      String url = (supplierId > 0 || (executiveId != null && executiveId > 0))
          ? '$_base/supplier/${supplierId > 0 ? supplierId : 0}/products/'
          : '$_base/products/';
      if (queryParams.isNotEmpty) {
        url += '?${queryParams.join('&')}';
      }
      final response = await http
          .get(
            Uri.parse(url),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
          BaseService.decodeJson(response),
        );
      }
      throw Exception('Server error ${response.statusCode}');
    } on TimeoutException {
      throw Exception(
        'The server is taking too long to respond. Please try again.',
      );
    }
  }

  static Future<Map<String, dynamic>> manageSupplierProducts(
    int supplierId,
    List<int> productIds,
  ) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/$supplierId/products/manage/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({'product_ids': productIds}),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(data['error'] ?? 'Failed to update supplier products');
  }

  static Future<List<Map<String, dynamic>>> getProductSuppliers(
    int productId,
  ) async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/products/$productId/suppliers/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = BaseService.decodeJson(response);
        if (data['suppliers'] is List) {
          return List<Map<String, dynamic>>.from(data['suppliers']);
        }
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> searchGlobalProducts({
    String query = '',
    int? mainCategoryId,
    int? subCategoryId,
    int? companySupplierMapId,
    String? sort,
  }) async {
    final queryParams = <String, String>{};
    if (query.trim().isNotEmpty) queryParams['q'] = query.trim();
    if (mainCategoryId != null && mainCategoryId > 0) {
      queryParams['maincategory_id'] = mainCategoryId.toString();
    }
    if (subCategoryId != null && subCategoryId > 0) {
      queryParams['subcategory_id'] = subCategoryId.toString();
    }
    if (companySupplierMapId != null && companySupplierMapId > 0) {
      queryParams['company_supplier_map_id'] = companySupplierMapId.toString();
    }
    if (sort != null && sort.trim().isNotEmpty) queryParams['sort'] = sort.trim();
    final uri = Uri.parse('$_base/supplier/global-products/').replace(
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );
    final response = await http
        .get(uri, headers: await BaseService.authenticatedHeaders())
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 && data is Map && data['products'] is List) {
      return List<Map<String, dynamic>>.from(data['products']);
    }
    throw Exception(
      (data is Map ? data['error'] : null) ?? 'Failed to search products',
    );
  }

  static Future<List<Map<String, dynamic>>> fetchSupplierMyProducts({
    String? sort,
  }) async {
    final uri = Uri.parse('$_base/supplier/my-products/').replace(
      queryParameters: (sort != null && sort.trim().isNotEmpty)
          ? {'sort': sort.trim()}
          : null,
    );
    final response = await http
        .get(
          uri,
          headers: await BaseService.authenticatedHeaders(),
        )
        .timeout(const Duration(seconds: 20));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 && data is Map && data['products'] is List) {
      return List<Map<String, dynamic>>.from(data['products']);
    }
    throw Exception(
      (data is Map ? data['error'] : null) ??
          'Failed to load supplier products',
    );
  }

  static Future<Map<String, dynamic>> addSupplierMyProduct({
    int? existingProductId,
    int? companySupplierMapId,
    required String name,
    int? mainCategoryId,
    String? mainCategoryName,
    int? subCategoryId,
    String? subCategoryName,
    int? categoryId,
    String? categoryName,
    int? unitId,
    String? unitName,
    List<XFile> photos = const [],
    List<String> retainedImages = const [],
  }) async {
    final uri = Uri.parse('$_base/supplier/my-products/add/');
    final authHeaders = await BaseService.authenticatedHeaders();
    final resolvedSubCatId = subCategoryId ?? categoryId;
    final resolvedSubCatName = (subCategoryName != null && subCategoryName.trim().isNotEmpty)
        ? subCategoryName.trim()
        : (categoryName?.trim() ?? '');

    if (photos.isNotEmpty || retainedImages.isNotEmpty) {
      final request = http.MultipartRequest('POST', uri);
      authHeaders.forEach((key, value) {
        if (key.toLowerCase() != 'content-type') {
          request.headers[key] = value;
        }
      });
      if (existingProductId != null && existingProductId > 0) {
        request.fields['existing_product_id'] = existingProductId.toString();
      }
      if (companySupplierMapId != null && companySupplierMapId > 0) {
        request.fields['company_supplier_map_id'] = companySupplierMapId
            .toString();
      }
      request.fields['productname'] = name.trim();
      if (mainCategoryId != null && mainCategoryId > 0) {
        request.fields['maincategory_id'] = mainCategoryId.toString();
      }
      if (mainCategoryName != null && mainCategoryName.trim().isNotEmpty) {
        request.fields['maincategory_name'] = mainCategoryName.trim();
      }
      if (resolvedSubCatId != null && resolvedSubCatId > 0) {
        request.fields['subcategory_id'] = resolvedSubCatId.toString();
        request.fields['category_id'] = resolvedSubCatId.toString();
      }
      if (resolvedSubCatName.isNotEmpty) {
        request.fields['subcategory_name'] = resolvedSubCatName;
        request.fields['category_name'] = resolvedSubCatName;
      }
      if (unitId != null) request.fields['unit_id'] = unitId.toString();
      if (unitName != null && unitName.trim().isNotEmpty) {
        request.fields['unit_name'] = unitName.trim();
      }
      if (retainedImages.isNotEmpty) {
        request.fields['retained_images'] = retainedImages.join(',');
      }
      for (final file in photos) {
        final bytes = await file.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'productphotopath',
            bytes,
            filename: file.name.isNotEmpty ? file.name : 'product.jpg',
          ),
        );
      }
      final streamed = await request.send().timeout(
        const Duration(seconds: 25),
      );
      final response = await http.Response.fromStream(streamed);
      final data = BaseService.decodeJson(response);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Map<String, dynamic>.from(data);
      }
      throw Exception(data['error'] ?? 'Failed to add product');
    }

    final response = await http
        .post(
          uri,
          headers: authHeaders,
          body: jsonEncode({
            if (existingProductId != null && existingProductId > 0)
              'existing_product_id': existingProductId,
            if (companySupplierMapId != null && companySupplierMapId > 0)
              'company_supplier_map_id': companySupplierMapId,
            'productname': name.trim(),
            if (mainCategoryId != null && mainCategoryId > 0)
              'maincategory_id': mainCategoryId,
            if (mainCategoryName != null && mainCategoryName.trim().isNotEmpty)
              'maincategory_name': mainCategoryName.trim(),
            if (resolvedSubCatId != null && resolvedSubCatId > 0) ...{
              'subcategory_id': resolvedSubCatId,
              'category_id': resolvedSubCatId,
            },
            if (resolvedSubCatName.isNotEmpty) ...{
              'subcategory_name': resolvedSubCatName,
              'category_name': resolvedSubCatName,
            },
            if (unitId != null) 'unit_id': unitId,
            if (unitName != null && unitName.trim().isNotEmpty)
              'unit_name': unitName.trim(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to add product');
  }

  static Future<Map<String, dynamic>> updateSupplierMyProduct({
    required int spId,
    required String name,
    bool? isActive,
    bool? catalogStatusConfirmed,
    int? categoryId,
    String? categoryName,
    int? unitId,
    String? unitName,
    List<XFile> photos = const [],
    List<String>? retainedImages,
  }) async {
    final uri = Uri.parse('$_base/supplier/my-products/$spId/');
    final authHeaders = await BaseService.authenticatedHeaders();

    if (photos.isNotEmpty || retainedImages != null) {
      final request = http.MultipartRequest('POST', uri);
      authHeaders.forEach((key, value) {
        if (key.toLowerCase() != 'content-type') {
          request.headers[key] = value;
        }
      });
      request.fields['productname'] = name.trim();
      if (isActive != null) {
        request.fields['is_active'] = isActive.toString();
      }
      if (catalogStatusConfirmed != null) {
        request.fields['catalog_status_confirmed'] = catalogStatusConfirmed
            .toString();
      }
      if (categoryId != null) {
        request.fields['category_id'] = categoryId.toString();
      }
      if (categoryName != null && categoryName.trim().isNotEmpty) {
        request.fields['category_name'] = categoryName.trim();
      }
      if (unitId != null) request.fields['unit_id'] = unitId.toString();
      if (unitName != null && unitName.trim().isNotEmpty) {
        request.fields['unit_name'] = unitName.trim();
      }
      if (retainedImages != null) {
        request.fields['retained_images'] = retainedImages.join(',');
      }
      for (final file in photos) {
        final bytes = await file.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'productphotopath',
            bytes,
            filename: file.name.isNotEmpty ? file.name : 'product.jpg',
          ),
        );
      }
      final streamed = await request.send().timeout(
        const Duration(seconds: 25),
      );
      final response = await http.Response.fromStream(streamed);
      final data = BaseService.decodeJson(response);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(data);
      }
      throw Exception(data['error'] ?? 'Failed to update product');
    }

    final response = await http
        .patch(
          uri,
          headers: authHeaders,
          body: jsonEncode({
            'productname': name.trim(),
            if (isActive != null) 'is_active': isActive,
            if (catalogStatusConfirmed != null)
              'catalog_status_confirmed': catalogStatusConfirmed,
            if (categoryId != null) 'category_id': categoryId,
            if (categoryName != null && categoryName.trim().isNotEmpty)
              'category_name': categoryName.trim(),
            if (unitId != null) 'unit_id': unitId,
            if (unitName != null && unitName.trim().isNotEmpty)
              'unit_name': unitName.trim(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to update product');
  }

  static Future<void> deleteSupplierMyProduct(int spId) async {
    final response = await http
        .delete(
          Uri.parse('$_base/supplier/my-products/$spId/'),
          headers: await BaseService.authenticatedHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      final data = BaseService.decodeJson(response);
      throw Exception(data['error'] ?? 'Failed to remove product');
    }
  }

  static Future<Map<String, dynamic>> sendSupplierConnectionRequest(
    int supplierUserId,
  ) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/connection-request/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({'supplier_user_id': supplierUserId}),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to send connection request');
  }

  static Future<Map<String, dynamic>> respondSupplierConnectionRequest({
    required int conversationId,
    required String action,
  }) async {
    final response = await http
        .post(
          Uri.parse(
            '$_base/supplier/connection-request/$conversationId/respond/',
          ),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({'action': action}),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to update connection request');
  }

  static Future<Map<String, dynamic>> fetchSupplierCatalogForImport(
    int supplierIdentifier, {
    int page = 1,
    int pageSize = 100,
    String? sort,
    bool preview = false,
  }) async {
    final uri =
        Uri.parse(
          '$_base/supplier/$supplierIdentifier/catalog-for-import/',
        ).replace(
          queryParameters: {
            'page': page.toString(),
            'page_size': pageSize.toString(),
            if (sort != null && sort.trim().isNotEmpty) 'sort': sort.trim(),
            if (preview) 'preview': '1',
          },
        );
    final response = await http
        .get(uri, headers: await BaseService.authenticatedHeaders())
        .timeout(const Duration(seconds: 20));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 && data is Map) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(
      (data is Map ? data['error'] : null) ?? 'Failed to load supplier catalog',
    );
  }

  static Future<Map<String, dynamic>> importSupplierProducts({
    required int supplierIdentifier,
    required List<int> productIds,
  }) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/$supplierIdentifier/import-products/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({'supplier_product_ids': productIds}),
        )
        .timeout(const Duration(seconds: 20));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to import supplier products');
  }

  static Future<Map<String, dynamic>> deactivateMappingProduct(
    int mappingProductId,
  ) async {
    final response = await http
        .post(
          Uri.parse(
            '$_base/company/mapping-products/$mappingProductId/deactivate/',
          ),
          headers: await BaseService.authenticatedHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Failed to remove product selection');
  }

  static Future<Map<String, dynamic>> reactivateMappingProduct(
    int mappingProductId,
  ) async {
    final response = await http
        .post(
          Uri.parse(
            '$_base/company/mapping-products/$mappingProductId/reactivate/',
          ),
          headers: await BaseService.authenticatedHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Failed to restore product selection');
  }

  static Future<Map<String, dynamic>> disconnectSupplier(
    int supplierIdentifier,
  ) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/$supplierIdentifier/disconnect/'),
          headers: await BaseService.authenticatedHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to disconnect supplier');
  }

  static Future<Map<String, dynamic>> fetchCompanySupplierMappings({
    bool includeInactive = false,
    int page = 1,
  }) async {
    final uri = Uri.parse('$_base/company/supplier-mappings/').replace(
      queryParameters: {
        'page': page.toString(),
        if (includeInactive) 'include_inactive': 'true',
      },
    );
    final response = await http
        .get(uri, headers: await BaseService.authenticatedHeaders())
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Failed to load supplier connections');
  }

  static Future<Map<String, dynamic>> fetchCompanyMappingProducts(
    int mappingId, {
    bool includeInactive = false,
    int page = 1,
  }) async {
    final uri =
        Uri.parse(
          '$_base/company/supplier-mappings/$mappingId/products/',
        ).replace(
          queryParameters: {
            'page': page.toString(),
            if (includeInactive) 'include_inactive': 'true',
          },
        );
    final response = await http
        .get(uri, headers: await BaseService.authenticatedHeaders())
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Failed to load selected products');
  }

  static Future<Map<String, dynamic>> addCompanyMappingProduct({
    required int mappingId,
    required int supplierProductId,
  }) async {
    final response = await http
        .post(
          Uri.parse('$_base/company/supplier-mappings/$mappingId/products/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({'supplier_product_id': supplierProductId}),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return Map<String, dynamic>.from(data);
    }
    throw Exception(data['error'] ?? 'Failed to select supplier product');
  }

  static Future<Map<String, dynamic>> setCompanySupplierMappingActive({
    required int mappingId,
    required bool active,
  }) async {
    final action = active ? 'reactivate' : 'deactivate';
    final response = await http
        .post(
          Uri.parse('$_base/company/supplier-mappings/$mappingId/$action/'),
          headers: await BaseService.authenticatedHeaders(),
        )
        .timeout(const Duration(seconds: 15));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Failed to update supplier connection');
  }

  static Map<String, dynamic> _decodeMapOrThrow(
    http.Response response,
    String fallbackError,
  ) {
    dynamic data;
    try {
      data = BaseService.decodeJson(response);
    } on FormatException {
      if (response.statusCode == 404) {
        throw Exception(
          'Preview route not found on server (HTTP 404). Pull latest backend code and restart gunicorn_catalog.',
        );
      }
      throw Exception(
        'Server returned an unexpected response (HTTP ${response.statusCode}). Please restart the backend server.',
      );
    }
    if (response.statusCode == 200) {
      if (data is Map) return Map<String, dynamic>.from(data);
      throw Exception(fallbackError);
    }
    throw Exception(
      (data is Map ? data['error'] : null) ??
          '$fallbackError (HTTP ${response.statusCode})',
    );
  }

  /// Parse an .xlsx or .csv file into a preview list without saving to DB yet.
  static Future<Map<String, dynamic>> previewSupplierBillsExcel({
    required List<int> fileBytes,
    required String fileName,
  }) async {
    final uri = Uri.parse('$_base/supplier/upload-bills-excel/preview/');
    final authHeaders = await BaseService.authenticatedHeaders();
    final request = http.MultipartRequest('POST', uri);
    authHeaders.forEach((key, value) {
      if (key.toLowerCase() != 'content-type') {
        request.headers[key] = value;
      }
    });
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        fileBytes,
        filename: fileName.isNotEmpty ? fileName : 'customer_bills.xlsx',
      ),
    );
    final streamed = await request.send().timeout(const Duration(seconds: 40));
    final response = await http.Response.fromStream(streamed);
    return _decodeMapOrThrow(response, 'Failed to preview bills file');
  }

  /// Commit selected rows from the preview screen.
  static Future<Map<String, dynamic>> submitSupplierBillsRows({
    required List<Map<String, dynamic>> rows,
  }) async {
    final response = await http
        .post(
          Uri.parse('$_base/supplier/upload-bills-excel/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode({'rows': rows}),
        )
        .timeout(const Duration(seconds: 40));
    return _decodeMapOrThrow(response, 'Failed to submit bills');
  }

  /// Upload an .xlsx or .csv file of customer bills mapped by Company GSTIN.
  static Future<Map<String, dynamic>> uploadSupplierBillsExcel({
    required List<int> fileBytes,
    required String fileName,
  }) async {
    final uri = Uri.parse('$_base/supplier/upload-bills-excel/');
    final authHeaders = await BaseService.authenticatedHeaders();
    final request = http.MultipartRequest('POST', uri);
    authHeaders.forEach((key, value) {
      if (key.toLowerCase() != 'content-type') {
        request.headers[key] = value;
      }
    });
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        fileBytes,
        filename: fileName.isNotEmpty ? fileName : 'customer_bills.xlsx',
      ),
    );
    final streamed = await request.send().timeout(const Duration(seconds: 40));
    final response = await http.Response.fromStream(streamed);
    return _decodeMapOrThrow(response, 'Failed to upload bills file');
  }

  /// Fetch staged Excel bill rows whose GSTIN hasn't matched a company yet.
  static Future<Map<String, dynamic>> fetchSupplierPendingExcelBills() async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/supplier/upload-bills-excel/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = BaseService.decodeJson(response);
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return {'pending_bills': []};
    } catch (_) {
      return {'pending_bills': []};
    }
  }
}
