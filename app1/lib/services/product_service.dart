import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product.dart';
import 'base_service.dart';

class ProductService {
  static String get _base => BaseService.baseUrl;

  static Future<List<Product>> fetchProducts({int? companyId}) async {
    String url = '$_base/products/';
    if (companyId != null) url += '?companyid=$companyId';
    final response = await http.get(Uri.parse(url), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) {
      final List<dynamic> data = BaseService.decodeJson(response);
      return data.map((json) => Product.fromJson(json)).toList();
    }
    throw Exception('Failed to load products: ${response.statusCode}');
  }

  static Future<List<String>> fetchCategories() async {
    final response = await http.get(Uri.parse('$_base/categories/'), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) {
      final List<dynamic> data = BaseService.decodeJson(response);
      return data.map((json) => json['productcategoryname'] as String).toList();
    }
    throw Exception('Failed to load categories: ${response.statusCode}');
  }

  static Future<List<Map<String, dynamic>>> fetchMainCategories() async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/maincategories/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJsonList(response);
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> fetchSubcategories({
    int? mainCategoryId,
  }) async {
    try {
      final uri = Uri.parse('$_base/subcategories/').replace(
        queryParameters: (mainCategoryId != null && mainCategoryId > 0)
            ? {'maincategory_id': mainCategoryId.toString()}
            : null,
      );
      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJsonList(response);
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> fetchCategoriesMap() async {
    try {
      final response = await http.get(Uri.parse('$_base/categories/'), headers: await BaseService.authenticatedHeaders());
      if (response.statusCode == 200) return BaseService.decodeJsonList(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> fetchUnitsMap() async {
    try {
      final response = await http.get(Uri.parse('$_base/units/'), headers: await BaseService.authenticatedHeaders());
      if (response.statusCode == 200) return BaseService.decodeJsonList(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Product> createProduct(Product product, {int? categoryId, int? unitId}) async {
    final prefs = await SharedPreferences.getInstance();
    final int? userId = prefs.getInt('loggedInUserId');

    final uri = Uri.parse('$_base/products/');
    final request = http.MultipartRequest('POST', uri);
    final authHeaders = await BaseService.authenticatedHeaders();
    if (authHeaders['Authorization'] case final authorization?) {
      request.headers['Authorization'] = authorization;
    }

    request.fields['productname'] = product.name;
    request.fields['productprice'] = product.price.toString();
    if (categoryId != null) request.fields['productcategoryid'] = categoryId.toString();
    if (unitId != null) request.fields['productunitid'] = unitId.toString();
    if (product.date != null && product.date!.isNotEmpty) request.fields['dateadded'] = product.date!;
    if (userId != null) request.fields['userid'] = userId.toString();

    for (var image in product.images) {
      final file = await http.MultipartFile.fromPath('productphotopath', image.path);
      request.files.add(file);
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 201) {
      return Product.fromJson(BaseService.decodeJson(response));
    }
    throw Exception('Failed to create product: ${response.body}');
  }

  static Future<Product> updateProduct(int id, Product product, {int? categoryId, int? unitId}) async {
    final uri = Uri.parse('$_base/products/$id/');
    final request = http.MultipartRequest('PATCH', uri);
    final authHeaders = await BaseService.authenticatedHeaders();
    if (authHeaders['Authorization'] case final authorization?) {
      request.headers['Authorization'] = authorization;
    }

    request.fields['productname'] = product.name;
    request.fields['productprice'] = product.price.toString();
    if (categoryId != null) request.fields['productcategoryid'] = categoryId.toString();
    if (unitId != null) request.fields['productunitid'] = unitId.toString();
    if (product.date != null && product.date!.isNotEmpty) request.fields['dateadded'] = product.date!;

    List<String> retainedImages = [];
    for (var image in product.images) {
      if (!image.path.startsWith('http')) {
        final file = await http.MultipartFile.fromPath('productphotopath', image.path);
        request.files.add(file);
      } else {
        retainedImages.add(image.path.split('/').last);
      }
    }
    request.fields['retained_images'] = retainedImages.join(',');

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      return Product.fromJson(BaseService.decodeJson(response));
    }
    throw Exception('Failed to update product: ${response.body}');
  }

  static Future<void> removeCompanyImportedProduct(int customerProductId) async {
    final response = await http.delete(
      Uri.parse('$_base/company/products/$customerProductId/'),
      headers: await BaseService.authenticatedHeaders(),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('Failed to remove product: ${response.statusCode}');
    }
  }

  static Future<void> deleteProduct(int id) async {
    await removeCompanyImportedProduct(id);
  }
}
