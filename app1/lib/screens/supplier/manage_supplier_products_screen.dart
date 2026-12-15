import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../models/product.dart';
import '../../widgets/custom_snackbar.dart';

class ManageSupplierProductsScreen extends StatefulWidget {
  final int supplierId;
  final String supplierName;
  final int companyId;

  const ManageSupplierProductsScreen({
    super.key,
    required this.supplierId,
    required this.supplierName,
    required this.companyId,
  });

  @override
  State<ManageSupplierProductsScreen> createState() => _ManageSupplierProductsScreenState();
}

class _ManageSupplierProductsScreenState extends State<ManageSupplierProductsScreen> {
  bool _isLoading = true;
  List<Product> _allCompanyProducts = [];
  Set<int> _assignedProductIds = {};
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      // Fetch all products for the company
      final productData = await ApiService.fetchAdminUserProducts(widget.companyId);
      final productsList = List<Map<String, dynamic>>.from(productData['products'] ?? []);
      final products = productsList.map((p) => Product.fromJson(p)).toList();
      
      // Fetch currently assigned products for this supplier in this company
      final assigned = await SupplierService.getSupplierProducts(widget.supplierId, companyId: widget.companyId);
      
      final assignedIds = assigned
          .map((p) => (p['product_id'] as num?)?.toInt() ?? int.tryParse(p['product_id']?.toString() ?? '') ?? 0)
          .where((id) => id > 0)
          .toSet();

      if (mounted) {
        setState(() {
          _allCompanyProducts = products;
          _assignedProductIds = assignedIds;
        });
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Failed to load products: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveChanges() async {
    setState(() => _isSaving = true);
    try {
      await SupplierService.manageSupplierProducts(
        widget.supplierId, 
        _assignedProductIds.toList()
      );
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Products updated successfully', isError: false);
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Failed to save changes: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Manage Products', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text(widget.supplierName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white70)),
          ],
        ),
        backgroundColor: const Color(0xFF0EA5E9),
        foregroundColor: Colors.white,
        actions: [
          if (!_isLoading)
            IconButton(
              icon: _isSaving 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.check_rounded),
              onPressed: _isSaving ? null : _saveChanges,
              tooltip: 'Save Changes',
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9))))
          : _allCompanyProducts.isEmpty
              ? const Center(child: Text('No products found for this company.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _allCompanyProducts.length,
                  itemBuilder: (context, index) {
                    final product = _allCompanyProducts[index];
                    final isAssigned = _assignedProductIds.contains(product.id);
                    
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isAssigned ? const Color(0xFF0EA5E9) : const Color(0xFFE5E7EB),
                          width: isAssigned ? 1.5 : 1,
                        ),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2)),
                        ],
                      ),
                      child: CheckboxListTile(
                        value: isAssigned,
                        onChanged: (bool? value) {
                          if (product.id == null) return;
                          setState(() {
                            if (value == true) {
                              _assignedProductIds.add(product.id!);
                            } else {
                              _assignedProductIds.remove(product.id!);
                            }
                          });
                        },
                        activeColor: const Color(0xFF0EA5E9),
                        title: Text(
                          product.name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        subtitle: product.category.isNotEmpty
                            ? Text(
                                product.category,
                                style: TextStyle(color: Colors.grey[600]),
                              )
                            : null,
                        secondary: (product.images.isNotEmpty && product.images.first.path.startsWith('http'))
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.network(
                                  product.images.first.path,
                                  width: 50,
                                  height: 50,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(Icons.image_not_supported, size: 40),
                                ),
                              )
                            : const Icon(Icons.inventory_2_outlined, size: 40, color: Colors.grey),
                      ),
                    );
                  },
                ),
    );
  }
}
