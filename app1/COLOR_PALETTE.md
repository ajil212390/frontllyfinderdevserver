# Frontlly Finder — Official App Color Palette & Design System Reference

> **Quick Reference Guide for Building New Screens**  
> This file documents the unified design system and exact color palette used across **HomeScreen**, **CompanyFinderScreen**, **CompanyDashboardScreen**, **CommitmentsScreen**, and throughout the entire Frontlly Finder app.  
> Whenever you create or redesign a screen, refer to these color tokens, gradients, and component blueprints to maintain 100% visual consistency.

---

## 🎨 System Overview

The app follows a modern **Tailwind-inspired aesthetic**:
- **Primary Brand Theme:** Dynamic Sky Blue (`Sky 500` & `Sky 600`) with signature gradients.
- **Surface & Neutrals:** Cool Slate (`Slate 50` through `Slate 900`).
- **Typography:** `Outfit` (loaded globally in `main.dart` via `GoogleFonts.outfitTextTheme()`).
- **Surface Elevation:** Clean, light border outlines (`Slate 300` / `Slate 200`) paired with subtle micro-shadows (`alpha: 0.02 - 0.04`).

---

## 1. Primary Brand Colors (Sky)

Used for primary buttons, floating action buttons (FABs), active tabs/chips, selected icons, badges, and pull-to-refresh spinners.

| Token Name | Hex Code | Flutter Dart Code | Common Usages |
| :--- | :--- | :--- | :--- |
| **Primary Brand** | `#0EA5E9` | `const Color(0xFF0EA5E9)` | Primary buttons, active tab indicators, FAB gradient start, active icons, loading spinners |
| **Primary Dark / Active** | `#0284C7` | `const Color(0xFF0284C7)` | Gradient end color, pressed state, active links, header accent |
| **Primary Light Accent** | `#38BDF8` | `const Color(0xFF38BDF8)` | Subtle highlights, hover borders, secondary blue icons |
| **Primary Border** | `#BAE6FD` | `const Color(0xFFBAE6FD)` | Border around light blue chips, alert boxes, active pill outlines |
| **Primary Tint / Soft Fill**| `#E0F2FE` | `const Color(0xFFE0F2FE)` | Background for active icons, badge backgrounds, pill unselected tint |
| **Primary Ultra-Light** | `#F0F9FF` | `const Color(0xFFF0F9FF)` | Very subtle active card background, banner backgrounds |

### Signature Brand Gradient
Used on all primary Call-to-Action (CTA) buttons, Floating Action Buttons, and Active Filter Pills:
```dart
const LinearGradient appPrimaryGradient = LinearGradient(
  colors: [
    Color(0xFF0EA5E9), // Sky 500
    Color(0xFF0284C7), // Sky 600
  ],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
```

---

## 2. Neutrals & Surfaces (Slate)

Used for screen backgrounds, cards, typography, borders, and input fields.

| Token Name | Hex Code | Flutter Dart Code | Usage & Placement |
| :--- | :--- | :--- | :--- |
| **Scaffold Background** | `#F8FAFC` | `const Color(0xFFF8FAFC)` | Root background for all screens (`Scaffold.backgroundColor`) |
| **Card / Modal Surface** | `#FFFFFF` | `Colors.white` | Cards, bottom sheets, dialogs, floating search bars |
| **Input / Soft Surface** | `#F1F5F9` | `const Color(0xFFF1F5F9)` | Text input fills, inactive filter chip background, avatar placeholder |
| **Divider / Subtle Border**| `#E2E8F0` | `const Color(0xFFE2E8F0)` | List dividers, subtle card internal borders, separator lines |
| **Standard Card Border** | `#CBD5E1` | `const Color(0xFFCBD5E1)` | Outlines for cards, search bars, text inputs, chip borders |
| **Placeholder / Muted** | `#94A3B8` | `const Color(0xFF94A3B8)` | Input placeholder text, clear icons, inactive trailing icons |
| **Secondary Text / Icons** | `#64748B` | `const Color(0xFF64748B)` | Subtitles, metadata, timestamps, inactive chip text/icons |
| **Medium Text** | `#475569` | `const Color(0xFF475569)` | Body copy, secondary button labels (e.g. Cancel), table values |
| **Dark Body Text** | `#334155` | `const Color(0xFF334155)` | Section labels, card sub-headers, high-readability body text |
| **Card Title / Sub-head** | `#1E293B` | `const Color(0xFF1E293B)` | Card headings, profile names, bold list item titles |
| **Primary Heading Text** | `#0F172A` | `const Color(0xFF0F172A)` | Screen titles, page headers, major numerical stats |

---

## 3. Semantic & Status Colors

Use these exact pairings (Background Fill + Border + Text/Icon) for status tags, payment states, stock alerts, and commitment statuses.

### 🟢 Success / Active / Approved / Paid
| Element | Hex Code | Flutter Dart Code |
| :--- | :--- | :--- |
| **Success Text & Icon** | `#16A34A` or `#059669` | `const Color(0xFF16A34A)` / `const Color(0xFF059669)` |
| **Success Border** | `#86EFAC` or `#BBF7D0` | `const Color(0xFF86EFAC)` / `const Color(0xFFBBF7D0)` |
| **Success Background** | `#DCFCE7` or `#F0FDF4` | `const Color(0xFFDCFCE7)` / `const Color(0xFFF0FDF4)` |

### 🔴 Danger / Error / Rejected / Overdue / Delete
| Element | Hex Code | Flutter Dart Code |
| :--- | :--- | :--- |
| **Danger Text & Icon** | `#DC2626` or `#EF4444` | `const Color(0xFFDC2626)` / `const Color(0xFFEF4444)` |
| **Danger Border** | `#FECACA` | `const Color(0xFFFECACA)` |
| **Danger Background** | `#FEE2E2` or `#FEF2F2` | `const Color(0xFFFEE2E2)` / `const Color(0xFFFEF2F2)` |

### 🟡 Warning / Pending / In Progress
| Element | Hex Code | Flutter Dart Code |
| :--- | :--- | :--- |
| **Warning Text & Icon** | `#D97706` or `#EA580C` | `const Color(0xFFD97706)` / `const Color(0xFFEA580C)` |
| **Warning Border** | `#FDE68A` | `const Color(0xFFFDE68A)` |
| **Warning Background** | `#FEF3C7` or `#FFFBEB` | `const Color(0xFFFEF3C7)` / `const Color(0xFFFFFBEB)` |

### 🟣 Role / Executive / Analytics
| Element | Hex Code | Flutter Dart Code |
| :--- | :--- | :--- |
| **Accent Text & Icon** | `#7C3AED` or `#8B5CF6` | `const Color(0xFF7C3AED)` / `const Color(0xFF8B5CF6)` |
| **Accent Background** | `#F3E8FF` | `const Color(0xFFF3E8FF)` |

---

## 4. Shadows, Overlays & STRICT NO-GLOW RULE

> [!IMPORTANT]
> **CRITICAL RULE: STRICTLY NO COLORED GLOW ON BUTTONS, TABS, OR PILLS**
> **NEVER** use colored box shadows (e.g. `Color(0xFF0EA5E9).withValues(alpha: ...)`) under buttons, action bars, FABs, or category filter chips/pills. 
> - **Primary buttons & action buttons**: Keep clean and flat (no `boxShadow` or `boxShadow: null`).
> - **Selected chips, tabs & pills**: Keep clean and flat without colored shadows (`boxShadow: null` when selected).
> - **Card / Container shadows**: Use ONLY soft neutral low-opacity black shadows (`Colors.black.withValues(alpha: 0.03)` to `0.06`), NEVER blue, purple, or neon glows!

```dart
// 1. Standard Card Shadow (Used in CompanyFinderScreen, HomeScreen cards)
BoxShadow(
  color: Colors.black.withValues(alpha: 0.03), // or 0.04
  blurRadius: 10,
  offset: const Offset(0, 2),
)

// 2. Primary / Action Buttons (STRICTLY NO COLORED GLOW - CLEAN & FLAT)
// ❌ WRONG: BoxShadow(color: Color(0xFF0EA5E9).withValues(alpha: 0.3), blurRadius: 10, offset: Offset(0, 4))
// ✅ CORRECT: Clean flat gradient or solid background with NO boxShadow:
BoxDecoration(
  gradient: const LinearGradient(
    colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  ),
  borderRadius: BorderRadius.circular(14),
  // No boxShadow! Clean, modern and flat.
)

// 3. Category Filter Chips / Selection Pills (NO GLOW)
// When selected, do NOT apply colored glow:
boxShadow: isSelected
    ? null // Clean flat gradient, no colored glow
    : [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.02),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ]

// 4. Modal Barrier / Backdrop
Colors.black.withValues(alpha: 0.5)
```

---

## 5. UI Component Blueprints (Ready to Copy)

### A. Screen Scaffold Setup
```dart
return AnnotatedRegion<SystemUiOverlayStyle>(
  value: SystemUiOverlayStyle.dark.copyWith(
    statusBarColor: Colors.transparent,
  ),
  child: Scaffold(
    backgroundColor: const Color(0xFFF8FAFC), // Slate 50
    // ... body ...
  ),
);
```

### B. Standard Search Bar (Company Finder & Home Screen Pattern)
```dart
Container(
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.03),
        blurRadius: 8,
        offset: const Offset(0, 2),
      ),
    ],
  ),
  child: TextField(
    style: const TextStyle(
      color: Color(0xFF0F172A),
      fontSize: 15,
      fontWeight: FontWeight.w500,
    ),
    decoration: const InputDecoration(
      hintText: 'Search...',
      hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 15),
      prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94A3B8), size: 22),
      border: InputBorder.none,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  ),
)
```

### C. Category Chip / Filter Pill (Active vs Inactive)
```dart
Widget buildFilterChip({
  required String label,
  required bool isSelected,
  required VoidCallback onTap,
}) {
  return GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: isSelected
            ? const LinearGradient(
                colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
              )
            : null,
        color: isSelected ? null : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSelected ? Colors.transparent : const Color(0xFFCBD5E1),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isSelected
                ? const Color(0xFF0EA5E9).withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isSelected ? Colors.white : const Color(0xFF334155),
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          fontSize: 13,
        ),
      ),
    ),
  );
}
```

### D. Primary Gradient Button / FAB
```dart
Container(
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
    ),
    borderRadius: BorderRadius.circular(14),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF0EA5E9).withValues(alpha: 0.3),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  ),
  child: ElevatedButton(
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.transparent,
      shadowColor: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    onPressed: () {},
    child: const Text(
      'Submit',
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: 15,
      ),
    ),
  ),
)
```

### E. Standard Content Card
```dart
Container(
  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.03),
        blurRadius: 10,
        offset: const Offset(0, 2),
      ),
    ],
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Card Title',
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Color(0xFF0F172A), // Slate 900
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'Subtitle description or details text goes here.',
        style: const TextStyle(
          fontSize: 14,
          color: Color(0xFF64748B), // Slate 500
        ),
      ),
    ],
  ),
)
```

### F. Status Badge (e.g. Success / Paid)
```dart
Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  decoration: BoxDecoration(
    color: const Color(0xFFDCFCE7), // Green 100
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF86EFAC), width: 1), // Green 300
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: const [
      Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 14),
      SizedBox(width: 4),
      Text(
        'Active',
        style: TextStyle(
          color: Color(0xFF15803D),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    ],
  ),
)
```

---

## 6. Optional: `AppColors` Dart Helper Class

You can reference these directly or drop this class into your project (e.g., `lib/constants/app_colors.dart`) to use in any new screen:

```dart
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Primary Sky
  static const Color primary = Color(0xFF0EA5E9);       // Sky 500
  static const Color primaryDark = Color(0xFF0284C7);   // Sky 600
  static const Color primaryLight = Color(0xFF38BDF8);  // Sky 400
  static const Color primaryBorder = Color(0xFFBAE6FD); // Sky 200
  static const Color primaryTint = Color(0xFFE0F2FE);   // Sky 100
  static const Color primaryUltraLight = Color(0xFFF0F9FF); // Sky 50

  // Neutrals (Slate)
  static const Color background = Color(0xFFF8FAFC);    // Slate 50
  static const Color surface = Colors.white;
  static const Color surfaceMuted = Color(0xFFF1F5F9);  // Slate 100
  static const Color borderLight = Color(0xFFE2E8F0);   // Slate 200
  static const Color border = Color(0xFFCBD5E1);        // Slate 300
  static const Color textMuted = Color(0xFF94A3B8);     // Slate 400
  static const Color textSecondary = Color(0xFF64748B); // Slate 500
  static const Color textMedium = Color(0xFF475569);    // Slate 600
  static const Color textDark = Color(0xFF334155);      // Slate 700
  static const Color textTitle = Color(0xFF1E293B);     // Slate 800
  static const Color textPrimary = Color(0xFF0F172A);   // Slate 900

  // Status: Success
  static const Color success = Color(0xFF16A34A);
  static const Color successBorder = Color(0xFF86EFAC);
  static const Color successBg = Color(0xFFDCFCE7);

  // Status: Danger / Error
  static const Color error = Color(0xFFDC2626);
  static const Color errorBorder = Color(0xFFFECACA);
  static const Color errorBg = Color(0xFFFEE2E2);

  // Status: Warning / Pending
  static const Color warning = Color(0xFFD97706);
  static const Color warningBorder = Color(0xFFFDE68A);
  static const Color warningBg = Color(0xFFFEF3C7);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, primaryDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
```
