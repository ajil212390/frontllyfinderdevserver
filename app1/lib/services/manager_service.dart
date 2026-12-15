import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_service.dart';

class ManagerService {
  static String get _base => BaseService.baseUrl;

  static Future<Map<String, dynamic>> registerSupplierManager({
    required int supplierUserId,
    required String managerName,
    required String managerUsername,
    required String managerPassword,
    String managerPhone = '',
    String managerArea = '',
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/supplier/managers/register/'),
        headers: BaseService.jsonHeaders,
        body: jsonEncode({
          'supplier_user_id': supplierUserId,
          'manager_name': managerName,
          'manager_username': managerUsername,
          'manager_password': managerPassword,
          'manager_phone': managerPhone,
          'manager_area': managerArea,
        }),
      ).timeout(const Duration(seconds: 15));
      final body = BaseService.decodeJson(response);
      if (response.statusCode == 201) return {'success': true, ...body};
      return {'success': false, 'error': body['error'] ?? 'Registration failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> loginSupplierManager({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/supplier/managers/login/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({'username': username, 'password': password}),
    ).timeout(const Duration(seconds: 15));
    final body = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      await BaseService.storeAccessToken(body['access_token']?.toString());
      return body;
    }
    throw Exception(body['error'] ?? 'Login failed');
  }

  static Future<List<dynamic>> fetchSupplierManagers(int supplierUserId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/head/$supplierUserId/managers/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> fetchManagerDashboard(int managerId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/managers/$managerId/dashboard/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<bool> deleteSupplierManager(int managerId) async {
    try {
      final response = await http
          .delete(Uri.parse('$_base/supplier/managers/$managerId/delete/'))
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}
