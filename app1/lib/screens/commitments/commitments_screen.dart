import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/frontlly_coin_badge.dart';
import '../company/company_glass_theme.dart';

class CommitmentsScreen extends StatefulWidget {
  final CommitmentMode mode;
  final int? userId;
  final int? companyId;
  final String partyTitle;
  final List<Map<String, dynamic>>? initialBills;

  const CommitmentsScreen({
    super.key,
    required this.mode,
    this.userId,
    this.companyId,
    required this.partyTitle,
    this.initialBills,
  });

  @override
  State<CommitmentsScreen> createState() => _CommitmentsScreenState();
}

enum _CommitmentTab { today, upcoming, overdue, all }
enum _RangePreset { nextMonthEnd, days10, days30, days60, custom }

class _CommitmentsScreenState extends State<CommitmentsScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<CommitmentItem> _allCommitments = [];
  String _searchQuery = '';

  _CommitmentTab _activeTab = _CommitmentTab.today;
  _RangePreset _activeRangePreset = _RangePreset.nextMonthEnd;

  late DateTime _rangeStart;
  late DateTime _rangeEnd;

  static const Color _bgScreen = Color(0xFFF8FAFC);
  static const Color _tileBorderColor = Color(0xFFCBD5E1);
  static const Color _primarySky = Color(0xFF0EA5E9);
  static const Color _primarySkyDark = Color(0xFF0284C7);

  static DateTime _getNextMonthEnd(DateTime now) {
    final firstDayAfterNextMonth = DateTime(now.year, now.month + 2, 1);
    final lastDayNextMonth = firstDayAfterNextMonth.subtract(const Duration(days: 1));
    return DateTime(lastDayNextMonth.year, lastDayNextMonth.month, lastDayNextMonth.day, 23, 59, 59);
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _rangeStart = DateTime(now.year, now.month, now.day);
    _rangeEnd = _getNextMonthEnd(now);
    _loadCommitments();
  }

  Future<void> _loadCommitments() async {
    if (widget.userId == null && (widget.initialBills == null || widget.initialBills!.isEmpty)) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'No user session available to load commitments.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await CommitmentService.fetchAggregatedCommitments(
        userId: widget.userId ?? 0,
        mode: widget.mode,
        initialBills: widget.initialBills,
      );

      if (mounted) {
        setState(() {
          _allCommitments = items;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<DateTimeRange?> _pickDateRange(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return await showDateRangePicker(
      context: context,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 730)),
      initialDateRange: DateTimeRange(start: _rangeStart, end: _rangeEnd),
      helpText: 'Select Due Date Range',
      saveText: 'Apply Range',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            scaffoldBackgroundColor: Colors.white,
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.white,
              foregroundColor: Color(0xFF0F172A),
              elevation: 0,
              scrolledUnderElevation: 0,
              iconTheme: IconThemeData(color: Color(0xFF0F172A)),
              titleTextStyle: TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            colorScheme: const ColorScheme.light(
              primary: _primarySkyDark,
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFE0F2FE),
              onPrimaryContainer: _primarySkyDark,
              secondary: Color(0xFFE0F2FE),
              onSecondary: _primarySkyDark,
              secondaryContainer: Color(0xFFE0F2FE),
              onSecondaryContainer: _primarySkyDark,
              surface: Colors.white,
              onSurface: Color(0xFF0F172A),
              surfaceContainerHighest: Color(0xFFF8FAFC),
              onSurfaceVariant: Color(0xFF64748B),
              outline: Color(0xFFCBD5E1),
            ),
            datePickerTheme: DatePickerThemeData(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              headerBackgroundColor: Colors.white,
              headerForegroundColor: const Color(0xFF0F172A),
              headerHeadlineStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
                letterSpacing: -0.5,
              ),
              headerHelpStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF64748B),
              ),
              rangePickerBackgroundColor: Colors.white,
              rangePickerSurfaceTintColor: Colors.transparent,
              rangePickerHeaderBackgroundColor: Colors.white,
              rangePickerHeaderForegroundColor: const Color(0xFF0F172A),
              rangePickerHeaderHeadlineStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
                letterSpacing: -0.5,
              ),
              rangePickerHeaderHelpStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF64748B),
              ),
              rangeSelectionBackgroundColor: const Color(0xFFE0F2FE),
              rangeSelectionOverlayColor: WidgetStateProperty.all(const Color(0xFFE0F2FE)),
              todayBorder: const BorderSide(color: _primarySkyDark, width: 1.5),
              todayForegroundColor: WidgetStateProperty.all(_primarySkyDark),
              weekdayStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF64748B),
              ),
              yearStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: _primarySkyDark,
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
  }

  Widget _durationShortcutChip(
    StateSetter setModalState,
    String label,
    VoidCallback onSelect,
  ) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setModalState(onSelect);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  void _showCustomRangeBottomSheet() async {
    DateTime tempStart = _rangeStart;
    DateTime tempEnd = _rangeEnd;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            final daysCount = tempEnd.difference(tempStart).inDays + 1;
            final navBarPadding = MediaQuery.of(modalCtx).padding.bottom;
            final bottomInset = MediaQuery.of(modalCtx).viewInsets.bottom;

            return Container(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                (navBarPadding > 0 ? navBarPadding : 16.0) + bottomInset + 16.0,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Header Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Custom Date Range',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.4,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Filter commitments by due date window',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.pop(modalCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // From / To Cards Row
                  Row(
                    children: [
                      // Start Date Box
                      Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: modalCtx,
                              initialDate: tempStart,
                              firstDate: DateTime.now().subtract(const Duration(days: 365)),
                              lastDate: DateTime.now().add(const Duration(days: 730)),
                              builder: (c, ch) => Theme(
                                data: Theme.of(c).copyWith(
                                  colorScheme: const ColorScheme.light(
                                    primary: _primarySkyDark,
                                    onPrimary: Colors.white,
                                    surface: Colors.white,
                                    onSurface: Color(0xFF0F172A),
                                  ),
                                ),
                                child: ch!,
                              ),
                            );
                            if (picked != null) {
                              setModalState(() {
                                tempStart = picked;
                                if (tempEnd.isBefore(tempStart)) {
                                  tempEnd = tempStart.add(const Duration(days: 7));
                                }
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'FROM DATE',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: _primarySkyDark,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.calendar_today_rounded, size: 14, color: Color(0xFF64748B)),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatDateShort(tempStart),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Arrow icon
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Color(0xFFE0F2FE),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.arrow_forward_rounded, size: 14, color: _primarySkyDark),
                      ),
                      const SizedBox(width: 10),
                      // End Date Box
                      Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: modalCtx,
                              initialDate: tempEnd.isAfter(tempStart) ? tempEnd : tempStart,
                              firstDate: tempStart,
                              lastDate: DateTime.now().add(const Duration(days: 730)),
                              builder: (c, ch) => Theme(
                                data: Theme.of(c).copyWith(
                                  colorScheme: const ColorScheme.light(
                                    primary: _primarySkyDark,
                                    onPrimary: Colors.white,
                                    surface: Colors.white,
                                    onSurface: Color(0xFF0F172A),
                                  ),
                                ),
                                child: ch!,
                              ),
                            );
                            if (picked != null) {
                              setModalState(() {
                                tempEnd = picked;
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TO DATE',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: _primarySkyDark,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.event_rounded, size: 14, color: Color(0xFF64748B)),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatDateShort(tempEnd),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Duration Pill
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.schedule_rounded, size: 14, color: _primarySkyDark),
                        const SizedBox(width: 6),
                        Text(
                          '$daysCount Days (${_formatDateShort(tempStart)} – ${_formatDateShort(tempEnd)})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _primarySkyDark,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Quick duration presets
                  const Text(
                    'QUICK DURATION',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF64748B),
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _durationShortcutChip(setModalState, '7 Days', () {
                          tempEnd = tempStart.add(const Duration(days: 7));
                        }),
                        const SizedBox(width: 8),
                        _durationShortcutChip(setModalState, '15 Days', () {
                          tempEnd = tempStart.add(const Duration(days: 15));
                        }),
                        const SizedBox(width: 8),
                        _durationShortcutChip(setModalState, '30 Days', () {
                          tempEnd = tempStart.add(const Duration(days: 30));
                        }),
                        const SizedBox(width: 8),
                        _durationShortcutChip(setModalState, '60 Days', () {
                          tempEnd = tempStart.add(const Duration(days: 60));
                        }),
                        const SizedBox(width: 8),
                        _durationShortcutChip(setModalState, '90 Days', () {
                          tempEnd = tempStart.add(const Duration(days: 90));
                        }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Full Calendar Picker shortcut
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await _pickDateRange(modalCtx);
                      if (picked != null) {
                        setModalState(() {
                          tempStart = picked.start;
                          tempEnd = picked.end;
                        });
                      }
                    },
                    icon: const Icon(Icons.date_range_rounded, size: 16),
                    label: const Text('Open Calendar Grid'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primarySkyDark,
                      side: const BorderSide(color: Color(0xFFBAE6FD), width: 1.2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      minimumSize: const Size(double.infinity, 42),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Apply button with signature gradient
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(modalCtx);
                      setState(() {
                        _activeRangePreset = _RangePreset.custom;
                        _rangeStart = tempStart;
                        _rangeEnd = tempEnd;
                      });
                    },
                    child: Container(
                      height: 48,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Apply Range Filter',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _applyRangePreset(_RangePreset preset) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (preset == _RangePreset.custom) {
      _showCustomRangeBottomSheet();
      return;
    }

    setState(() {
      _activeRangePreset = preset;
      switch (preset) {
        case _RangePreset.nextMonthEnd:
          _rangeStart = today;
          _rangeEnd = _getNextMonthEnd(now);
          break;
        case _RangePreset.days10:
          _rangeStart = today;
          _rangeEnd = today.add(const Duration(days: 10, hours: 23, minutes: 59, seconds: 59));
          break;
        case _RangePreset.days30:
          _rangeStart = today;
          _rangeEnd = today.add(const Duration(days: 30, hours: 23, minutes: 59, seconds: 59));
          break;
        case _RangePreset.days60:
          _rangeStart = today;
          _rangeEnd = today.add(const Duration(days: 60, hours: 23, minutes: 59, seconds: 59));
          break;
        case _RangePreset.custom:
          break;
      }
    });
  }

  List<CommitmentItem> get _filteredCommitments {
    final query = _searchQuery.trim().toLowerCase();

    return _allCommitments.where((item) {
      // 1. Search filter
      if (query.isNotEmpty) {
        final matchesBill = item.billNo.toLowerCase().contains(query);
        final matchesParty = item.partyName.toLowerCase().contains(query);
        if (!matchesBill && !matchesParty) return false;
      }

      // 2. Tab filter
      switch (_activeTab) {
        case _CommitmentTab.today:
          return item.isDueToday;
        case _CommitmentTab.upcoming:
          if (item.isOverdue || item.isDueToday) return false;
          final due = DateTime(
            item.currentDueDate.year,
            item.currentDueDate.month,
            item.currentDueDate.day,
          );
          final start = DateTime(
            _rangeStart.year,
            _rangeStart.month,
            _rangeStart.day,
          );
          final end = DateTime(
            _rangeEnd.year,
            _rangeEnd.month,
            _rangeEnd.day,
            23,
            59,
            59,
          );
          return (due.isAfter(start) || due.isAtSameMomentAs(start)) &&
              (due.isBefore(end) || due.isAtSameMomentAs(end));
        case _CommitmentTab.overdue:
          return item.isOverdue && !item.isSettled;
        case _CommitmentTab.all:
          return true;
      }
    }).toList();
  }

  String _formatCurrency(double amount) {
    return '₹ ${amount.toStringAsFixed(2)}';
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '-';
    return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';
  }

  String _formatDateShort(DateTime dt) {
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  Future<void> _makePhoneCall(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open phone dialer')),
        );
      }
    }
  }

  bool _isAdjustmentNote(CommitmentItem item) {
    final raw = item.rawBill;
    final rawType = (raw['type'] ?? raw['voucher_type'] ?? raw['bill_type'] ?? '').toString().toLowerCase();
    return rawType.contains('debit') ||
        rawType.contains('credit') ||
        rawType.contains('return') ||
        rawType.contains('refund') ||
        raw['is_return'] == true ||
        raw['is_note'] == true ||
        raw['is_debit_note'] == true ||
        raw['is_credit_note'] == true;
  }

  void _showRoadmapModal(CommitmentItem item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => CommitmentRoadmapBottomSheet(
        item: item,
        mode: widget.mode,
        onOpenExtend: widget.mode == CommitmentMode.company && !item.isSettled && !_isAdjustmentNote(item)
            ? () {
                Navigator.pop(modalCtx);
                _showExtendDueDateModal(item);
              }
            : null,
      ),
    );
  }

  void _showExtendDueDateModal(CommitmentItem item) async {
    if (_isAdjustmentNote(item)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Debit notes and credit notes cannot be extended.')),
      );
      return;
    }
    if (item.isSettled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This bill is already settled and cannot be extended.')),
      );
      return;
    }
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => _ExtendDueDateBottomSheet(
        item: item,
        mode: widget.mode,
        companyId: widget.companyId,
        onCommitmentAdded: () {
          Navigator.pop(modalCtx, true);
        },
      ),
    );

    if (result == true) {
      _loadCommitments();
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final overdueList = _allCommitments.where((e) => e.isOverdue && !e.isSettled).toList();

    final displayedItems = _filteredCommitments;
    final double activeTotalAmount = displayedItems.fold(0.0, (sum, item) => sum + item.balance);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _bgScreen,
        body: Column(
          children: [
            // Top Bar
            Container(
              padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 10),
              decoration: const BoxDecoration(
                color: _bgScreen,
              ),
              child: Row(
                children: [
                  const AppBackButton(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Commitments',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                            letterSpacing: -0.5,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.mode == CommitmentMode.company
                              ? 'Outgoing Payables'
                              : 'Incoming Receivables',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable Content
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadCommitments,
                color: _primarySky,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ── 1. Clean Segmented Tab Bar (Simple, flat, no glow) ──
                            Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                              ),
                              padding: const EdgeInsets.all(3),
                              child: Row(
                                children: [
                                  _buildCapsuleTab(
                                    label: 'Today',
                                    tab: _CommitmentTab.today,
                                  ),
                                  const SizedBox(width: 3),
                                  _buildCapsuleTab(
                                    label: 'Upcoming',
                                    tab: _CommitmentTab.upcoming,
                                  ),
                                  const SizedBox(width: 3),
                                  _buildCapsuleTab(
                                    label: 'Overdue',
                                    tab: _CommitmentTab.overdue,
                                    hasAlert: overdueList.isNotEmpty,
                                  ),
                                ],
                              ),
                            ),

                            // ── 2. Date Range Selectors (when Upcoming tab active) ──
                            if (_activeTab == _CommitmentTab.upcoming) ...[
                              const SizedBox(height: 10),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: [
                                    _buildRangeChip(' Month End', _RangePreset.nextMonthEnd),
                                    const SizedBox(width: 8),
                                    _buildRangeChip('10 Days', _RangePreset.days10),
                                    const SizedBox(width: 8),
                                    _buildRangeChip('30 Days', _RangePreset.days30),
                                    const SizedBox(width: 8),
                                    _buildRangeChip('60 Days', _RangePreset.days60),
                                    const SizedBox(width: 8),
                                    _buildRangeChip('Custom Range...', _RangePreset.custom, isCustom: true),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              GestureDetector(
                                onTap: () => _applyRangePreset(_RangePreset.custom),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_month_rounded, size: 16, color: _primarySkyDark),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Window: ${_formatDateShort(_rangeStart)} – ${_formatDateShort(_rangeEnd)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                      const Spacer(),
                                      const Icon(Icons.edit_calendar_rounded, size: 15, color: Color(0xFF64748B)),
                                    ],
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 10),

                            // ── 3. Light Summary Balance Card (Simple, clean, matches the app) ──
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Icon(
                                      _activeTab == _CommitmentTab.today
                                          ? Icons.today_rounded
                                          : _activeTab == _CommitmentTab.upcoming
                                              ? Icons.calendar_month_rounded
                                              : _activeTab == _CommitmentTab.overdue
                                                  ? Icons.warning_amber_rounded
                                                  : Icons.receipt_long_rounded,
                                      color: _activeTab == _CommitmentTab.overdue && overdueList.isNotEmpty
                                          ? const Color(0xFFDC2626)
                                          : _primarySkyDark,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _activeTab == _CommitmentTab.today
                                              ? "Today's Commitments"
                                              : _activeTab == _CommitmentTab.upcoming
                                                  ? "Upcoming Commitments"
                                                  : _activeTab == _CommitmentTab.overdue
                                                      ? "Overdue Bills"
                                                      : "All Commitments",
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF1E293B),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${displayedItems.length} bills listed',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF64748B),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text(
                                        'TOTAL BALANCE',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF94A3B8),
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _formatCurrency(activeTotalAmount),
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: (_activeTab == _CommitmentTab.overdue && overdueList.isNotEmpty)
                                              ? const Color(0xFFDC2626)
                                              : const Color(0xFF0F172A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 10),

                            // ── 4. Unified Search Bar ──
                            Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                              ),
                              child: TextField(
                                onChanged: (val) => setState(() => _searchQuery = val),
                                style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A), fontWeight: FontWeight.w500),
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                                  prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 19),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear_rounded, size: 17, color: Color(0xFF64748B)),
                                          onPressed: () => setState(() => _searchQuery = ''),
                                        )
                                      : null,
                                  hintText: 'Search by bill number or party name...',
                                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),

                    // ── Commitments List / States ──
                    if (_isLoading)
                      const SliverFillRemaining(
                        child: Center(
                          child: CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(_primarySky),
                          ),
                        ),
                      )
                    else if (_errorMessage != null)
                      SliverFillRemaining(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 40),
                                const SizedBox(height: 12),
                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 14, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 16),
                                TextButton.icon(
                                  onPressed: _loadCommitments,
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
                                  style: TextButton.styleFrom(foregroundColor: _primarySky),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (displayedItems.isEmpty)
                      SliverFillRemaining(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: _activeTab == _CommitmentTab.overdue
                                        ? const Color(0xFFECFDF5)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: _activeTab == _CommitmentTab.overdue
                                          ? const Color(0xFFA7F3D0)
                                          : const Color(0xFFCBD5E1),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Icon(
                                    _activeTab == _CommitmentTab.overdue
                                        ? Icons.verified_rounded
                                        : _activeTab == _CommitmentTab.today
                                            ? Icons.event_available_rounded
                                            : _activeTab == _CommitmentTab.upcoming
                                                ? Icons.calendar_today_rounded
                                                : Icons.receipt_long_rounded,
                                    color: _activeTab == _CommitmentTab.overdue
                                        ? const Color(0xFF059669)
                                        : _primarySkyDark,
                                    size: 32,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _activeTab == _CommitmentTab.today
                                      ? 'No Commitments Due Today'
                                      : _activeTab == _CommitmentTab.upcoming
                                          ? 'No Upcoming Commitments'
                                          : _activeTab == _CommitmentTab.overdue
                                              ? 'Zero Overdue Bills!'
                                              : 'No Commitments Recorded',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _activeTab == _CommitmentTab.today
                                      ? 'All payments for today are settled or up to date.'
                                      : _activeTab == _CommitmentTab.upcoming
                                          ? 'Try expanding the date range filter above.'
                                          : _activeTab == _CommitmentTab.overdue
                                              ? 'All bills are settled or comfortably on schedule.'
                                              : (_searchQuery.isNotEmpty
                                                  ? 'No commitments match your search query.'
                                                  : 'No commitment bills were found for this account.'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                if (_activeTab != _CommitmentTab.all && _allCommitments.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _activeTab = _CommitmentTab.all);
                                    },
                                    icon: const Icon(Icons.receipt_long_rounded, size: 16, color: Colors.white),
                                    label: Text(
                                      'View All Bills (${_allCommitments.length})',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      backgroundColor: _primarySkyDark,
                                      elevation: 0,
                                      side: const BorderSide(color: Color(0xFF0369A1), width: 1.2),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = displayedItems[index];
                              return _buildCommitmentCard(item);
                            },
                            childCount: displayedItems.length,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapsuleTab({
    required String label,
    required _CommitmentTab tab,
    bool hasAlert = false,
  }) {
    final isSelected = _activeTab == tab;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _activeTab = tab);
        },
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? _primarySkyDark : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              color: isSelected
                  ? Colors.white
                  : hasAlert
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }


  Widget _buildRangeChip(String label, _RangePreset preset, {bool isCustom = false}) {
    final isSelected = _activeRangePreset == preset;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _applyRangePreset(preset);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? _primarySkyDark : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? _primarySkyDark : _tileBorderColor,
            width: 1.2,
          ),
          boxShadow: [
            if (!isSelected)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  Widget _buildCommitmentCard(CommitmentItem item) {
    // Determine Due Status Style (Subtle Green & Red per user requirements)
    final bool isSettled = item.isSettled;
    final bool isDueToday = item.isDueToday;
    final bool isOverdue = item.isOverdue;

    Color badgeBg;
    Color badgeBorder;
    Color badgeText;
    String badgeLabel;
    IconData badgeIcon;

    if (isSettled) {
      badgeBg = const Color(0xFFECFDF5);
      badgeBorder = const Color(0xFFA7F3D0);
      badgeText = const Color(0xFF059669);
      badgeLabel = 'Settled';
      badgeIcon = Icons.check_circle_outline_rounded;
    } else if (isDueToday) {
      badgeBg = const Color(0xFFECFDF5);
      badgeBorder = const Color(0xFFA7F3D0);
      badgeText = const Color(0xFF059669);
      badgeLabel = 'Due Today';
      badgeIcon = Icons.event_available_rounded;
    } else if (isOverdue) {
      final days = item.daysDifference.abs();
      badgeBg = const Color(0xFFFEF2F2);
      badgeBorder = const Color(0xFFFECACA);
      badgeText = const Color(0xFFDC2626);
      badgeLabel = 'Overdue ($days d)';
      badgeIcon = Icons.warning_amber_rounded;
    } else {
      final days = item.daysDifference;
      badgeBg = const Color(0xFFF1F5F9);
      badgeBorder = const Color(0xFFE2E8F0);
      badgeText = const Color(0xFF475569);
      badgeLabel = 'In $days d';
      badgeIcon = Icons.schedule_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Card Header Row ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Bill No Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Bill #${item.billNo}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                // Status Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: badgeBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(badgeIcon, size: 13, color: badgeText),
                      const SizedBox(width: 4),
                      Text(
                        badgeLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Divider
          const Divider(height: 1, color: Color(0xFFF1F5F9)),

          // ── Card Body ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Party Name + Avatar
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        item.partyName.trim().isNotEmpty
                            ? item.partyName.trim()[0].toUpperCase()
                            : 'C',
                        style: const TextStyle(
                          color: Color(0xFF0284C7),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.partyName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            widget.mode == CommitmentMode.company ? 'Supplier Party' : 'Company Party',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Amount Column
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _formatCurrency(item.balance),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          'Total: ${_formatCurrency(item.totalAmount)}',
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

                const SizedBox(height: 12),

                // Due Date Details Block
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.event_note_rounded, size: 16, color: _primarySkyDark),
                      const SizedBox(width: 8),
                      Expanded(
                        child: item.hasCommitmentExtension
                            ? RichText(
                                text: TextSpan(
                                  children: [
                                    const TextSpan(
                                      text: 'Commitment Due: ',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    TextSpan(
                                      text: _formatDate(item.currentDueDate),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _primarySkyDark,
                                      ),
                                    ),
                                    if (item.originalDueDate != null)
                                      TextSpan(
                                        text: ' (Original: ${_formatDate(item.originalDueDate)})',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF94A3B8),
                                          decoration: TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            : Text(
                                'Due Date: ${_formatDate(item.currentDueDate)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                      ),
                      if (item.hasCommitmentExtension)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Text(
                            '${item.history.length} extended',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _primarySkyDark,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Narration / Notes if present
                if (item.narration.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      'Note: ${item.narration}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF475569),
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Divider
          const Divider(height: 1, color: Color(0xFFF1F5F9)),

          // ── Card Action Footer ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                // Roadmap Button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _showRoadmapModal(item);
                    },
                    icon: const Icon(Icons.timeline_rounded, size: 15),
                    label: const Text('Roadmap', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primarySkyDark,
                      side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                      backgroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                    ),
                  ),
                ),
                if (widget.mode == CommitmentMode.company && !item.isSettled && !_isAdjustmentNote(item)) ...[
                  const SizedBox(width: 8),
                  // Extend Due Date button with signature dark-to-normal blue gradient
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _showExtendDueDateModal(item);
                      },
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.edit_calendar_rounded, size: 15, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              'Extend Due Date',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else if (item.isSettled) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFA7F3D0), width: 1.2),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_rounded, size: 15, color: Color(0xFF059669)),
                          SizedBox(width: 6),
                          Text(
                            'Fully Settled',
                            style: TextStyle(
                              color: Color(0xFF059669),
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                // Phone Call Button
                if (item.partyPhone != null && item.partyPhone!.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.phone_rounded, color: _primarySkyDark, size: 17),
                      padding: EdgeInsets.zero,
                      tooltip: 'Call Party',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        _makePhoneCall(item.partyPhone);
                      },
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
}

// ── 1. Dedicated Extend Due Date Bottom Sheet Modal ──
class _ExtendDueDateBottomSheet extends StatefulWidget {
  final CommitmentItem item;
  final CommitmentMode mode;
  final int? companyId;
  final VoidCallback onCommitmentAdded;

  const _ExtendDueDateBottomSheet({
    required this.item,
    required this.mode,
    required this.companyId,
    required this.onCommitmentAdded,
  });

  @override
  State<_ExtendDueDateBottomSheet> createState() => _ExtendDueDateBottomSheetState();
}

class _ExtendDueDateBottomSheetState extends State<_ExtendDueDateBottomSheet> {
  static const Color _primarySkyDark = Color(0xFF0284C7);
  static const Color _tileBorderColor = Color(0xFFCBD5E1);

  late DateTime _selectedDate;
  int _selectedExtensionDays = 10;
  final TextEditingController _narrationController = TextEditingController();
  bool _isSubmitting = false;
  bool _isLoadingWallet = true;
  int _companyCoinsBalance = 0; // Represents company's Premium Tokens balance

  final List<String> _quickReasons = const [
    'Awaiting client collection',
    'Stock under verification',
    'Payment scheduled next week',
    'Bank clearance pending',
  ];

  int get _extensionNumber => widget.item.history.length + 1;

  bool get _isInsufficientBalance =>
      !_isLoadingWallet &&
      widget.mode == CommitmentMode.company &&
      _coinCost > 0 &&
      _companyCoinsBalance < _coinCost;

  double get _billAmount {
    if (widget.item.balance > 0) return widget.item.balance;
    if (widget.item.totalAmount > 0) return widget.item.totalAmount;
    return 0.0;
  }

  double get _escalationRate => CommitmentService.getEscalationRate(widget.item.history.length);

  int get _coinCost {
    if (widget.mode == CommitmentMode.supplier) return 0;
    return CommitmentService.calcPremiumExtensionTokens(
      billAmount: _billAmount,
      existingExtensionCount: widget.item.history.length,
    );
  }

  @override
  void initState() {
    super.initState();
    final baseDate = widget.item.currentDueDate;
    _selectedDate = baseDate.add(Duration(days: _selectedExtensionDays));
    _loadCompanyWallet();
  }

  Future<void> _loadCompanyWallet() async {
    final companyId = widget.companyId;
    if (companyId == null || companyId <= 0) {
      if (mounted) setState(() => _isLoadingWallet = false);
      return;
    }

    // 1. Immediately read cached balance to prevent any premature red flash
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getInt('company_premium_tokens_$companyId') ??
          prefs.getInt('frontlly_wallet_company_premium_$companyId') ??
          prefs.getInt('company_coins_$companyId');
      if (cached != null && mounted) {
        setState(() {
          _companyCoinsBalance = cached;
          _isLoadingWallet = false;
        });
      }
    } catch (_) {}

    // 2. Fetch latest balance
    try {
      final bal = await WalletService.getBalance(
        role: UserRole.company,
        id: companyId,
        tokenType: TokenType.premium,
      );
      if (mounted) {
        setState(() {
          _companyCoinsBalance = bal;
          _isLoadingWallet = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingWallet = false);
    }
  }

  void _openRechargeModal() {
    final companyId = widget.companyId;
    if (companyId == null || companyId <= 0) return;
    FrontllyRechargeModal.show(
      context,
      role: UserRole.company,
      id: companyId,
      currentBalance: _companyCoinsBalance,
      tokenType: TokenType.premium,
      onSuccess: (newBalance, rechargeAmount) {
        if (mounted) {
          setState(() {
            _companyCoinsBalance = newBalance;
            _isLoadingWallet = false;
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _narrationController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';
  }

  String _formatApiDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Widget _durationOptionChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: isSelected
                ? const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isSelected ? null : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: isSelected ? Colors.white : const Color(0xFF475569),
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveCommitment() async {
    final coinCost = _coinCost;
    if (widget.mode == CommitmentMode.company && coinCost > 0) {
      if (widget.companyId == null || widget.companyId! <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Company wallet is unavailable. Please refresh and try again.')),
        );
        return;
      }
      if (_companyCoinsBalance < coinCost) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Insufficient Premium Tokens! Required: $coinCost, Available: $_companyCoinsBalance'),
            backgroundColor: const Color(0xFFDC2626),
            action: SnackBarAction(
              label: 'Recharge',
              textColor: Colors.white,
              onPressed: _openRechargeModal,
            ),
          ),
        );
        return;
      }
    }

    final narration = _narrationController.text.trim();
    final narrationText = narration.isNotEmpty ? narration : 'Extended by $_selectedExtensionDays days';

    setState(() => _isSubmitting = true);

    try {
      final currentDueStr = _formatDate(widget.item.currentDueDate);
      final apiDateStr = _formatApiDate(_selectedDate);

      final savedCommitment = await ApiService.saveCommitment(
        billNo: widget.item.billNo,
        billId: widget.item.billId,
        companyId: widget.mode == CommitmentMode.supplier ? widget.item.partyId : widget.companyId,
        supplierId: widget.mode == CommitmentMode.company ? widget.item.partyId : null,
        chargeCompanyWallet: widget.mode == CommitmentMode.company,
        previousDueDate: currentDueStr,
        newDueDate: apiDateStr,
        extensionDays: _selectedExtensionDays,
        narration: narrationText,
      );

      final actualCoinCost = savedCommitment.coinsDeducted ?? coinCost;
      final newBal = savedCommitment.coinsBalance ?? (_companyCoinsBalance - actualCoinCost);
      if (widget.mode == CommitmentMode.company && mounted) {
        setState(() => _companyCoinsBalance = newBal);
      }

      // Deduct from Company Premium Tokens cache and sync authoritative server balance
      if (widget.mode == CommitmentMode.company && actualCoinCost > 0 && widget.companyId != null) {
        await WalletService.deductTokens(
          role: UserRole.company,
          id: widget.companyId!,
          amount: actualCoinCost,
          reason: 'Extension fee for Bill #${widget.item.billNo}',
          referenceId: widget.item.billNo,
          tokenType: TokenType.premium,
        );
      }
      if (widget.mode == CommitmentMode.company &&
          savedCommitment.coinsBalance != null &&
          widget.companyId != null) {
        await WalletService.setBalance(
          role: UserRole.company,
          id: widget.companyId!,
          balance: savedCommitment.coinsBalance!,
          tokenType: TokenType.premium,
        );
      }

      // Credit supplier wallet cache if tokens were deducted from company
      if (widget.mode == CommitmentMode.company && actualCoinCost > 0 && widget.item.partyId != null) {
        await WalletService.creditTokens(
          role: UserRole.supplier,
          id: widget.item.partyId!,
          amount: actualCoinCost,
          reason: 'Commitment extension fee for Bill #${widget.item.billNo}',
          referenceId: widget.item.billNo,
          tokenType: TokenType.premium,
        );
      }

      // Show local notification for credited funds
      if (actualCoinCost > 0) {
        try {
          await FcmService.showNotification(
            title: 'Commitment Extension Tokens Paid',
            body: '$actualCoinCost Premium Tokens credited to ${widget.item.partyName} for Bill #${widget.item.billNo}.',
          );
        } catch (_) {}
      }

      if (mounted) {
        final msg = 'Due date extended by +$_selectedExtensionDays days! $actualCoinCost Premium Tokens credited to ${widget.item.partyName}.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600))),
              ],
            ),
            backgroundColor: const Color(0xFF059669),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
        widget.onCommitmentAdded();
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text('Error saving commitment: $e', style: const TextStyle(fontWeight: FontWeight.w600))),
              ],
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final navBarPadding = MediaQuery.of(context).padding.bottom;
    final item = widget.item;
    final baseDate = item.currentDueDate;
    final bool isButtonDisabled = _isSubmitting ||
        _isInsufficientBalance ||
        (_isLoadingWallet && widget.mode == CommitmentMode.company);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        (navBarPadding > 0 ? navBarPadding : 16.0) + bottomInset + 16.0,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4)),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag Handle Bar
            Center(
              child: Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Top Header Row
            Row(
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
                          color: _primarySkyDark,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Extend Due Date',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Bill #${item.billNo} • ${item.partyName}',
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
            ),

            const SizedBox(height: 14),

            // Current Status Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _tileBorderColor, width: 1.2),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statusCol('Balance Due', '₹ ${item.balance.toStringAsFixed(2)}'),
                  Container(width: 1, height: 30, color: const Color(0xFFE2E8F0)),
                  _statusCol('Current Due', _formatDate(item.currentDueDate)),
                  Container(width: 1, height: 30, color: const Color(0xFFE2E8F0)),
                  _statusCol('Extensions', '${item.history.length} recorded'),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Extension Duration Selector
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
              children: [
                _durationOptionChip(
                  label: '+5 Days',
                  isSelected: _selectedExtensionDays == 5,
                  onTap: () {
                    setState(() {
                      _selectedExtensionDays = 5;
                      _selectedDate = baseDate.add(const Duration(days: 5));
                    });
                  },
                ),
                const SizedBox(width: 8),
                _durationOptionChip(
                  label: '+10 Days',
                  isSelected: _selectedExtensionDays == 10,
                  onTap: () {
                    setState(() {
                      _selectedExtensionDays = 10;
                      _selectedDate = baseDate.add(const Duration(days: 10));
                    });
                  },
                ),
                const SizedBox(width: 8),
                _durationOptionChip(
                  label: (_selectedExtensionDays != 5 && _selectedExtensionDays != 10)
                      ? '+${_selectedExtensionDays}d Custom'
                      : 'Custom',
                  icon: Icons.calendar_today_rounded,
                  isSelected: _selectedExtensionDays != 5 && _selectedExtensionDays != 10,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: baseDate.add(const Duration(days: 1)),
                      lastDate: baseDate.add(const Duration(days: 730)),
                      builder: (c, ch) => Theme(
                        data: Theme.of(c).copyWith(
                          colorScheme: const ColorScheme.light(
                            primary: _primarySkyDark,
                            onPrimary: Colors.white,
                            surface: Colors.white,
                            onSurface: Color(0xFF0F172A),
                          ),
                        ),
                        child: ch!,
                      ),
                    );
                    if (picked != null) {
                      setState(() {
                        _selectedDate = picked;
                        final diff = picked.difference(baseDate).inDays;
                        _selectedExtensionDays = diff > 0 ? diff : 1;
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // New Promised Date Card
            Container(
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
                        _formatDate(_selectedDate),
                        style: const TextStyle(
                          fontSize: 17,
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
                      '+$_selectedExtensionDays Days',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Token Fee Card (Company mode)
            if (widget.mode == CommitmentMode.company) ...[
              Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isInsufficientBalance
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFCBD5E1),
                      width: 1.2,
                    ),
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
                      // Header Row: Extension Title & Cost Pill
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Icon(
                                  Icons.stars_rounded,
                                  color: Color(0xFFD97706),
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Extension #$_extensionNumber (${(_escalationRate * 100).toInt()}% Fee)',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: _isInsufficientBalance
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF9A3412),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$_coinCost Tokens',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Fee credited directly to ${widget.item.partyName}\'s B2B settlement wallet.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Wallet Balance & Quick Recharge Row
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _isInsufficientBalance
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _isInsufficientBalance
                                ? const Color(0xFFFECACA)
                                : const Color(0xFFE2E8F0),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _isInsufficientBalance
                                      ? Icons.warning_amber_rounded
                                      : Icons.account_balance_wallet_outlined,
                                  size: 16,
                                  color: _isInsufficientBalance
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF475569),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _isLoadingWallet
                                      ? 'Checking wallet...'
                                      : _isInsufficientBalance
                                          ? 'Low Balance: $_companyCoinsBalance Tokens'
                                          : 'Wallet: $_companyCoinsBalance Tokens',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _isInsufficientBalance
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                            GestureDetector(
                              onTap: _openRechargeModal,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _isInsufficientBalance
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF9A3412),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _isInsufficientBalance ? 'Recharge Now' : '+ Recharge',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.2,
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
              const SizedBox(height: 14),
            ],

            // Quick Reasons Chips
            const Text(
              'REASON / NARRATION',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF64748B),
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickReasons.map((reason) {
                final isSelected = _narrationController.text == reason;
                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (isSelected) {
                        _narrationController.clear();
                      } else {
                        _narrationController.text = reason;
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? const LinearGradient(
                              colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      color: isSelected ? null : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isSelected) ...[
                          const Icon(Icons.check_rounded, size: 13, color: Colors.white),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          reason,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? Colors.white : const Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),

            // Narration Notes Input
            TextField(
              controller: _narrationController,
              maxLines: 2,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                hintText: 'Enter reason or notes for extension...',
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Save Commitment Button
            Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                gradient: isButtonDisabled
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                color: isButtonDisabled ? const Color(0xFF94A3B8) : null,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ElevatedButton(
                onPressed: isButtonDisabled ? null : _saveCommitment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.bookmark_added_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.mode == CommitmentMode.company
                                  ? (_isInsufficientBalance
                                      ? 'Insufficient Tokens ($_coinCost req.)'
                                      : 'Confirm Extension · Pay $_coinCost Tokens')
                                  : 'Save Commitment',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusCol(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ── 2. Dedicated Commitment Roadmap Bottom Sheet Modal ──
class CommitmentRoadmapBottomSheet extends StatelessWidget {
  final CommitmentItem item;
  final CommitmentMode mode;
  final VoidCallback? onOpenExtend;

  const CommitmentRoadmapBottomSheet({
    super.key,
    required this.item,
    required this.mode,
    this.onOpenExtend,
  });

  String _formatDate(DateTime? dt) {
    if (dt == null) return '-';
    return formatShortDayMonth(dt, includeYear: true);
  }

  String _formatDisplayDate(String raw) {
    final parsed = parseFlexDate(raw);
    if (parsed != null) return formatShortDayMonth(parsed, includeYear: true);
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final navBarPadding = MediaQuery.of(context).padding.bottom;
    final history = item.history;

    final int totalTokens = history.asMap().entries.fold<int>(0, (sum, entry) {
      final idx = entry.key;
      final c = entry.value;
      final t = (c.coinsDeducted != null && c.coinsDeducted! > 0)
          ? c.coinsDeducted!
          : CommitmentService.calcPremiumExtensionTokens(
              billAmount: item.totalAmount,
              existingExtensionCount: idx,
            );
      return sum + t;
    });

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        (navBarPadding > 0 ? navBarPadding : 16.0) + bottomInset + 16.0,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF4F7FD),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag Handle Bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Top Header Row
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: CompanyGlassTokens.softBlue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.timeline_rounded,
                    color: CompanyGlassTokens.blue,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Commitment roadmap',
                        style: CompanyGlassTokens.textStyle(
                          size: 20,
                          weight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Invoice ${item.billNo} · ${item.partyName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14141E3C),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: CompanyGlassTokens.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Liquid Glass Hero Summary Card
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'BALANCE DUE',
                        style: CompanyGlassTokens.textStyle(
                          size: 11,
                          weight: FontWeight.w800,
                          color: CompanyGlassTokens.blue,
                          letterSpacing: 0.7,
                        ),
                      ),
                      _buildTargetStatusBadge(item),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatInr(item.balance),
                    style: CompanyGlassTokens.textStyle(
                      size: 28,
                      weight: FontWeight.w800,
                      color: item.isSettled
                          ? CompanyGlassTokens.green
                          : CompanyGlassTokens.red,
                      height: 1.1,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: CompanyGlassTokens.divider),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _statusCol(
                        'Current due',
                        _formatDate(item.currentDueDate),
                      ),
                      _statusCol(
                        'Extensions',
                        '${history.length}',
                      ),
                      _statusCol(
                        mode == CommitmentMode.supplier
                            ? 'Tokens gained'
                            : 'Tokens spent',
                        mode == CommitmentMode.supplier
                            ? '+$totalTokens'
                            : '$totalTokens',
                        valueColor: mode == CommitmentMode.supplier
                            ? CompanyGlassTokens.green
                            : const Color(0xFFC25710),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Section Title
            Row(
              children: [
                Expanded(
                  child: Text(
                    'DUE DATE TIMELINE',
                    style: CompanyGlassTokens.textStyle(
                      size: 11.5,
                      weight: FontWeight.w800,
                      color: CompanyGlassTokens.blue,
                      letterSpacing: 0.7,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: CompanyGlassTokens.softBlue,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${history.length + 1} milestone${history.isEmpty ? '' : 's'}',
                    style: CompanyGlassTokens.textStyle(
                      size: 11.5,
                      weight: FontWeight.w700,
                      color: CompanyGlassTokens.blue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Chronological Timeline
            _buildRealRoadmap(item),

            if (onOpenExtend != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: onOpenExtend,
                  icon: const Icon(Icons.edit_calendar_rounded, size: 17),
                  label: Text(
                    'Extend Due Date',
                    style: CompanyGlassTokens.textStyle(
                      size: 15,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CompanyGlassTokens.blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRealRoadmap(CommitmentItem item) {
    final history = item.history;
    final originalDate =
        item.originalDueDate ?? item.invoiceDate ?? item.currentDueDate;

    return Column(
      children: [
        if (item.isSettled)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: GlassCard(
              borderRadius: 20,
              borderColor: CompanyGlassTokens.green.withValues(alpha: 0.35),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: CompanyGlassTokens.greenSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: CompanyGlassTokens.green,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Commitment cycle closed',
                          style: CompanyGlassTokens.textStyle(
                            size: 13.5,
                            weight: FontWeight.w700,
                            color: CompanyGlassTokens.green,
                          ),
                        ),
                        Text(
                          'Receipts match bill total. All dues cleared.',
                          style: CompanyGlassTokens.textStyle(
                            size: 12,
                            color: CompanyGlassTokens.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: CompanyGlassTokens.greenSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'PAID',
                      style: CompanyGlassTokens.textStyle(
                        size: 10.5,
                        weight: FontWeight.w800,
                        color: CompanyGlassTokens.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Stop 1: Original Bill Due Date
        _buildTimelineStop(
          isLast: false,
          dotColor: CompanyGlassTokens.green,
          dotBorder: Colors.white,
          innerChild: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          cardChild: GlassCard(
            borderRadius: 20,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CompanyGlassTokens.greenSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'ORIGINAL DUE',
                        style: CompanyGlassTokens.textStyle(
                          size: 10,
                          weight: FontWeight.w800,
                          color: CompanyGlassTokens.green,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Bill ${formatInr(item.totalAmount)}',
                        style: CompanyGlassTokens.textStyle(
                          size: 12,
                          weight: FontWeight.w600,
                          color: CompanyGlassTokens.muted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _formatDate(originalDate),
                  style: CompanyGlassTokens.textStyle(
                    size: 15.5,
                    weight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Invoice issued · Initial agreed date',
                  style: CompanyGlassTokens.textStyle(
                    size: 12,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Intermediate Extension Milestones
        for (int i = 0; i < history.length; i++) ...[
          _buildTimelineStop(
            isLast: false,
            dotColor: const Color(0xFFC25710),
            dotBorder: Colors.white,
            innerChild: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            cardChild: GlassCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '+${history[i].extensionDays}d Extension #${i + 1}',
                          style: CompanyGlassTokens.textStyle(
                            size: 11,
                            weight: FontWeight.w700,
                            color: const Color(0xFFC25710),
                          ),
                        ),
                      ),
                      if (history[i].createdAt.isNotEmpty)
                        Flexible(
                          child: Text(
                            _formatDate(
                              DateTime.tryParse(history[i].createdAt),
                            ),
                            style: CompanyGlassTokens.textStyle(
                              size: 11.5,
                              color: CompanyGlassTokens.muted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _formatDisplayDate(history[i].newDueDate),
                          style: CompanyGlassTokens.textStyle(
                            size: 15.5,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Builder(
                        builder: (context) {
                          final int stepTokens =
                              (history[i].coinsDeducted != null &&
                                      history[i].coinsDeducted! > 0)
                                  ? history[i].coinsDeducted!
                                  : CommitmentService
                                      .calcPremiumExtensionTokens(
                                      billAmount: item.totalAmount,
                                      existingExtensionCount: i,
                                    );
                          if (stepTokens <= 0) return const SizedBox.shrink();
                          final isSup = mode == CommitmentMode.supplier;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isSup
                                  ? CompanyGlassTokens.greenSoft
                                  : CompanyGlassTokens.redSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isSup
                                  ? '+$stepTokens tokens'
                                  : '-$stepTokens tokens',
                              style: CompanyGlassTokens.textStyle(
                                size: 11,
                                weight: FontWeight.w700,
                                color: isSup
                                    ? CompanyGlassTokens.green
                                    : CompanyGlassTokens.red,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  if (history[i].previousDueDate.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Moved from ${_formatDisplayDate(history[i].previousDueDate)}',
                      style: CompanyGlassTokens.textStyle(
                        size: 12,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ],
                  if (history[i].narration.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F6FC),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '"${history[i].narration}"',
                        style: CompanyGlassTokens.textStyle(
                          size: 12,
                          color: CompanyGlassTokens.muted,
                        ).copyWith(fontStyle: FontStyle.italic),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],

        // Final Target Milestone or Settled Stop
        if (item.isSettled)
          _buildTimelineStop(
            isLast: true,
            dotColor: CompanyGlassTokens.green,
            dotBorder: Colors.white,
            innerChild:
                const Icon(Icons.check_rounded, size: 12, color: Colors.white),
            cardChild: GlassCard(
              borderRadius: 20,
              borderColor: CompanyGlassTokens.green.withValues(alpha: 0.35),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.green,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'SETTLED · CLOSED',
                          style: CompanyGlassTokens.textStyle(
                            size: 10,
                            weight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Text(
                        '₹0 due',
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          weight: FontWeight.w700,
                          color: CompanyGlassTokens.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bill fully cleared',
                    style: CompanyGlassTokens.textStyle(
                      size: 15,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'All receipts received against this bill.',
                    style: CompanyGlassTokens.textStyle(
                      size: 12,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          _buildTimelineStop(
            isLast: true,
            dotColor: item.isOverdue
                ? CompanyGlassTokens.red
                : CompanyGlassTokens.blue,
            dotBorder: Colors.white,
            innerChild: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            cardChild: GlassCard(
              borderRadius: 20,
              borderColor: CompanyGlassTokens.blue.withValues(alpha: 0.35),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'CURRENT TARGET',
                        style: CompanyGlassTokens.textStyle(
                          size: 10.5,
                          weight: FontWeight.w800,
                          color: CompanyGlassTokens.blue,
                          letterSpacing: 0.6,
                        ),
                      ),
                      _buildTargetStatusBadge(item),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _formatDate(item.currentDueDate),
                    style: CompanyGlassTokens.textStyle(
                      size: 17,
                      weight: FontWeight.w800,
                      color: item.isOverdue
                          ? CompanyGlassTokens.red
                          : CompanyGlassTokens.blue,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Outstanding balance ${formatInr(item.balance)}',
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTimelineStop({
    required bool isLast,
    required Color dotColor,
    required Color dotBorder,
    required Widget innerChild,
    required Widget cardChild,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: dotBorder, width: 2.5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14141E3C),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(child: innerChild),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: const Color(0xFFD5DDF0),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 14),
              child: cardChild,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTargetStatusBadge(CommitmentItem item) {
    final String text;
    final Color fg;
    final Color bg;

    if (item.isSettled) {
      text = 'Settled';
      fg = CompanyGlassTokens.green;
      bg = CompanyGlassTokens.greenSoft;
    } else if (item.isOverdue) {
      text = 'Overdue ${item.daysDifference.abs()}d';
      fg = CompanyGlassTokens.red;
      bg = CompanyGlassTokens.redSoft;
    } else if (item.isDueToday) {
      text = 'Due today';
      fg = const Color(0xFFC25710);
      bg = const Color(0xFFFFF3E6);
    } else {
      text = 'In ${item.daysDifference}d';
      fg = CompanyGlassTokens.blue;
      bg = CompanyGlassTokens.softBlue;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: CompanyGlassTokens.textStyle(
          size: 11,
          weight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _statusCol(String label, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: CompanyGlassTokens.textStyle(
            size: 11.5,
            color: CompanyGlassTokens.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: CompanyGlassTokens.textStyle(
            size: 14,
            weight: FontWeight.w800,
            color: valueColor ?? CompanyGlassTokens.ink,
          ),
        ),
      ],
    );
  }
}
