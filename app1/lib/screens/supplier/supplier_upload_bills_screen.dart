import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';
import 'supplier_excel_preview_screen.dart';

class SupplierUploadBillsScreen extends StatefulWidget {
  final String supplierName;
  final bool showBackButton;

  const SupplierUploadBillsScreen({
    super.key,
    required this.supplierName,
    this.showBackButton = true,
  });

  @override
  State<SupplierUploadBillsScreen> createState() =>
      _SupplierUploadBillsScreenState();
}

class _SupplierUploadBillsScreenState extends State<SupplierUploadBillsScreen> {
  List<int>? _selectedBytes;
  String? _selectedFileName;
  bool _isUploading = false;
  bool _isLoadingPending = true;
  bool _didUploadSuccessfully = false;
  Map<String, dynamic>? _uploadResult;
  List<Map<String, dynamic>> _pendingBills = [];

  @override
  void initState() {
    super.initState();
    _loadPendingBills();
  }

  Future<void> _loadPendingBills() async {
    try {
      final resp = await ApiService.fetchSupplierPendingExcelBills();
      final list =
          (resp['pending_bills'] as List?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          [];
      if (mounted) {
        setState(() {
          _pendingBills = list;
          _isLoadingPending = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingPending = false);
    }
  }

  Future<void> _pickFile() async {
    HapticFeedback.selectionClick();
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'csv'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      List<int>? bytes = file.bytes;
      if ((bytes == null || bytes.isEmpty) &&
          file.path != null &&
          file.path!.isNotEmpty) {
        bytes = await XFile(file.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Could not read the selected file.',
            isError: true,
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _selectedBytes = bytes;
          _selectedFileName = file.name;
        });
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'File picker error: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _previewAndReviewFile() async {
    if (_selectedBytes == null || _selectedFileName == null || _isUploading) {
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _isUploading = true);
    try {
      final previewData = await ApiService.previewSupplierBillsExcel(
        fileBytes: _selectedBytes!,
        fileName: _selectedFileName!,
      );
      if (!mounted) return;
      setState(() => _isUploading = false);

      final parsedRows =
          (previewData['rows'] as List?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          [];
      final errs =
          (previewData['errors'] as List?)?.map((e) => e.toString()).toList() ??
          [];
      if (parsedRows.isEmpty) {
        CustomSnackBar.show(
          context: context,
          message: errs.isNotEmpty
              ? errs.first
              : 'No valid bill rows found in the selected file.',
          isError: true,
        );
        return;
      }

      final skipped = (previewData['skipped_count'] as num?)?.toInt() ?? 0;

      final res = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
          builder: (_) => SupplierExcelPreviewScreen(
            fileName: _selectedFileName!,
            rows: parsedRows,
            errors: errs,
            skippedCount: skipped,
          ),
        ),
      );
      if (res == null || !mounted) return;

      setState(() {
        _uploadResult = res;
        _didUploadSuccessfully = true;
      });
      await _loadPendingBills();
      if (!mounted) return;
      final mapped = (res['mapped_count'] as num?)?.toInt() ?? 0;
      final pending = (res['pending_gst_count'] as num?)?.toInt() ?? 0;
      CustomSnackBar.show(
        context: context,
        message:
            'Submitted $mapped bill${mapped == 1 ? '' : 's'}${pending > 0 ? ' · $pending pending' : ''}.',
        isError: false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  String _formatSize(int byteCount) {
    if (byteCount < 1024) return '$byteCount B';
    if (byteCount < 1024 * 1024) {
      return '${(byteCount / 1024).toStringAsFixed(1)} KB';
    }
    return '${(byteCount / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _buildColumnChip(String text, {bool required = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: required ? CompanyGlassTokens.softBlue : const Color(0xFFF3F6FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        required ? '$text *' : text,
        style: CompanyGlassTokens.textStyle(
          size: 12,
          weight: required ? FontWeight.w700 : FontWeight.w600,
          color: required ? CompanyGlassTokens.blue : CompanyGlassTokens.muted,
        ),
      ),
    );
  }

  Widget _buildUploadCard() {
    final hasFile = _selectedBytes != null && _selectedFileName != null;
    return GlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: _isUploading ? null : _pickFile,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
              decoration: BoxDecoration(
                color: hasFile
                    ? const Color(0xFFF3F7FE)
                    : const Color(0xFFF6F9FF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: hasFile
                      ? CompanyGlassTokens.blue.withValues(alpha: 0.35)
                      : const Color(0xFFD9E3F5),
                  width: 1.3,
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      color: CompanyGlassTokens.softBlue,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      hasFile
                          ? Icons.description_outlined
                          : Icons.upload_file_rounded,
                      color: CompanyGlassTokens.blue,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    hasFile ? _selectedFileName! : 'Select Excel or CSV file',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 15.5,
                      weight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasFile
                        ? '${_formatSize(_selectedBytes!.length)} · Tap to choose another file'
                        : 'Supports .xlsx and .csv customer bill sheets',
                    textAlign: TextAlign.center,
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: (!hasFile || _isUploading) ? null : _previewAndReviewFile,
            child: Container(
              height: 48,
              width: double.infinity,
              decoration: BoxDecoration(
                color: hasFile
                    ? CompanyGlassTokens.blue
                    : const Color(0xFFCCD7EC),
                borderRadius: BorderRadius.circular(22),
              ),
              alignment: Alignment.center,
              child: _isUploading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.3,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.visibility_outlined,
                          size: 18,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Preview & Review',
                          style: CompanyGlassTokens.textStyle(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: Colors.white,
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

  Widget _buildColumnsGuideCard() {
    return GlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: CompanyGlassTokens.softBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.table_chart_outlined,
                  size: 18,
                  color: CompanyGlassTokens.blue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Excel Column Format',
                  style: CompanyGlassTokens.textStyle(
                    size: 15.5,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Bills are matched using Customer GSTIN so each company sees only its own bills.',
            style: CompanyGlassTokens.textStyle(
              size: 12.5,
              color: CompanyGlassTokens.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _buildColumnChip('Customer GST', required: true),
              _buildColumnChip('Bill No', required: true),
              _buildColumnChip('Amount', required: true),
              _buildColumnChip('Bill Date'),
              _buildColumnChip('Due Date'),
              _buildColumnChip('Paid Amount'),
              _buildColumnChip('Balance'),
              _buildColumnChip('Narration'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard() {
    final res = _uploadResult;
    if (res == null) return const SizedBox.shrink();

    final mappedCount = (res['mapped_count'] as num?)?.toInt() ?? 0;
    final pendingCount = (res['pending_gst_count'] as num?)?.toInt() ?? 0;
    final skippedCount = (res['skipped_count'] as num?)?.toInt() ?? 0;
    final matchedCompanies =
        (res['matched_companies'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        [];
    final unmatchedGsts =
        (res['unmatched_gsts'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        [];
    final errors =
        (res['errors'] as List?)?.map((e) => e.toString()).toList() ?? [];

    return GlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'UPLOAD SUMMARY',
            style: CompanyGlassTokens.textStyle(
              size: 11.5,
              weight: FontWeight.w800,
              color: CompanyGlassTokens.blue,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _statBox(
                  value: '$mappedCount',
                  label: 'Linked',
                  color: CompanyGlassTokens.green,
                  bg: CompanyGlassTokens.greenSoft,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statBox(
                  value: '$pendingCount',
                  label: 'Pending',
                  color: const Color(0xFFC25710),
                  bg: const Color(0xFFFFF3E6),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statBox(
                  value: '$skippedCount',
                  label: 'Skipped',
                  color: CompanyGlassTokens.muted,
                  bg: const Color(0xFFF1F4F9),
                ),
              ),
            ],
          ),
          if (matchedCompanies.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Linked Companies',
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (final c in matchedCompanies)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F9FF),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        size: 18,
                        color: CompanyGlassTokens.green,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (c['company_name'] ?? 'Company').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 13.5,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'GST: ${c['gst']} · ${c['bills_count']} bill${c['bills_count'] == 1 ? '' : 's'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 11.5,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatInr(
                          (c['total_amount'] as num?)?.toDouble() ?? 0.0,
                        ),
                        style: CompanyGlassTokens.textStyle(
                          size: 13.5,
                          weight: FontWeight.w800,
                          color: CompanyGlassTokens.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (unmatchedGsts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Awaiting Company GST Registration',
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                weight: FontWeight.w800,
                color: const Color(0xFFC25710),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Saved safely — these bills will auto-link as soon as the customer enters their GSTIN in Company Profile.',
              style: CompanyGlassTokens.textStyle(
                size: 12,
                color: CompanyGlassTokens.muted,
              ),
            ),
            const SizedBox(height: 8),
            for (final u in unmatchedGsts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8F1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 17,
                        color: Color(0xFFC25710),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GST: ${u['gst'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 13.5,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${u['bills_count']} bill${u['bills_count'] == 1 ? '' : 's'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 11.5,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatInr(
                          (u['total_amount'] as num?)?.toDouble() ?? 0.0,
                        ),
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          weight: FontWeight.w700,
                          color: const Color(0xFFC25710),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (errors.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final err in errors)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• $err',
                  style: CompanyGlassTokens.textStyle(
                    size: 11.5,
                    color: CompanyGlassTokens.red,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _statBox({
    required String value,
    required String label,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: CompanyGlassTokens.textStyle(
              size: 18,
              weight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: CompanyGlassTokens.textStyle(
              size: 11,
              weight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    final page = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              topInset + 14,
              16,
              bottomInset + (widget.showBackButton ? 28 : 100),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (widget.showBackButton) ...[
                      GlassBackButton(
                        onPressed: () =>
                            Navigator.of(context).pop(_didUploadSuccessfully),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        widget.showBackButton ? 'Upload Bills' : 'Buyer Bills',
                        style: CompanyGlassTokens.textStyle(
                          size: 24,
                          weight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildUploadCard(),
                if (_uploadResult != null) ...[
                  const SizedBox(height: 14),
                  _buildResultCard(),
                ],
                const SizedBox(height: 14),
                _buildColumnsGuideCard(),
                if (!_isLoadingPending && _pendingBills.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'PENDING GST MATCH (${_pendingBills.length})',
                    style: CompanyGlassTokens.textStyle(
                      size: 11.5,
                      weight: FontWeight.w800,
                      color: CompanyGlassTokens.muted,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 10),
                  GlassCard(
                    borderRadius: 22,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (int i = 0; i < _pendingBills.length; i++) ...[
                          if (i > 0)
                            const Divider(
                              height: 1,
                              indent: 16,
                              endIndent: 16,
                              color: CompanyGlassTokens.divider,
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'GST: ${_pendingBills[i]['customer_gst'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CompanyGlassTokens.textStyle(
                                          size: 14.5,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Bill #${_pendingBills[i]['bill_no']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CompanyGlassTokens.textStyle(
                                          size: 12,
                                          color: CompanyGlassTokens.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      formatInr(
                                        (_pendingBills[i]['amount'] as num?)
                                                ?.toDouble() ??
                                            0.0,
                                      ),
                                      style: CompanyGlassTokens.textStyle(
                                        size: 14,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'Bal: ${formatInr((_pendingBills[i]['balance'] as num?)?.toDouble() ?? 0.0)}',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 11.5,
                                        weight: FontWeight.w600,
                                        color: const Color(0xFFC25710),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (!widget.showBackButton) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_didUploadSuccessfully);
      },
      child: page,
    );
  }
}
