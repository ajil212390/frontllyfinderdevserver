import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:http/http.dart' as http;
import 'base_service.dart';

class ChatService {
  static String get _base => BaseService.baseUrl;

  static Future<List<dynamic>> getCompanyConversations(int companyId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/conversations/company/$companyId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getCompanyExecutiveConversations(int companyId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/conversations/company/$companyId/executives/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getSupplierDirectConversations(int supplierUserId) async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/chat/conversations/supplier/$supplierUserId/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<List<dynamic>> getEndUserConversations(int enduserId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/conversations/enduser/$enduserId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getExecutiveConversations(int executiveId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/conversations/executive/$executiveId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getConversationMessages(int conversationId, {String? senderType, bool markRead = true}) async {
    try {
      final queryParams = <String, String>{};
      if (senderType != null && senderType.isNotEmpty) {
        queryParams['sender_type'] = senderType;
      }
      if (!markRead) {
        queryParams['mark_read'] = 'false';
      }
      final base = '$_base/chat/$conversationId/messages/';
      final uri = queryParams.isNotEmpty
          ? Uri.parse(base).replace(queryParameters: queryParams)
          : Uri.parse(base);
      final response = await http.get(uri, headers: await BaseService.authenticatedHeaders()).timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getConversationDetails({
    int? conversationId,
    int? companyId,
    int? enduserId,
    int? executiveId,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (companyId != null && companyId > 0) queryParams['company_id'] = companyId.toString();
      if (enduserId != null && enduserId > 0) queryParams['enduser_id'] = enduserId.toString();
      if (executiveId != null && executiveId > 0) queryParams['executive_id'] = executiveId.toString();

      final baseUri = (conversationId != null && conversationId > 0)
          ? '$_base/chat/conversations/$conversationId/details/'
          : '$_base/chat/conversations/details/';

      final uri = Uri.parse(baseUri).replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
      final response = await http.get(uri, headers: await BaseService.authenticatedHeaders()).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = BaseService.decodeJson(response);
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<int?> sendChatMessage({
    required int companyId,
    int? enduserId,
    int? executiveId,
    int? supplierUserId,
    required String senderType,
    int? conversationId,
    String? textContent,
    String? audioFilePath,
    String? imageFilePath,
    int? duration,
    String? waveform,
  }) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse('$_base/chat/send/'));
      final authHeaders = await BaseService.authenticatedHeaders();
      if (authHeaders['Authorization'] case final authorization?) {
        request.headers['Authorization'] = authorization;
      }
      request.fields['company_id'] = companyId.toString();
      if (enduserId != null && enduserId > 0) {
        request.fields['enduser_id'] = enduserId.toString();
      }
      if (executiveId != null && executiveId > 0) {
        request.fields['executive_id'] = executiveId.toString();
      }
      if (supplierUserId != null && supplierUserId > 0) {
        request.fields['supplier_user_id'] = supplierUserId.toString();
      }
      request.fields['sender_type'] = senderType;
      if (conversationId != null && conversationId > 0) {
        request.fields['conversation_id'] = conversationId.toString();
      }
      if (textContent != null && textContent.trim().isNotEmpty) {
        request.fields['text_content'] = textContent.trim();
      }
      if (audioFilePath != null && audioFilePath.isNotEmpty) {
        if (kIsWeb || audioFilePath.startsWith('blob:') || audioFilePath.startsWith('http') || audioFilePath.startsWith('data:')) {
          final xFile = XFile(audioFilePath);
          final bytes = await xFile.readAsBytes();
          request.files.add(http.MultipartFile.fromBytes(
            'audio_file',
            bytes,
            filename: 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
          ));
        } else {
          final file = File(audioFilePath);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            final name = audioFilePath.split(Platform.pathSeparator).last;
            request.files.add(http.MultipartFile.fromBytes(
              'audio_file',
              bytes,
              filename: name.isNotEmpty ? name : 'voice.m4a',
            ));
          }
        }
      }
      if (imageFilePath != null && imageFilePath.isNotEmpty) {
        if (imageFilePath.startsWith('data:')) {
          final data = UriData.parse(imageFilePath);
          final bytes = data.contentAsBytes();
          request.files.add(http.MultipartFile.fromBytes('image_file', bytes, filename: 'upload.png'));
        } else if (kIsWeb || imageFilePath.startsWith('blob:')) {
          final xFile = XFile(imageFilePath);
          final bytes = await xFile.readAsBytes();
          request.files.add(http.MultipartFile.fromBytes(
            'image_file',
            bytes,
            filename: xFile.name.isNotEmpty ? xFile.name : 'upload.jpg',
          ));
        } else {
          final file = File(imageFilePath);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            final name = imageFilePath.split(Platform.pathSeparator).last;
            request.files.add(http.MultipartFile.fromBytes(
              'image_file',
              bytes,
              filename: name.isNotEmpty ? name : 'upload.jpg',
            ));
          }
        }
      }
      if (duration != null) request.fields['duration'] = duration.toString();
      if (waveform != null) request.fields['waveform'] = waveform;

      var streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final json = jsonDecode(response.body);
        if (json is Map && json.containsKey('conversation_id')) {
          final cId = json['conversation_id'];
          return cId is int ? cId : int.tryParse(cId?.toString() ?? '');
        }
        return conversationId;
      } else {
        dynamic errJson;
        try {
          errJson = jsonDecode(response.body);
        } catch (_) {}
        final errMsg = (errJson is Map ? (errJson['error'] ?? errJson['message']) : null) ??
            'Error ${response.statusCode}: ${response.body}';
        throw Exception(errMsg);
      }
    } catch (e) {
      rethrow;
    }
  }

  static Future<bool> sendOrderMessage({
    required int companyId,
    int? enduserId,
    int? executiveId,
    int? conversationId,
    required List<Map<String, dynamic>> cartItems,
    int? buyerCompanyId,
    String? note,
    String? senderType,
  }) async {
    try {
      final body = <String, dynamic>{
        'company_id': companyId,
        'cart_items': cartItems,
      };
      if (enduserId != null && enduserId > 0) {
        body['enduser_id'] = enduserId;
      }
      if (executiveId != null && executiveId > 0) {
        body['executive_id'] = executiveId;
      }
      if (conversationId != null && conversationId > 0) {
        body['conversation_id'] = conversationId;
      }
      if (buyerCompanyId != null && buyerCompanyId > 0) {
        body['buyer_company_id'] = buyerCompanyId;
      }
      if (note != null && note.trim().isNotEmpty) {
        body['note'] = note.trim();
      }
      if (senderType != null && senderType.isNotEmpty) {
        body['sender_type'] = senderType;
      }
      final response = await http.post(
        Uri.parse('$_base/chat/send-order/'),
        headers: await BaseService.authenticatedHeaders(),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 20));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> getOrCreateCompanyBuyerProfile({
    required int companyId,
    String? companyName,
  }) async {
    try {
      final payload = <String, dynamic>{'company_id': companyId};
      if (companyName != null && companyName.isNotEmpty) {
        payload['company_name'] = companyName;
      }
      final response = await http.post(
        Uri.parse('$_base/chat/company-buyer-profile/'),
        headers: await BaseService.authenticatedHeaders(),
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return BaseService.decodeJson(response);
      }
    } catch (_) {}
    return null;
  }

  static Future<List<dynamic>> getSupplierMonitoredConversations(int supplierUserId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/supplier-monitor/$supplierUserId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getManagerMonitoredConversations(int managerId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/manager-monitor/$managerId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<bool> deleteChatMessage(int messageId, {String? senderType}) async {
    try {
      final uri = Uri.parse('$_base/chat/messages/$messageId/delete/').replace(
        queryParameters: senderType != null ? {'sender_type': senderType} : null,
      );
      final response = await http.delete(uri, headers: await BaseService.authenticatedHeaders()).timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> updateOrderStatus(int messageId, String status) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/chat/messages/$messageId/status/'),
        headers: await BaseService.authenticatedHeaders(),
        body: jsonEncode({'status': status}),
      ).timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> deleteConversations(List<int> conversationIds) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/chat/conversations/delete/'),
        headers: await BaseService.authenticatedHeaders(),
        body: jsonEncode({'conversation_ids': conversationIds}),
      ).timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<List<dynamic>> fetchEnduserOrders(int enduserId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/orders/enduser/$enduserId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> fetchCompanyOrders(int companyId) async {
    try {
      final response = await http
          .get(Uri.parse('$_base/chat/orders/company/$companyId/'), headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) return BaseService.decodeJson(response);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> fetchEndUserWallet(int enduserId, {int? companyId}) async {
    try {
      final uri = companyId != null && companyId > 0
          ? Uri.parse('$_base/enduser/wallet/$enduserId/?company_id=$companyId')
          : Uri.parse('$_base/enduser/wallet/$enduserId/');
      final response = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> fetchCompanyWallet(int companyId) async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/company/wallet/$companyId/'),
            headers: await BaseService.authenticatedHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static dynamic _tryDecode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> confirmOrderBill(int messageId, {int? requiredCoins}) async {
    try {
      final body = <String, dynamic>{};
      if (requiredCoins != null) {
        body['required_coins'] = requiredCoins;
      }
      final response = await http.post(
        Uri.parse('$_base/chat/messages/$messageId/confirm-bill/'),
        headers: await BaseService.authenticatedHeaders(),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = _tryDecode(response.body);
        if (data is Map<String, dynamic>) return data;
        return {'success': true};
      } else {
        final err = _tryDecode(response.body);
        final msg = (err is Map<String, dynamic>) ? err['error'] : null;
        return {'success': false, 'error': msg ?? 'Server returned status ${response.statusCode}'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> completeOrderDelivery(int messageId) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/chat/messages/$messageId/complete-delivery/'),
        headers: await BaseService.authenticatedHeaders(),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = _tryDecode(response.body);
        if (data is Map<String, dynamic>) return data;
        return {'success': true};
      } else {
        final err = _tryDecode(response.body);
        final msg = (err is Map<String, dynamic>) ? err['error'] : null;
        return {'success': false, 'error': msg ?? 'Server returned status ${response.statusCode}'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<bool> toggleTrustedCustomer(int enduserId) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/company/customers/$enduserId/toggle-trusted/'),
        headers: await BaseService.authenticatedHeaders(),
      ).timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> companyPackOrder(int messageId) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/chat/messages/$messageId/pack-order/'),
        headers: await BaseService.authenticatedHeaders(),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = _tryDecode(response.body);
        if (data is Map<String, dynamic>) return data;
        return {'success': true};
      } else {
        final err = _tryDecode(response.body);
        final msg = (err is Map<String, dynamic>) ? err['error'] : null;
        return {'success': false, 'error': msg ?? 'Server returned status ${response.statusCode}'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> forfeitOrderCoins(int messageId) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/chat/messages/$messageId/forfeit-coins/'),
        headers: await BaseService.authenticatedHeaders(),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        final err = jsonDecode(response.body);
        return {'success': false, 'error': err['error'] ?? 'Failed to forfeit coins'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> rechargeEndUserWallet(int enduserId, int amount) async {
    try {
      final response = await http.post(
        Uri.parse('$_base/enduser/wallet/$enduserId/recharge/'),
        headers: await BaseService.authenticatedHeaders(),
        body: jsonEncode({'amount': amount}),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        final err = jsonDecode(response.body);
        return {'success': false, 'error': err['error'] ?? 'Recharge failed'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }
}
