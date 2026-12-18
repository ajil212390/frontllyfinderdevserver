import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';

class QuickExtensionSheet extends StatefulWidget {
  final int companyId;
  final String companyName;
  final int supplierId;
  final Map<String, dynamic> bill;
  final List<Map<String, dynamic>>? allPendingBills;
  final VoidCallback onExtensionSuccess;

  const QuickExtensionSheet({
    super.key,
    required this.companyId,
    required this.companyName,
    required this.supplierId,
    required this.bill,
    this.allPendingBills,
    required this.onExtensionSuccess,
  });

  @override
  State<QuickExtensionSheet> createState() => _QuickExtensionSheetState();
}

class _QuickExtensionSheetState extends State<QuickExtensionSheet> {
  int _selectedPreset = 0; // 0: +7d, 1: +14d, 2: Month End, 3: Custom
  DateTime? _customDate;
  bool _otpSent = false;
  bool _isSendingOtp = false;
  bool _isConfirming = false;
  bool _isSuccess = false;
  DateTime? _extendedTo;
  String? _errorMsg;

  DateTime? _otpSentAt;
  static const int _otpResendSeconds = 60;

  final List<TextEditingController> _otpControllers =
      List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes =
      List.generate(4, (_) => FocusNode());

  int _liveExtensionCount = -1;

  @override
  void initState() {
    super.initState();
    _fetchLiveExtensionCount();
  }

  Future<void> _fetchLiveExtensionCount() async {
    try {
      final list = await CommitmentService.fetchBillCommitments(_billNo, billId: _billId);
      if (mounted && list.isNotEmpty) {
        setState(() {
          _liveExtensionCount = list.length;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  double get _billAmount {
    final amt = (widget.bill['amount'] as num?)?.toDouble() ??
        double.tryParse(widget.bill['amount']?.toString() ?? '') ?? 0.0;
    final paid = (widget.bill['paid_amount'] as num?)?.toDouble() ??
        double.tryParse(widget.bill['paid_amount']?.toString() ?? '') ?? 0.0;
    return ((widget.bill['balance'] as num?)?.toDouble() ?? (amt - paid)).clamp(0, double.infinity);
  }

  int get _existingExtensions {
    if (_liveExtensionCount >= 0) return _liveExtensionCount;
    final h = widget.bill['extension_count'] ??
        widget.bill['extensions_count'] ?? widget.bill['commitment_count'] ?? 0;
    return (h is int) ? h : int.tryParse(h.toString()) ?? 0;
  }

  int get _tokenCost => CommitmentService.calcPremiumExtensionTokens(
        billAmount: _billAmount, existingExtensionCount: _existingExtensions);

  double get _feePercent => CommitmentService.getEscalationRate(_existingExtensions) * 100;

  DateTime get _newDueDate {
    final today = DateTime.now();
    final d = DateTime(today.year, today.month, today.day);
    switch (_selectedPreset) {
      case 0: return d.add(const Duration(days: 7));
      case 1: return d.add(const Duration(days: 14));
      case 2: return DateTime(today.year, today.month + 1, 0);
      case 3: return _customDate ?? d.add(const Duration(days: 7));
      default: return d.add(const Duration(days: 7));
    }
  }

  int get _extensionDays {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(_newDueDate.year, _newDueDate.month, _newDueDate.day);
    return target.difference(today).inDays.clamp(1, 365);
  }

  String _fmtDate(DateTime dt) {
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${m[dt.month - 1]} ${dt.year}';
  }

  String _fmtCurr(double v) {
    final parts = v.toStringAsFixed(2).split('.');
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return '${parts[0].replaceAllMapped(reg, (mm) => '${mm[1]},')}.${parts[1]}';
  }

  String get _billNo =>
      (widget.bill['bill_no'] ?? widget.bill['supplierbillno'] ?? widget.bill['billno'] ?? 'Bill').toString();

  int get _billId {
    final id = widget.bill['id'] ?? widget.bill['supplierbillid'];
    return (id is int) ? id : int.tryParse(id?.toString() ?? '') ?? 0;
  }

  String get _otpString => _otpControllers.map((c) => c.text).join();

  int get _resendCountdown {
    if (_otpSentAt == null) return 0;
    final elapsed = DateTime.now().difference(_otpSentAt!).inSeconds;
    return (_otpResendSeconds - elapsed).clamp(0, _otpResendSeconds);
  }

  Future<void> _sendOtp() async {
    setState(() { _isSendingOtp = true; _errorMsg = null; });
    final result = await CommitmentService.requestExtensionOtp(
      companyId: widget.companyId,
      supplierId: widget.supplierId,
      billId: _billId,
      billNo: _billNo,
      newDueDate: _newDueDate.toIso8601String().split('T').first,
      extensionDays: _extensionDays,
      tokenCost: _tokenCost,
    );
    if (!mounted) return;
    setState(() { _isSendingOtp = false; });
    if (result['success'] == true) {
      if (result['extension_count'] != null) {
        final c = int.tryParse(result['extension_count'].toString());
        if (c != null) {
          _liveExtensionCount = c;
        }
      }
      setState(() { _otpSent = true; _otpSentAt = DateTime.now(); });
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) _otpFocusNodes[0].requestFocus();
      });
    } else {
      setState(() => _errorMsg = result['error']?.toString() ?? 'Failed to send OTP');
    }
  }

  Future<void> _confirmExtension() async {
    final otp = _otpString.trim();
    if (otp.length < 4) {
      setState(() => _errorMsg = 'Please enter the complete 4-digit OTP');
      return;
    }
    setState(() { _isConfirming = true; _errorMsg = null; });
    final prefs = await SharedPreferences.getInstance();
    final execId = prefs.getInt('executiveId');
    final result = await CommitmentService.verifyAndExtend(
      companyId: widget.companyId,
      supplierId: widget.supplierId,
      billId: _billId,
      billNo: _billNo,
      otpCode: otp,
      newDueDate: _newDueDate.toIso8601String().split('T').first,
      extensionDays: _extensionDays,
      tokenCost: _tokenCost,
      executiveId: execId,
    );
    if (!mounted) return;
    setState(() { _isConfirming = false; });
    if (result['success'] == true) {
      if (result['company_premium_tokens_balance'] != null) {
        final bal = (result['company_premium_tokens_balance'] as num).toInt();
        await prefs.setInt('company_premium_tokens_balance', bal);
        await prefs.setInt('company_premium_tokens_${widget.companyId}', bal);
        await WalletService.setBalance(
          role: UserRole.company,
          id: widget.companyId,
          balance: bal,
          tokenType: TokenType.premium,
        );
      }
      if (result['supplier_premium_tokens_balance'] != null) {
        final bal = (result['supplier_premium_tokens_balance'] as num).toInt();
        await prefs.setInt('supplier_premium_tokens_balance', bal);
        await prefs.setInt('supplier_premium_tokens_${widget.supplierId}', bal);
        await WalletService.setBalance(
          role: UserRole.supplier,
          id: widget.supplierId,
          balance: bal,
          tokenType: TokenType.premium,
        );
      }
      setState(() { _isSuccess = true; _extendedTo = _newDueDate; });
      widget.onExtensionSuccess();
      await Future.delayed(const Duration(milliseconds: 2000));
      if (mounted) Navigator.pop(context);
    } else {
      setState(() => _errorMsg = result['error']?.toString() ?? 'Invalid OTP. Please try again.');
    }
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 7)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Select New Due Date',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF0284C7), onPrimary: Colors.white,
            surface: Colors.white, onSurface: Color(0xFF0F172A),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _customDate = picked;
        _selectedPreset = 3;
        _otpSent = false;
        for (final c in _otpControllers) {
          c.clear();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final navBarPadding = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        (navBarPadding > 0 ? navBarPadding : 16.0) + bottom + 16.0,
      ),
      child: SingleChildScrollView(
        child: _isSuccess ? _buildSuccess() : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _handle(),
            _header(),
            const SizedBox(height: 14),
            _billCard(),
            const SizedBox(height: 14),
            _presets(),
            const SizedBox(height: 12),
            _newDueDateCard(),
            const SizedBox(height: 14),
            _tokenCard(),
            const SizedBox(height: 14),
            if (_errorMsg != null) _errorBanner(),
            if (!_otpSent) _sendOtpBtn() else _otpEntry(),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _handle() => Center(
        child: Container(
          width: 42,
          height: 4.5,
          margin: const EdgeInsets.only(top: 12, bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFCBD5E1),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      );

  Widget _header() => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                  ),
                  child: const Icon(
                    Icons.edit_calendar_rounded,
                    color: Color(0xFF0284C7),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Extend Due Date',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Bill #$_billNo • ${widget.companyName}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );

  Widget _billCard() {
    final dueDateStr = (widget.bill['due_date'] ?? widget.bill['supplierbillduedate'] ?? '').toString();
    final dueDate = DateTime.tryParse(dueDateStr);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statusCol('Balance Due', '₹ ${_fmtCurr(_billAmount)}'),
          Container(width: 1, height: 30, color: const Color(0xFFE2E8F0)),
          _statusCol('Current Due', dueDate != null ? _fmtDate(dueDate) : '-'),
          Container(width: 1, height: 30, color: const Color(0xFFE2E8F0)),
          _statusCol('Extensions', '$_existingExtensions recorded'),
        ],
      ),
    );
  }

  Widget _statusCol(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF64748B),
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _presets() {
    final presets = [('+7 Days', 0), ('+14 Days', 1), ('Month End', 2), ('Custom', 3)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'EXTEND BY',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF64748B),
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: presets.map((p) {
            final selected = _selectedPreset == p.$2;
            return Expanded(
              child: GestureDetector(
                onTap: () async {
                  if (p.$2 == 3) {
                    await _pickCustomDate();
                  } else {
                    setState(() {
                      _selectedPreset = p.$2;
                      _otpSent = false;
                      for (final c in _otpControllers) {
                        c.clear();
                      }
                    });
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: selected
                        ? const LinearGradient(
                            colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: selected ? null : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                      width: 1.2,
                    ),
                  ),
                  child: Text(
                    p.$1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _newDueDateCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'New Promised Due Date',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0369A1),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _fmtDate(_newDueDate),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0C4A6E),
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF0284C7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '+$_extensionDays Days',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tokenCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.stars_rounded,
                        color: Color(0xFFD97706),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Premium Extension Fee',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Extension #${_existingExtensions + 1} (${_feePercent.toStringAsFixed(0)}% Fee rate)',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    '$_tokenCost Tokens',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 13, color: Color(0xFF64748B)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tokens will be deducted from Store Wallet upon OTP verification.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _errorBanner() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFECACA)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _errorMsg!,
                  style: const TextStyle(
                    color: Color(0xFFDC2626),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _sendOtpBtn() => Container(
        width: double.infinity,
        height: 48,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: ElevatedButton(
          onPressed: _isSendingOtp ? null : _sendOtp,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _isSendingOtp
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 18, color: Colors.white),
                    SizedBox(width: 8),
                    Text(
                      'Request OTP from Store Owner',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
        ),
      );

  Widget _otpEntry() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'OTP sent to Store Owner app. Ask the store owner for the 4-digit code.',
                    style: TextStyle(
                      color: Color(0xFF16A34A),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'ENTER 4-DIGIT OTP',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF64748B),
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              4,
              (i) => Container(
                width: 58,
                height: 60,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                child: TextField(
                  controller: _otpControllers[i],
                  focusNode: _otpFocusNodes[i],
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 1,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: EdgeInsets.zero,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF0284C7), width: 2),
                    ),
                  ),
                  onChanged: (val) {
                    if (val.length == 1 && i < 3) {
                      _otpFocusNodes[i + 1].requestFocus();
                    } else if (val.isEmpty && i > 0) {
                      _otpFocusNodes[i - 1].requestFocus();
                    }
                    setState(() {});
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: StreamBuilder<int>(
              stream: Stream.periodic(const Duration(seconds: 1), (_) => _resendCountdown),
              builder: (ctx, snap) {
                final sec = snap.data ?? _resendCountdown;
                if (sec > 0) {
                  return Text(
                    'Resend OTP in ${sec}s',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8),
                      fontWeight: FontWeight.w500,
                    ),
                  );
                }
                return TextButton(
                  onPressed: _isSendingOtp
                      ? null
                      : () {
                          setState(() {
                            _otpSent = false;
                            for (final c in _otpControllers) {
                              c.clear();
                            }
                          });
                        },
                  child: const Text(
                    'Resend OTP',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            height: 48,
            decoration: BoxDecoration(
              color: _otpString.length == 4 ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ElevatedButton(
              onPressed: (_isConfirming || _otpString.length < 4) ? null : _confirmExtension,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isConfirming
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                        SizedBox(width: 10),
                        Text('Verifying & Extending...', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      ],
                    )
                  : Text(
                      'Confirm & Extend ($_tokenCost Tokens)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
            ),
          ),
        ],
      );

  Widget _buildSuccess() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _handle(),
            const SizedBox(height: 20),
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: Color(0xFFDCFCE7), shape: BoxShape.circle),
              child: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 44),
            ),
            const SizedBox(height: 18),
            const Text(
              'Due Date Extended!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 8),
            if (_extendedTo != null)
              Text(
                'New Due Date: ${_fmtDate(_extendedTo!)}',
                style: const TextStyle(fontSize: 14, color: Color(0xFF16A34A), fontWeight: FontWeight.w700),
              ),
            const SizedBox(height: 6),
            Text(
              '$_tokenCost tokens deducted from Store Wallet\nSupplier credited $_tokenCost tokens',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      );
}
