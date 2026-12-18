import 'package:flutter/material.dart';

import 'import_supplier_products_screen.dart';

/// Compatibility wrapper for the company's manual supplier catalogue selector.
class ManageSupplierProductsScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return ImportSupplierProductsScreen(
      supplierIdentifier: supplierId,
      supplierName: supplierName,
    );
  }
}
