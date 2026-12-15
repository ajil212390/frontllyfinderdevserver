import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens and Liquid Glass primitives derived from the Frontlly
/// Company Dashboard Liquid Glass design system.
class CompanyGlassTokens {
  CompanyGlassTokens._();

  static const Color canvasBg = Color(0xFFEEF1F8);
  static const Color canvasBgTop = Color(0xFFF3F6FC);
  static const Color ink = Color(0xFF1D1D1F);
  static const Color muted = Color(0xFF4A4F5C);
  static const Color subtle = Color(0xFF7B8191);
  static const Color blue = Color(0xFF0A64D8);
  static const Color blueLight = Color(0xFF2B7CEB);
  static const Color green = Color(0xFF1F9D55);
  static const Color greenSoft = Color(0xFFE4F5EC);
  static const Color red = Color(0xFFD64545);
  static const Color redSoft = Color(0xFFFDEAEA);
  static const Color badgeRed = Color(0xFFFF3B30);
  static const Color softBlue = Color(0xFFE3EBFB);
  static const Color divider = Color(0x18141E3C);
  static const Color shadowColor = Color(0x1F141E3C);
  static const Color deepShadowColor = Color(0x36141E3C);

  static TextStyle textStyle({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color color = ink,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.ibmPlexSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }
}

const List<String> _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatIndianInt(int value) {
  final digits = value.toString();
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final chunks = <String>[];
  while (rest.length > 2) {
    chunks.add(rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) chunks.add(rest);
  return '${chunks.reversed.join(',')},$last3';
}

/// Formats an amount in Indian numbering system (`₹4,82,350` or `₹14,200.50`).
String formatInr(double amount, {bool showDecimalsWhenWhole = false}) {
  final isNegative = amount < 0;
  final absVal = amount.abs();
  final hasDecimals = (absVal - absVal.truncateToDouble()).abs() >= 0.005;
  final useDecimals = hasDecimals || showDecimalsWhenWhole;

  String formatted;
  if (useDecimals) {
    final fixed = absVal.toStringAsFixed(2);
    final dotIndex = fixed.indexOf('.');
    final whole = int.parse(fixed.substring(0, dotIndex));
    final dec = fixed.substring(dotIndex);
    formatted = '${_formatIndianInt(whole)}$dec';
  } else {
    formatted = _formatIndianInt(absVal.round());
  }
  return '${isNegative ? '-' : ''}₹$formatted';
}

/// Extracts up to 2 uppercase initials from a person/company name.
String initialsFromName(String name) {
  final cleaned = name.trim();
  if (cleaned.isEmpty) return '??';
  final parts = cleaned.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.length == 1) {
    return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
}

/// Formats a DateTime as `"6 Dec"` (or `"6 Dec 2026"` if [includeYear]).
String formatShortDayMonth(DateTime date, {bool includeYear = false}) {
  final m = _shortMonths[date.month - 1];
  return includeYear ? '${date.day} $m ${date.year}' : '${date.day} $m';
}

/// Parses ISO or common Indian ledger date strings (`dd-MM-yyyy`, `dd/MM/yyyy`, `d MMM yyyy`).
DateTime? parseFlexDate(dynamic raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;

  final iso = DateTime.tryParse(s);
  if (iso != null) return DateTime(iso.year, iso.month, iso.day);

  final dmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})').firstMatch(s);
  if (dmy != null) {
    final d = int.tryParse(dmy.group(1)!);
    final m = int.tryParse(dmy.group(2)!);
    final y = int.tryParse(dmy.group(3)!);
    if (d != null && m != null && y != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return DateTime(y, m, d);
    }
  }

  final dMonY = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})$').firstMatch(s);
  if (dMonY != null) {
    final d = int.tryParse(dMonY.group(1)!);
    final mIdx = _shortMonths.indexWhere((e) => e.toLowerCase() == dMonY.group(2)!.toLowerCase());
    final y = int.tryParse(dMonY.group(3)!);
    if (d != null && mIdx >= 0 && y != null) {
      return DateTime(y, mIdx + 1, d);
    }
  }
  return null;
}

/// Ambient cool-blue washed background matching `#EEF1F8` with soft radial highlights.
class CompanyGlassScaffoldBackground extends StatelessWidget {
  final Widget child;

  const CompanyGlassScaffoldBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            CompanyGlassTokens.canvasBgTop,
            CompanyGlassTokens.canvasBg,
            Color(0xFFEAEFF8),
          ],
        ),
      ),
      child: child,
    );
  }
}

/// Frosted Liquid Glass card surface.
/// Uses translucent diagonal white gradients + specular white rim border + ambient shadow.
/// Set [enableBlur] to true only on floating overlays (nav bar, popovers, pills) to
/// preserve smooth 60fps scrolling on Android lists.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final VoidCallback? onTap;
  final bool enableBlur;
  final List<Color>? gradientColors;
  final Color? borderColor;
  final List<BoxShadow>? shadows;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = 26,
    this.onTap,
    this.enableBlur = false,
    this.gradientColors,
    this.borderColor,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      borderRadius: radius,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientColors ??
            const [
              Color(0xEBFFFFFF),
              Color(0xCCFFFFFF),
              Color(0xD9F7FAFF),
            ],
      ),
      border: Border.all(
        color: borderColor ?? const Color(0xE6FFFFFF),
        width: 1.15,
      ),
      boxShadow: shadows ??
          const [
            BoxShadow(
              color: Color(0x17141E3C),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
            BoxShadow(
              color: Color(0x80FFFFFF),
              blurRadius: 1,
              spreadRadius: 0,
              offset: Offset(0, -1),
            ),
          ],
    );

    Widget content = Container(
      padding: padding,
      decoration: decoration,
      child: child,
    );

    if (enableBlur) {
      content = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: content,
        ),
      );
    }

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          splashColor: CompanyGlassTokens.blue.withValues(alpha: 0.06),
          highlightColor: Colors.white.withValues(alpha: 0.2),
          child: content,
        ),
      );
    }
    return content;
  }
}

/// Circular 42x42 Liquid Glass back button (`<`).
class GlassBackButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const GlassBackButton({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed ?? () => Navigator.of(context).maybePop(),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFF3F6FD),
            ],
          ),
          border: Border.all(color: const Color(0xFFE5ECF8), width: 1.1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22141E3C),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(
          Icons.chevron_left_rounded,
          color: CompanyGlassTokens.ink,
          size: 24,
        ),
      ),
    );
  }
}

/// Circular party initials avatar (with optional network image) used across dashboards.
class GlassAvatarCircle extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final Color color;
  final double size;
  final double fontSize;
  final Border? border;

  const GlassAvatarCircle({
    super.key,
    required this.name,
    this.imageUrl,
    this.color = CompanyGlassTokens.blue,
    this.size = 44,
    this.fontSize = 14,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final trimmedUrl = imageUrl?.trim() ?? '';
    final fallback = Text(
      initialsFromName(name),
      style: CompanyGlassTokens.textStyle(
        size: fontSize,
        weight: FontWeight.w700,
        color: Colors.white,
      ),
    );

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: border,
      ),
      child: trimmedUrl.isNotEmpty
          ? Image.network(
              trimmedUrl,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  Center(child: fallback),
            )
          : fallback,
    );
  }
}

/// Profile identity card that keeps the clean circular avatar when no image
/// is set, and transforms into a seamless blended photo backdrop only when a
/// company profile picture URL is available (never trapped inside a circle).
class BlendedProfileIdentityCard extends StatelessWidget {
  final String headlineName;
  final String? secondaryLine;
  final String? badgeText;
  final Color badgeBgColor;
  final Color badgeTextColor;
  final String? imageUrl;
  final bool useCircularAvatar;
  final bool isUploading;
  final VoidCallback? onEditPhoto;

  const BlendedProfileIdentityCard({
    super.key,
    required this.headlineName,
    this.secondaryLine,
    this.badgeText,
    this.badgeBgColor = CompanyGlassTokens.softBlue,
    this.badgeTextColor = CompanyGlassTokens.blue,
    this.imageUrl,
    this.useCircularAvatar = false,
    this.isUploading = false,
    this.onEditPhoto,
  });

  Widget _buildDefaultRow() {
    return GlassCard(
      borderRadius: 28,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Row(
        children: [
          GestureDetector(
            onTap: isUploading ? null : onEditPhoto,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GlassAvatarCircle(
                  name: headlineName,
                  imageUrl: imageUrl,
                  size: 56,
                  fontSize: 18,
                ),
                if (isUploading)
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    ),
                  )
                else if (onEditPhoto != null)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: CompanyGlassTokens.blue,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white,
                          width: 1.8,
                        ),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        color: Colors.white,
                        size: 11.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headlineName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 19,
                    weight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                if (secondaryLine != null && secondaryLine!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    secondaryLine!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 13,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
                if (badgeText != null && badgeText!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBgColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      badgeText!,
                      style: CompanyGlassTokens.textStyle(
                        size: 11.5,
                        weight: FontWeight.w700,
                        color: badgeTextColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmedUrl = imageUrl?.trim() ?? '';
    if (useCircularAvatar || trimmedUrl.isEmpty) {
      return _buildDefaultRow();
    }

    return GlassCard(
      borderRadius: 28,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 172,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Edge-to-edge company photo softly faded into the card surface
              ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFFFFFF),
                    Color(0xE8FFFFFF),
                    Color(0x70FFFFFF),
                    Color(0x14FFFFFF),
                  ],
                  stops: [0.0, 0.42, 0.76, 1.0],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: Image.network(
                  trimmedUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFEAF1FD), Color(0xFFF6F9FF)],
                      ),
                    ),
                  ),
                ),
              ),
              // Gentle frosted scrim for guaranteed text legibility
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [
                      const Color(0xF5FFFFFF),
                      const Color(0xD8F6F9FF),
                      const Color(0x38FFFFFF),
                    ],
                    stops: const [0.0, 0.56, 1.0],
                  ),
                ),
              ),
              // Subtle top-right frosted action pill when editable
              if (onEditPhoto != null)
                Positioned(
                  top: 12,
                  right: 12,
                  child: GestureDetector(
                    onTap: isUploading ? null : onEditPhoto,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.86),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white,
                          width: 1.1,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x16141E3C),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isUploading)
                            const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CompanyGlassTokens.blue,
                              ),
                            )
                          else
                            const Icon(
                              Icons.camera_alt_rounded,
                              size: 14,
                              color: CompanyGlassTokens.blue,
                            ),
                          const SizedBox(width: 6),
                          Text(
                            isUploading ? 'Uploading...' : 'Edit photo',
                            style: CompanyGlassTokens.textStyle(
                              size: 12,
                              weight: FontWeight.w700,
                              color: CompanyGlassTokens.blue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Foreground identity block blended naturally at bottom-left
              Positioned(
                left: 18,
                right: 18,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (badgeText != null && badgeText!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBgColor.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          badgeText!,
                          style: CompanyGlassTokens.textStyle(
                            size: 11.5,
                            weight: FontWeight.w700,
                            color: badgeTextColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      headlineName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompanyGlassTokens.textStyle(
                        size: 21.5,
                        weight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: CompanyGlassTokens.ink,
                      ),
                    ),
                    if (secondaryLine != null && secondaryLine!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        secondaryLine!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          weight: FontWeight.w600,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Overlapping circular initials chips (`RK`, `PS`, `AV`, `+124`) shown on KPI cards.
class OverlappingInitialsStack extends StatelessWidget {
  final List<String> names;
  final int totalCount;
  final Color circleColor;
  final Color chipBgColor;

  const OverlappingInitialsStack({
    super.key,
    required this.names,
    required this.totalCount,
    required this.circleColor,
    required this.chipBgColor,
  });

  @override
  Widget build(BuildContext context) {
    final visibleNames = names.take(3).toList();
    final remaining = totalCount > visibleNames.length ? totalCount - visibleNames.length : 0;

    if (visibleNames.isEmpty && totalCount <= 0) {
      return const SizedBox.shrink();
    }

    const double circleSize = 28;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (int i = 0; i < visibleNames.length; i++)
          Align(
            widthFactor: (i < visibleNames.length - 1 || remaining > 0) ? 0.78 : 1.0,
            alignment: Alignment.centerLeft,
            child: Container(
              width: circleSize,
              height: circleSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: circleColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.8),
              ),
              child: Text(
                initialsFromName(visibleNames[i]),
                style: CompanyGlassTokens.textStyle(
                  size: 10,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        if (remaining > 0)
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: chipBgColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white, width: 1.8),
            ),
            child: Text(
              '+$remaining',
              style: CompanyGlassTokens.textStyle(
                size: 11.5,
                weight: FontWeight.w700,
                color: circleColor,
              ),
            ),
          ),
      ],
    );
  }
}

/// Lightweight preview descriptor for [OverlappingProductImagesStack].
class GlassProductPreviewItem {
  final String? imageUrl;
  final IconData fallbackIcon;

  const GlassProductPreviewItem({
    this.imageUrl,
    this.fallbackIcon = Icons.inventory_2_rounded,
  });
}

/// Stacked circular product photo preview pills (up to 3 images + "+N" pill),
/// matching [OverlappingInitialsStack] on the dashboard KPI cards.
class OverlappingProductImagesStack extends StatelessWidget {
  final List<GlassProductPreviewItem> items;
  final int totalCount;

  const OverlappingProductImagesStack({
    super.key,
    required this.items,
    required this.totalCount,
  });

  @override
  Widget build(BuildContext context) {
    final visibleItems = items.take(3).toList();
    final remaining =
        totalCount > visibleItems.length ? totalCount - visibleItems.length : 0;

    if (visibleItems.isEmpty && totalCount <= 0) {
      return const SizedBox.shrink();
    }

    const double circleSize = 46;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (int i = 0; i < visibleItems.length; i++)
          Align(
            widthFactor:
                (i < visibleItems.length - 1 || remaining > 0) ? 0.72 : 1.0,
            alignment: Alignment.centerLeft,
            child: _buildProductCircle(visibleItems[i], circleSize),
          ),
        if (remaining > 0)
          Container(
            height: circleSize,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: CompanyGlassTokens.softBlue,
              borderRadius: BorderRadius.circular(circleSize / 2),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Text(
              '+$remaining',
              style: CompanyGlassTokens.textStyle(
                size: 13,
                weight: FontWeight.w700,
                color: CompanyGlassTokens.blue,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProductCircle(GlassProductPreviewItem item, double circleSize) {
    final url = item.imageUrl?.trim() ?? '';
    final fallback = Container(
      color: CompanyGlassTokens.softBlue,
      alignment: Alignment.center,
      child: Icon(
        item.fallbackIcon,
        size: 20,
        color: CompanyGlassTokens.blue,
      ),
    );

    return Container(
      width: circleSize,
      height: circleSize,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFE4E9F2), width: 1),
        ),
        child: url.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.all(3),
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => fallback,
                ),
              )
            : fallback,
      ),
    );
  }
}

/// Reusable Search + `Sort v` bar matching Pages 3, 4, 5, 6, 7 of the Liquid Glass design.
class GlassSearchAndSortBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final String sortLabel;
  final VoidCallback onSortTap;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;

  const GlassSearchAndSortBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.sortLabel,
    required this.onSortTap,
    required this.onChanged,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xF2FFFFFF), Color(0xD4FFFFFF)],
              ),
              border: Border.all(color: Colors.white, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x12141E3C),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: CompanyGlassTokens.textStyle(size: 14.5, weight: FontWeight.w500),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: CompanyGlassTokens.textStyle(
                  size: 14.5,
                  weight: FontWeight.w400,
                  color: CompanyGlassTokens.subtle,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: CompanyGlassTokens.muted,
                  size: 20,
                ),
                suffixIcon: controller.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18, color: CompanyGlassTokens.muted),
                        onPressed: onClear ??
                            () {
                              controller.clear();
                              onChanged('');
                            },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onSortTap,
            borderRadius: BorderRadius.circular(23),
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: CompanyGlassTokens.blue,
                borderRadius: BorderRadius.circular(23),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    sortLabel,
                    style: CompanyGlassTokens.textStyle(
                      size: 14,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_drop_down_rounded, color: Colors.white, size: 20),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Floating Liquid Glass bottom navigation pill for 4 root tabs.
/// Defaults to: 0: Home, 1: Messages, 2: Bills Dues, 3: Profile.
class FloatingLiquidGlassNavBar extends StatelessWidget {
  final int currentIndex;
  final int unreadMessagesCount;
  final ValueChanged<int> onTap;
  final String thirdTabLabel;
  final IconData thirdTabIcon;
  final IconData thirdTabActiveIcon;

  const FloatingLiquidGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.unreadMessagesCount,
    required this.onTap,
    this.thirdTabLabel = 'Bills Dues',
    this.thirdTabIcon = Icons.account_balance_wallet_outlined,
    this.thirdTabActiveIcon = Icons.account_balance_wallet_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final items = <_NavBarItemData>[
      const _NavBarItemData(
        label: 'Home',
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
      ),
      _NavBarItemData(
        label: 'Messages',
        icon: Icons.chat_bubble_outline_rounded,
        activeIcon: Icons.chat_bubble_outline_rounded,
        badgeCount: unreadMessagesCount,
      ),
      _NavBarItemData(
        label: thirdTabLabel,
        icon: thirdTabIcon,
        activeIcon: thirdTabActiveIcon,
      ),
      const _NavBarItemData(
        label: 'Profile',
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_outline_rounded,
      ),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset > 0 ? bottomInset + 6 : 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: 70,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xD9FFFFFF),
                  Color(0x9EFFFFFF),
                  Color(0xBFF5F8FF),
                ],
              ),
              border: Border.all(color: const Color(0xF2FFFFFF), width: 1.4),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24141E3C),
                  blurRadius: 30,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tabWidth = constraints.maxWidth / items.length;
                return Stack(
                  children: [
                    // Sliding Liquid Glass active capsule
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      left: currentIndex * tabWidth,
                      top: 0,
                      bottom: 0,
                      width: tabWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFCFFFFFF),
                              Color(0xE8F3F7FF),
                            ],
                          ),
                          border: Border.all(color: Colors.white, width: 1.2),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x16141E3C),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(items.length, (index) {
                        final item = items[index];
                        final isActive = index == currentIndex;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () => onTap(index),
                            behavior: HitTestBehavior.opaque,
                            child: Center(
                              child: AnimatedScale(
                                scale: isActive ? 1.04 : 1.0,
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        if (index == 0)
                                          HomeNavIcon(
                                            size: 22,
                                            color: isActive
                                                ? CompanyGlassTokens.blue
                                                : CompanyGlassTokens.ink,
                                            filled: isActive,
                                          )
                                        else if (index == 1)
                                          MessagesChatBubblesIcon(
                                            size: 22,
                                            color: isActive
                                                ? CompanyGlassTokens.blue
                                                : CompanyGlassTokens.ink,
                                          )
                                        else
                                          Icon(
                                            isActive
                                                ? item.activeIcon
                                                : item.icon,
                                            size: 22,
                                            color: isActive
                                                ? CompanyGlassTokens.blue
                                                : CompanyGlassTokens.ink,
                                          ),
                                        if (item.badgeCount > 0)
                                          Positioned(
                                            right: -9,
                                            top: -5,
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minWidth: 18,
                                                minHeight: 18,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 4,
                                              ),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: CompanyGlassTokens.badgeRed,
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                                border: Border.all(
                                                  color: Colors.white,
                                                  width: 1.4,
                                                ),
                                              ),
                                              child: Text(
                                                item.badgeCount > 99
                                                    ? '99+'
                                                    : '${item.badgeCount}',
                                                style:
                                                    CompanyGlassTokens.textStyle(
                                                  size: 9.5,
                                                  weight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    AnimatedDefaultTextStyle(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      curve: Curves.easeOutCubic,
                                      style: CompanyGlassTokens.textStyle(
                                        size: 11,
                                        weight: isActive
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isActive
                                            ? CompanyGlassTokens.blue
                                            : CompanyGlassTokens.ink,
                                      ),
                                      child: Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBarItemData {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int badgeCount;

  const _NavBarItemData({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badgeCount = 0,
  });
}

/// Coordinates hiding the floating bottom nav bar while actively scrolling
/// down and automatically revealing it again whenever scrolling stops.
class ScrollNavVisibilityController {
  Timer? _idleTimer;
  final Duration idleDelay;
  final VoidCallback onShouldShow;
  final VoidCallback onShouldHide;

  ScrollNavVisibilityController({
    this.idleDelay = const Duration(milliseconds: 220),
    required this.onShouldShow,
    required this.onShouldHide,
  });

  void cancelTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  void _scheduleRevealAfterIdle() {
    _idleTimer?.cancel();
    _idleTimer = Timer(idleDelay, onShouldShow);
  }

  bool handleNotification(
    ScrollNotification notification, {
    required bool isCurrentlyVisible,
    bool disabled = false,
  }) {
    if (disabled) return false;
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.metrics.maxScrollExtent <= 0) return false;

    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse) {
        if (isCurrentlyVisible) onShouldHide();
        _scheduleRevealAfterIdle();
      } else if (notification.direction == ScrollDirection.forward) {
        cancelTimer();
        if (!isCurrentlyVisible) onShouldShow();
      } else if (notification.direction == ScrollDirection.idle) {
        if (!isCurrentlyVisible) _scheduleRevealAfterIdle();
      }
    } else if (notification is ScrollUpdateNotification) {
      if (notification.metrics.pixels <= 8) {
        cancelTimer();
        if (!isCurrentlyVisible) onShouldShow();
      } else if ((notification.scrollDelta ?? 0) > 1.0) {
        if (isCurrentlyVisible) onShouldHide();
        _scheduleRevealAfterIdle();
      } else if (!isCurrentlyVisible) {
        _scheduleRevealAfterIdle();
      }
    } else if (notification is ScrollEndNotification) {
      cancelTimer();
      if (!isCurrentlyVisible) onShouldShow();
    }
    return false;
  }

  void dispose() {
    cancelTimer();
  }
}

/// Liquid Glass notification banner with a pulsing outer glow/scale on the
/// pill card and a realistic ringing bell + sonar halo animation.
class GlassPulsingAlertBanner extends StatefulWidget {
  final String title;
  final String subtitle;
  final String actionLabel;
  final Color accentColor;
  final VoidCallback onTap;

  const GlassPulsingAlertBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel = 'View',
    this.accentColor = CompanyGlassTokens.blue,
    required this.onTap,
  });

  @override
  State<GlassPulsingAlertBanner> createState() =>
      _GlassPulsingAlertBannerState();
}

class _GlassPulsingAlertBannerState extends State<GlassPulsingAlertBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        // Smooth breathing curve 0 -> 1 -> 0 across each cycle
        final pulse = 0.5 - 0.5 * math.cos(2 * math.pi * t);

        // Ring the bell during the first 45% of each cycle, rest gently for 55%
        double bellAngle = 0.0;
        if (t < 0.45) {
          final ringT = t / 0.45;
          bellAngle = math.sin(ringT * 6 * math.pi) * 0.28 * (1.0 - ringT);
        }

        final pillScale = 1.0 + 0.015 * pulse;

        return Transform.scale(
          scale: pillScale,
          child: GlassCard(
            borderRadius: 28,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: widget.onTap,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: widget.accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: Transform.rotate(
                    angle: bellAngle,
                    alignment: const Alignment(0, -0.5),
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: CompanyGlassTokens.textStyle(
                          size: 15.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        widget.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: widget.accentColor,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    widget.actionLabel,
                    style: CompanyGlassTokens.textStyle(
                      size: 13.5,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Custom 2x2 rounded-square checkerboard icon for "All" / "All Categories" tabs:
/// top-left and bottom-right tiles are filled solid; top-right and bottom-left are outlined.
class AllCategoriesGridIcon extends StatelessWidget {
  final double size;
  final Color color;

  const AllCategoriesGridIcon({
    super.key,
    this.size = 20,
    this.color = CompanyGlassTokens.blue,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _AllCategoriesGridPainter(color: color),
    );
  }
}

class _AllCategoriesGridPainter extends CustomPainter {
  final Color color;

  const _AllCategoriesGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final gap = side * 0.12;
    final tile = (side - gap) / 2.0;
    final radius = Radius.circular(tile * 0.28);
    final strokeW = side * 0.105;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;

    // Top-left (solid)
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, tile, tile), radius),
      fillPaint,
    );

    // Bottom-right (solid)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(tile + gap, tile + gap, tile, tile),
        radius,
      ),
      fillPaint,
    );

    // Top-right (outlined, inset by half stroke so outer edges align)
    final half = strokeW / 2.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          tile + gap + half,
          half,
          tile - strokeW,
          tile - strokeW,
        ),
        Radius.circular((tile * 0.28) - half * 0.4),
      ),
      strokePaint,
    );

    // Bottom-left (outlined)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          half,
          tile + gap + half,
          tile - strokeW,
          tile - strokeW,
        ),
        Radius.circular((tile * 0.28) - half * 0.4),
      ),
      strokePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _AllCategoriesGridPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Custom vector FMCG icon depicting a grain pouch, pump bottle, milk carton,
/// and canned tin matching the uploaded reference illustration.
class FmcgCategoryIcon extends StatelessWidget {
  final double size;
  final Color color;

  const FmcgCategoryIcon({
    super.key,
    this.size = 24,
    this.color = CompanyGlassTokens.blue,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _FmcgCategoryPainter(color: color),
    );
  }
}

class _FmcgCategoryPainter extends CustomPainter {
  final Color color;

  const _FmcgCategoryPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final bounds = Rect.fromLTWH(0, 0, s, s);
    canvas.saveLayer(bounds, Paint());

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final clearPaint = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.fill;

    final clearStroke = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.055).clamp(1.0, 2.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Tall grain pouch / bag in back center
    final pouch = Path()
      ..moveTo(s * 0.34, s * 0.11)
      ..quadraticBezierTo(s * 0.52, s * 0.135, s * 0.71, s * 0.11)
      ..lineTo(s * 0.67, s * 0.23)
      ..lineTo(s * 0.68, s * 0.79)
      ..lineTo(s * 0.37, s * 0.79)
      ..lineTo(s * 0.38, s * 0.23)
      ..close();
    canvas.drawPath(pouch, fillPaint);

    // Pouch crimp horizontal line & grain sprig cutout
    canvas.drawLine(
      Offset(s * 0.39, s * 0.21),
      Offset(s * 0.66, s * 0.21),
      clearStroke..strokeWidth = (s * 0.045).clamp(0.9, 1.8),
    );
    canvas.drawLine(
      Offset(s * 0.46, s * 0.57),
      Offset(s * 0.59, s * 0.35),
      clearStroke..strokeWidth = (s * 0.045).clamp(0.9, 1.8),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.58, s * 0.36),
        width: s * 0.10,
        height: s * 0.06,
      ),
      clearPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.51, s * 0.45),
        width: s * 0.09,
        height: s * 0.055,
      ),
      clearPaint,
    );

    // 2. Left pump dispenser bottle with clean separation border
    final bottleBody = RRect.fromRectAndCorners(
      Rect.fromLTWH(s * 0.09, s * 0.43, s * 0.28, s * 0.46),
      topLeft: Radius.circular(s * 0.11),
      topRight: Radius.circular(s * 0.11),
      bottomLeft: Radius.circular(s * 0.05),
      bottomRight: Radius.circular(s * 0.05),
    );
    canvas.drawRRect(
      bottleBody,
      clearStroke..strokeWidth = (s * 0.08).clamp(1.4, 2.8),
    );
    canvas.drawRRect(bottleBody, fillPaint);
    // Bottle neck & curved pump nozzle
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.17, s * 0.35, s * 0.12, s * 0.07),
        Radius.circular(s * 0.025),
      ),
      fillPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(s * 0.215, s * 0.29, s * 0.03, s * 0.06),
      fillPaint,
    );
    final nozzle = Path()
      ..moveTo(s * 0.13, s * 0.31)
      ..quadraticBezierTo(s * 0.17, s * 0.26, s * 0.27, s * 0.26)
      ..lineTo(s * 0.27, s * 0.305)
      ..lineTo(s * 0.17, s * 0.305)
      ..close();
    canvas.drawPath(nozzle, fillPaint);
    // Front label cutout on bottle
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.145, s * 0.53, s * 0.17, s * 0.23),
        Radius.circular(s * 0.045),
      ),
      clearPaint,
    );

    // 3. Right gable-top milk/beverage carton
    final carton = Path()
      ..moveTo(s * 0.62, s * 0.56)
      ..lineTo(s * 0.67, s * 0.44)
      ..lineTo(s * 0.87, s * 0.44)
      ..lineTo(s * 0.92, s * 0.56)
      ..lineTo(s * 0.92, s * 0.89)
      ..lineTo(s * 0.62, s * 0.89)
      ..close();
    canvas.drawPath(
      carton,
      clearStroke..strokeWidth = (s * 0.08).clamp(1.4, 2.8),
    );
    canvas.drawPath(carton, fillPaint);
    // Carton top cap
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.68, s * 0.36, s * 0.18, s * 0.065),
        Radius.circular(s * 0.025),
      ),
      fillPaint,
    );
    // Carton gable & side crease cutouts
    final gableCut = Path()
      ..moveTo(s * 0.64, s * 0.56)
      ..lineTo(s * 0.685, s * 0.46)
      ..lineTo(s * 0.77, s * 0.46)
      ..lineTo(s * 0.80, s * 0.56)
      ..close();
    canvas.drawPath(gableCut, clearPaint);
    canvas.drawLine(
      Offset(s * 0.80, s * 0.56),
      Offset(s * 0.80, s * 0.89),
      clearStroke..strokeWidth = (s * 0.045).clamp(0.9, 1.8),
    );

    // 4. Front center-left tin / can
    final tinRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.25, s * 0.64, s * 0.30, s * 0.26),
      Radius.circular(s * 0.07),
    );
    canvas.drawRRect(
      tinRect,
      clearStroke..strokeWidth = (s * 0.085).clamp(1.5, 3.0),
    );
    canvas.drawRRect(tinRect, fillPaint);
    // Top rim oval cutout on tin
    canvas.drawOval(
      Rect.fromLTWH(s * 0.275, s * 0.655, s * 0.25, s * 0.075),
      clearStroke..strokeWidth = (s * 0.042).clamp(0.85, 1.6),
    );
    // Bottom rim curve cutout on tin
    canvas.drawArc(
      Rect.fromLTWH(s * 0.275, s * 0.79, s * 0.25, s * 0.08),
      0.15,
      2.84,
      false,
      clearStroke..strokeWidth = (s * 0.04).clamp(0.8, 1.5),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FmcgCategoryPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Custom vector Packets icon depicting two serrated snack/product pouches
/// and top-right spark lines matching the uploaded reference illustration.
class PacketsCategoryIcon extends StatelessWidget {
  final double size;
  final Color color;

  const PacketsCategoryIcon({
    super.key,
    this.size = 24,
    this.color = CompanyGlassTokens.blue,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _PacketsCategoryPainter(color: color),
    );
  }
}

class _PacketsCategoryPainter extends CustomPainter {
  final Color color;

  const _PacketsCategoryPainter({required this.color});

  Path _buildSerratedPouch({
    required double left,
    required double top,
    required double right,
    required double bottom,
    required double amp,
    required int teeth,
    required double waistInset,
  }) {
    final p = Path()..moveTo(left, top);
    final step = (right - left) / (teeth * 2);
    for (int i = 0; i < teeth * 2; i++) {
      final x = left + (i + 1) * step;
      final y = (i % 2 == 0) ? top - amp : top;
      p.lineTo(x, y);
    }
    p.lineTo(right, top + (bottom - top) * 0.15);
    p.quadraticBezierTo(
      right - waistInset,
      (top + bottom) * 0.5,
      right,
      bottom - (bottom - top) * 0.15,
    );
    p.lineTo(right, bottom);
    for (int i = teeth * 2 - 1; i >= 0; i--) {
      final x = left + i * step;
      final y = (i % 2 == 1) ? bottom + amp : bottom;
      p.lineTo(x, y);
    }
    p.lineTo(left, bottom - (bottom - top) * 0.15);
    p.quadraticBezierTo(
      left + waistInset,
      (top + bottom) * 0.5,
      left,
      top + (bottom - top) * 0.15,
    );
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final bounds = Rect.fromLTWH(0, 0, s, s);
    canvas.saveLayer(bounds, Paint());

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.065).clamp(1.2, 2.5)
      ..strokeCap = StrokeCap.round;

    final clearPaint = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.fill;

    final clearStroke = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.05).clamp(0.95, 2.0)
      ..strokeCap = StrokeCap.round;

    // 1. Back left large snack packet
    final bigPouch = _buildSerratedPouch(
      left: s * 0.08,
      top: s * 0.16,
      right: s * 0.62,
      bottom: s * 0.82,
      amp: s * 0.028,
      teeth: 5,
      waistInset: s * 0.032,
    );
    canvas.drawPath(bigPouch, fillPaint);

    // Top & bottom crimp lines on big pouch
    canvas.drawLine(
      Offset(s * 0.10, s * 0.24),
      Offset(s * 0.60, s * 0.24),
      clearStroke..strokeWidth = (s * 0.042).clamp(0.85, 1.7),
    );
    canvas.drawLine(
      Offset(s * 0.10, s * 0.74),
      Offset(s * 0.60, s * 0.74),
      clearStroke..strokeWidth = (s * 0.042).clamp(0.85, 1.7),
    );

    // Chip ovals cutout inside big pouch
    canvas.save();
    canvas.translate(s * 0.36, s * 0.45);
    canvas.rotate(-0.45);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: s * 0.26, height: s * 0.14),
      clearPaint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(s * 0.32, s * 0.59);
    canvas.rotate(0.28);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: s * 0.14, height: s * 0.085),
      clearPaint,
    );
    canvas.restore();

    // 2. Front right tilted smaller packet (with clear gap halo)
    canvas.save();
    canvas.translate(s * 0.68, s * 0.66);
    canvas.rotate(0.14);
    final smallPouch = _buildSerratedPouch(
      left: -s * 0.21,
      top: -s * 0.23,
      right: s * 0.21,
      bottom: s * 0.24,
      amp: s * 0.024,
      teeth: 4,
      waistInset: s * 0.018,
    );
    canvas.drawPath(
      smallPouch,
      clearStroke
        ..strokeWidth = (s * 0.085).clamp(1.5, 3.0)
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(smallPouch, fillPaint);
    canvas.drawLine(
      Offset(-s * 0.19, -s * 0.16),
      Offset(s * 0.19, -s * 0.16),
      clearStroke..strokeWidth = (s * 0.04).clamp(0.8, 1.6),
    );
    canvas.drawLine(
      Offset(-s * 0.19, s * 0.17),
      Offset(s * 0.19, s * 0.17),
      clearStroke..strokeWidth = (s * 0.04).clamp(0.8, 1.6),
    );
    canvas.save();
    canvas.rotate(-0.62);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: s * 0.21, height: s * 0.105),
      clearPaint,
    );
    canvas.restore();
    canvas.restore();

    // 3. Three crisp burst lines top-right
    canvas.drawLine(
      Offset(s * 0.69, s * 0.21),
      Offset(s * 0.725, s * 0.13),
      strokePaint,
    );
    canvas.drawLine(
      Offset(s * 0.75, s * 0.28),
      Offset(s * 0.84, s * 0.22),
      strokePaint,
    );
    canvas.drawLine(
      Offset(s * 0.78, s * 0.35),
      Offset(s * 0.87, s * 0.36),
      strokePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PacketsCategoryPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Renders the custom vector icon when a category matches All / FMCG / Packets,
/// falling back cleanly to [fallbackIcon].
Widget buildCompanyCategoryIcon({
  required String label,
  required double size,
  required Color color,
  required IconData fallbackIcon,
  bool forceAll = false,
}) {
  final lower = label.trim().toLowerCase();
  if (forceAll || lower == 'all' || lower == 'all stores') {
    return AllCategoriesGridIcon(size: size, color: color);
  }
  if (lower.contains('fmcg')) {
    return FmcgCategoryIcon(size: size + 2.5, color: color);
  }
  if (lower.contains('packet')) {
    return PacketsCategoryIcon(size: size + 2.5, color: color);
  }
  return Icon(fallbackIcon, size: size, color: color);
}

/// Custom dual speech-bubble chat icon matching the uploaded reference:
/// front-left filled bubble with three dots and back-right outlined bubble.
class MessagesChatBubblesIcon extends StatelessWidget {
  final double size;
  final Color color;

  const MessagesChatBubblesIcon({
    super.key,
    this.size = 22,
    this.color = CompanyGlassTokens.blue,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _MessagesChatBubblesPainter(color: color),
    );
  }
}

class _MessagesChatBubblesPainter extends CustomPainter {
  final Color color;

  const _MessagesChatBubblesPainter({required this.color});

  Path _buildBubblePath({
    required Rect body,
    required double tailTipX,
    required double tailTipY,
    required double tailLeftX,
    required double tailRightX,
  }) {
    final r = body.height * 0.48;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(body, Radius.circular(r)));
    final tail = Path()
      ..moveTo(tailLeftX, body.bottom - body.height * 0.14)
      ..lineTo(tailTipX, tailTipY)
      ..lineTo(tailRightX, body.bottom - body.height * 0.04)
      ..close();
    return Path.combine(PathOperation.union, path, tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final bounds = Rect.fromLTWH(0, 0, s, s);
    canvas.saveLayer(bounds, Paint());

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.085).clamp(1.4, 2.8)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final clearFill = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.fill;

    final clearStroke = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.14).clamp(2.2, 4.2)
      ..strokeJoin = StrokeJoin.round;

    // 1. Back-right outlined bubble
    final backBubble = _buildBubblePath(
      body: Rect.fromLTWH(s * 0.36, s * 0.34, s * 0.56, s * 0.44),
      tailTipX: s * 0.80,
      tailTipY: s * 0.88,
      tailLeftX: s * 0.69,
      tailRightX: s * 0.80,
    );
    canvas.drawPath(backBubble, strokePaint);

    // 2. Front-left filled bubble (clear behind it for crisp halo separation)
    final frontBody = Rect.fromLTWH(s * 0.07, s * 0.13, s * 0.64, s * 0.50);
    final frontBubble = _buildBubblePath(
      body: frontBody,
      tailTipX: s * 0.16,
      tailTipY: s * 0.74,
      tailLeftX: s * 0.18,
      tailRightX: s * 0.32,
    );
    canvas.drawPath(frontBubble, clearFill);
    canvas.drawPath(frontBubble, clearStroke);
    canvas.drawPath(frontBubble, fillPaint);

    // 3. Three crisp dots centered in front bubble
    final dotY = frontBody.center.dy;
    final dotR = (s * 0.045).clamp(0.95, 1.8);
    final cx = frontBody.center.dx;
    final spread = s * 0.145;
    canvas.drawCircle(Offset(cx - spread, dotY), dotR, clearFill);
    canvas.drawCircle(Offset(cx, dotY), dotR, clearFill);
    canvas.drawCircle(Offset(cx + spread, dotY), dotR, clearFill);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MessagesChatBubblesPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Custom pitched-roof home icon with chimney, 2x2 window, and arched doorway
/// matching the uploaded reference design.
class HomeNavIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool filled;

  const HomeNavIcon({
    super.key,
    this.size = 22,
    this.color = CompanyGlassTokens.blue,
    this.filled = true,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HomeNavPainter(color: color, filled: filled),
    );
  }
}

class _HomeNavPainter extends CustomPainter {
  final Color color;
  final bool filled;

  const _HomeNavPainter({
    required this.color,
    required this.filled,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final bounds = Rect.fromLTWH(0, 0, s, s);
    canvas.saveLayer(bounds, Paint());

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final roofStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.11).clamp(1.7, 3.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final clearFill = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.fill;

    // 1. Pitched roof chevron + right chimney
    final roof = Path()
      ..moveTo(s * 0.11, s * 0.48)
      ..lineTo(s * 0.50, s * 0.16)
      ..lineTo(s * 0.89, s * 0.48);
    canvas.drawPath(roof, roofStroke);

    final chimney = RRect.fromRectAndCorners(
      Rect.fromLTWH(s * 0.67, s * 0.17, s * 0.11, s * 0.21),
      topLeft: Radius.circular(s * 0.03),
      topRight: Radius.circular(s * 0.03),
    );
    canvas.drawRRect(chimney, fillPaint);

    // 2. House body (solid when active, clean outline when inactive)
    final houseBody = Path()
      ..moveTo(s * 0.50, s * 0.29)
      ..lineTo(s * 0.79, s * 0.53)
      ..lineTo(s * 0.79, s * 0.83)
      ..quadraticBezierTo(s * 0.79, s * 0.89, s * 0.73, s * 0.89)
      ..lineTo(s * 0.27, s * 0.89)
      ..quadraticBezierTo(s * 0.21, s * 0.89, s * 0.21, s * 0.83)
      ..lineTo(s * 0.21, s * 0.53)
      ..close();

    if (filled) {
      // Carve crisp gap below the upper roof before filling body
      final roofClear = Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = (s * 0.055).clamp(0.9, 1.8)
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(houseBody, roofClear);
      canvas.drawPath(houseBody, fillPaint);

      // 2x2 rounded window cutouts
      const double winLeft = 0.405;
      const double winTop = 0.455;
      const double pane = 0.082;
      const double winGap = 0.028;
      final r = Radius.circular(s * 0.02);
      for (int row = 0; row < 2; row++) {
        for (int col = 0; col < 2; col++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                s * (winLeft + col * (pane + winGap)),
                s * (winTop + row * (pane + winGap)),
                s * pane,
                s * pane,
              ),
              r,
            ),
            clearFill,
          );
        }
      }

      // Arched doorway cutout at bottom center
      final door = RRect.fromRectAndCorners(
        Rect.fromLTWH(s * 0.42, s * 0.71, s * 0.16, s * 0.19),
        topLeft: Radius.circular(s * 0.055),
        topRight: Radius.circular(s * 0.055),
      );
      canvas.drawRRect(door, clearFill);
    } else {
      final bodyOutline = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = (s * 0.075).clamp(1.2, 2.2)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(houseBody, bodyOutline);

      final doorOutline = RRect.fromRectAndCorners(
        Rect.fromLTWH(s * 0.425, s * 0.69, s * 0.15, s * 0.20),
        topLeft: Radius.circular(s * 0.05),
        topRight: Radius.circular(s * 0.05),
      );
      canvas.drawRRect(doorOutline, bodyOutline);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HomeNavPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.filled != filled;
  }
}

/// Smoothly scrolls overflowing text horizontally (with a pause at both ends),
/// and falls back to static [Text] whenever it already fits inside the width.
class ScrollingMarqueeText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final double gap;
  final double pixelsPerSecond;

  const ScrollingMarqueeText({
    super.key,
    required this.text,
    required this.style,
    this.gap = 42,
    this.pixelsPerSecond = 34,
  });

  @override
  State<ScrollingMarqueeText> createState() => _ScrollingMarqueeTextState();
}

class _ScrollingMarqueeTextState extends State<ScrollingMarqueeText> {
  final ScrollController _controller = ScrollController();
  bool _isAnimating = false;
  double _lastMaxScroll = 0;

  @override
  void dispose() {
    _isAnimating = false;
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ScrollingMarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _lastMaxScroll = 0;
      if (_controller.hasClients) {
        _controller.jumpTo(0);
      }
    }
  }

  Future<void> _startLoop(double maxScroll) async {
    if (_isAnimating || maxScroll <= 0) return;
    _isAnimating = true;
    try {
      while (mounted && _isAnimating && _lastMaxScroll > 0) {
        await Future.delayed(const Duration(milliseconds: 1200));
        if (!mounted || !_controller.hasClients || _lastMaxScroll <= 0) break;
        final distance = _lastMaxScroll;
        final ms = ((distance / widget.pixelsPerSecond) * 1000).round().clamp(
              1400,
              9000,
            );
        await _controller.animateTo(
          distance,
          duration: Duration(milliseconds: ms),
          curve: Curves.linear,
        );
        await Future.delayed(const Duration(milliseconds: 900));
        if (!mounted || !_controller.hasClients) break;
        await _controller.animateTo(
          0,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    } catch (_) {
      // Ignore disposed scroll controller errors during route transitions.
    } finally {
      _isAnimating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: Directionality.of(context),
        )..layout();

        final textWidth = painter.width;
        final maxWidth = constraints.maxWidth;
        final overflows = maxWidth.isFinite && textWidth > maxWidth + 2;

        if (!overflows) {
          _lastMaxScroll = 0;
          return Text(
            widget.text,
            style: widget.style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
        }

        final overflowDistance = (textWidth - maxWidth) + 14;
        _lastMaxScroll = overflowDistance;
        if (!_isAnimating) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_isAnimating && _lastMaxScroll > 0) {
              _startLoop(_lastMaxScroll);
            }
          });
        }

        return ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: [0.0, 0.90, 1.0],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Text(
                widget.text,
                style: widget.style,
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ),
        );
      },
    );
  }
}
