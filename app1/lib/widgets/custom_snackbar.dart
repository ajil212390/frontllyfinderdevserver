import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CustomSnackBar {
  /// Standard alert popup matching the Extension Success UI (vibrant emerald green / rich crimson)
  static void show({
    required BuildContext context,
    required String message,
    required bool isError,
    String? title,
    Duration? duration,
    IconData? icon,
  }) {
    // Dismiss any active snackbar immediately so alerts never stack or lag
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    try {
      HapticFeedback.lightImpact();
    } catch (_) {}

    // Pure vibrant color palette (Matches the Due Date Extension alert)
    final Color bgColor = isError
        ? const Color(0xFFDC2626) // Clean Crimson Red
        : const Color(0xFF059669); // Rich Emerald Green

    final IconData statusIcon = icon ??
        (isError ? Icons.error_outline_rounded : Icons.check_circle_rounded);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        elevation: 6,
        backgroundColor: bgColor,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        duration: duration ?? const Duration(seconds: 3),
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // White Crisp Status Icon
            Icon(
              statusIcon,
              color: Colors.white,
              size: 22,
            ),
            const SizedBox(width: 12),

            // Clean White Text
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),

            // Subtle White Dismiss Icon
            GestureDetector(
              onTap: () {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Convenience helper for success alerts
  static void success(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
  }) {
    show(
      context: context,
      message: message,
      isError: false,
      duration: duration,
    );
  }

  /// Convenience helper for error alerts
  static void error(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
  }) {
    show(
      context: context,
      message: message,
      isError: true,
      duration: duration,
    );
  }

  /// Convenience helper for informational alerts
  static void info(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
  }) {
    show(
      context: context,
      message: message,
      isError: false,
      icon: Icons.info_outline_rounded,
      duration: duration,
    );
  }
}
