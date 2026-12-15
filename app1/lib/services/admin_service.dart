import 'dart:async';
import 'package:http/http.dart' as http;
import 'base_service.dart';

class AdminService {
  static String get _base => BaseService.baseUrl;

  static Future<Map<String, dynamic>> fetchAdminOverview() async {
    final response = await http.get(Uri.parse('$_base/admin/overview/'), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) return BaseService.decodeJson(response);
    throw Exception('Failed to fetch overview');
  }

  static Future<List<Map<String, dynamic>>> fetchAdminCompanies() async {
    final response = await http.get(Uri.parse('$_base/admin/companies/'), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) return BaseService.decodeJsonList(response);
    throw Exception('Failed to fetch companies');
  }

  static Future<List<Map<String, dynamic>>> fetchAdminUsers() async {
    final response = await http.get(Uri.parse('$_base/admin/users/'), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) return BaseService.decodeJsonList(response);
    throw Exception('Failed to fetch users');
  }

  static Future<List<Map<String, dynamic>>> fetchAdminProducts() async {
    final response = await http.get(Uri.parse('$_base/admin/products/'), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) return BaseService.decodeJsonList(response);
    throw Exception('Failed to fetch admin products');
  }

  static Future<Map<String, dynamic>> fetchAdminUserProducts(int userId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/admin/user/$userId/products/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      throw Exception('Failed to fetch user products');
    } on TimeoutException {
      throw Exception('The server is taking too long to respond. Please try again.');
    }
  }

  static Future<Map<String, dynamic>> fetchCustomerSupplierOverview(int userId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/admin/user/$userId/customer-supplier-overview/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      throw Exception('Failed to fetch customer supplier overview');
    } on TimeoutException {
      throw Exception('The server is taking too long to respond. Please try again.');
    }
  }

  static Future<Map<String, dynamic>> fetchAdminCompanyProducts(int companyId) async {
    final response = await http.get(Uri.parse('$_base/admin/company/$companyId/products/'), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) return BaseService.decodeJson(response);
    throw Exception('Failed to fetch company products');
  }

  static Future<List<Map<String, dynamic>>> fetchAdminSuppliers({int? companyId, int? connected}) async {
    String url = '$_base/admin/suppliers/';
    final queryParams = <String>[];
    if (companyId != null) queryParams.add('company_id=$companyId');
    if (connected != null) queryParams.add('connected=$connected');
    if (queryParams.isNotEmpty) {
      url += '?${queryParams.join('&')}';
    }
    final response = await http.get(Uri.parse(url), headers: await BaseService.authenticatedHeaders());
    if (response.statusCode == 200) return BaseService.decodeJsonList(response);
    throw Exception('Failed to fetch admin suppliers');
  }
}

