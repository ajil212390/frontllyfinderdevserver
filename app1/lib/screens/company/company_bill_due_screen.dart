import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/frontlly_coin_badge.dart';
import '../commitments/commitments_screen.dart' show CommitmentRoadmapBottomSheet;
import 'company_glass_theme.dart';

enum _BillDueFilter { upcoming, today, tomorrow, overdue, all }

enum _BillDueSort { dueEarliest, dueLatest, amountHigh, amountLow, supplierAz }

enum _DueRangePreset { nextMonthEnd, days10, days30, days60, custom }

/// Returns true if [item] represents a debit/credit note or return voucher
/// rather than a standard payable invoice.
bool isAdjustmentNoteCommitment(CommitmentItem item) {
  final raw = item.rawBill;
  final rawType =
      (raw['type'] ?? raw['voucher_type'] ?? raw['bill_type'] ?? '')
          .toString()
          .toLowerCase();
  return rawType.contains('debit') ||
      rawType.contains('credit') ||
      rawType.contains('return') ||
      rawType.contains('refund') ||
      raw['is_return'] == true ||
      raw['is_note'] == true ||
      raw['is_debit_note'] == true ||
      raw['is_credit_note'] == true;
}

/// Opens the Extend Due Date modal sheet for a payable [CommitmentItem].
/// Returns `true` if the extension succeeded so callers can refresh.
Future<bool> showCompanyExtendDueDateSheet(
  BuildContext context, {
  required CommitmentItem item,
  required int? companyId,
}) async {
  if (isAdjustmentNoteCommitment(item)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Debit notes and credit notes cannot be extended.')),
    );
    return false;
  }
  if (item.isSettled) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This bill is already settled and cannot be extended.')),
    );
    return false;
  }
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (modalCtx) => CompanyExtendDueDateSheet(
      item: item,
      companyId: companyId,
      onExtended: () => Navigator.pop(modalCtx, true),
    ),
  );
  return result == true;
}

/// Redesigned Liquid Glass "Bills due" / "Total Receivable" screen shared by
/// Company Dashboard and Supplier Dashboard.
class CompanyBillDueScreen extends StatefulWidget {
  final int? userId;
  final int? companyId;
  final String partyTitle;
  final List<Map<String, dynamic>>? initialBills;
  final bool showBackButton;
  final VoidCallback? onBillsChanged;
  final CommitmentMode mode;
  final bool allowExtend;
  final String? screenTitle;
  final String? summaryKpiLabel;
  final String? initialPartyFilterKey;
  final String? initialPartyFilterLabel;
  final Widget? headerTrailingAction;
  final void Function(int partyId, String partyName, String? partyPhone)?
      onOpenPartyProfile;

  const CompanyBillDueScreen({
    super.key,
    this.userId,
    this.companyId,
    required this.partyTitle,
    this.initialBills,
    this.showBackButton = false,
    this.onBillsChanged,
    this.mode = CommitmentMode.company,
    this.allowExtend = true,
    this.screenTitle,
    this.summaryKpiLabel,
    this.initialPartyFilterKey,
    this.initialPartyFilterLabel,
    this.headerTrailingAction,
    this.onOpenPartyProfile,
  });

  @override
  State<CompanyBillDueScreen> createState() => _CompanyBillDueScreenState();
}

class _CompanyBillDueScreenState extends State<CompanyBillDueScreen> {
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<CommitmentItem> _allBills = [];
  String _searchQuery = '';

  _BillDueFilter _activeFilter = _BillDueFilter.upcoming;
  _BillDueSort _sortMode = _BillDueSort.dueEarliest;
  _DueRangePreset _activeRangePreset = _DueRangePreset.nextMonthEnd;

  String? _selectedSupplierKey;
  String? _selectedSupplierLabel;

  late DateTime _rangeStart;
  late DateTime _rangeEnd;

  static DateTime _getNextMonthEnd(DateTime now) {
    final firstDayAfterNextMonth = DateTime(now.year, now.month + 2, 1);
    final lastDayNextMonth =
        firstDayAfterNextMonth.subtract(const Duration(days: 1));
    return DateTime(
      lastDayNextMonth.year,
      lastDayNextMonth.month,
      lastDayNextMonth.day,
      23,
      59,
      59,
    );
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _rangeStart = DateTime(now.year, now.month, now.day);
    _rangeEnd = _getNextMonthEnd(now);
    final initKey = widget.initialPartyFilterKey?.trim().toLowerCase() ?? '';
    if (initKey.isNotEmpty) {
      _selectedSupplierKey = initKey;
      _selectedSupplierLabel =
          (widget.initialPartyFilterLabel ?? widget.initialPartyFilterKey ?? '')
              .trim();
      _activeFilter = _BillDueFilter.all;
    }
    _loadBills();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  Color _amountColor(double amount, {bool isSettled = false}) {
    if (widget.mode == CommitmentMode.supplier) {
      return amount < 0 ? CompanyGlassTokens.red : CompanyGlassTokens.green;
    }
    return (isSettled || amount <= 0)
        ? CompanyGlassTokens.green
        : CompanyGlassTokens.red;
  }

  bool _isDueTomorrow(CommitmentItem item) {
    if (item.isSettled) return false;
    final now = DateTime.now();
    final tomorrow = _dayOnly(now).add(const Duration(days: 1));
    return _dayOnly(item.currentDueDate) == tomorrow;
  }

  Future<void> _loadBills() async {
    if (widget.userId == null &&
        (widget.initialBills == null || widget.initialBills!.isEmpty)) {
      setState(() {
        _isLoading = false;
        _errorMessage = widget.mode == CommitmentMode.supplier
            ? 'No supplier session available to load receivable bills.'
            : 'No company session available to load due bills.';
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
          _allBills = items;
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

  void _applyRangePreset(_DueRangePreset preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (preset == _DueRangePreset.custom) {
      _showCustomRangeBottomSheet();
      return;
    }

    setState(() {
      _activeRangePreset = preset;
      switch (preset) {
        case _DueRangePreset.nextMonthEnd:
          _rangeStart = today;
          _rangeEnd = _getNextMonthEnd(now);
          break;
        case _DueRangePreset.days10:
          _rangeStart = today;
          _rangeEnd = today.add(
            const Duration(days: 10, hours: 23, minutes: 59, seconds: 59),
          );
          break;
        case _DueRangePreset.days30:
          _rangeStart = today;
          _rangeEnd = today.add(
            const Duration(days: 30, hours: 23, minutes: 59, seconds: 59),
          );
          break;
        case _DueRangePreset.days60:
          _rangeStart = today;
          _rangeEnd = today.add(
            const Duration(days: 60, hours: 23, minutes: 59, seconds: 59),
          );
          break;
        case _DueRangePreset.custom:
          break;
      }
    });
  }

  String get _rangeSummaryLabel {
    switch (_activeRangePreset) {
      case _DueRangePreset.nextMonthEnd:
        return 'Through ${formatShortDayMonth(_rangeEnd)}';
      case _DueRangePreset.days10:
        return 'Next 10 days';
      case _DueRangePreset.days30:
        return 'Next 30 days';
      case _DueRangePreset.days60:
        return 'Next 60 days';
      case _DueRangePreset.custom:
        return '${formatShortDayMonth(_rangeStart)} – ${formatShortDayMonth(_rangeEnd)}';
    }
  }

  void _showCustomRangeBottomSheet() async {
    DateTime tempStart = _rangeStart;
    DateTime tempEnd = _rangeEnd;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final bottomInset = MediaQuery.of(ctx).padding.bottom;
          return Container(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              (bottomInset > 0 ? bottomInset : 16) + 12,
            ),
            decoration: const BoxDecoration(
              color: Color(0xFFF6F8FD),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Upcoming Date Range',
                            style: CompanyGlassTokens.textStyle(
                              size: 19,
                              weight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Filter upcoming due bills in your chosen window',
                            style: CompanyGlassTokens.textStyle(
                              size: 13,
                              color: CompanyGlassTokens.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(modalCtx),
                      icon: const Icon(Icons.close_rounded, color: CompanyGlassTokens.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _rangeQuickButton('Next month', _DueRangePreset.nextMonthEnd, () {
                      Navigator.pop(modalCtx);
                      _applyRangePreset(_DueRangePreset.nextMonthEnd);
                    }),
                    _rangeQuickButton('10 days', _DueRangePreset.days10, () {
                      Navigator.pop(modalCtx);
                      _applyRangePreset(_DueRangePreset.days10);
                    }),
                    _rangeQuickButton('30 days', _DueRangePreset.days30, () {
                      Navigator.pop(modalCtx);
                      _applyRangePreset(_DueRangePreset.days30);
                    }),
                    _rangeQuickButton('60 days', _DueRangePreset.days60, () {
                      Navigator.pop(modalCtx);
                      _applyRangePreset(_DueRangePreset.days60);
                    }),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _dateBox(
                        label: 'FROM DATE',
                        date: tempStart,
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: tempStart,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2032),
                          );
                          if (picked != null) {
                            setModalState(() {
                              tempStart = DateTime(picked.year, picked.month, picked.day);
                              if (tempEnd.isBefore(tempStart)) {
                                tempEnd = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  23,
                                  59,
                                  59,
                                );
                              }
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _dateBox(
                        label: 'TO DATE',
                        date: tempEnd,
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: tempEnd.isBefore(tempStart) ? tempStart : tempEnd,
                            firstDate: tempStart,
                            lastDate: DateTime(2032),
                          );
                          if (picked != null) {
                            setModalState(() {
                              tempEnd = DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                                23,
                                59,
                                59,
                              );
                            });
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _activeRangePreset = _DueRangePreset.custom;
                        _rangeStart = tempStart;
                        _rangeEnd = tempEnd;
                      });
                      Navigator.pop(modalCtx);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CompanyGlassTokens.blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Apply Custom Range',
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _rangeQuickButton(String label, _DueRangePreset preset, VoidCallback onTap) {
    final active = _activeRangePreset == preset;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      onSelected: (_) => onTap(),
      selectedColor: CompanyGlassTokens.blue,
      backgroundColor: Colors.white,
      labelStyle: CompanyGlassTokens.textStyle(
        size: 12.5,
        weight: FontWeight.w700,
        color: active ? Colors.white : CompanyGlassTokens.ink,
      ),
      side: BorderSide(
        color: active ? CompanyGlassTokens.blue : const Color(0xFFD6DEEF),
      ),
    );
  }

  Widget _dateBox({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return GlassCard(
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: CompanyGlassTokens.textStyle(
              size: 10.5,
              weight: FontWeight.w700,
              color: CompanyGlassTokens.subtle,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatShortDayMonth(date, includeYear: true),
            style: CompanyGlassTokens.textStyle(
              size: 14,
              weight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  List<CommitmentItem> get _filteredBills {
    final query = _searchQuery.trim().toLowerCase();
    final start = _dayOnly(_rangeStart);
    final end = DateTime(_rangeEnd.year, _rangeEnd.month, _rangeEnd.day, 23, 59, 59);

    final list = _allBills.where((item) {
      if (_selectedSupplierKey != null &&
          item.partyName.trim().toLowerCase() != _selectedSupplierKey) {
        return false;
      }

      if (query.isNotEmpty) {
        final matchesBill = item.billNo.toLowerCase().contains(query);
        final matchesParty = item.partyName.toLowerCase().contains(query);
        if (!matchesBill && !matchesParty) return false;
      }

      switch (_activeFilter) {
        case _BillDueFilter.upcoming:
          if (item.isSettled || item.isOverdue) return false;
          final due = _dayOnly(item.currentDueDate);
          return (due.isAfter(start) || due.isAtSameMomentAs(start)) &&
              (due.isBefore(end) || due.isAtSameMomentAs(end));
        case _BillDueFilter.today:
          return item.isDueToday;
        case _BillDueFilter.tomorrow:
          return _isDueTomorrow(item);
        case _BillDueFilter.overdue:
          return item.isOverdue && !item.isSettled;
        case _BillDueFilter.all:
          return true;
      }
    }).toList();

    list.sort((a, b) {
      switch (_sortMode) {
        case _BillDueSort.dueEarliest:
          return a.currentDueDate.compareTo(b.currentDueDate);
        case _BillDueSort.dueLatest:
          return b.currentDueDate.compareTo(a.currentDueDate);
        case _BillDueSort.amountHigh:
          return b.balance.compareTo(a.balance);
        case _BillDueSort.amountLow:
          return a.balance.compareTo(b.balance);
        case _BillDueSort.supplierAz:
          return a.partyName.toLowerCase().compareTo(b.partyName.toLowerCase());
      }
    });

    return list;
  }

  void _showSupplierPickerModal() {
    final bool isSupplierMode = widget.mode == CommitmentMode.supplier;
    final Map<String, Map<String, dynamic>> grouped = {};
    for (final bill in _allBills) {
      final rawName = bill.partyName.trim();
      final name =
          rawName.isEmpty ? (isSupplierMode ? 'Company' : 'Supplier') : rawName;
      final key = name.toLowerCase();
      final existing = grouped[key];
      if (existing == null) {
        grouped[key] = {
          'key': key,
          'name': name,
          'count': 1,
          'dueAmount': bill.isSettled ? 0.0 : bill.balance,
        };
      } else {
        existing['count'] = (existing['count'] as int) + 1;
        existing['dueAmount'] = (existing['dueAmount'] as double) +
            (bill.isSettled ? 0.0 : bill.balance);
      }
    }

    final suppliers = grouped.values.toList()
      ..sort(
        (a, b) => (b['dueAmount'] as double).compareTo(a['dueAmount'] as double),
      );

    final searchCtrl = TextEditingController();
    String popupQuery = '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final bottomInset = MediaQuery.of(ctx).padding.bottom;
          final keyboardInset = MediaQuery.of(ctx).viewInsets.bottom;
          final filtered = suppliers.where((s) {
            if (popupQuery.isEmpty) return true;
            return (s['name'] as String).toLowerCase().contains(popupQuery);
          }).toList();

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.78,
            ),
            padding: EdgeInsets.fromLTRB(
              18,
              12,
              18,
              (bottomInset > 0 ? bottomInset : 16) + keyboardInset + 12,
            ),
            decoration: const BoxDecoration(
              color: Color(0xFFF4F7FD),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSupplierMode ? 'Select company' : 'Select supplier',
                            style: CompanyGlassTokens.textStyle(
                              size: 20,
                              weight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isSupplierMode
                                ? 'Filter receivable bills by company'
                                : 'Filter due bills by supplier',
                            style: CompanyGlassTokens.textStyle(
                              size: 13,
                              color: CompanyGlassTokens.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(modalCtx),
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
                const SizedBox(height: 14),
                Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: Colors.white),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x12141E3C),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (v) => setModalState(
                      () => popupQuery = v.trim().toLowerCase(),
                    ),
                    style: CompanyGlassTokens.textStyle(size: 14),
                    decoration: InputDecoration(
                      hintText: isSupplierMode
                          ? 'Search company...'
                          : 'Search supplier...',
                      hintStyle: CompanyGlassTokens.textStyle(
                        size: 14,
                        color: CompanyGlassTokens.subtle,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: CompanyGlassTokens.muted,
                        size: 19,
                      ),
                      suffixIcon: popupQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: CompanyGlassTokens.muted,
                              ),
                              onPressed: () {
                                searchCtrl.clear();
                                setModalState(() => popupQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              isSupplierMode
                                  ? 'No companies found'
                                  : 'No suppliers found',
                              style: CompanyGlassTokens.textStyle(
                                size: 14,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          physics: const BouncingScrollPhysics(),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final sup = filtered[index];
                            final key = sup['key'] as String;
                            final name = sup['name'] as String;
                            final count = sup['count'] as int;
                            final dueAmount = sup['dueAmount'] as double;
                            final isSelected = _selectedSupplierKey == key;

                            return GlassCard(
                              borderRadius: 20,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              borderColor: isSelected
                                  ? CompanyGlassTokens.blue
                                  : Colors.white,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _selectedSupplierKey = key;
                                  _selectedSupplierLabel = name;
                                });
                                Navigator.pop(modalCtx);
                              },
                              child: Row(
                                children: [
                                  GlassAvatarCircle(name: name, size: 40),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 15,
                                            weight: FontWeight.w700,
                                            color: isSelected
                                                ? CompanyGlassTokens.blue
                                                : CompanyGlassTokens.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$count bill${count == 1 ? '' : 's'}',
                                          style: CompanyGlassTokens.textStyle(
                                            size: 12.5,
                                            color: CompanyGlassTokens.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    formatInr(dueAmount),
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14.5,
                                      weight: FontWeight.w700,
                                      color: _amountColor(
                                        dueAmount,
                                        isSettled: dueAmount <= 0,
                                      ),
                                    ),
                                  ),
                                  if (isSelected) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: CompanyGlassTokens.blue,
                                      size: 20,
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() => searchCtrl.dispose());
  }

  String get _sortShortLabel {
    switch (_sortMode) {
      case _BillDueSort.dueEarliest:
      case _BillDueSort.dueLatest:
        return 'Sort';
      case _BillDueSort.amountHigh:
        return 'High ₹';
      case _BillDueSort.amountLow:
        return 'Low ₹';
      case _BillDueSort.supplierAz:
        return 'A–Z';
    }
  }

  void _showSortMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => Container(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          MediaQuery.of(modalCtx).padding.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
            const SizedBox(height: 14),
            Text(
              'Sort bills',
              style: CompanyGlassTokens.textStyle(size: 18, weight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _sortOptionRow(modalCtx, _BillDueSort.dueEarliest, 'Due date (earliest first)'),
            _sortOptionRow(modalCtx, _BillDueSort.dueLatest, 'Due date (latest first)'),
            _sortOptionRow(modalCtx, _BillDueSort.amountHigh, 'Amount (highest first)'),
            _sortOptionRow(modalCtx, _BillDueSort.amountLow, 'Amount (lowest first)'),
            _sortOptionRow(
              modalCtx,
              _BillDueSort.supplierAz,
              widget.mode == CommitmentMode.supplier
                  ? 'Company name (A–Z)'
                  : 'Supplier name (A–Z)',
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortOptionRow(BuildContext modalCtx, _BillDueSort mode, String title) {
    final selected = _sortMode == mode;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(
        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.subtle,
      ),
      title: Text(
        title,
        style: CompanyGlassTokens.textStyle(
          size: 14.5,
          weight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.ink,
        ),
      ),
      onTap: () {
        setState(() => _sortMode = mode);
        Navigator.pop(modalCtx);
      },
    );
  }

  Future<void> _makePhoneCall(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: phone.trim());
    try {
      await launchUrl(uri);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open dialer for $phone')),
        );
      }
    }
  }

  void _showRoadmapModal(CommitmentItem item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => CommitmentRoadmapBottomSheet(
        item: item,
        mode: widget.mode,
        onOpenExtend: widget.allowExtend &&
                !item.isSettled &&
                !isAdjustmentNoteCommitment(item)
            ? () {
                Navigator.pop(modalCtx);
                _handleExtendTap(item);
              }
            : null,
      ),
    );
  }

  Future<void> _handleExtendTap(CommitmentItem item) async {
    final extended = await showCompanyExtendDueDateSheet(
      context,
      item: item,
      companyId: widget.companyId,
    );
    if (extended && mounted) {
      await _loadBills();
      widget.onBillsChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final displayed = _filteredBills;
    final todayCount = displayed.where((e) => e.isDueToday).length;
    final double totalDisplayedAmount =
        displayed.fold(0.0, (sum, e) => sum + e.balance);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: RefreshIndicator(
            onRefresh: _loadBills,
            color: CompanyGlassTokens.blue,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (widget.showBackButton) ...[
                              const GlassBackButton(),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Text(
                                widget.screenTitle ?? 'Bills due',
                                style: CompanyGlassTokens.textStyle(
                                  size: 29,
                                  weight: FontWeight.w800,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                            if (widget.headerTrailingAction != null) ...[
                              const SizedBox(width: 10),
                              widget.headerTrailingAction!,
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        GlassSearchAndSortBar(
                          controller: _searchController,
                          hintText: 'Search bills',
                          sortLabel: _sortShortLabel,
                          onSortTap: _showSortMenu,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                        const SizedBox(height: 14),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _filterPill(_BillDueFilter.upcoming, 'Upcoming'),
                              const SizedBox(width: 8),
                              _filterPill(_BillDueFilter.today, 'Today'),
                              const SizedBox(width: 8),
                              _filterPill(_BillDueFilter.tomorrow, 'Tomorrow'),
                              const SizedBox(width: 8),
                              _filterPill(_BillDueFilter.overdue, 'Overdue'),
                              const SizedBox(width: 8),
                              _filterPill(_BillDueFilter.all, 'All'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              widget.summaryKpiLabel ?? 'TOTAL DUE',
                              style: CompanyGlassTokens.textStyle(
                                size: 11.5,
                                weight: FontWeight.w800,
                                color: CompanyGlassTokens.blue,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const Spacer(),
                            if (_activeFilter == _BillDueFilter.upcoming)
                              GestureDetector(
                                onTap: _showCustomRangeBottomSheet,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CompanyGlassTokens.softBlue,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.date_range_rounded,
                                        size: 13,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _rangeSummaryLabel,
                                        style: CompanyGlassTokens.textStyle(
                                          size: 11.5,
                                          weight: FontWeight.w700,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      formatInr(totalDisplayedAmount),
                                      style: CompanyGlassTokens.textStyle(
                                        size: 32,
                                        weight: FontWeight.w800,
                                        color: _amountColor(totalDisplayedAmount),
                                        letterSpacing: -0.8,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${displayed.length} bill${displayed.length == 1 ? '' : 's'}'
                                    '${todayCount > 0 ? ' · $todayCount due today' : ''}',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13.5,
                                      weight: FontWeight.w500,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            _buildCustomerWisePill(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (_isLoading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: CircularProgressIndicator(
                        color: CompanyGlassTokens.blue,
                      ),
                    ),
                  )
                else if (_errorMessage != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: CompanyGlassTokens.textStyle(
                                size: 14,
                                color: CompanyGlassTokens.muted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: _loadBills,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: CompanyGlassTokens.blue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (displayed.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      6,
                      16,
                      widget.showBackButton ? 36 : 115,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate(
                        _buildGroupedBillSections(displayed),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCustomerWisePill() {
    final bool hasSelection = _selectedSupplierLabel != null;

    if (!hasSelection) {
      return GlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        onTap: _showSupplierPickerModal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.person_outline_rounded,
              size: 16,
              color: CompanyGlassTokens.blue,
            ),
            const SizedBox(width: 5),
            Text(
              widget.mode == CommitmentMode.supplier
                  ? 'Company wise'
                  : 'Customer wise',
              style: CompanyGlassTokens.textStyle(
                size: 12.5,
                weight: FontWeight.w700,
                color: CompanyGlassTokens.blue,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: CompanyGlassTokens.blue,
            ),
          ],
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _showSupplierPickerModal,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 135),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: CompanyGlassTokens.blue,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(
              _selectedSupplierLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CompanyGlassTokens.textStyle(
                size: 12.5,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _selectedSupplierKey = null;
              _selectedSupplierLabel = null;
            });
          },
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: Colors.white, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14141E3C),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.close_rounded,
              size: 17,
              color: CompanyGlassTokens.ink,
            ),
          ),
        ),
      ],
    );
  }

  Widget _filterPill(_BillDueFilter filter, String label) {
    final active = _activeFilter == filter;
    return GestureDetector(
      onTap: () => setState(() => _activeFilter = filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: active
                ? const [Color(0xFFFFFFFF), Color(0xFFF6F9FF)]
                : const [Color(0x99FFFFFF), Color(0x5CEBF0FA)],
          ),
          border: Border.all(
            color: active ? Colors.white : const Color(0xB3FFFFFF),
            width: 1.2,
          ),
          boxShadow: active
              ? const [
                  BoxShadow(
                    color: Color(0x18141E3C),
                    blurRadius: 14,
                    offset: Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: CompanyGlassTokens.textStyle(
            size: 14,
            weight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? CompanyGlassTokens.ink : CompanyGlassTokens.muted,
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGroupedBillSections(List<CommitmentItem> items) {
    final shouldGroup = _sortMode == _BillDueSort.dueEarliest ||
        _sortMode == _BillDueSort.dueLatest;

    if (!shouldGroup) {
      return [_buildBillGroupCard(items)];
    }

    final overdue = <CommitmentItem>[];
    final dueToday = <CommitmentItem>[];
    final tomorrow = <CommitmentItem>[];
    final upcoming = <CommitmentItem>[];
    final settled = <CommitmentItem>[];

    for (final item in items) {
      if (item.isSettled) {
        settled.add(item);
      } else if (item.isOverdue) {
        overdue.add(item);
      } else if (item.isDueToday) {
        dueToday.add(item);
      } else if (_isDueTomorrow(item)) {
        tomorrow.add(item);
      } else {
        upcoming.add(item);
      }
    }

    final sections = <Widget>[];
    void addSection(String title, List<CommitmentItem> group, {Color? titleColor}) {
      if (group.isEmpty) return;
      final subtotal = group.fold(0.0, (s, e) => s + e.balance);
      if (sections.isNotEmpty) {
        sections.add(const SizedBox(height: 20));
      }
      sections.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: CompanyGlassTokens.textStyle(
                  size: 11.5,
                  weight: FontWeight.w800,
                  color: titleColor ?? CompanyGlassTokens.blue,
                  letterSpacing: 0.7,
                ),
              ),
              Text(
                formatInr(subtotal),
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  weight: FontWeight.w600,
                  color: CompanyGlassTokens.muted,
                ),
              ),
            ],
          ),
        ),
      );
      sections.add(_buildBillGroupCard(group));
    }

    addSection('OVERDUE', overdue, titleColor: CompanyGlassTokens.red);
    addSection('DUE TODAY', dueToday);
    addSection('TOMORROW', tomorrow);
    addSection('UPCOMING', upcoming);
    addSection('SETTLED', settled, titleColor: CompanyGlassTokens.green);

    return sections;
  }

  Widget _buildBillGroupCard(List<CommitmentItem> group) {
    return Column(
      children: [
        for (int i = 0; i < group.length; i++) ...[
          _buildBillRow(group[i]),
          if (i < group.length - 1)
            const Padding(
              padding: EdgeInsets.only(left: 58),
              child: Divider(
                height: 1,
                thickness: 1,
                color: CompanyGlassTokens.divider,
              ),
            ),
        ],
      ],
    );
  }

  String _dueStatusLabel(CommitmentItem item) {
    if (item.isSettled) return 'Settled';
    if (item.isOverdue) {
      final days = _dayOnly(DateTime.now())
          .difference(_dayOnly(item.currentDueDate))
          .inDays;
      return days <= 1 ? 'Overdue 1 day' : 'Overdue $days days';
    }
    if (item.isDueToday) return 'Due today';
    if (_isDueTomorrow(item)) return 'Due tomorrow';
    return 'Due ${formatShortDayMonth(item.currentDueDate)}';
  }

  Widget _buildBillRow(CommitmentItem item) {
    final bool canExtend = widget.allowExtend &&
        !item.isSettled &&
        !isAdjustmentNoteCommitment(item);
    final String dueStatus = _dueStatusLabel(item);
    final bool isOverdue = item.isOverdue && !item.isSettled;

    return InkWell(
      onTap: () => _openBillActionsSheet(item),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            GlassAvatarCircle(
              name: item.partyName,
              color: isOverdue
                  ? CompanyGlassTokens.red
                  : CompanyGlassTokens.blue,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.partyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 15.5,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Invoice ${item.billNo} · $dueStatus'
                    '${item.history.isNotEmpty ? ' · Ext ×${item.history.length}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      weight: isOverdue ? FontWeight.w600 : FontWeight.w400,
                      color: isOverdue
                          ? CompanyGlassTokens.red
                          : CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatInr(item.balance),
              style: CompanyGlassTokens.textStyle(
                size: 15,
                weight: FontWeight.w700,
                color: _amountColor(item.balance, isSettled: item.isSettled),
              ),
            ),
            if (canExtend) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _handleExtendTap(item),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFFFFF), Color(0xFFF1F5FD)],
                    ),
                    border: Border.all(color: Colors.white, width: 1.2),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14141E3C),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    'Extend',
                    style: CompanyGlassTokens.textStyle(
                      size: 13,
                      weight: FontWeight.w700,
                      color: CompanyGlassTokens.blue,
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

  void _openBillActionsSheet(CommitmentItem item) {
    final phone = item.partyPhone;
    final bool isSupplierMode = widget.mode == CommitmentMode.supplier;
    final bool canExtend = widget.allowExtend &&
        !item.isSettled &&
        !isAdjustmentNoteCommitment(item);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => Container(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          MediaQuery.of(modalCtx).padding.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
            Row(
              children: [
                GlassAvatarCircle(name: item.partyName, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.partyName,
                        style: CompanyGlassTokens.textStyle(
                          size: 17,
                          weight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Invoice ${item.billNo} · ${_dueStatusLabel(item)}',
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatInr(item.balance),
                  style: CompanyGlassTokens.textStyle(
                    size: 17,
                    weight: FontWeight.w800,
                    color: _amountColor(item.balance, isSettled: item.isSettled),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            GlassCard(
              borderRadius: 18,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.timeline_rounded, color: CompanyGlassTokens.blue),
                    title: Text(
                      'Commitment Roadmap & History',
                      style: CompanyGlassTokens.textStyle(
                        size: 14.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, color: CompanyGlassTokens.muted),
                    onTap: () {
                      Navigator.pop(modalCtx);
                      _showRoadmapModal(item);
                    },
                  ),
                  if (canExtend) ...[
                    const Divider(height: 1, color: CompanyGlassTokens.divider),
                    ListTile(
                      leading: const Icon(Icons.update_rounded, color: CompanyGlassTokens.blue),
                      title: Text(
                        'Extend Due Date',
                        style: CompanyGlassTokens.textStyle(
                          size: 14.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: CompanyGlassTokens.muted),
                      onTap: () {
                        Navigator.pop(modalCtx);
                        _handleExtendTap(item);
                      },
                    ),
                  ],
                  if (widget.onOpenPartyProfile != null && item.partyId != null) ...[
                    const Divider(height: 1, color: CompanyGlassTokens.divider),
                    ListTile(
                      leading: const Icon(
                        Icons.storefront_outlined,
                        color: CompanyGlassTokens.blue,
                      ),
                      title: Text(
                        isSupplierMode
                            ? 'View Company Profile'
                            : 'View Supplier Profile',
                        style: CompanyGlassTokens.textStyle(
                          size: 14.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        item.partyName,
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: CompanyGlassTokens.muted,
                      ),
                      onTap: () {
                        Navigator.pop(modalCtx);
                        widget.onOpenPartyProfile!(
                          item.partyId!,
                          item.partyName,
                          phone,
                        );
                      },
                    ),
                  ],
                  if (phone != null && phone.trim().isNotEmpty) ...[
                    const Divider(height: 1, color: CompanyGlassTokens.divider),
                    ListTile(
                      leading: const Icon(Icons.call_outlined, color: CompanyGlassTokens.green),
                      title: Text(
                        'Call ${item.partyName}',
                        style: CompanyGlassTokens.textStyle(
                          size: 14.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        phone,
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: CompanyGlassTokens.muted),
                      onTap: () {
                        Navigator.pop(modalCtx);
                        _makePhoneCall(phone);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final label = switch (_activeFilter) {
      _BillDueFilter.upcoming => 'No upcoming bills in this range',
      _BillDueFilter.today => 'No bills due today',
      _BillDueFilter.tomorrow => 'No bills due tomorrow',
      _BillDueFilter.overdue => 'No overdue bills',
      _BillDueFilter.all => 'No bills found',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 115),
      child: Center(
        child: GlassCard(
          borderRadius: 24,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: CompanyGlassTokens.softBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.event_available_rounded,
                  color: CompanyGlassTokens.blue,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                label,
                textAlign: TextAlign.center,
                style: CompanyGlassTokens.textStyle(
                  size: 17,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _activeFilter == _BillDueFilter.upcoming
                    ? 'Try switching tabs or expanding your date range.'
                    : (widget.mode == CommitmentMode.supplier
                        ? 'All matching receivable bills are settled.'
                        : 'All matching payable commitments are up to date.'),
                textAlign: TextAlign.center,
                style: CompanyGlassTokens.textStyle(
                  size: 13.5,
                  color: CompanyGlassTokens.muted,
                ),
              ),
              if (_activeFilter != _BillDueFilter.all && _allBills.isNotEmpty) ...[
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => setState(() => _activeFilter = _BillDueFilter.all),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CompanyGlassTokens.blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'View All (${_allBills.length})',
                    style: CompanyGlassTokens.textStyle(
                      size: 13.5,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Liquid Glass modal sheet for extending a supplier bill's due date.
class CompanyExtendDueDateSheet extends StatefulWidget {
  final CommitmentItem item;
  final int? companyId;
  final VoidCallback onExtended;

  const CompanyExtendDueDateSheet({
    super.key,
    required this.item,
    required this.companyId,
    required this.onExtended,
  });

  @override
  State<CompanyExtendDueDateSheet> createState() =>
      _CompanyExtendDueDateSheetState();
}

class _CompanyExtendDueDateSheetState extends State<CompanyExtendDueDateSheet> {
  late DateTime _selectedDate;
  int _selectedExtensionDays = 10;
  final TextEditingController _narrationController = TextEditingController();
  bool _isSubmitting = false;
  bool _isLoadingWallet = true;
  int _companyCoinsBalance = 0;

  final List<String> _quickReasons = const [
    'Awaiting client collection',
    'Stock under verification',
    'Payment scheduled next week',
    'Bank clearance pending',
  ];

  int get _extensionNumber => widget.item.history.length + 1;

  double get _billAmount {
    if (widget.item.balance > 0) return widget.item.balance;
    if (widget.item.totalAmount > 0) return widget.item.totalAmount;
    return 0.0;
  }

  double get _escalationRate =>
      CommitmentService.getEscalationRate(widget.item.history.length);

  int get _coinCost => CommitmentService.calcPremiumExtensionTokens(
        billAmount: _billAmount,
        existingExtensionCount: widget.item.history.length,
      );

  bool get _isInsufficientBalance =>
      !_isLoadingWallet && _coinCost > 0 && _companyCoinsBalance < _coinCost;

  @override
  void initState() {
    super.initState();
    _selectedDate =
        widget.item.currentDueDate.add(Duration(days: _selectedExtensionDays));
    _loadCompanyWallet();
  }

  Future<void> _loadCompanyWallet() async {
    final companyId = widget.companyId;
    if (companyId == null || companyId <= 0) {
      if (mounted) setState(() => _isLoadingWallet = false);
      return;
    }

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
      onSuccess: (newBalance, _) {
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

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';

  String _formatApiDate(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  Future<void> _saveExtension() async {
    final coinCost = _coinCost;
    if (coinCost > 0) {
      if (widget.companyId == null || widget.companyId! <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Company wallet is unavailable. Please refresh and try again.'),
          ),
        );
        return;
      }
      if (_companyCoinsBalance < coinCost) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Insufficient Premium Tokens! Required: $coinCost, Available: $_companyCoinsBalance',
            ),
            backgroundColor: CompanyGlassTokens.red,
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
    final narrationText = narration.isNotEmpty
        ? narration
        : 'Extended by $_selectedExtensionDays days';

    setState(() => _isSubmitting = true);

    try {
      final currentDueStr = _formatDate(widget.item.currentDueDate);
      final apiDateStr = _formatApiDate(_selectedDate);

      final saved = await ApiService.saveCommitment(
        billNo: widget.item.billNo,
        billId: widget.item.billId,
        companyId: widget.companyId,
        supplierId: widget.item.partyId,
        chargeCompanyWallet: true,
        previousDueDate: currentDueStr,
        newDueDate: apiDateStr,
        extensionDays: _selectedExtensionDays,
        narration: narrationText,
      );

      final actualCoinCost = saved.coinsDeducted ?? coinCost;
      final newBal =
          saved.coinsBalance ?? (_companyCoinsBalance - actualCoinCost);
      if (mounted) {
        setState(() => _companyCoinsBalance = newBal);
      }

      if (actualCoinCost > 0 && widget.companyId != null) {
        await WalletService.deductTokens(
          role: UserRole.company,
          id: widget.companyId!,
          amount: actualCoinCost,
          reason: 'Extension fee for Bill #${widget.item.billNo}',
          referenceId: widget.item.billNo,
          tokenType: TokenType.premium,
        );
      }
      if (saved.coinsBalance != null && widget.companyId != null) {
        await WalletService.setBalance(
          role: UserRole.company,
          id: widget.companyId!,
          balance: saved.coinsBalance!,
          tokenType: TokenType.premium,
        );
      }

      if (actualCoinCost > 0 && widget.item.partyId != null) {
        await WalletService.creditTokens(
          role: UserRole.supplier,
          id: widget.item.partyId!,
          amount: actualCoinCost,
          reason: 'Due date extension fee for Bill #${widget.item.billNo}',
          referenceId: widget.item.billNo,
          tokenType: TokenType.premium,
        );
      }

      if (actualCoinCost > 0) {
        try {
          await FcmService.showNotification(
            title: 'Bill Due Extension Tokens Paid',
            body:
                '$actualCoinCost Premium Tokens credited to ${widget.item.partyName} for Bill #${widget.item.billNo}.',
          );
        } catch (_) {}
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Due date extended by +$_selectedExtensionDays days! $actualCoinCost Premium Tokens credited to ${widget.item.partyName}.',
              style: CompanyGlassTokens.textStyle(
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            backgroundColor: CompanyGlassTokens.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
        widget.onExtended();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error extending due date: $e'),
            backgroundColor: CompanyGlassTokens.red,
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
    final baseDate = widget.item.currentDueDate;
    final bool isButtonDisabled =
        _isSubmitting || _isInsufficientBalance || _isLoadingWallet;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        (navBarPadding > 0 ? navBarPadding : 16.0) + bottomInset + 16.0,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF6F8FD),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Extend Due Date',
                        style: CompanyGlassTokens.textStyle(
                          size: 20,
                          weight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Invoice ${widget.item.billNo} • ${widget.item.partyName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          weight: FontWeight.w500,
                          color: CompanyGlassTokens.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: CompanyGlassTokens.muted),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GlassCard(
              borderRadius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statCol('Balance Due', formatInr(widget.item.balance)),
                  Container(width: 1, height: 28, color: CompanyGlassTokens.divider),
                  _statCol('Current Due', _formatDate(baseDate)),
                  Container(width: 1, height: 28, color: CompanyGlassTokens.divider),
                  _statCol('New Due', _formatDate(_selectedDate), highlight: true),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _dayChip('+5 Days', _selectedExtensionDays == 5, () {
                  setState(() {
                    _selectedExtensionDays = 5;
                    _selectedDate = baseDate.add(const Duration(days: 5));
                  });
                }),
                const SizedBox(width: 8),
                _dayChip('+10 Days', _selectedExtensionDays == 10, () {
                  setState(() {
                    _selectedExtensionDays = 10;
                    _selectedDate = baseDate.add(const Duration(days: 10));
                  });
                }),
                const SizedBox(width: 8),
                _dayChip(
                  (_selectedExtensionDays != 5 && _selectedExtensionDays != 10)
                      ? '+${_selectedExtensionDays}d'
                      : 'Custom',
                  _selectedExtensionDays != 5 && _selectedExtensionDays != 10,
                  () async {
                    final baseDay = DateTime(baseDate.year, baseDate.month, baseDate.day);
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate.isAfter(baseDay)
                          ? _selectedDate
                          : baseDay.add(const Duration(days: 1)),
                      firstDate: baseDay.add(const Duration(days: 1)),
                      lastDate: baseDay.add(const Duration(days: 730)),
                    );
                    if (picked != null) {
                      setState(() {
                        _selectedDate = picked;
                        final pickedDay = DateTime(picked.year, picked.month, picked.day);
                        final diff = pickedDay.difference(baseDay).inDays;
                        _selectedExtensionDays = diff > 0 ? diff : 1;
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            GlassCard(
              borderRadius: 18,
              padding: const EdgeInsets.all(14),
              borderColor: _isInsufficientBalance
                  ? CompanyGlassTokens.red.withValues(alpha: 0.5)
                  : Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Extension #$_extensionNumber (${(_escalationRate * 100).toInt()}% Fee)',
                        style: CompanyGlassTokens.textStyle(
                          size: 13.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '$_coinCost Tokens',
                        style: CompanyGlassTokens.textStyle(
                          size: 14,
                          weight: FontWeight.w800,
                          color: _isInsufficientBalance
                              ? CompanyGlassTokens.red
                              : CompanyGlassTokens.blue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _isLoadingWallet
                            ? 'Checking wallet...'
                            : 'Wallet: $_companyCoinsBalance Tokens',
                        style: CompanyGlassTokens.textStyle(
                          size: 12.5,
                          weight: FontWeight.w600,
                          color: _isInsufficientBalance
                              ? CompanyGlassTokens.red
                              : CompanyGlassTokens.muted,
                        ),
                      ),
                      GestureDetector(
                        onTap: _openRechargeModal,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                            color: _isInsufficientBalance
                                ? CompanyGlassTokens.red
                                : CompanyGlassTokens.blue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _isInsufficientBalance ? 'Recharge Now' : '+ Recharge',
                            style: CompanyGlassTokens.textStyle(
                              size: 11.5,
                              weight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickReasons.map((reason) {
                final isSelected = _narrationController.text == reason;
                return InkWell(
                  onTap: () => setState(() {
                    _narrationController.text = isSelected ? '' : reason;
                  }),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: isSelected ? CompanyGlassTokens.blue : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? CompanyGlassTokens.blue
                            : const Color(0xFFD6DEEF),
                      ),
                    ),
                    child: Text(
                      reason,
                      style: CompanyGlassTokens.textStyle(
                        size: 12,
                        weight: FontWeight.w600,
                        color: isSelected ? Colors.white : CompanyGlassTokens.muted,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFDCE3F1)),
              ),
              child: TextField(
                controller: _narrationController,
                maxLines: 2,
                style: CompanyGlassTokens.textStyle(size: 13.5),
                decoration: InputDecoration(
                  hintText: 'Reason / note for supplier (optional)',
                  hintStyle: CompanyGlassTokens.textStyle(
                    size: 13,
                    color: CompanyGlassTokens.subtle,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: isButtonDisabled ? null : _saveExtension,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CompanyGlassTokens.blue,
                  disabledBackgroundColor: const Color(0xFFB8C7E0),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                    : Text(
                        _isInsufficientBalance
                            ? 'Insufficient Tokens'
                            : 'Confirm Extension (+$_selectedExtensionDays Days)',
                        style: CompanyGlassTokens.textStyle(
                          size: 15,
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
  }

  Widget _statCol(String label, String value, {bool highlight = false}) {
    return Column(
      children: [
        Text(
          label,
          style: CompanyGlassTokens.textStyle(
            size: 11,
            weight: FontWeight.w600,
            color: CompanyGlassTokens.subtle,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: CompanyGlassTokens.textStyle(
            size: 13.5,
            weight: FontWeight.w800,
            color: highlight ? CompanyGlassTokens.blue : CompanyGlassTokens.ink,
          ),
        ),
      ],
    );
  }

  Widget _dayChip(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? CompanyGlassTokens.blue : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? CompanyGlassTokens.blue : const Color(0xFFDCE3F1),
            ),
          ),
          child: Text(
            label,
            style: CompanyGlassTokens.textStyle(
              size: 13,
              weight: FontWeight.w700,
              color: active ? Colors.white : CompanyGlassTokens.ink,
            ),
          ),
        ),
      ),
    );
  }
}
