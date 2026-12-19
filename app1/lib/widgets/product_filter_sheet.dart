import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../screens/company/company_glass_theme.dart';

class ProductFilterSelection {
  final String mainCategory;
  final String subCategory;
  final String sortBy;

  const ProductFilterSelection({
    required this.mainCategory,
    required this.subCategory,
    required this.sortBy,
  });
}

Future<void> showProductFilterBottomSheet({
  required BuildContext context,
  required String initialMainCategory,
  required String initialSubCategory,
  required String initialSortBy,
  required List<String> mainCategories,
  required List<String> Function(String mainCategory) subCategoriesFor,
  required ValueChanged<ProductFilterSelection> onApply,
}) {
  HapticFeedback.selectionClick();
  String draftMain = initialMainCategory;
  String draftSub = initialSubCategory;
  String draftSort = initialSortBy;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 320),
      reverseDuration: Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final viewInsetsBottom = MediaQuery.viewInsetsOf(sheetCtx).bottom;
          final bottomInset = MediaQuery.paddingOf(sheetCtx).bottom;
          final maxHeight = MediaQuery.sizeOf(sheetCtx).height * 0.85;
          final subItems = subCategoriesFor(draftMain);
          const sortOptions = [
            ('name_asc', 'Name (A–Z)', Icons.sort_by_alpha_rounded),
            ('name_desc', 'Name (Z–A)', Icons.sort_by_alpha_rounded),
            ('main_category', 'Main Category', Icons.folder_copy_outlined),
            ('subcategory', 'Sub Category', Icons.category_outlined),
          ];

          return Container(
            constraints: BoxConstraints(maxHeight: maxHeight),
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              (viewInsetsBottom > 0 ? viewInsetsBottom : bottomInset) + 18,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD5DCE8),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Filter & Sort Products',
                          style: CompanyGlassTokens.textStyle(
                            size: 18,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setSheetState(() {
                            draftMain = 'All';
                            draftSub = 'All';
                            draftSort = 'name_asc';
                          });
                        },
                        child: Text(
                          'Reset',
                          style: CompanyGlassTokens.textStyle(
                            size: 13,
                            weight: FontWeight.w700,
                            color: CompanyGlassTokens.blue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'MAIN CATEGORY',
                    style: CompanyGlassTokens.textStyle(
                      size: 11,
                      weight: FontWeight.w800,
                      color: CompanyGlassTokens.muted,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ProductSearchableFilterDropdown(
                    hintText: 'Search main category...',
                    allLabel: 'All Main Categories',
                    selectedValue: draftMain,
                    items: mainCategories,
                    onSelected: (val) {
                      setSheetState(() {
                        draftMain = val;
                        final validSubs = subCategoriesFor(val);
                        if (!validSubs.any(
                          (s) => s.toLowerCase() == draftSub.toLowerCase(),
                        )) {
                          draftSub = 'All';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'SUB CATEGORY',
                    style: CompanyGlassTokens.textStyle(
                      size: 11,
                      weight: FontWeight.w800,
                      color: CompanyGlassTokens.muted,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ProductSearchableFilterDropdown(
                    hintText: 'Search sub category...',
                    allLabel: 'All Sub Categories',
                    selectedValue: draftSub,
                    items: subItems,
                    onSelected: (val) {
                      setSheetState(() => draftSub = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'SORT BY',
                    style: CompanyGlassTokens.textStyle(
                      size: 11,
                      weight: FontWeight.w800,
                      color: CompanyGlassTokens.muted,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final opt in sortOptions)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setSheetState(() => draftSort = opt.$1);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: draftSort == opt.$1
                                  ? CompanyGlassTokens.blue
                                  : const Color(0xFFF6F8FC),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: draftSort == opt.$1
                                    ? CompanyGlassTokens.blue
                                    : const Color(0xFFE4E9F2),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  opt.$3,
                                  size: 15,
                                  color: draftSort == opt.$1
                                      ? Colors.white
                                      : CompanyGlassTokens.muted,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  opt.$2,
                                  style: CompanyGlassTokens.textStyle(
                                    size: 12.5,
                                    weight: FontWeight.w700,
                                    color: draftSort == opt.$1
                                        ? Colors.white
                                        : CompanyGlassTokens.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(sheetCtx);
                        onApply(
                          ProductFilterSelection(
                            mainCategory: draftMain,
                            subCategory: draftSub,
                            sortBy: draftSort,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CompanyGlassTokens.blue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(
                        'Apply Filter',
                        style: CompanyGlassTokens.textStyle(
                          size: 14.5,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class ProductSearchableFilterDropdown extends StatefulWidget {
  final String hintText;
  final String allLabel;
  final String selectedValue;
  final List<String> items;
  final ValueChanged<String> onSelected;

  const ProductSearchableFilterDropdown({
    super.key,
    required this.hintText,
    required this.allLabel,
    required this.selectedValue,
    required this.items,
    required this.onSelected,
  });

  @override
  State<ProductSearchableFilterDropdown> createState() =>
      _ProductSearchableFilterDropdownState();
}

class _ProductSearchableFilterDropdownState
    extends State<ProductSearchableFilterDropdown> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isExpanded = false;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    HapticFeedback.selectionClick();
    setState(() {
      _isExpanded = !_isExpanded;
      if (!_isExpanded) {
        _searchCtrl.clear();
        _query = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = widget.items.where((item) {
      if (q.isEmpty) return true;
      final label = item == 'All' ? widget.allLabel : item;
      return label.toLowerCase().contains(q);
    }).toList();
    final displayText =
        widget.selectedValue == 'All' ? widget.allLabel : widget.selectedValue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _toggleExpanded,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F8FC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isExpanded
                    ? CompanyGlassTokens.blue
                    : const Color(0xFFE4E9F2),
                width: _isExpanded ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    displayText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 14,
                      weight: widget.selectedValue == 'All'
                          ? FontWeight.w600
                          : FontWeight.w700,
                      color: widget.selectedValue == 'All'
                          ? CompanyGlassTokens.muted
                          : CompanyGlassTokens.ink,
                    ),
                  ),
                ),
                if (widget.selectedValue != 'All')
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSelected('All');
                    },
                    child: const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ),
                AnimatedRotation(
                  turns: _isExpanded ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: _isExpanded
                        ? CompanyGlassTokens.blue
                        : CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: !_isExpanded
                ? const SizedBox.shrink()
                : Padding(
                    key: const ValueKey('expanded-dropdown'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFDCE3F0)),
                        boxShadow: const [
                          BoxShadow(
                            color: CompanyGlassTokens.shadowColor,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF6F8FC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFE4E9F2),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.search_rounded,
                                    size: 17,
                                    color: CompanyGlassTokens.muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextField(
                                      controller: _searchCtrl,
                                      autofocus: true,
                                      onChanged: (v) =>
                                          setState(() => _query = v),
                                      style: CompanyGlassTokens.textStyle(
                                        size: 13.5,
                                        weight: FontWeight.w600,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: widget.hintText,
                                        hintStyle: CompanyGlassTokens.textStyle(
                                          size: 13,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                        border: InputBorder.none,
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 10,
                                            ),
                                      ),
                                    ),
                                  ),
                                  if (_query.isNotEmpty)
                                    GestureDetector(
                                      onTap: () {
                                        _searchCtrl.clear();
                                        setState(() => _query = '');
                                      },
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: CompanyGlassTokens.muted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 180),
                            child: filtered.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(
                                      'No matching categories',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 12.5,
                                        color: CompanyGlassTokens.muted,
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    shrinkWrap: true,
                                    padding: const EdgeInsets.fromLTRB(
                                      6,
                                      0,
                                      6,
                                      8,
                                    ),
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, _) => const Divider(
                                      height: 1,
                                      color: Color(0xFFF1F4F9),
                                    ),
                                    itemBuilder: (_, idx) {
                                      final item = filtered[idx];
                                      final label = item == 'All'
                                          ? widget.allLabel
                                          : item;
                                      final isSelected =
                                          item.toLowerCase() ==
                                          widget.selectedValue.toLowerCase();
                                      return ListTile(
                                        dense: true,
                                        visualDensity: VisualDensity.compact,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        tileColor: isSelected
                                            ? CompanyGlassTokens.softBlue
                                            : null,
                                        title: Text(
                                          label,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 13.5,
                                            weight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? CompanyGlassTokens.blue
                                                : CompanyGlassTokens.ink,
                                          ),
                                        ),
                                        trailing: isSelected
                                            ? const Icon(
                                                Icons.check_rounded,
                                                size: 17,
                                                color: CompanyGlassTokens.blue,
                                              )
                                            : null,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          _searchCtrl.clear();
                                          setState(() {
                                            _query = '';
                                            _isExpanded = false;
                                          });
                                          widget.onSelected(item);
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
