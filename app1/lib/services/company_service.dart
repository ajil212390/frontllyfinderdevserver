import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'base_service.dart';

class CompanyService {
  static String get _base => BaseService.baseUrl;

  static Future<List<Map<String, dynamic>>> fetchCompanies() async {
    try {
      final response = await http.get(Uri.parse('$_base/companies/'), headers: await BaseService.authenticatedHeaders());
      if (response.statusCode == 200) {
        return BaseService.decodeJsonList(response);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> fetchCompanyById(int companyId) async {
    try {
      final response = await http.get(
        Uri.parse('$_base/companies/$companyId/'),
        headers: await BaseService.authenticatedHeaders(),
      );
      if (response.statusCode == 200) {
        final decoded = BaseService.decodeJson(response);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> fetchCompanyCategories() async {
    try {
      final response = await http.get(Uri.parse('$_base/companycategories/'), headers: await BaseService.authenticatedHeaders());
      if (response.statusCode == 200) {
        return BaseService.decodeJsonList(response);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Fetch gallery images ({id, url}) for a company.
  static Future<List<Map<String, dynamic>>> fetchCompanyImages(
      int companyId) async {
    try {
      final uri = Uri.parse('$_base/company/images/').replace(
        queryParameters: {'company_id': companyId.toString()},
      );
      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final decoded = BaseService.decodeJson(response);
        if (decoded is Map && decoded['images'] is List) {
          return (decoded['images'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  /// Upload one or more gallery images for the logged-in company.
  static Future<List<Map<String, dynamic>>> uploadCompanyImages({
    required List<String> filePaths,
  }) async {
    final uri = Uri.parse('$_base/company/images/');
    final authHeaders = await BaseService.authenticatedHeaders();
    final request = http.MultipartRequest('POST', uri);
    authHeaders.forEach((key, value) {
      if (key.toLowerCase() != 'content-type') {
        request.headers[key] = value;
      }
    });

    for (var i = 0; i < filePaths.length; i++) {
      final path = filePaths[i];
      if (path.trim().isEmpty) continue;
      final xFile = XFile(path);
      final bytes = await xFile.readAsBytes();
      final name =
          xFile.name.isNotEmpty ? xFile.name : 'company_photo_${i + 1}.jpg';
      request.files.add(
        http.MultipartFile.fromBytes('images', bytes, filename: name),
      );
    }

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      if (data is Map && data['images'] is List) {
        return (data['images'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return [];
    }
    throw Exception(
      (data is Map ? data['error'] : null) ?? 'Failed to upload company photos',
    );
  }

  /// Delete a single gallery image owned by the logged-in company.
  static Future<List<Map<String, dynamic>>> deleteCompanyImage(
      int imageId) async {
    final uri = Uri.parse('$_base/company/images/$imageId/');
    final response = await http
        .delete(uri, headers: await BaseService.authenticatedHeaders())
        .timeout(const Duration(seconds: 12));
    final data = BaseService.decodeJson(response);
    if (response.statusCode == 200) {
      if (data is Map && data['images'] is List) {
        return (data['images'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return [];
    }
    throw Exception(
      (data is Map ? data['error'] : null) ?? 'Failed to remove photo',
    );
  }
}
