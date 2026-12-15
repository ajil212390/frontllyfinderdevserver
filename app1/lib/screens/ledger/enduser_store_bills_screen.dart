import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../../widgets/app_back_button.dart';

class EndUserStoreBillsScreen extends StatefulWidget {
  final String userName;
  final String userEmail;

  const EndUserStoreBillsScreen({
    super.key,
    required this.userName,
    required this.userEmail,
  });

  @override
  State<EndUserStoreBillsScreen> createState() => _EndUserStoreBillsScreenState();
}

class _EndUserStoreBillsScreenState extends State<EndUserStoreBillsScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  String _searchText = '';
  List<Map<String, dynamic>> _storeSummaries = [];
  String _userPhone = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final endUserId = prefs.getInt('endUserId');
      final phone = prefs.getString('endUserPhone') ?? '';

      _userPhone = phone;

      if (endUserId == null || endUserId <= 0) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No end-user session found. Please sign in again.';
        });
        return;
      }

      final summaries = await ApiService.fetchEndUserStoreBillsSummary(endUserId);

      if (mounted) {
        setState(() {
          _storeSummaries = summaries;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  String _formatCurrency(double amount) {
    return amount.toStringAsFixed(2);
  }

  List<Map<String, dynamic>> get _filteredSummaries {
    if (_searchText.trim().isEmpty) return _storeSummaries;
    final query = _searchText.toLowerCase();
    return _storeSummaries.where((s) {
      final compName = (s['company_name'] ?? '').toString().toLowerCase();
      final compPhone = (s['company_phone'] ?? '').toString().toLowerCase();
      return compName.contains(query) || compPhone.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSummaries;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Section
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Row(
                    children: [
                      const AppBackButton(),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Store Bills & Balances',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F172A),
                                letterSpacing: -0.6,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Your bill summary across registered stores',
                              style: TextStyle(
                                fontSize: 13,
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

                // Search Bar
                if (!_isLoading && _storeSummaries.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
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
                        onChanged: (val) => setState(() => _searchText = val),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search store name...',
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w500,
                          ),
                          border: InputBorder.none,
                          icon: Icon(Icons.search_rounded, color: Color(0xFF0EA5E9), size: 22),
                        ),
                      ),
                    ),
                  ),

                // Body content with RefreshIndicator
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadData,
                    color: const Color(0xFF0EA5E9),
                    child: _buildBody(filtered),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(List<Map<String, dynamic>> items) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF0EA5E9)),
      );
    }

    if (_errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(Icons.error_outline_rounded, size: 48, color: Colors.red.shade400),
                const SizedBox(height: 16),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loadData,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0EA5E9),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                    color: Color(0xFFE0F2FE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.receipt_long_rounded, size: 48, color: Color(0xFF0284C7)),
                ),
                const SizedBox(height: 20),
                const Text(
                  'No Store Bill Records Found',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 8),
                Text(
                  _userPhone.isNotEmpty
                    ? 'No store has registered bills for your phone number ($_userPhone) yet. When you buy from connected stores, your bills and balances will show here.'
                    : 'Your registered phone number has no matching customer records at this time.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF64748B), height: 1.4),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final item = items[index];
        return _buildStoreSummaryCard(item);
      },
    );
  }

  Widget _buildStoreSummaryCard(Map<String, dynamic> item) {
    final companyName = (item['company_name'] ?? 'Store').toString();

    final int billsCount = int.tryParse(item['bills_count']?.toString() ?? '0') ?? 0;
    final double billsAmount = double.tryParse(item['bills_amount']?.toString() ?? '0') ?? 0.0;
    final int creditNotesCount = int.tryParse(item['credit_notes_count']?.toString() ?? '0') ?? 0;
    final double creditNotesAmount = double.tryParse(item['credit_notes_amount']?.toString() ?? '0') ?? 0.0;
    final double grossBillAmount = double.tryParse(item['gross_bill_amount']?.toString() ?? '0') ?? 0.0;
    final double paidAmount = double.tryParse(item['paid_amount']?.toString() ?? '0') ?? 0.0;
    final double balanceAmount = double.tryParse(item['balance_amount']?.toString() ?? '0') ?? 0.0;

    final isPositive = balanceAmount > 0.0001;
    final isNegative = balanceAmount < -0.0001;
    final displayColor = isPositive
        ? const Color(0xFFDC2626)
        : isNegative
            ? const Color(0xFF16A34A)
            : const Color(0xFF0EA5E9);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Store Header Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: const Color(0xFF0284C7), width: 0.5),
                          ),
                          child: Text(
                            companyName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0284C7),
                              letterSpacing: 0.3,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),



          // Summary Body Table
          Padding(
            padding: const EdgeInsets.all(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _twoColumnRow('Total bills ($billsCount)', _formatCurrency(billsAmount)),
                  const SizedBox(height: 8),
                  _twoColumnRow('Total credit notes ($creditNotesCount)', _formatCurrency(creditNotesAmount)),
                  const SizedBox(height: 8),
                  _twoColumnRow('Gross bill amount', _formatCurrency(grossBillAmount)),
                  const SizedBox(height: 8),
                  _twoColumnRow('Paid', _formatCurrency(paidAmount)),
                  const SizedBox(height: 8),
                  const Divider(thickness: 1.2, color: Color(0xFFCBD5E1)),
                  const SizedBox(height: 8),
                  _twoColumnRow(
                    isNegative ? 'Exceeding Amount' : 'Total Outstanding',
                    '',
                    valueWidget: Text(
                      _formatCurrency(isNegative ? balanceAmount.abs() : balanceAmount),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'monospace',
                        color: displayColor,
                      ),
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

  Widget _twoColumnRow(String left, String right, {TextStyle? valueStyle, Widget? valueWidget}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            left,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              color: Color(0xFF374151),
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: valueWidget ??
              Text(
                right,
                textAlign: TextAlign.right,
                style: valueStyle ??
                    const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      color: Color(0xFF111827),
                      fontWeight: FontWeight.w900,
                    ),
              ),
        ),
      ],
    );
  }
}
