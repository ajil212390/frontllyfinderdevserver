import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/commitment.dart';
import 'base_service.dart';
import 'admin_service.dart';
import 'supplier_service.dart';
import 'wallet_service.dart';

class CommitmentService {
  static String get _base => BaseService.baseUrl;
  static const String _prefKeyPrefix = 'bill_commitments_';

  /// Save a new commitment / due date extension
  static Future<BillCommitment> saveCommitment({
    required String billNo,
    int? billId,
    int? companyId,
    int? supplierId,
    bool chargeCompanyWallet = false,
    required String previousDueDate,
    required String newDueDate,
    required int extensionDays,
    required String narration,
  }) async {
    final payload = {
      'bill_no': billNo,
      'bill_id': ?billId,
      'company_id': ?companyId,
      'supplier_id': ?supplierId,
      'charge_company_wallet': chargeCompanyWallet,
      'previous_due_date': previousDueDate,
      'new_due_date': newDueDate,
      'extension_days': extensionDays,
      'narration': narration,
      'created_at': DateTime.now().toIso8601String(),
    };

    final response = await http
        .post(
          Uri.parse('$_base/supplier/bills/commitments/'),
          headers: await BaseService.authenticatedHeaders(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errorData = BaseService.decodeJson(response);
      throw Exception(errorData is Map<String, dynamic>
          ? errorData['error'] ?? 'Commitment was not accepted by the server.'
          : 'Commitment was not accepted by the server.');
    }

    final responseData = BaseService.decodeJson(response);
    if (responseData is! Map<String, dynamic> ||
        (responseData['id'] == null && responseData['commitment_id'] == null)) {
      throw Exception('The server returned an invalid commitment response.');
    }
    final normalized = <String, dynamic>{
      ...responseData,
      'id': responseData['id'] ?? responseData['commitment_id'],
    };
    final commitment = BillCommitment.fromJson(normalized);
    await _saveLocalCommitment(billNo, commitment);
    return commitment;
  }

  /// Fetch commitment roadmap / history for a given bill number
  static Future<List<BillCommitment>> fetchBillCommitments(String billNo, {int? billId}) async {
    final cleanBillNo = billNo.trim();
    if (cleanBillNo.isEmpty) return [];

    List<BillCommitment> remoteCommitments = [];

    // Try backend fetch
    final endpoints = [
      '$_base/supplier/bills/$cleanBillNo/commitments/',
      '$_base/commitments/?bill_no=$cleanBillNo',
      if (billId != null) '$_base/supplier/bills/$billId/commitments/',
    ];

    for (final url in endpoints) {
      try {
        final response = await http
            .get(Uri.parse(url), headers: await BaseService.authenticatedHeaders())
            .timeout(const Duration(seconds: 4));
        if (response.statusCode == 200) {
          final data = BaseService.decodeJson(response);
          if (data is List) {
            remoteCommitments = data.map((e) => BillCommitment.fromJson(e as Map<String, dynamic>)).toList();
            if (remoteCommitments.isNotEmpty) break;
          }
        }
      } catch (_) {}
    }

    // Also load local commitments and merge
    final localList = await _loadLocalCommitments(cleanBillNo);
    
    // Merge by id / timestamp
    final combined = <int, BillCommitment>{};
    for (final item in remoteCommitments) {
      combined[item.id] = item;
    }
    for (final item in localList) {
      combined[item.id] = item;
    }

    final result = combined.values.toList();
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// Parse flexible date formats: YYYY-MM-DD, DD-MM-YYYY, DD/MM/YYYY, ISO8601
  static DateTime? parseFlexibleDate(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    if (s.isEmpty || s == '-' || s == 'null') return null;
    final direct = DateTime.tryParse(s);
    if (direct != null) return direct;
    final parts = s.split(RegExp(r'[-/]'));
    if (parts.length == 3) {
      if (parts[0].length == 4) {
        // YYYY-MM-DD
        return DateTime.tryParse('${parts[0]}-${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}');
      } else if (parts[2].length == 4) {
        // DD-MM-YYYY
        return DateTime.tryParse('${parts[2]}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}');
      }
    }
    return null;
  }

  /// Fetch and aggregate all commitments for a company or supplier
  static Future<List<CommitmentItem>> fetchAggregatedCommitments({
    required int userId,
    required CommitmentMode mode,
    List<Map<String, dynamic>>? initialBills,
  }) async {
    List<Map<String, dynamic>> rawBills = [];
    if (initialBills != null && initialBills.isNotEmpty) {
      rawBills = List<Map<String, dynamic>>.from(initialBills);
    } else {
      try {
        if (mode == CommitmentMode.company) {
          final overview = await AdminService.fetchCustomerSupplierOverview(userId);
          final list = overview['supplier_bills'];
          if (list is List) {
            rawBills = List<Map<String, dynamic>>.from(list);
          }
        } else {
          final list = await SupplierService.fetchSupplierBills(userId);
          rawBills = List<Map<String, dynamic>>.from(list);
        }
      } catch (_) {}
    }

    // Filter: ONLY real purchase/sales bills (EXCLUDE debit notes, credit notes, returns, receipts, payments)
    final filteredBills = rawBills.where((b) {
      final type = (b['type'] ?? b['voucher_type'] ?? b['vouchertype'] ?? b['bill_type'] ?? '').toString().toLowerCase();
      final isExcluded = type.contains('debit') ||
          type.contains('credit') ||
          type.contains('return') ||
          type.contains('refund') ||
          type.contains('receipt') ||
          type.contains('payment') ||
          b['is_return'] == true ||
          b['is_note'] == true ||
          b['is_debit_note'] == true ||
          b['is_credit_note'] == true;
      return !isExcluded;
    }).toList();

    final items = <CommitmentItem>[];

    for (int i = 0; i < filteredBills.length; i++) {
      final b = filteredBills[i];
      final billNo = (b['bill_no'] ?? b['billno'] ?? b['supplierbillno'] ?? 'BILL-${b['id'] ?? (i + 1)}').toString().trim();
      final billId = b['id'] is int ? b['id'] as int : int.tryParse(b['id']?.toString() ?? '');
      
      final partyName = mode == CommitmentMode.company
          ? (b['supplier_name'] ?? b['suppliername'] ?? b['party_name'] ?? 'Supplier').toString()
          : (b['company_name'] ?? b['companyname'] ?? b['customer_name'] ?? 'Company').toString();

      final partyId = mode == CommitmentMode.company
          ? (b['supplier_id'] is int ? b['supplier_id'] as int : int.tryParse(b['supplier_id']?.toString() ?? ''))
          : (b['company_id'] is int ? b['company_id'] as int : int.tryParse(b['company_id']?.toString() ?? ''));

      final partyPhone = (b['phone'] ?? b['supplier_phone'] ?? b['company_phone'] ?? b['mobile'])?.toString();

      final invoiceDate = parseFlexibleDate(b['date'] ?? b['bill_date'] ?? b['invoice_date']);
      final serverDueDate = parseFlexibleDate(b['due_date'] ?? b['duedate']);
      final originalDueDate = parseFlexibleDate(b['original_due_date'] ?? b['due_date'] ?? b['duedate']);

      // Merge server commitments (authoritative) with local cached commitments without duplicating IDs
      final combined = <String, BillCommitment>{};
      try {
        final localHistory = await _loadLocalCommitments(billNo);
        for (final c in localHistory) {
          final key = c.id > 0 ? 'id_${c.id}' : 'loc_${c.createdAt}_${c.newDueDate}';
          combined[key] = c;
        }
      } catch (_) {}

      final rawCommits = b['commitments'];
      if (rawCommits is List) {
        for (final entry in rawCommits) {
          if (entry is Map<String, dynamic>) {
            final c = BillCommitment.fromJson(entry);
            final key = c.id > 0 ? 'id_${c.id}' : 'rem_${c.createdAt}_${c.newDueDate}';
            combined[key] = c;
          } else if (entry is Map) {
            final c = BillCommitment.fromJson(Map<String, dynamic>.from(entry));
            final key = c.id > 0 ? 'id_${c.id}' : 'rem_${c.createdAt}_${c.newDueDate}';
            combined[key] = c;
          }
        }
      }

      final history = combined.values.toList()
        ..sort((a, b) {
          final cmp = b.createdAt.compareTo(a.createdAt);
          return cmp != 0 ? cmp : b.id.compareTo(a.id);
        });

      DateTime? currentDue = serverDueDate;
      if (history.isNotEmpty) {
        for (final c in history) {
          final parsed = parseFlexibleDate(c.newDueDate);
          if (parsed != null) {
            if (currentDue == null || parsed.isAfter(currentDue)) {
              currentDue = parsed;
            }
            break;
          }
        }
      }

      currentDue ??= originalDueDate ?? invoiceDate ?? DateTime.now();

      final totalAmt = (b['amount'] as num?)?.toDouble() ?? double.tryParse(b['amount']?.toString() ?? '0') ?? 0.0;
      final paidAmt = (b['paid_amount'] as num?)?.toDouble() ?? double.tryParse(b['paid_amount']?.toString() ?? '0') ?? 0.0;
      final balanceAmt = (b['balance'] as num?)?.toDouble() ?? double.tryParse(b['balance']?.toString() ?? '') ?? (totalAmt - paidAmt);
      final narration = (b['narration'] ?? b['remarks'] ?? b['notes'] ?? '').toString();

      items.add(
        CommitmentItem(
          billNo: billNo,
          billId: billId,
          partyName: partyName,
          partyId: partyId,
          partyPhone: partyPhone,
          invoiceDate: invoiceDate,
          originalDueDate: originalDueDate,
          currentDueDate: currentDue,
          totalAmount: totalAmt,
          paidAmount: paidAmt,
          balance: balanceAmt,
          narration: narration,
          history: history,
          rawBill: b,
        ),
      );
    }

    // Sort by current due date ascending, then invoice date descending, then billId descending
    items.sort((a, b) {
      final cmp = a.currentDueDate.compareTo(b.currentDueDate);
      if (cmp != 0) return cmp;
      final dtA = a.invoiceDate ?? DateTime(2000);
      final dtB = b.invoiceDate ?? DateTime(2000);
      final dtCmp = dtB.compareTo(dtA);
      if (dtCmp != 0) return dtCmp;
      final idA = a.billId ?? 0;
      final idB = b.billId ?? 0;
      final idCmp = idB.compareTo(idA);
      if (idCmp != 0) return idCmp;
      return a.billNo.compareTo(b.billNo);
    });
    return items;
  }

  static Future<void> _saveLocalCommitment(String billNo, BillCommitment commitment) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefKeyPrefix${billNo.trim()}';
      final existingJson = prefs.getString(key);
      final list = <Map<String, dynamic>>[];
      if (existingJson != null && existingJson.isNotEmpty) {
        final decoded = jsonDecode(existingJson) as List<dynamic>;
        for (final e in decoded) {
          if (e is Map) {
            final map = Map<String, dynamic>.from(e);
            final existingId = map['id'];
            if (commitment.id > 0 && existingId == commitment.id) {
              continue;
            }
            list.add(map);
          }
        }
      }
      list.add(commitment.toJson());
      await prefs.setString(key, jsonEncode(list));
    } catch (_) {}
  }

  static Future<List<BillCommitment>> _loadLocalCommitments(String billNo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefKeyPrefix${billNo.trim()}';
      final jsonStr = prefs.getString(key);
      if (jsonStr == null || jsonStr.isEmpty) return [];
      final list = jsonDecode(jsonStr) as List<dynamic>;
      return list.map((e) => BillCommitment.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Clears all locally cached commitments from SharedPreferences
  static Future<void> clearAllLocalCommitments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefKeyPrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  /// B2B Commitment Due Date Extension Formula:
  /// - 1st Extension (count = 0): 10% of bill amount (e.g. ₹1000 -> 100 tokens)
  /// - 2nd Extension (count = 1): 11% of bill amount (e.g. ₹1000 -> 110 tokens)
  /// - 3rd Extension (count = 2): 12% of bill amount (e.g. ₹1000 -> 120 tokens)
  /// - Each subsequent extension increases by +1% (13%, 14%, 15%...).
  static double getEscalationRate(int existingExtensionCount) {
    final int count = existingExtensionCount < 0 ? 0 : existingExtensionCount;
    return (10 + count) / 100.0;
  }

  static int calcPremiumExtensionTokens({
    required double billAmount,
    required int existingExtensionCount,
  }) {
    if (billAmount <= 0) return 0;
    final double rate = getEscalationRate(existingExtensionCount);
    return (billAmount * rate).round();
  }

  /// Calculate Token cost for a due date extension.
  static int calcExtensionCoinCost(int extensionDays, int extensionCount, {double? billAmount}) {
    if (billAmount != null && billAmount > 0) {
      return calcPremiumExtensionTokens(
        billAmount: billAmount,
        existingExtensionCount: extensionCount,
      );
    }
    final int count = extensionCount < 0 ? 0 : extensionCount;
    final double rate = getEscalationRate(count);
    return (1000.0 * rate).round();
  }

  /// Get company premium token / coin balance for commitments
  static Future<int> getCompanyCoinBalance({
    int? companyId,
    TokenType tokenType = TokenType.premium,
  }) async {
    if (companyId != null && companyId > 0) {
      return await WalletService.getBalance(
        role: UserRole.company,
        id: companyId,
        tokenType: tokenType,
      );
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = tokenType == TokenType.premium ? 'company_premium_tokens_balance' : 'company_coins_balance';
      return prefs.getInt(key) ?? (tokenType == TokenType.premium ? 500 : 1000);
    } catch (_) {
      return tokenType == TokenType.premium ? 500 : 1000;
    }
  }

  /// Deduct company coins/tokens for commitment extension
  static Future<int> deductCompanyCoins(
    int amount, {
    int? companyId,
    TokenType tokenType = TokenType.premium,
  }) async {
    if (companyId != null && companyId > 0) {
      final current = await WalletService.getBalance(
        role: UserRole.company,
        id: companyId,
        tokenType: tokenType,
      );
      final updated = (current - amount).clamp(0, 999999);
      final prefs = await SharedPreferences.getInstance();
      final key = tokenType == TokenType.premium
          ? 'company_premium_tokens_$companyId'
          : 'company_coins_$companyId';
      await prefs.setInt(key, updated);
      return updated;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = tokenType == TokenType.premium ? 'company_premium_tokens_balance' : 'company_coins_balance';
      final current = prefs.getInt(key) ?? (tokenType == TokenType.premium ? 500 : 1000);
      final updated = (current - amount).clamp(0, 999999);
      await prefs.setInt(key, updated);
      return updated;
    } catch (_) {
      return 0;
    }
  }

  // ─── OTP-Based On-Field Extension ─────────────────────────────────────────

  /// Step 1: Request Django to generate an OTP and push it to the
  /// Company Store Owner's mobile app via FCM / in-app notification.
  ///
  /// Returns a map with:
  ///   { 'success': true, 'expires_in': 300, 'message': '...' }
  static Future<Map<String, dynamic>> requestExtensionOtp({
    required int companyId,
    required int supplierId,
    required int billId,
    required String billNo,
    required String newDueDate,
    required int extensionDays,
    required int tokenCost,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_base/commitments/request-extension-otp/'),
            headers: await BaseService.authenticatedHeaders(),
            body: jsonEncode({
              'company_id': companyId,
              'supplier_id': supplierId,
              'bill_id': billId,
              'bill_no': billNo,
              'new_due_date': newDueDate,
              'extension_days': extensionDays,
              'token_cost': tokenCost,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = BaseService.decodeJson(response);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {'success': true, ...?((data is Map<String, dynamic>) ? data : null)};
      }
      final errMsg = (data is Map<String, dynamic>)
          ? (data['error'] ?? data['detail'] ?? 'Could not send OTP')
          : 'Could not send OTP';
      return {'success': false, 'error': errMsg};
    } catch (e) {
      return {'success': false, 'error': 'Network error: $e'};
    }
  }

  /// Step 2: Verify the 4-digit OTP entered by the executive.
  /// On success, Django atomically:
  ///   • Deducts tokens from Company wallet
  ///   • Credits tokens to Supplier wallet
  ///   • Updates bill due date
  ///   • Creates BillCommitment history record
  ///   • Sends confirmation push notifications to both parties
  ///
  /// Returns a map with:
  ///   { 'success': true, 'new_due_date': '...', 'new_wallet_balance': 350 }
  static Future<Map<String, dynamic>> verifyAndExtend({
    required int companyId,
    required int supplierId,
    required int billId,
    required String billNo,
    required String otpCode,
    required String newDueDate,
    required int extensionDays,
    required int tokenCost,
    int? executiveId,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_base/commitments/verify-and-extend/'),
            headers: await BaseService.authenticatedHeaders(),
            body: jsonEncode({
              'company_id': companyId,
              'supplier_id': supplierId,
              'bill_id': billId,
              'bill_no': billNo,
              'otp_code': otpCode,
              'new_due_date': newDueDate,
              'extension_days': extensionDays,
              'token_cost': tokenCost,
              'executive_id': ?executiveId,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = BaseService.decodeJson(response);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {'success': true, ...?((data is Map<String, dynamic>) ? data : null)};
      }
      final errMsg = (data is Map<String, dynamic>)
          ? (data['error'] ?? data['detail'] ?? 'Invalid OTP or extension failed')
          : 'Invalid OTP or extension failed';
      return {'success': false, 'error': errMsg};
    } catch (e) {
      return {'success': false, 'error': 'Network error: $e'};
    }
  }

  /// Checks if there is an active, unexpired, unused Due Date Extension OTP for this company.
  /// Returns a map with { 'has_pending': true, 'otp': '1234', 'bill_no': '...', ... } or { 'has_pending': false }
  static Future<Map<String, dynamic>> getPendingExtensionOtp(int companyId) async {
    try {
      final url = Uri.parse('$_base/commitments/pending-extension-otp/?company_id=$companyId');
      final response = await http
          .get(url, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 8));

      final data = BaseService.decodeJson(response);
      if (response.statusCode >= 200 && response.statusCode < 300 && data is Map<String, dynamic>) {
        return data;
      }
      return {'has_pending': false};
    } catch (_) {
      return {'has_pending': false};
    }
  }
}


