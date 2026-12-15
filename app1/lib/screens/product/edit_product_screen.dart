import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/searchable_picker.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/app_back_button.dart';
import 'edit_product_photos_screen.dart';

class EditProductScreen extends StatefulWidget {
  final Product product;

  const EditProductScreen({
    super.key,
    required this.product,
  });

  @override
  State<EditProductScreen> createState() => _EditProductScreenState();
}

class _EditProductScreenState extends State<EditProductScreen> {
  late TextEditingController _productNameController;
  String? _selectedCategory;
  int? _selectedCategoryId;
  String? _selectedUnit;
  int? _selectedUnitId;
  DateTime? _selectedDate;
  bool _loadingDropdowns = true;

  List<Map<String, dynamic>> _categoriesMap = [];
  List<String> _categories = [];

  List<Map<String, dynamic>> _unitsMap = [];
  List<String> _units = [];

  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _productNameController = TextEditingController(text: widget.product.name);
    _selectedCategory = widget.product.category;

    final initialUnit =
        widget.product.unit != null && widget.product.unit!.isNotEmpty
            ? widget.product.unit!
            : null;
    if (initialUnit != null && !_units.contains(initialUnit)) {
      _units.add(initialUnit);
    }
    _selectedUnit = initialUnit;

    if (widget.product.date != null && widget.product.date!.isNotEmpty) {
      try {
        _selectedDate = DateTime.parse(widget.product.date!);
      } catch (e) {
        _selectedDate = DateTime.now();
      }
    } else {
      _selectedDate = DateTime.now();
    }
    _loadDropdowns();
  }

  @override
  void dispose() {
    _productNameController.dispose();
    super.dispose();
  }

  Future<void> _loadDropdowns() async {
    try {
      final cats = await ApiService.fetchCategoriesMap();
      final units = await ApiService.fetchUnitsMap();
      if (mounted) {
        setState(() {
          _categoriesMap = cats;
          _categories = cats.map((c) => c['productcategoryname'] as String).toList();
          if (_selectedCategory != null) {
            final match = cats.firstWhere(
              (c) => c['productcategoryname'] == _selectedCategory,
              orElse: () => {},
            );
            _selectedCategoryId = match['productcategoryid'];
          }

          _unitsMap = units;
          _units = units.map((u) => u['productunitname'] as String).toList();
          if (_selectedUnit != null) {
            final match = units.firstWhere(
              (u) => u['productunitname'] == _selectedUnit,
              orElse: () => {},
            );
            _selectedUnitId = match['productunitid'];
          }
          _loadingDropdowns = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingDropdowns = false);
      }
    }
  }

  Future<void> _pickDate() async {
    HapticFeedback.selectionClick();
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0EA5E9),
              onPrimary: Colors.white,
              onSurface: Color(0xFF1E293B),
            ),
          ),
          child: child!,
        );
      },
    );
    if (date != null) {
      setState(() => _selectedDate = date);
    }
  }

  // ── Validation ──────────────────────────────────────────────────────────────

  Product? _buildProductFromForm() {
    final name = _productNameController.text.trim();
    final category = _selectedCategory;
    final unit = _selectedUnit;

    if (name.isEmpty || category == null || unit == null) {
      CustomSnackBar.show(
        context: context,
        message: 'Please fill in Product Name, Category, and Unit.',
        isError: true,
      );
      return null;
    }

    return Product(
      id: widget.product.id,
      name: name,
      category: category,
      price: 0.0,
      unit: unit,
      date: _selectedDate != null
          ? "${_selectedDate!.year.toString().padLeft(4, '0')}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}"
          : null,
      companyName: widget.product.companyName,
      companyPhone: widget.product.companyPhone,
      images: widget.product.images,
    );
  }

  // ── "Save Changes" – update details only, then pop ─────────────────────────

  Future<void> _saveChanges() async {
    HapticFeedback.mediumImpact();
    final product = _buildProductFromForm();
    if (product == null) return;

    setState(() => _submitting = true);
    try {
      final saved = widget.product.id != null
          ? await ApiService.updateProduct(
              widget.product.id!,
              product,
              categoryId: _selectedCategoryId,
              unitId: _selectedUnitId,
            )
          : product;

      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Updated ${product.name}!',
          isError: false,
        );
        Navigator.pop(context, saved);
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: "Couldn't update product. Try again.",
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ── "Next: Photos" – update details then navigate to Step 2 ────────────────

  Future<void> _next() async {
    HapticFeedback.mediumImpact();
    final product = _buildProductFromForm();
    if (product == null) return;

    setState(() => _submitting = true);
    try {
      final saved = widget.product.id != null
          ? await ApiService.updateProduct(
              widget.product.id!,
              product,
              categoryId: _selectedCategoryId,
              unitId: _selectedUnitId,
            )
          : product;

      if (!mounted) return;

      final result = await Navigator.push<Product>(
        context,
        MaterialPageRoute(
          builder: (context) => EditProductPhotosScreen(savedProduct: saved),
        ),
      );

      if (mounted) {
        Navigator.pop(context, result ?? saved);
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: "Couldn't save product. Try again.",
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ── UI Components ──────────────────────────────────────────────────────────

  Widget _buildTitleSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const AppBackButton(),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Edit Product',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1E293B),
                    letterSpacing: -0.6,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Update product information and pricing.',
            style: TextStyle(
              fontSize: 15,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 20),
          _buildStepProgress(),
        ],
      ),
    );
  }

  Widget _buildStepProgress() {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Step 1 Active
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.edit_note_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text(
                    '1. Details',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Step 2 Inactive
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo_library_outlined, color: Color(0xFF94A3B8), size: 18),
                  SizedBox(width: 8),
                  Text(
                    '2. Photos',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label, {bool isRequired = true}) {
    return Padding(
      padding: const EdgeInsets.only(left: 2.0, bottom: 8.0),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF334155),
              letterSpacing: -0.2,
            ),
          ),
          if (isRequired)
            const Text(
              ' *',
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFormTextField({
    required TextEditingController controller,
    required String hintText,
    required TextInputType keyboardType,
    Widget? prefixIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: const TextStyle(
          color: Color(0xFF1E293B),
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: prefixIcon,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF0EA5E9), width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        ),
      ),
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          body: SafeArea(
            child: Column(
              children: [
                // ── Scrollable form ──────────────────────────────────────────
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTitleSection(),
                        const SizedBox(height: 24),

                        // Form Container Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Product Name
                              _buildFieldLabel('Product Name'),
                              _buildFormTextField(
                                controller: _productNameController,
                                hintText: 'e.g. Basmati Rice 5kg',
                                keyboardType: TextInputType.text,
                                prefixIcon: null,
                              ),
                              const SizedBox(height: 20),

                              // Category
                              _buildFieldLabel('Category'),
                              _loadingDropdowns
                                  ? Container(
                                      height: 54,
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                                      ),
                                      child: const Row(
                                        children: [
                                          SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9)),
                                            ),
                                          ),
                                          SizedBox(width: 12),
                                          Text(
                                            'Loading categories...',
                                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                          ),
                                        ],
                                      ),
                                    )
                                  : SearchablePicker(
                                      title: 'Select Category',
                                      selectedValue: _selectedCategory,
                                      items: _categories,
                                      hintText: 'Select Category',
                                      onChanged: (value) {
                                        setState(() {
                                          _selectedCategory = value;
                                          final match = _categoriesMap.firstWhere(
                                            (c) => c['productcategoryname'] == value,
                                            orElse: () => {},
                                          );
                                          _selectedCategoryId = match['productcategoryid'];
                                        });
                                      },
                                    ),
                              const SizedBox(height: 20),

                              // Unit
                              _buildFieldLabel('Unit'),
                              _loadingDropdowns
                                  ? const SizedBox.shrink()
                                  : SearchablePicker(
                                      title: 'Select Unit',
                                      selectedValue: _selectedUnit,
                                      items: _units,
                                      hintText: 'Select Unit',
                                      displayTransformer: (unit) =>
                                          unit == 'None' ? 'None (No Unit)' : unit,
                                      onChanged: (value) {
                                        setState(() {
                                          _selectedUnit = value;
                                          if (value == 'None') {
                                            _selectedUnitId = null;
                                          } else {
                                            final match = _unitsMap.firstWhere(
                                              (u) => u['productunitname'] == value,
                                              orElse: () => {},
                                            );
                                            _selectedUnitId = match['productunitid'];
                                          }
                                        });
                                      },
                                    ),
                              const SizedBox(height: 20),

                              // Date
                              _buildFieldLabel('Effective Date', isRequired: false),
                              GestureDetector(
                                onTap: _pickDate,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.02),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.calendar_today_rounded,
                                        color: Color(0xFF0EA5E9),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text(
                                          _selectedDate != null
                                              ? "${_selectedDate!.day.toString().padLeft(2, '0')}/${_selectedDate!.month.toString().padLeft(2, '0')}/${_selectedDate!.year}"
                                              : "Select Date",
                                          style: TextStyle(
                                            color: _selectedDate != null
                                                ? const Color(0xFF1E293B)
                                                : const Color(0xFF94A3B8),
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.arrow_drop_down_rounded,
                                        color: Color(0xFF94A3B8),
                                        size: 24,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Bottom Action Bar ────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: const Border(
                      top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Save changes button
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton(
                            onPressed: _submitting ? null : _saveChanges,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                              backgroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9)),
                                    ),
                                  )
                                : const Text(
                                    'Save',
                                    style: TextStyle(
                                      color: Color(0xFF475569),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 12),

                      // Next: Photos button
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _submitting ? null : _next,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0EA5E9),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Next',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      SizedBox(width: 6),
                                      Icon(Icons.arrow_forward_rounded, size: 18),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
