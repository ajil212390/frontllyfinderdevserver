import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_service.dart';

class ExecutiveService {
  static String get _base => BaseService.baseUrl;

  static Future<Map<String, dynamic>> loginSupplierExecutive({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/supplier/executives/login/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({'username': username, 'password': password}),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      final data = BaseService.decodeJson(response);
      final token = (data['access_token'] ??
              data['token'] ??
              data['access'] ??
              data['accessToken'] ??
              data['key'])
          ?.toString();
      if (token != null && token.isNotEmpty) {
        await BaseService.storeAccessToken(token);
      }
      return data;
    }
    throw Exception('Failed to login executive: ${response.body}');
  }

  static Future<Map<String, dynamic>> registerSupplierExecutive({
    required int managerId,
    required String name,
    required String username,
    required String password,
    required String phone,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/supplier/executives/register/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'manager_id': managerId,
        'executive_name': name,
        'name': name,
        'executive_username': username,
        'username': username,
        'executive_password': password,
        'password': password,
        'executive_phone': phone,
        'phone': phone,
      }),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200 || response.statusCode == 201) {
      return BaseService.decodeJson(response);
    }
    throw Exception('Failed to register executive: ${response.body}');
  }

  static Future<List<dynamic>> fetchSupplierExecutives(int managerId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/manager/$managerId/executives/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<bool> allocateCompanyToExecutive({
    required int executiveId,
    required List<int> companyIds,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/supplier/executives/allocate/'),
        headers: BaseService.jsonHeaders,
        body: jsonEncode({'executive_id': executiveId, 'company_ids': companyIds}),
      ).timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<List<dynamic>> fetchAllocatedCompanies(int executiveId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/executives/$executiveId/companies/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<bool> placeExecutiveOrder({
    required int executiveId,
    required int companyId,
    required int supplierId,
    required List<Map<String, dynamic>> items,
    required double? latitude,
    required double? longitude,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/supplier/executives/order/'),
        headers: BaseService.jsonHeaders,
        body: jsonEncode({
          'executive_id': executiveId,
          'company_id': companyId,
          'supplier_id': supplierId,
          'items': items,
          'latitude': latitude,
          'longitude': longitude,
        }),
      ).timeout(const Duration(seconds: 20));
      return response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  static Future<List<dynamic>> fetchSupplierManagerOrders(int managerId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/manager/$managerId/orders-list/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> fetchAllSupplierFieldOrders(int supplierUserId) async {
    // 1. Try direct supplier endpoints
    final endpoints = [
      '$_base/supplier/$supplierUserId/orders/',
      '$_base/supplier/$supplierUserId/field-orders/',
      '$_base/supplier/orders/?supplier_id=$supplierUserId',
      '$_base/supplier/head/$supplierUserId/orders/',
    ];

    for (final url in endpoints) {
      try {
        final response = await http
            .get(Uri.parse(url), headers: await BaseService.authenticatedHeaders())
            .timeout(const Duration(seconds: 4));
        if (response.statusCode == 200) {
          final data = BaseService.decodeJson(response);
          if (data is List && data.isNotEmpty) {
            return data;
          } else if (data is Map && data['orders'] is List && (data['orders'] as List).isNotEmpty) {
            return data['orders'];
          }
        }
      } catch (_) {}
    }

    // 2. Fetch all managers for this supplier and aggregate orders from all their executives
    final allOrders = <dynamic>[];
    final seenOrderIds = <dynamic>{};

    try {
      final managers = await fetchSupplierManagers(supplierUserId);
      for (final m in managers) {
        final mId = m['manager_id'] is int
            ? m['manager_id'] as int
            : int.tryParse(m['manager_id']?.toString() ?? '');
        final mName = (m['manager_name'] ?? m['name'] ?? '').toString();
        if (mId != null) {
          final managerOrders = await fetchSupplierManagerOrders(mId);
          for (final ord in managerOrders) {
            if (ord is Map) {
              final ordMap = Map<String, dynamic>.from(ord);
              if (mName.isNotEmpty && !ordMap.containsKey('manager_name')) {
                ordMap['manager_name'] = mName;
              }
              final oId = ordMap['id'] ?? ordMap['order_id'];
              if (oId == null || seenOrderIds.add(oId)) {
                allOrders.add(ordMap);
              }
            }
          }
        }
      }
    } catch (_) {}

    return allOrders;
  }

  static Future<List<dynamic>> fetchManagerConnectedCompanies(int managerId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/manager/$managerId/connected-companies/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> fetchExecutiveOrders(int executiveId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/executives/$executiveId/orders/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<bool> updateExecutiveOrderStatus(int orderId, String status) async {
    final urls = [
      '$_base/supplier/manager/orders/$orderId/status/',
      '$_base/supplier/executives/orders/$orderId/status/',
      '$_base/supplier/executives/order/$orderId/status/',
      '$_base/supplier/orders/$orderId/status/',
      '$_base/supplier/orders/$orderId/approve/',
      '$_base/supplier/manager/orders/$orderId/approve/',
      '$_base/chat/messages/$orderId/status/',
      '$_base/chat/orders/$orderId/status/',
      '$_base/orders/$orderId/status/',
      '$_base/orders/status/$orderId/',
    ];

    for (final url in urls) {
      try {
        final response = await http.post(
          Uri.parse(url),
          headers: BaseService.jsonHeaders,
          body: jsonEncode({'status': status, 'order_id': orderId}),
        ).timeout(const Duration(seconds: 3));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return true;
        }
      } catch (_) {}
    }

    for (final url in urls.take(4)) {
      try {
        final response = await http.patch(
          Uri.parse(url),
          headers: BaseService.jsonHeaders,
          body: jsonEncode({'status': status, 'order_id': orderId}),
        ).timeout(const Duration(seconds: 3));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return true;
        }
      } catch (_) {}
    }

    return false;
  }

  static final Map<int, Map<String, dynamic>> _supplierExecutiveCache = {};

  static Future<Map<String, dynamic>?> getExecutiveForSupplier(int supplierUserId) async {
    if (_supplierExecutiveCache.containsKey(supplierUserId)) {
      return _supplierExecutiveCache[supplierUserId];
    }
    try {
      final managers = await fetchSupplierManagers(supplierUserId);
      for (final m in managers) {
        final mId = m['manager_id'] is int ? m['manager_id'] as int : int.tryParse(m['manager_id']?.toString() ?? '');
        if (mId != null) {
          final execs = await fetchSupplierExecutives(mId);
          if (execs.isNotEmpty) {
            final exec = Map<String, dynamic>.from(execs.first);
            _supplierExecutiveCache[supplierUserId] = exec;
            return exec;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<List<dynamic>> fetchSupplierManagers(int supplierUserId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/supplier/head/$supplierUserId/managers/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<bool> deleteSupplierExecutive(int executiveId) async {
    try {
      final response = await http
          .delete(Uri.parse('$_base/supplier/executives/$executiveId/delete/'))
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> deleteExecutiveOrders(List<int> orderIds) async {
    if (orderIds.isEmpty) return true;
    for (final id in orderIds) {
      await deleteExecutiveOrder(id);
    }
    return true;
  }

  static Future<bool> deleteExecutiveOrder(int orderId) async {
    final urls = [
      '$_base/supplier/orders/$orderId/delete/',
      '$_base/supplier/orders/$orderId/',
      '$_base/supplier/executives/orders/$orderId/delete/',
      '$_base/supplier/executives/orders/$orderId/',
      '$_base/supplier/manager/orders/$orderId/delete/',
      '$_base/chat/messages/$orderId/delete/',
      '$_base/chat/orders/$orderId/delete/',
      '$_base/orders/$orderId/delete/',
      '$_base/orders/$orderId/',
    ];

    for (final url in urls) {
      try {
        final response = await http
            .delete(Uri.parse(url), headers: BaseService.jsonHeaders)
            .timeout(const Duration(seconds: 4));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return true;
        }
      } catch (_) {}
    }

    final postUrls = [
      '$_base/supplier/orders/delete/',
      '$_base/supplier/executives/orders/delete/',
      '$_base/orders/delete/',
    ];
    for (final url in postUrls) {
      try {
        final response = await http
            .post(
              Uri.parse(url),
              headers: BaseService.jsonHeaders,
              body: jsonEncode({'order_id': orderId, 'order_ids': [orderId]}),
            )
            .timeout(const Duration(seconds: 4));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return true;
        }
      } catch (_) {}
    }

    return false;
  }
}
