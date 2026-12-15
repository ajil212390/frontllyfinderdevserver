import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';

class SupplierExcelPreviewScreen extends StatefulWidget {
  final String fileName;
  final List<Map<String, dynamic>> rows;
  final List<String> errors;
  final int skippedCount;

  const SupplierExcelPreviewScreen({
    super.key,
    required this.fileName,
    required this.rows,
    this.errors = const [],
    this.skippedCount = 0,
  });

  @override
  State<SupplierExcelPreviewScreen> createState() =>
      _SupplierExcelPreviewScreenState();
}

class _SupplierExcelPreviewScreenState
    extends State<SupplierExcelPreviewScreen> {
  late final Set<int> _selectedIndices = {
    for (int i = 0; i < widget.rows.length; i++) i,
  };
  bool _isSubmitting = false;

  bool get _allSelected =>
      widget.rows.isNotEmpty && _selectedIndices.length == widget.rows.length;

  void _toggleAll() {
    HapticFeedback.selectionClick();
    setState(() {
      if (_allSelected) {
        _selectedIndices.clear();
      } else {
        for (int i = 0; i < widget.rows.length; i++) {
          _selectedIndices.add(i);
        }
      }
    });
  }

  Future<void> _submitSelected() async {
    if (_selectedIndices.isEmpty || _isSubmitting) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);
    try {
      final selectedRows = _selectedIndices.toList()..sort();
      final payload = [for (final idx in selectedRows) widget.rows[idx]];
      final result = await ApiService.submitSupplierBillsRows(rows: payload);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final selectedRows = [
      for (int i = 0; i < widget.rows.length; i++)
        if (_selectedIndices.contains(i)) widget.rows[i],
    ];
    final matchedSelected =
        selectedRows.where((r) => r['is_matched'] == true).length;
    final pendingSelected = selectedRows.length - matchedSelected;
    final totalSelectedAmount = selectedRows.fold<double>(
      0.0,
      (sum, r) => sum + ((r['amount'] as num?)?.toDouble() ?? 0.0),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        bottomNavigationBar: Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            border: const Border(
              top: BorderSide(color: CompanyGlassTokens.divider, width: 1),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14141E3C),
                blurRadius: 16,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_selectedIndices.length} of ${widget.rows.length} selected',
                      style: CompanyGlassTokens.textStyle(
                        size: 13.5,
                        weight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      formatInr(totalSelectedAmount),
                      style: CompanyGlassTokens.textStyle(
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: CompanyGlassTokens.blue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: (_selectedIndices.isEmpty || _isSubmitting)
                    ? null
                    : _submitSelected,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: _selectedIndices.isNotEmpty
                        ? CompanyGlassTokens.blue
                        : const Color(0xFFCCD7EC),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Submit Bills',
                          style: CompanyGlassTokens.textStyle(
                            size: 14,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
        body: CompanyGlassScaffoldBackground(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: topInset + 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const GlassBackButton(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Review Excel',
                            style: CompanyGlassTokens.textStyle(
                              size: 24,
                              weight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            widget.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CompanyGlassTokens.textStyle(
                              size: 12.5,
                              color: CompanyGlassTokens.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: _toggleAll,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.softBlue,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          _allSelected ? 'Deselect All' : 'Select All',
                          style: CompanyGlassTokens.textStyle(
                            size: 12,
                            weight: FontWeight.w700,
                            color: CompanyGlassTokens.blue,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: _summaryPill(
                        '${selectedRows.length}',
                        'Bills',
                        CompanyGlassTokens.blue,
                        CompanyGlassTokens.softBlue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _summaryPill(
                        '$matchedSelected',
                        'Matched',
                        CompanyGlassTokens.green,
                        CompanyGlassTokens.greenSoft,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _summaryPill(
                        '$pendingSelected',
                        'Pending',
                        const Color(0xFFC25710),
                        const Color(0xFFFFF3E6),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.skippedCount > 0 || widget.errors.isNotEmpty) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: CompanyGlassTokens.redSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      widget.errors.isNotEmpty
                          ? '${widget.skippedCount} row(s) skipped · ${widget.errors.first}'
                          : '${widget.skippedCount} row(s) skipped due to missing GST, Bill No, or Amount.',
                      style: CompanyGlassTokens.textStyle(
                        size: 12,
                        weight: FontWeight.w600,
                        color: CompanyGlassTokens.red,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: widget.rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final row = widget.rows[idx];
                    final isSelected = _selectedIndices.contains(idx);
                    final isMatched = row['is_matched'] == true;
                    final compName =
                        (row['matched_company_name'] ?? '').toString().trim();
                    final gst = (row['customer_gst'] ?? '').toString();
                    final billNo = (row['bill_no'] ?? '').toString();
                    final billDate = (row['bill_date'] ?? '').toString();
                    final dueDate = (row['due_date'] ?? '').toString();
                    final amount = (row['amount'] as num?)?.toDouble() ?? 0.0;
                    final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0.0;
                    final balance = (row['balance'] as num?)?.toDouble() ?? 0.0;
                    final narration = (row['narration'] ?? '').toString().trim();

                    return GlassCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (isSelected) {
                            _selectedIndices.remove(idx);
                          } else {
                            _selectedIndices.add(idx);
                          }
                        });
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: isSelected,
                            activeColor: CompanyGlassTokens.blue,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(5),
                            ),
                            onChanged: (val) {
                              HapticFeedback.selectionClick();
                              setState(() {
                                if (val == true) {
                                  _selectedIndices.add(idx);
                                } else {
                                  _selectedIndices.remove(idx);
                                }
                              });
                            },
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        billNo,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CompanyGlassTokens.textStyle(
                                          size: 15.5,
                                          weight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      formatInr(amount),
                                      style: CompanyGlassTokens.textStyle(
                                        size: 15,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'GST: $gst',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 12,
                                        weight: FontWeight.w700,
                                        color: CompanyGlassTokens.muted,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isMatched
                                            ? CompanyGlassTokens.greenSoft
                                            : const Color(0xFFFFF3E6),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        isMatched
                                            ? (compName.isNotEmpty
                                                ? compName
                                                : 'Registered')
                                            : 'Awaiting GST',
                                        style: CompanyGlassTokens.textStyle(
                                          size: 10.5,
                                          weight: FontWeight.w700,
                                          color: isMatched
                                              ? CompanyGlassTokens.green
                                              : const Color(0xFFC25710),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Date: $billDate · Due: $dueDate',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 11.5,
                                    color: CompanyGlassTokens.muted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Paid: ${formatInr(paid)} · Balance: ${formatInr(balance)}',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 12,
                                    weight: FontWeight.w600,
                                    color: CompanyGlassTokens.ink,
                                  ),
                                ),
                                if (narration.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    narration,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11.5,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryPill(String value, String label, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: CompanyGlassTokens.textStyle(
              size: 15,
              weight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: CompanyGlassTokens.textStyle(
              size: 11.5,
              weight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
