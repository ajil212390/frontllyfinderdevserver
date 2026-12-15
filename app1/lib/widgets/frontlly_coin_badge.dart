import 'package:flutter/material.dart';
import '../services/wallet_service.dart';

/// The official frontlly Coin Icon: A circular coin with a bold white "F" (or "P" for Premium) in the center.
class FrontllyCoinIcon extends StatelessWidget {
  final double size;
  final bool isPremium;

  const FrontllyCoinIcon({super.key, this.size = 22, this.isPremium = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: isPremium
              ? const [Color(0xFFD97706), Color(0xFFFBBF24)]
              : const [Color(0xFF0284C7), Color(0xFF38BDF8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: isPremium ? const Color(0xFFFEF3C7) : Colors.white,
          width: size * 0.08,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.generating_tokens_rounded,
        color: Colors.white,
        size: size * 0.62,
      ),
    );
  }
}

String _formatCoinsNumber(int count) {
  return count.toString().replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (Match m) => '${m[1]},',
  );
}

/// The official "frontlly Card" displayed on EndUser's profile
class FrontllyCard extends StatelessWidget {
  final int coinsBalance;
  final bool isVerified;
  final int completedOrdersCount;
  final VoidCallback? onRecharge;
  final VoidCallback? onHistory;

  const FrontllyCard({
    super.key,
    required this.coinsBalance,
    this.isVerified = true,
    this.completedOrdersCount = 0,
    this.onRecharge,
    this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0369A1),
            Color(0xFF0284C7),
            Color(0xFF38BDF8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0.0, 0.65, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Brand and Clean Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Frontlly Card',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onHistory != null)
                    GestureDetector(
                      onTap: onHistory,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Icon(
                          Icons.history_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  if (isVerified)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.verified_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Verified',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Balance Section
          const Text(
            'AVAILABLE BALANCE',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  _formatCoinsNumber(coinsBalance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Frontlly Tokens',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Bottom Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                      ),
                      child: const Text(
                        '₹1 = 20 Coins',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isVerified
                            ? '⭐ 0 Coins required'
                            : '💡 Lock orders with coins',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (onRecharge != null) ...[
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: onRecharge,
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: const Text(
                    'Recharge',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF0284C7),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The official "Frontlly Card (Store Balance)" displayed on Company's or Supplier's profile.
/// Shows standard Frontlly Token balance (B2C) and exposes a dedicated "Recharge" button.
/// Can also show inline premium tokens if [premiumTokensBalance] is provided for backward compatibility.
class CompanyFrontllyCard extends StatelessWidget {
  final int coinsBalance;
  final String title;
  final VoidCallback? onRecharge;
  final int? premiumTokensBalance;
  final VoidCallback? onRechargeStandard;
  final VoidCallback? onRechargePremium;
  final VoidCallback? onHistory;

  const CompanyFrontllyCard({
    super.key,
    required this.coinsBalance,
    this.title = 'Store Frontlly Balance',
    this.onRecharge,
    this.premiumTokensBalance,
    this.onRechargeStandard,
    this.onRechargePremium,
    this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRechargeStandard = onRecharge ?? onRechargeStandard;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0C4A6E),
            Color(0xFF0369A1),
            Color(0xFF0284C7),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              if (onHistory != null)
                GestureDetector(
                  onTap: onHistory,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.history_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Standard Tokens row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FRONTLLY TOKENS (B2C)',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            _formatCoinsNumber(coinsBalance),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 27,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.6,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Tokens',
                            style: TextStyle(
                              color: Color(0xFFBAE6FD),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (effectiveRechargeStandard != null && premiumTokensBalance != null) ...[
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: effectiveRechargeStandard,
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: const Text(
                    'Recharge',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF0284C7),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  ),
                ),
              ],
            ],
          ),

          // Premium Tokens row (only shown if premiumTokensBalance is provided)
          if (premiumTokensBalance != null) ...[
            const SizedBox(height: 12),
            Container(
              height: 1,
              color: Colors.white.withValues(alpha: 0.15),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'B2B PREMIUM TOKENS',
                        style: TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          const Icon(Icons.stars_rounded, color: Color(0xFFFBBF24), size: 18),
                          const SizedBox(width: 6),
                          Text(
                            _formatCoinsNumber(premiumTokensBalance!),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Tokens',
                            style: TextStyle(
                              color: Color(0xFFE2E8F0),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onRechargePremium != null) ...[
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: onRechargePremium,
                    icon: const Icon(Icons.add_rounded, size: 14),
                    label: const Text(
                      'Recharge',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0F172A),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '₹1 = 20 Tokens (B2C) · ₹1 = 10 Tokens (B2B Premium)',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 10.5),
            ),
          ] else ...[
            const SizedBox(height: 12),
            // Bottom Action Row when standard-only
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    '⭐ ₹1 = 20 Tokens',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (effectiveRechargeStandard != null) ...[
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: effectiveRechargeStandard,
                    icon: const Icon(Icons.add_rounded, size: 14),
                    label: const Text(
                      'Recharge',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0284C7),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The dedicated "Premium Frontlly Card" displayed for B2B Premium Token balance.
/// Exposes a dedicated "Recharge" button for the premium token recharge modal.
class PremiumFrontllyCard extends StatelessWidget {
  final int coinsBalance;
  final String title;
  final VoidCallback? onRecharge;
  final VoidCallback? onHistory;

  const PremiumFrontllyCard({
    super.key,
    required this.coinsBalance,
    this.title = 'Premium B2B Tokens',
    this.onRecharge,
    this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7F1D1D), // Deep dark red
            Color(0xFF9A3412), // Dark reddish orange
            Color(0xFFC2410C), // Rich dark burnt orange
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0.0, 0.55, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Brand, Great Premium Icon & Clean Badge with overflow protection
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (onHistory != null)
                GestureDetector(
                  onTap: onHistory,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.history_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Balance Section
          const Text(
            'AVAILABLE BALANCE',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  _formatCoinsNumber(coinsBalance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Premium Tokens',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Bottom Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  '⚡ ₹1 = 10 Tokens',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onRecharge != null) ...[
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: onRecharge,
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: const Text(
                    'Recharge',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF9A3412),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// Backwards-compatibility aliases
// ignore: camel_case_types
typedef frontllyCoinIcon = FrontllyCoinIcon;
// ignore: camel_case_types
typedef frontllyCard = FrontllyCard;
// ignore: camel_case_types
typedef CompanyfrontllyCard = CompanyFrontllyCard;
// ignore: camel_case_types
typedef premiumFrontllyCard = PremiumFrontllyCard;

/// A clean, modern celebration dialog shown when Frontlly Coins/Tokens are credited
class FrontllyRechargeSuccessDialog {
  static void show(
    BuildContext context, {
    required int amount,
    required int newBalance,
    bool isPremium = false,
  }) {
    final primaryColor = isPremium ? const Color(0xFF9A3412) : const Color(0xFF0284C7);
    final tokenName = isPremium ? 'Premium Tokens' : 'Tokens';

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 0,
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Clean Celebration Check Badge (No P/F token icon)
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFDCFCE7),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF16A34A),
                  ),
                  child: const Icon(Icons.check_rounded, color: Colors.white, size: 30),
                ),
              ),
              const SizedBox(height: 18),

              Text(
                '$tokenName Credited!',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '+${_formatCoinsNumber(amount)} $tokenName successfully added to your wallet.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 18),

              // Balance Capsule
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Updated Balance',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${_formatCoinsNumber(newBalance)} $tokenName',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: primaryColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Done', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Definition for 3 clean recharge tiers
class StandardRechargeTier {
  final int rupees;
  final int tokens;
  const StandardRechargeTier({required this.rupees, required this.tokens});
}

const List<StandardRechargeTier> _standardRechargeTiers = [
  StandardRechargeTier(rupees: 100, tokens: 2000),
  StandardRechargeTier(rupees: 250, tokens: 5000),
  StandardRechargeTier(rupees: 500, tokens: 10000),
];

const List<StandardRechargeTier> _premiumRechargeTiers = [
  StandardRechargeTier(rupees: 100, tokens: 1000),
  StandardRechargeTier(rupees: 250, tokens: 2500),
  StandardRechargeTier(rupees: 500, tokens: 5000),
];

/// A shared, reusable recharge bottom sheet for Frontlly Tokens (Standard or Premium)
class FrontllyRechargeModal {
  static Future<void> show(
    BuildContext context, {
    required UserRole role,
    required int id,
    required int currentBalance,
    TokenType tokenType = TokenType.standard,
    required void Function(int newBalance, int rechargeAmount) onSuccess,
  }) async {
    final bool isPremium = tokenType == TokenType.premium;
    final tiers = isPremium ? _premiumRechargeTiers : _standardRechargeTiers;
    final primaryColor = isPremium ? const Color(0xFF9A3412) : const Color(0xFF0284C7);
    final lightBg = isPremium ? const Color(0xFFFFF1F2) : const Color(0xFFF0F9FF);
    final tokenLabel = isPremium ? 'Premium Tokens' : 'Tokens';

    StandardRechargeTier selectedTier = tiers[0];
    bool isProcessing = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final navBarPadding = MediaQuery.of(ctx).padding.bottom;
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Container(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              (navBarPadding > 0 ? navBarPadding : 16.0) + bottomInset + 16.0,
            ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Text(
                isPremium ? 'Recharge Premium Tokens' : 'Recharge Frontlly Tokens',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Current balance: ${_formatCoinsNumber(currentBalance)} $tokenLabel',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (isPremium) ...[
                const SizedBox(height: 4),
                const Text(
                  '⚡ Premium Tokens are used for B2B Wholesale Bill Due Date Extensions (+10 days/ext).',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFFD97706),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              const Text(
                'Select Pack',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: Color(0xFF374151),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: tiers.map((tier) {
                  final isSelected = selectedTier.rupees == tier.rupees;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setModalState(() => selectedTier = tier),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? lightBg : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected ? primaryColor : const Color(0xFFCBD5E1),
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '₹${tier.rupees}',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                                color: isSelected ? primaryColor : const Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '+${_formatCoinsNumber(tier.tokens)}\n$tokenLabel',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                                color: isSelected ? primaryColor : const Color(0xFF64748B),
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isProcessing
                      ? null
                      : () async {
                          if (id <= 0) return;
                          setModalState(() => isProcessing = true);
                          final res = await WalletService.recharge(
                            role: role,
                            id: id,
                            amount: selectedTier.tokens,
                            tokenType: tokenType,
                          );
                          if (res['success'] != true) {
                            if (context.mounted) {
                              setModalState(() => isProcessing = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    res['error']?.toString() ?? 'Recharge was not completed.',
                                  ),
                                ),
                              );
                            }
                            return;
                          }
                          if (context.mounted) {
                            Navigator.pop(ctx);
                            final newBal = (isPremium
                                ? (res['premium_tokens_balance'] as num?)?.toInt()
                                : (res['coins_balance'] as num?)?.toInt()) ??
                                (res['new_balance'] as num?)?.toInt() ??
                                (currentBalance + selectedTier.tokens);
                            onSuccess(newBal, selectedTier.tokens);
                            FrontllyRechargeSuccessDialog.show(
                              context,
                              amount: selectedTier.tokens,
                              newBalance: newBal,
                              isPremium: isPremium,
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: isProcessing
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          'Recharge +${_formatCoinsNumber(selectedTier.tokens)} $tokenLabel (₹${selectedTier.rupees})',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
  }
}
