import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'base_service.dart';

enum UserRole { enduser, company, supplier }
enum TokenType { standard, premium }

class WalletTransaction {
  final String id;
  final int amount; // positive for credit/recharge/refund, negative for deduction
  final String type; // 'recharge', 'deduct', 'credit', 'refund', 'order_lock'
  final String reason;
  final String? referenceId;
  final DateTime timestamp;
  final TokenType tokenType;

  WalletTransaction({
    required this.id,
    required this.amount,
    required this.type,
    required this.reason,
    this.referenceId,
    required this.timestamp,
    this.tokenType = TokenType.standard,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'type': type,
        'reason': reason,
        'reference_id': referenceId,
        'timestamp': timestamp.toIso8601String(),
        'token_type': tokenType.name,
      };

  factory WalletTransaction.fromJson(Map<String, dynamic> json) => WalletTransaction(
        id: json['id']?.toString() ?? '',
        amount: (json['amount'] as num?)?.toInt() ?? 0,
        type: json['type']?.toString() ?? 'unknown',
        reason: json['reason']?.toString() ?? '',
        referenceId: json['reference_id']?.toString(),
        timestamp: json['timestamp'] != null
            ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
            : DateTime.now(),
        tokenType: json['token_type'] != null
            ? TokenType.values.firstWhere(
                (e) => e.name == json['token_type'].toString(),
                orElse: () => TokenType.standard,
              )
            : TokenType.standard,
      );
}

/// Unified Frontlly Token & Wallet Service
/// Handles balance retrieval, token purchase/recharge, deduction, refund, and transaction logging
/// for EndUsers, Companies, and Suppliers.

class WalletService {
  static String get _base => BaseService.baseUrl;

  /// Standard Tokens (B2C: Customer <-> Store): ₹100 = 2,000 Tokens (₹1 = 20 Tokens, ₹0.05/token)
  static const int standardTokensPerRupee = 20;

  /// Premium Tokens (B2B: Store <-> Supplier): ₹100 = 1,000 Tokens (₹1 = 10 Tokens, ₹0.10/token)
  static const int premiumTokensPerRupee = 10;

  static int rupeesToStandardTokens(int rupees) => rupees * standardTokensPerRupee;
  static int standardTokensToRupees(int tokens) => (tokens / standardTokensPerRupee).round();

  static int rupeesToPremiumTokens(int rupees) => rupees * premiumTokensPerRupee;
  static int premiumTokensToRupees(int tokens) => (tokens / premiumTokensPerRupee).round();

  static String _balanceKey(UserRole role, int id, {TokenType tokenType = TokenType.standard}) =>
      'frontlly_wallet_${role.name}_${tokenType.name}_$id';
  static String _txKey(UserRole role, int id) => 'frontlly_tx_${role.name}_$id';

  static Future<void> _cacheBalance(
    SharedPreferences prefs,
    UserRole role,
    int id,
    int balance, {
    TokenType tokenType = TokenType.standard,
  }) async {
    await prefs.setInt(_balanceKey(role, id, tokenType: tokenType), balance);
    if (role == UserRole.company) {
      if (tokenType == TokenType.premium) {
        await prefs.setInt('company_premium_tokens_$id', balance);
      } else {
        await prefs.setInt('company_coins_$id', balance);
      }
    } else if (role == UserRole.supplier) {
      if (tokenType == TokenType.premium) {
        await prefs.setInt('supplier_premium_tokens_$id', balance);
      } else {
        await prefs.setInt('supplier_coins_$id', balance);
      }
    } else {
      await prefs.setInt('enduser_coins_$id', balance);
    }
  }

  static String _responseError(http.Response response, String fallback) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic> && data['error'] != null) {
        return data['error'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  /// Get the token balance for a user/company/supplier.
  /// Supports both standard and premium token types.
  static Future<int> getBalance({
    required UserRole role,
    required int id,
    TokenType tokenType = TokenType.standard,
  }) async {
    if (id <= 0) return 0;

    final prefs = await SharedPreferences.getInstance();

    try {
      Uri uri;
      switch (role) {
        case UserRole.enduser:
          uri = Uri.parse('$_base/enduser/wallet/$id/');
          break;
        case UserRole.company:
          uri = Uri.parse('$_base/company/wallet/$id/');
          break;
        case UserRole.supplier:
          uri = Uri.parse('$_base/supplier/wallet/$id/');
          break;
      }

      final res = await http
          .get(uri, headers: await BaseService.authenticatedHeaders())
          .timeout(const Duration(seconds: 4));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic>) {
          int? serverBal;
          if (tokenType == TokenType.premium) {
            serverBal = (data['premium_tokens_balance'] as num?)?.toInt() ??
                (data['premium_tokens'] as num?)?.toInt() ??
                0;
          } else {
            serverBal = (data['standard_tokens_balance'] as num?)?.toInt() ??
                (data['standard_tokens'] as num?)?.toInt() ??
                (data['coins_balance'] as num?)?.toInt();
          }

          if (serverBal != null) {
            await _cacheBalance(prefs, role, id, serverBal, tokenType: tokenType);
            return serverBal;
          }
        }
      }
      debugPrint('[WalletService] getBalance rejected by server: ${res.statusCode}');
    } catch (e) {
      debugPrint('[WalletService] getBalance backend error: $e');
    }

    // Cached fallback
    final cached = prefs.getInt(_balanceKey(role, id, tokenType: tokenType));
    if (cached != null) return cached;
    if (role == UserRole.company && tokenType == TokenType.premium) {
      return prefs.getInt('company_premium_tokens_$id') ?? 0;
    }
    return 0;
  }

  /// Recharge (purchase) tokens for EndUser, Company, or Supplier.
  /// Supports both standard tokens (B2C) and premium tokens (B2B).
  static Future<Map<String, dynamic>> recharge({
    required UserRole role,
    required int id,
    required int amount,
    TokenType tokenType = TokenType.standard,
    String? note,
  }) async {
    if (id <= 0 || amount <= 0) {
      return {'success': false, 'error': 'Invalid recharge amount'};
    }

    final prefs = await SharedPreferences.getInstance();
    try {
      Uri uri;
      switch (role) {
        case UserRole.enduser:
          uri = Uri.parse('$_base/enduser/wallet/$id/recharge/');
          break;
        case UserRole.company:
          uri = tokenType == TokenType.premium
              ? Uri.parse('$_base/company/wallet/$id/recharge-premium/')
              : Uri.parse('$_base/company/wallet/$id/recharge/');
          break;
        case UserRole.supplier:
          uri = tokenType == TokenType.premium
              ? Uri.parse('$_base/supplier/wallet/$id/recharge-premium/')
              : Uri.parse('$_base/supplier/wallet/$id/recharge/');
          break;
      }

      final res = await http
          .post(
            uri,
            headers: await BaseService.authenticatedHeaders(),
            body: jsonEncode({'amount': amount, 'token_type': tokenType.name}),
          )
          .timeout(const Duration(seconds: 5));

      final data = jsonDecode(res.body);
      if (res.statusCode < 200 ||
          res.statusCode >= 300 ||
          data is! Map<String, dynamic> ||
          data['success'] != true) {
        return {
          'success': false,
          'error': _responseError(res, 'Recharge was not accepted by the server'),
        };
      }

      final num? balNum = (tokenType == TokenType.premium && data['premium_tokens_balance'] != null)
          ? data['premium_tokens_balance'] as num?
          : data['coins_balance'] as num?;
      final serverBal = balNum?.toInt() ?? amount;

      await _cacheBalance(prefs, role, id, serverBal, tokenType: tokenType);
      await _recordTransaction(
        role: role,
        id: id,
        tx: WalletTransaction(
          id: 'rcg_${DateTime.now().millisecondsSinceEpoch}',
          amount: amount,
          type: 'recharge',
          reason: note ?? '${tokenType == TokenType.premium ? "Premium" : "Frontlly"} Tokens Recharge (+$amount)',
          timestamp: DateTime.now(),
          tokenType: tokenType,
        ),
      );
      final num? coinsNum = data['coins_balance'] as num? ?? data['standard_tokens_balance'] as num?;
      final num? premNum = data['premium_tokens_balance'] as num? ?? data['premium_tokens'] as num?;
      return {
        'success': true,
        'coins_balance': coinsNum?.toInt() ?? (tokenType == TokenType.standard ? serverBal : null),
        'standard_tokens_balance': coinsNum?.toInt(),
        'premium_tokens_balance': premNum?.toInt() ?? (tokenType == TokenType.premium ? serverBal : null),
        'new_balance': serverBal,
        'added_amount': amount,
        'token_type': tokenType.name,
        'message': 'Successfully recharged $amount ${tokenType == TokenType.premium ? "Premium" : "Frontlly"} Tokens!',
      };
    } catch (e) {
      debugPrint('[WalletService] Backend recharge failed: $e');
      return {'success': false, 'error': 'Recharge could not be confirmed by the server'};
    }
  }

  /// Deduct coins from EndUser, Company, or Supplier (e.g. for commitment due date extension, order deposit).
  /// Verifies balance, reduces balance immediately, logs transaction, and attempts backend sync.
  static Future<Map<String, dynamic>> deductCoins({
    required UserRole role,
    required int id,
    required int amount,
    required String reason,
    String? referenceId,
  }) async {
    if (id <= 0 || amount < 0) {
      return {'success': false, 'error': 'Invalid deduction amount'};
    }
    if (amount == 0) {
      final cur = await getBalance(role: role, id: id);
      return {'success': true, 'coins_balance': cur, 'deducted_amount': 0};
    }

    if (role != UserRole.company) {
      return {
        'success': false,
        'error': 'This role cannot use the generic wallet deduction flow',
      };
    }

    final prefs = await SharedPreferences.getInstance();
    try {
      Uri uri;
      switch (role) {
        case UserRole.enduser:
          uri = Uri.parse('$_base/enduser/wallet/$id/deduct/');
          break;
        case UserRole.company:
          uri = Uri.parse('$_base/company/wallet/$id/deduct/');
          break;
        case UserRole.supplier:
          uri = Uri.parse('$_base/supplier/wallet/$id/deduct/');
          break;
      }

        final res = await http
          .post(
            uri,
            headers: BaseService.jsonHeaders,
            body: jsonEncode({'amount': amount, 'reason': reason, 'reference_id': referenceId}),
          )
          .timeout(const Duration(seconds: 4));
      final data = jsonDecode(res.body);
      if (res.statusCode < 200 || res.statusCode >= 300 ||
          data is! Map<String, dynamic> || data['success'] != true ||
          data['coins_balance'] is! num) {
        return {
          'success': false,
          'error': _responseError(res, 'Deduction was not accepted by the server'),
        };
      }

      final serverBal = (data['coins_balance'] as num).toInt();
      await _cacheBalance(prefs, role, id, serverBal);
      await _recordTransaction(
        role: role,
        id: id,
        tx: WalletTransaction(
          id: 'ded_${DateTime.now().millisecondsSinceEpoch}',
          amount: -amount,
          type: 'deduct',
          reason: reason,
          referenceId: referenceId,
          timestamp: DateTime.now(),
          tokenType: TokenType.standard,
        ),
      );
      return {
        'success': true,
        'coins_balance': serverBal,
        'deducted_amount': amount,
        'reason': reason,
      };
    } catch (e) {
      debugPrint('[WalletService] Backend deduction failed: $e');
      return {'success': false, 'error': 'Deduction could not be confirmed by the server'};
    }
  }


  /// Credit tokens to user/company/supplier (e.g. commitment extension compensation)
  static Future<void> creditTokens({
    required UserRole role,
    required int id,
    required int amount,
    required String reason,
    String? referenceId,
    TokenType tokenType = TokenType.premium,
  }) async {
    if (id <= 0 || amount <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final cur = await getBalance(role: role, id: id, tokenType: tokenType);
    final updated = cur + amount;
    await _cacheBalance(prefs, role, id, updated, tokenType: tokenType);
    await _recordTransaction(
      role: role,
      id: id,
      tx: WalletTransaction(
        id: 'crd_${DateTime.now().millisecondsSinceEpoch}',
        amount: amount,
        type: 'credit',
        reason: reason,
        referenceId: referenceId,
        timestamp: DateTime.now(),
        tokenType: tokenType,
      ),
    );
  }

  /// Deduct tokens specifically by tokenType (e.g. Premium Tokens for commitment extension)
  static Future<void> deductTokens({
    required UserRole role,
    required int id,
    required int amount,
    required String reason,
    String? referenceId,
    TokenType tokenType = TokenType.premium,
  }) async {
    if (id <= 0 || amount <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final cur = await getBalance(role: role, id: id, tokenType: tokenType);
    final updated = (cur - amount).clamp(0, 99999999);
    await _cacheBalance(prefs, role, id, updated, tokenType: tokenType);
    await _recordTransaction(
      role: role,
      id: id,
      tx: WalletTransaction(
        id: 'ded_${DateTime.now().millisecondsSinceEpoch}',
        amount: -amount,
        type: 'deduct',
        reason: reason,
        referenceId: referenceId,
        timestamp: DateTime.now(),
        tokenType: tokenType,
      ),
    );
  }

  /// Explicitly set cached token balance
  static Future<void> setBalance({
    required UserRole role,
    required int id,
    required int balance,
    TokenType tokenType = TokenType.standard,
  }) async {
    if (id <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    await _cacheBalance(prefs, role, id, balance, tokenType: tokenType);
  }

  /// Refund coins to EndUser, Company, or Supplier (e.g. order delivery pickup refund, cancelled commitment refund).
  /// Credits balance immediately, logs transaction, and updates wallet.
  static Future<Map<String, dynamic>> refundCoins({
    required UserRole role,
    required int id,
    required int amount,
    required String reason,
    String? referenceId,
  }) async {
    if (id <= 0 || amount < 0) {
      return {'success': false, 'error': 'Invalid refund amount'};
    }
    if (amount == 0) {
      final cur = await getBalance(role: role, id: id, tokenType: TokenType.standard);
      return {'success': true, 'coins_balance': cur, 'refunded_amount': 0};
    }
    final prefs = await SharedPreferences.getInstance();
    final cur = await getBalance(role: role, id: id, tokenType: TokenType.standard);
    final updated = cur + amount;
    await _cacheBalance(prefs, role, id, updated, tokenType: TokenType.standard);
    await _recordTransaction(
      role: role,
      id: id,
      tx: WalletTransaction(
        id: 'ref_${DateTime.now().millisecondsSinceEpoch}',
        amount: amount,
        type: 'refund',
        reason: reason,
        referenceId: referenceId,
        timestamp: DateTime.now(),
        tokenType: TokenType.standard,
      ),
    );
    return {
      'success': true,
      'coins_balance': updated,
      'refunded_amount': amount,
    };
  }

  /// Fetch transaction history for wallet with optional tokenType filter.
  static Future<List<WalletTransaction>> getTransactions({
    required UserRole role,
    required int id,
    TokenType? tokenType,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _txKey(role, id);
      final raw = prefs.getString(key);
      List<WalletTransaction> localTx = [];
      if (raw != null && raw.isNotEmpty) {
        final List<dynamic> list = jsonDecode(raw);
        localTx = list.map((e) => WalletTransaction.fromJson(e as Map<String, dynamic>)).toList();
      }

      List<WalletTransaction> remoteTx = [];
      bool remoteSuccess = false;
      try {
        String endpoint;
        switch (role) {
          case UserRole.company:
            endpoint = '$_base/company/wallet/$id/transactions/';
            break;
          case UserRole.enduser:
            endpoint = '$_base/enduser/wallet/$id/transactions/';
            break;
          case UserRole.supplier:
            endpoint = '$_base/supplier/wallet/$id/premium-transactions/';
            break;
        }

        final res = await http.get(Uri.parse(endpoint), headers: BaseService.jsonHeaders).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data['success'] == true && data['transactions'] is List) {
            remoteTx = (data['transactions'] as List)
                .map((e) => WalletTransaction.fromJson(e as Map<String, dynamic>))
                .toList();
            remoteSuccess = true;
          }
        }
      } catch (e) {
        debugPrint('[WalletService] Remote transaction fetch fallback: $e');
      }

      List<WalletTransaction> combined;
      if (remoteSuccess) {
        final existingIds = remoteTx.map((e) => e.id).toSet();
        final localRecharges = localTx.where((e) => (e.type == 'recharge' || e.amount > 0) && !existingIds.contains(e.id)).toList();
        combined = [...remoteTx, ...localRecharges];
        // Update local cache to match merged source of truth
        await prefs.setString(key, jsonEncode(combined.take(50).map((e) => e.toJson()).toList()));
      } else {
        combined = localTx;
      }

      // Sort descending by timestamp
      combined.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      if (tokenType != null) {
        return combined.where((t) => t.tokenType == tokenType).toList();
      }
      return combined;
    } catch (_) {
      return [];
    }
  }

  /// Clear all cached wallet balances and transaction logs from SharedPreferences
  static Future<void> clearAllLocalWalletData() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().toList();
    for (final k in keys) {
      if (k.startsWith('frontlly_wallet_') ||
          k.startsWith('frontlly_tx_') ||
          k.contains('coins') ||
          k.contains('premium_tokens')) {
        await prefs.remove(k);
      }
    }
  }

  static Future<void> _recordTransaction({
    required UserRole role,
    required int id,
    required WalletTransaction tx,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _txKey(role, id);
      final raw = prefs.getString(key);
      List<dynamic> list = raw != null && raw.isNotEmpty ? jsonDecode(raw) : [];
      list.insert(0, tx.toJson());
      if (list.length > 50) list = list.sublist(0, 50); // keep last 50
      await prefs.setString(key, jsonEncode(list));
    } catch (_) {}
  }
}
