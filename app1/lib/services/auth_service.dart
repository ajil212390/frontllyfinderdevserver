import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:shared_preferences/shared_preferences.dart';
import 'base_service.dart';

class AuthService {
  static String get _base => BaseService.baseUrl;

  static Future<Map<String, dynamic>> registerUser({
    required String name,
    required String email,
    required String password,
    required String companyName,
    required String companyPhone,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/register/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'username': name,
        'useremail': email,
        'userpassword': password,
        'companyname': companyName,
        'companyphonenumber': companyPhone,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 201) {
      await BaseService.storeAccessToken(data['access_token']?.toString());
      return data;
    }
    throw Exception(data['error'] ?? 'Registration failed');
  }

  static Future<Map<String, dynamic>> loginUser({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/login/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'username': username,
        'userpassword': password,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      await BaseService.storeAccessToken(data['access_token']?.toString());
      return data;
    }
    throw Exception(data['error'] ?? 'Login failed');
  }

  static Future<Map<String, dynamic>> registerEndUser({
    required String username,
    required String password,
    String? email,
    String? phone,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/register-enduser/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'endusername': username,
        'enduserpassword': password,
        if (email != null && email.isNotEmpty) 'enduseremail': email,
        if (phone != null && phone.isNotEmpty) 'enduserphone': phone,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 201) {
      await BaseService.storeAccessToken(data['access_token']?.toString());
      return data;
    }
    throw Exception(data['error'] ?? 'Registration failed');
  }

  static Future<Map<String, dynamic>> loginEndUser({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/login-enduser/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'endusername': username,
        'enduserpassword': password,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      await BaseService.storeAccessToken(data['access_token']?.toString());
      return data;
    }
    throw Exception(data['error'] ?? 'Login failed');
  }

  static Future<int?> getOrCreateEndUserForCompany({
    int? companyId,
    required String companyName,
    required String companyPhone,
    String? companyEmail,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final normalizedName = companyName.toLowerCase().trim();
      final cacheKey = 'company_enduser_id_$normalizedName';
      final cachedId = prefs.getInt(cacheKey);
      if (cachedId != null && cachedId > 0) {
        return cachedId;
      }

      if (companyId != null || normalizedName.isNotEmpty) {
        try {
          final res = await http.post(
            Uri.parse('$_base/chat/company-buyer-profile/'),
            headers: await BaseService.authenticatedHeaders(),
            body: jsonEncode({
              if (companyId != null) 'company_id': companyId,
              'company_name': companyName,
              if (companyPhone.isNotEmpty) 'company_phone': companyPhone,
              if (companyEmail != null && companyEmail.isNotEmpty)
                'company_email': companyEmail,
            }),
          ).timeout(const Duration(seconds: 10));
          if (res.statusCode == 200) {
            final data = BaseService.decodeJson(res);
            final rawId = data['enduser_id'];
            final intParsed = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
            if (intParsed != null && intParsed > 0) {
              await prefs.setInt(cacheKey, intParsed);
              await prefs.setInt('company_buyer_enduser_id', intParsed);
              return intParsed;
            }
          }
        } catch (_) {}
      }

    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> registerSupplier({
    required String supplierName,
    required String username,
    required String password,
    String? phone,
    String? email,
    String? address,
    String? gstNumber,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/register-supplier/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'suppliername': supplierName,
        'supplierusername': username,
        'supplieruserpassword': password,
        if (phone != null && phone.isNotEmpty) 'supplieruserphone': phone,
        if (email != null && email.isNotEmpty) 'supplieruseremail': email,
        if (address != null && address.isNotEmpty) 'supplieruseraddress': address,
        if (gstNumber != null && gstNumber.isNotEmpty)
          'supplierusergstnumber': gstNumber,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 201) {
      await BaseService.storeAccessToken(data['access_token']?.toString());
      return data;
    }
    throw Exception(data['error'] ?? 'Supplier registration failed');
  }

  static Future<Map<String, dynamic>> loginSupplier({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/login-supplier/'),
      headers: BaseService.jsonHeaders,
      body: jsonEncode({
        'supplierusername': username,
        'supplieruserpassword': password,
        'phone': username,
        'supplieruserphone': username,
        'username': username,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      await BaseService.storeAccessToken(data['access_token']?.toString());
      return data;
    }
    throw Exception(data['error'] ?? 'Login failed');
  }

  static Future<Map<String, dynamic>> updateCompany({
    required int userId,
    String? companyName,
    String? companyPhone,
    String? companyGstNumber,
    int? companyCategoryId,
    String? logoFilePath,
    bool removeLogo = false,
  }) async {
    final uri = Uri.parse('$_base/update-company/');
    final authHeaders = await BaseService.authenticatedHeaders();

    if (logoFilePath != null && logoFilePath.isNotEmpty) {
      final request = http.MultipartRequest('POST', uri);
      authHeaders.forEach((key, value) {
        if (key.toLowerCase() != 'content-type') {
          request.headers[key] = value;
        }
      });
      request.fields['userid'] = userId.toString();
      if (companyName != null) request.fields['companyname'] = companyName;
      if (companyPhone != null) {
        request.fields['companyphonenumber'] = companyPhone;
      }
      if (companyGstNumber != null) {
        request.fields['companygstnumber'] = companyGstNumber;
      }
      if (companyCategoryId != null) {
        request.fields['company_category_id'] = companyCategoryId.toString();
      }

      final xFile = XFile(logoFilePath);
      final bytes = await xFile.readAsBytes();
      final name = xFile.name.isNotEmpty ? xFile.name : 'company_logo.jpg';
      request.files.add(
        http.MultipartFile.fromBytes('companylogo', bytes, filename: name),
      );

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      final data = BaseService.decodeJson(response);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data);
      throw Exception(data['error'] ?? 'Update failed');
    }

    final Map<String, dynamic> body = {'userid': userId};
    if (companyName != null) body['companyname'] = companyName;
    if (companyPhone != null) body['companyphonenumber'] = companyPhone;
    if (companyGstNumber != null) body['companygstnumber'] = companyGstNumber;
    if (companyCategoryId != null) body['company_category_id'] = companyCategoryId;
    if (removeLogo) body['remove_logo'] = true;
    final response = await http.post(
      uri,
      headers: authHeaders,
      body: jsonEncode(body),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Update failed');
  }

  static Future<Map<String, dynamic>?> fetchSupplierProfile({
    int? supplierUserId,
  }) async {
    try {
      final uri = Uri.parse('$_base/update-supplier-profile/').replace(
        queryParameters: supplierUserId != null
            ? {'supplier_user_id': supplierUserId.toString()}
            : null,
      );
      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final data = BaseService.decodeJson(response);
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> updateSupplierProfile({
    int? supplierUserId,
    String? supplierName,
    String? phone,
    String? email,
    String? address,
    String? gstNumber,
    String? logoFilePath,
    bool removeLogo = false,
  }) async {
    final uri = Uri.parse('$_base/update-supplier-profile/');
    final authHeaders = await BaseService.authenticatedHeaders();

    if (logoFilePath != null && logoFilePath.isNotEmpty) {
      final request = http.MultipartRequest('POST', uri);
      authHeaders.forEach((key, value) {
        if (key.toLowerCase() != 'content-type') {
          request.headers[key] = value;
        }
      });
      if (supplierUserId != null && supplierUserId > 0) {
        request.fields['supplier_user_id'] = supplierUserId.toString();
      }
      if (supplierName != null) request.fields['suppliername'] = supplierName;
      if (phone != null) request.fields['supplieruserphone'] = phone;
      if (email != null) request.fields['supplieruseremail'] = email;
      if (address != null) request.fields['supplieruseraddress'] = address;
      if (gstNumber != null) {
        request.fields['supplierusergstnumber'] = gstNumber;
      }

      final xFile = XFile(logoFilePath);
      final bytes = await xFile.readAsBytes();
      final name = xFile.name.isNotEmpty ? xFile.name : 'supplier_logo.jpg';
      request.files.add(
        http.MultipartFile.fromBytes('supplierlogo', bytes, filename: name),
      );

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      final data = BaseService.decodeJson(response);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data);
      throw Exception(data['error'] ?? 'Update failed');
    }

    final Map<String, dynamic> body = {};
    if (supplierUserId != null && supplierUserId > 0) {
      body['supplier_user_id'] = supplierUserId;
    }
    if (supplierName != null) body['suppliername'] = supplierName;
    if (phone != null) body['supplieruserphone'] = phone;
    if (email != null) body['supplieruseremail'] = email;
    if (address != null) body['supplieruseraddress'] = address;
    if (gstNumber != null) body['supplierusergstnumber'] = gstNumber;
    if (removeLogo) body['remove_logo'] = true;

    final response = await http.post(
      uri,
      headers: authHeaders,
      body: jsonEncode(body),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return Map<String, dynamic>.from(data);
    throw Exception(data['error'] ?? 'Update failed');
  }

  static Future<Map<String, dynamic>> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await http.post(
      Uri.parse('$_base/change-password/'),
      headers: await BaseService.authenticatedHeaders(),
      body: jsonEncode({
        'userid': userId,
        'current_password': currentPassword,
        'new_password': newPassword,
      }),
    );
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(data['error'] ?? 'Change password failed');
  }

  static Future<List<Map<String, dynamic>>> fetchEndUserStoreBillsSummary(int enduserId) async {
    final response = await http.get(
      Uri.parse('$_base/enduser/$enduserId/store-bills-summary/'),
      headers: BaseService.jsonHeaders,
    );
    if (response.statusCode == 200) {
      return BaseService.decodeJsonList(response);
    }
    return [];
  }
}
