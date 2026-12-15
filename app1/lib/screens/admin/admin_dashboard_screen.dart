import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'admin_profile_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _currentIndex = 0;

  int _totalC = 0;
  int _totalP = 0;
  int _totalS = 0;
  int _totalCS = 0;
  bool _overviewLoading = true;

  List<Map<String, dynamic>> _companies = [];
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _suppliers = [];

  bool _cLoad = false;
  bool _pLoad = false;
  bool _sLoad = false;

  String _cQ = '';
  String _pQ = '';
  String _sQ = '';
  int _supplierFilter = 0; // 0 = All, 1 = Connected, 2 = Local

  final TextEditingController _companySearchCtrl = TextEditingController();
  final TextEditingController _productSearchCtrl = TextEditingController();
  final TextEditingController _supplierSearchCtrl = TextEditingController();

  // Minimal UI Blue Design Tokens
  static const Color _primary = Color(0xFF0EA5E9);
  static const Color _primaryDark = Color(0xFF0284C7);
  static const Color _primarySoft = Color(0xFFF0F9FF);
  static const Color _primaryContainer = Color(0xFFE0F2FE);
  static const Color _primaryBorder = Color(0xFFBAE6FD);

  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _cardBorder = Color(0xFFE2E8F0);
  static const Color _textMain = Color(0xFF0F172A);
  static const Color _textMuted = Color(0xFF64748B);
  static const Color _textLight = Color(0xFF94A3B8);

  @override
  void initState() {
    super.initState();
    _fetchOverview();
    _loadCompanies();
  }

  @override
  void dispose() {
    _companySearchCtrl.dispose();
    _productSearchCtrl.dispose();
    _supplierSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchOverview() async {
    try {
      final d = await ApiService.fetchAdminOverview();
      if (mounted) {
        setState(() {
          _totalC = d['total_companies'] ?? 0;
          _totalP = d['total_products'] ?? 0;
          _totalS = d['total_suppliers'] ?? 0;
          _totalCS = d['total_connected_suppliers'] ?? 0;
          _overviewLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _overviewLoading = false);
    }
  }

  Future<void> _loadCompanies() async {
    if (_companies.isNotEmpty) return;
    setState(() => _cLoad = true);
    try {
      final d = await ApiService.fetchAdminCompanies();
      if (mounted) setState(() => _companies = d);
    } catch (_) {}
    if (mounted) setState(() => _cLoad = false);
  }

  Future<void> _loadProducts() async {
    if (_products.isNotEmpty) return;
    setState(() => _pLoad = true);
    try {
      final d = await ApiService.fetchAdminProducts();
      if (mounted) setState(() => _products = d);
    } catch (_) {}
    if (mounted) setState(() => _pLoad = false);
  }

  Future<void> _loadSuppliers() async {
    if (_suppliers.isNotEmpty) return;
    setState(() => _sLoad = true);
    try {
      final d = await ApiService.fetchAdminSuppliers();
      if (mounted) setState(() => _suppliers = d);
    } catch (_) {}
    if (mounted) setState(() => _sLoad = false);
  }

  void _onNavTap(int index) {
    if (_currentIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = index);
    if (index == 1) _loadCompanies();
    if (index == 2) _loadProducts();
    if (index == 3) _loadSuppliers();
  }

  Future<void> _refreshAll() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _overviewLoading = true;
      _companies = [];
      _products = [];
      _suppliers = [];
    });
    await _fetchOverview();
    if (_currentIndex == 0 || _currentIndex == 1) await _loadCompanies();
    if (_currentIndex == 2) await _loadProducts();
    if (_currentIndex == 3) await _loadSuppliers();
  }

  // ── Global Shared UI Helpers ──────────────────────────────────────────────
  Widget _spin() => const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(color: _primary, strokeWidth: 2.5),
        ),
      );

  Widget _empty(String message, IconData icon) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: _cardBorder),
                ),
                child: Icon(icon, size: 28, color: _textLight),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: const TextStyle(
                  fontSize: 14,
                  color: _textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _headerActionBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Center(
            child: Icon(icon, color: _primaryDark, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _searchBar({
    required String hint,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
  }) {
    return Container(
      height: 46,
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorder, width: 1.2),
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
        onChanged: onChanged,
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: _textMain,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            color: _textLight,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: const Icon(Icons.search_rounded, color: _primary, size: 20),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, color: _textLight, size: 18),
                  onPressed: onClear,
                )
              : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
    );
  }

  Widget _pillTag({
    required String text,
    IconData? icon,
    bool isPrimary = true,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isPrimary ? _primarySoft : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: isPrimary ? _primaryBorder : _cardBorder,
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: isPrimary ? _primaryDark : _textMuted),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isPrimary ? _primaryDark : _textMuted,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }

  // ── SCREEN 0: OVERVIEW ────────────────────────────────────────────────────
  Widget _buildOverviewScreen() {
    final topInset = MediaQuery.of(context).padding.top;
    final connectedPercent = _totalS > 0 ? ((_totalCS / _totalS) * 100).toInt() : 0;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'ADMIN CONSOLE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _primaryDark,
                          letterSpacing: 1.5,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Overview',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: _textMain,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ],
                  ),
                ),
                _headerActionBtn(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh',
                  onTap: _refreshAll,
                ),
                const SizedBox(width: 8),
                _headerActionBtn(
                  icon: Icons.person_outline_rounded,
                  tooltip: 'Profile',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AdminProfileScreen()),
                    );
                  },
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Row(
                  children: [
                    _buildMetricCard(
                      title: 'Companies',
                      value: _overviewLoading ? '…' : '$_totalC',
                      subtitle: 'Active businesses',
                      icon: Icons.business_rounded,
                      onTap: () => _onNavTap(1),
                    ),
                    const SizedBox(width: 12),
                    _buildMetricCard(
                      title: 'Products',
                      value: _overviewLoading ? '…' : '$_totalP',
                      subtitle: 'Master catalog items',
                      icon: Icons.inventory_2_rounded,
                      onTap: () => _onNavTap(2),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildMetricCard(
                      title: 'Suppliers',
                      value: _overviewLoading ? '…' : '$_totalS',
                      subtitle: 'Vendor accounts',
                      icon: Icons.local_shipping_rounded,
                      onTap: () {
                        setState(() => _supplierFilter = 0);
                        _onNavTap(3);
                      },
                    ),
                    const SizedBox(width: 12),
                    _buildMetricCard(
                      title: 'Connected',
                      value: _overviewLoading ? '…' : '$_totalCS',
                      subtitle: '$connectedPercent% integration',
                      icon: Icons.hub_rounded,
                      onTap: () {
                        setState(() => _supplierFilter = 1);
                        _onNavTap(3);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _cardBorder, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: _primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'SYSTEM STATUS & AUDIT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _primaryDark,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const Spacer(),
                      _pillTag(text: 'ONLINE', icon: Icons.check_circle_rounded),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Multi-tenant Catalog Network',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _textMain,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Unified control plane across all registered company entities, master inventory data, and local vendor connections.',
                    style: TextStyle(
                      fontSize: 13,
                      color: _textMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: _statMini(label: 'CONNECTED RATIO', value: '$connectedPercent%'),
                      ),
                      Expanded(
                        child: _statMini(
                          label: 'AVG PRODUCTS/COMPANY',
                          value: _totalC > 0 ? (_totalP / _totalC).toStringAsFixed(1) : '0',
                        ),
                      ),
                      Expanded(
                        child: _statMini(
                          label: 'AVG SUPPLIERS/COMPANY',
                          value: _totalC > 0 ? (_totalS / _totalC).toStringAsFixed(1) : '0',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'QUICK SECTIONS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _textMuted,
                    letterSpacing: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                _buildQuickActionTile(
                  icon: Icons.business_rounded,
                  title: 'Companies Directory',
                  subtitle: 'Audit businesses and check vendor links',
                  onTap: () => _onNavTap(1),
                ),
                const SizedBox(height: 8),
                _buildQuickActionTile(
                  icon: Icons.inventory_2_rounded,
                  title: 'Master Catalog',
                  subtitle: 'Explore all uploaded products and categories',
                  onTap: () => _onNavTap(2),
                ),
                const SizedBox(height: 8),
                _buildQuickActionTile(
                  icon: Icons.local_shipping_rounded,
                  title: 'Vendor Network',
                  subtitle: 'Inspect connected and local supplier accounts',
                  onTap: () => _onNavTap(3),
                ),
              ],
            ),
          ),

          const SizedBox(height: 120),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _cardBorder, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _primarySoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _primaryBorder, width: 0.8),
                      ),
                      child: Center(
                        child: Icon(icon, color: _primaryDark, size: 18),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: _textLight,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: _textMain,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _textMain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statMini({required String label, required String value}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: _textLight,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: _primaryDark,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _cardBorder, width: 1.2),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _primarySoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _primaryBorder, width: 0.8),
                ),
                child: Center(
                  child: Icon(icon, color: _primaryDark, size: 18),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _textMain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18, color: _textLight),
            ],
          ),
        ),
      ),
    );
  }

  // ── SCREEN 1: COMPANIES ───────────────────────────────────────────────────
  Widget _buildCompaniesScreen() {
    final topInset = MediaQuery.of(context).padding.top;
    final list = _companies.where((c) {
      final q = _cQ.toLowerCase();
      final name = (c['companyname'] ?? '').toString().toLowerCase();
      final phone = (c['companyphonenumber'] ?? '').toString().toLowerCase();
      return q.isEmpty || name.contains(q) || phone.contains(q);
    }).toList();

    return Column(
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DIRECTORY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _primaryDark,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Text(
                          'Companies',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: _textMain,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _pillTag(text: '${_companies.length}'),
                      ],
                    ),
                  ],
                ),
              ),
              _headerActionBtn(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onTap: () async {
                  setState(() => _companies = []);
                  await _loadCompanies();
                },
              ),
            ],
          ),
        ),

        _searchBar(
          hint: 'Search companies by name or phone...',
          controller: _companySearchCtrl,
          onChanged: (v) => setState(() => _cQ = v),
          onClear: () {
            _companySearchCtrl.clear();
            setState(() => _cQ = '');
          },
        ),

        Expanded(
          child: _cLoad
              ? _spin()
              : list.isEmpty
                  ? _empty('No companies found', Icons.business_outlined)
                  : RefreshIndicator(
                      color: _primary,
                      strokeWidth: 2.5,
                      onRefresh: () async {
                        setState(() => _companies = []);
                        await _loadCompanies();
                      },
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                        itemCount: list.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _buildCompanyCard(list[i]),
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildCompanyCard(Map<String, dynamic> c) {
    final name = c['companyname'] ?? 'Unnamed Company';
    final phone = (c['companyphonenumber'] ?? '').toString();
    final productCount = c['product_count'] ?? 0;
    final supplierCount = c['supplier_count'] ?? 0;
    final connectedCount = c['connected_supplier_count'] ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            if (c['companyid'] != null) {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => _CompanyProductsScreen(company: c)),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _primarySoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _primaryBorder, width: 0.8),
                      ),
                      child: const Center(
                        child: Icon(Icons.business_rounded, color: _primaryDark, size: 22),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _textMain,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(Icons.phone_rounded, size: 12, color: _textLight),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  phone.isNotEmpty ? phone : 'No phone recorded',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: _textLight),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _pillTag(
                      text: '$productCount Products',
                      icon: Icons.inventory_2_rounded,
                      isPrimary: true,
                    ),
                    _pillTag(
                      text: '$supplierCount Suppliers${connectedCount > 0 ? ' ($connectedCount conn)' : ''}',
                      icon: Icons.local_shipping_rounded,
                      isPrimary: connectedCount > 0,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── SCREEN 2: PRODUCTS ────────────────────────────────────────────────────
  Widget _buildProductsScreen() {
    final topInset = MediaQuery.of(context).padding.top;
    final list = _products.where((p) {
      final q = _pQ.toLowerCase();
      final name = (p['productname'] ?? '').toString().toLowerCase();
      final cat = (p['category'] ?? '').toString().toLowerCase();
      final comp = (p['company'] ?? '').toString().toLowerCase();
      final by = (p['uploaded_by'] ?? '').toString().toLowerCase();
      return q.isEmpty ||
          name.contains(q) ||
          cat.contains(q) ||
          comp.contains(q) ||
          by.contains(q);
    }).toList();

    return Column(
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'INVENTORY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _primaryDark,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Text(
                          'Products',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: _textMain,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _pillTag(text: '${_products.length}'),
                      ],
                    ),
                  ],
                ),
              ),
              _headerActionBtn(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onTap: () async {
                  setState(() => _products = []);
                  await _loadProducts();
                },
              ),
            ],
          ),
        ),

        _searchBar(
          hint: 'Search products, categories, companies...',
          controller: _productSearchCtrl,
          onChanged: (v) => setState(() => _pQ = v),
          onClear: () {
            _productSearchCtrl.clear();
            setState(() => _pQ = '');
          },
        ),

        Expanded(
          child: _pLoad
              ? _spin()
              : list.isEmpty
                  ? _empty('No products found', Icons.inventory_2_outlined)
                  : RefreshIndicator(
                      color: _primary,
                      strokeWidth: 2.5,
                      onRefresh: () async {
                        setState(() => _products = []);
                        await _loadProducts();
                      },
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                        itemCount: list.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _buildProductCard(list[i]),
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildProductCard(Map<String, dynamic> p) {
    final name = p['productname'] ?? 'Unnamed Product';
    final cat = (p['category'] ?? '').toString();
    final unit = (p['unit'] ?? '').toString();
    final by = (p['uploaded_by'] ?? '').toString();
    final company = (p['company'] ?? '').toString();
    final time = (p['createdat'] ?? '').toString();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _primarySoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _primaryBorder, width: 0.8),
              ),
              child: const Center(
                child: Icon(Icons.inventory_2_outlined, color: _primaryDark, size: 20),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textMain,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (cat.isNotEmpty)
                        _pillTag(text: cat, isPrimary: false),
                      if (unit.isNotEmpty)
                        _pillTag(text: unit, isPrimary: true),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.business_rounded, size: 12, color: _textLight),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          company.isNotEmpty ? company : 'Independent',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _textMuted,
                          ),
                        ),
                      ),
                      if (by.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.person_outline_rounded, size: 12, color: _textLight),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            by,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _textMuted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (time.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      time,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _textLight,
                      ),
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

  // ── SCREEN 3: SUPPLIERS ───────────────────────────────────────────────────
  Widget _buildSuppliersScreen() {
    final topInset = MediaQuery.of(context).padding.top;
    final list = _suppliers.where((s) {
      final q = _sQ.toLowerCase();
      final name = (s['suppliername'] ?? '').toString().toLowerCase();
      final comp = (s['companyname'] ?? '').toString().toLowerCase();
      final phone = (s['supplierphonenumber'] ?? '').toString().toLowerCase();
      final gst = (s['suppliergst'] ?? '').toString().toLowerCase();
      final isConn = (s['isconnected'] ?? 0) == 1;

      final matchQuery = q.isEmpty ||
          name.contains(q) ||
          comp.contains(q) ||
          phone.contains(q) ||
          gst.contains(q);

      if (!matchQuery) return false;
      if (_supplierFilter == 1) return isConn;
      if (_supplierFilter == 2) return !isConn;
      return true;
    }).toList();

    final connectedCount = _suppliers.where((s) => (s['isconnected'] ?? 0) == 1).length;
    final localCount = _suppliers.where((s) => (s['isconnected'] ?? 0) != 1).length;

    return Column(
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'VENDORS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _primaryDark,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Text(
                          'Suppliers',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: _textMain,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _pillTag(text: '${_suppliers.length}'),
                      ],
                    ),
                  ],
                ),
              ),
              _headerActionBtn(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onTap: () async {
                  setState(() => _suppliers = []);
                  await _loadSuppliers();
                },
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Container(
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _buildSegmentButton('All (${_suppliers.length})', 0),
                _buildSegmentButton('Connected ($connectedCount)', 1),
                _buildSegmentButton('Local ($localCount)', 2),
              ],
            ),
          ),
        ),

        _searchBar(
          hint: 'Search suppliers by name, company, GST, phone...',
          controller: _supplierSearchCtrl,
          onChanged: (v) => setState(() => _sQ = v),
          onClear: () {
            _supplierSearchCtrl.clear();
            setState(() => _sQ = '');
          },
        ),

        Expanded(
          child: _sLoad
              ? _spin()
              : list.isEmpty
                  ? _empty('No suppliers found', Icons.local_shipping_outlined)
                  : RefreshIndicator(
                      color: _primary,
                      strokeWidth: 2.5,
                      onRefresh: () async {
                        setState(() => _suppliers = []);
                        await _loadSuppliers();
                      },
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                        itemCount: list.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _buildSupplierCard(list[i]),
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildSegmentButton(String label, int index) {
    final isSelected = _supplierFilter == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _supplierFilter = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? _primaryDark : _textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSupplierCard(Map<String, dynamic> s) {
    final name = s['suppliername'] ?? 'Unnamed Supplier';
    final companyName = (s['companyname'] ?? '').toString();
    final phone = (s['supplierphonenumber'] ?? '').toString();
    final gst = (s['suppliergst'] ?? '').toString();
    final isConn = (s['isconnected'] ?? 0) == 1;
    final billCount = s['bill_count'] ?? 0;
    final dynamic rawBal = s['suppliercurrentbal'];
    final double bal = rawBal is num ? rawBal.toDouble() : double.tryParse(rawBal?.toString() ?? '') ?? 0.0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isConn ? _primaryBorder : _cardBorder,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            _showSupplierDetailModal(s);
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isConn ? _primaryContainer : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isConn ? _primaryBorder : _cardBorder,
                          width: 0.8,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.local_shipping_rounded,
                          color: isConn ? _primaryDark : _textMuted,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _textMain,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (companyName.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(Icons.business_rounded, size: 12, color: _textLight),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    companyName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    _pillTag(
                      text: isConn ? 'CONNECTED' : 'LOCAL',
                      icon: isConn ? Icons.link_rounded : Icons.link_off_rounded,
                      isPrimary: isConn,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (phone.isNotEmpty) ...[
                      const Icon(Icons.phone_rounded, size: 12, color: _textLight),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          phone,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (gst.isNotEmpty) ...[
                      Flexible(child: _pillTag(text: 'GST: $gst', isPrimary: false)),
                      const SizedBox(width: 8),
                    ],
                    const Spacer(),
                    if (billCount > 0)
                      Text(
                        '$billCount bills',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _primaryDark,
                        ),
                      ),
                    if (bal != 0.0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '₹${bal.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _primaryDark,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSupplierDetailModal(Map<String, dynamic> s) {
    final name = s['suppliername'] ?? 'Supplier';
    final companyName = (s['companyname'] ?? '').toString();
    final phone = (s['supplierphonenumber'] ?? '').toString();
    final email = (s['supplieremail'] ?? '').toString();
    final gst = (s['suppliergst'] ?? '').toString();
    final pan = (s['supplierpanno'] ?? '').toString();
    final address = (s['supplieraddress'] ?? '').toString();
    final state = (s['supplierstate'] ?? '').toString();
    final pin = (s['supplierpincode'] ?? '').toString();
    final isConn = (s['isconnected'] ?? 0) == 1;
    final dynamic rawBal = s['suppliercurrentbal'];
    final double bal = rawBal is num ? rawBal.toDouble() : double.tryParse(rawBal?.toString() ?? '') ?? 0.0;
    final dynamic rawOpBal = s['supplieropeningbal'];
    final double opBal = rawOpBal is num ? rawOpBal.toDouble() : double.tryParse(rawOpBal?.toString() ?? '') ?? 0.0;
    final bills = s['bill_count'] ?? 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _cardBorder,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isConn ? _primaryContainer : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isConn ? _primaryBorder : _cardBorder),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.local_shipping_rounded,
                        color: isConn ? _primaryDark : _textMuted,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: _textMain,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (companyName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Linked to: $companyName',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _primaryDark,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _pillTag(
                    text: isConn ? 'CONNECTED' : 'LOCAL',
                    icon: isConn ? Icons.link_rounded : Icons.link_off_rounded,
                    isPrimary: isConn,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 16),
              _modalRow(Icons.phone_rounded, 'Phone', phone.isNotEmpty ? phone : 'Not provided'),
              if (email.isNotEmpty) _modalRow(Icons.email_rounded, 'Email', email),
              if (gst.isNotEmpty) _modalRow(Icons.badge_rounded, 'GST Number', gst),
              if (pan.isNotEmpty) _modalRow(Icons.credit_card_rounded, 'PAN Number', pan),
              if (address.isNotEmpty || state.isNotEmpty || pin.isNotEmpty)
                _modalRow(
                  Icons.location_on_rounded,
                  'Address',
                  [address, state, pin].where((e) => e.isNotEmpty).join(', '),
                ),
              _modalRow(Icons.receipt_long_rounded, 'Bills Recorded', '$bills bills'),
              if (bal != 0.0) _modalRow(Icons.account_balance_wallet_rounded, 'Balance', '₹${bal.toStringAsFixed(2)}'),
              if (opBal != 0.0) _modalRow(Icons.history_rounded, 'Opening Balance', '₹${opBal.toStringAsFixed(2)}'),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modalRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _textLight),
          const SizedBox(width: 10),
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _textMain),
            ),
          ),
        ],
      ),
    );
  }

  // ── BOTTOM NAVIGATION BAR ─────────────────────────────────────────────────
  Widget _buildBottomNavBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: _cardBorder, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navBarItem(
                index: 0,
                icon: Icons.grid_view_rounded,
                label: 'Overview',
              ),
              _navBarItem(
                index: 1,
                icon: Icons.business_rounded,
                label: 'Companies',
              ),
              _navBarItem(
                index: 2,
                icon: Icons.inventory_2_rounded,
                label: 'Products',
              ),
              _navBarItem(
                index: 3,
                icon: Icons.local_shipping_rounded,
                label: 'Suppliers',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navBarItem({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isSelected = _currentIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () => _onNavTap(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected ? _primaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Icon(
                icon,
                color: isSelected ? _primaryDark : _textLight,
                size: 22,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? _primaryDark : _textLight,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Main Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _bg,
        body: IndexedStack(
          index: _currentIndex,
          children: [
            _buildOverviewScreen(),
            _buildCompaniesScreen(),
            _buildProductsScreen(),
            _buildSuppliersScreen(),
          ],
        ),
        bottomNavigationBar: _buildBottomNavBar(),
      ),
    );
  }
}

// ── Company Drill-down Screen (Products & Suppliers) ─────────────────────────
class _CompanyProductsScreen extends StatefulWidget {
  final Map<String, dynamic> company;
  const _CompanyProductsScreen({required this.company});

  @override
  State<_CompanyProductsScreen> createState() => _CompanyProductsScreenState();
}

class _CompanyProductsScreenState extends State<_CompanyProductsScreen> {
  bool _loading = true;
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _companySuppliers = [];
  int _activeSubTab = 0; // 0 = Products, 1 = Suppliers

  String _error = '';
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();

  static const Color _primary = Color(0xFF0EA5E9);
  static const Color _primaryDark = Color(0xFF0284C7);
  static const Color _primarySoft = Color(0xFFF0F9FF);
  static const Color _primaryContainer = Color(0xFFE0F2FE);
  static const Color _primaryBorder = Color(0xFFBAE6FD);

  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _cardBorder = Color(0xFFE2E8F0);
  static const Color _textMain = Color(0xFF0F172A);
  static const Color _textMuted = Color(0xFF64748B);
  static const Color _textLight = Color(0xFF94A3B8);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final cid = widget.company['companyid'];
      final results = await Future.wait([
        ApiService.fetchAdminCompanyProducts(cid),
        ApiService.fetchAdminSuppliers(companyId: cid).catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (mounted) {
        setState(() {
          _data = results[0] as Map<String, dynamic>;
          _companySuppliers = results[1] as List<Map<String, dynamic>>;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Widget _pillTag(String text, {bool isPrimary = true}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isPrimary ? _primarySoft : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: isPrimary ? _primaryBorder : _cardBorder, width: 0.8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: isPrimary ? _primaryDark : _textMuted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final products = (_data?['products'] as List? ?? []).cast<Map<String, dynamic>>();
    final filteredProducts = _search.isEmpty
        ? products
        : products
            .where((p) =>
                (p['productname'] ?? '').toString().toLowerCase().contains(_search.toLowerCase()) ||
                (p['category'] ?? '').toString().toLowerCase().contains(_search.toLowerCase()))
            .toList();

    final filteredSuppliers = _search.isEmpty
        ? _companySuppliers
        : _companySuppliers
            .where((s) =>
                (s['suppliername'] ?? '').toString().toLowerCase().contains(_search.toLowerCase()) ||
                (s['supplierphonenumber'] ?? '').toString().toLowerCase().contains(_search.toLowerCase()))
            .toList();

    final totalProducts = _data?['total'] ?? products.length;
    final totalSuppliers = _companySuppliers.length;
    final companyname = widget.company['companyname'] ?? 'Company';
    final phone = (widget.company['companyphonenumber'] ?? '').toString();
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _bg,
        body: Column(
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(16, topInset + 12, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _cardBorder, width: 1.2),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.pop(context),
                            child: const Center(
                              child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: _textMain),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              companyname,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: _textMain,
                                letterSpacing: -0.4,
                              ),
                            ),
                            if (phone.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                phone,
                                style: const TextStyle(fontSize: 12, color: _textMuted),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  Container(
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _activeSubTab = 0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: _activeSubTab == 0 ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Center(
                                child: Text(
                                  'Products ($totalProducts)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: _activeSubTab == 0 ? FontWeight.w800 : FontWeight.w600,
                                    color: _activeSubTab == 0 ? _primaryDark : _textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _activeSubTab = 1),
                            child: Container(
                              decoration: BoxDecoration(
                                color: _activeSubTab == 1 ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Center(
                                child: Text(
                                  'Suppliers ($totalSuppliers)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: _activeSubTab == 1 ? FontWeight.w800 : FontWeight.w600,
                                    color: _activeSubTab == 1 ? _primaryDark : _textMuted,
                                  ),
                                ),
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

            Container(
              height: 46,
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _cardBorder, width: 1.2),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _search = v),
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _textMain),
                decoration: InputDecoration(
                  hintText: _activeSubTab == 0 ? 'Search products in company...' : 'Search linked suppliers...',
                  hintStyle: const TextStyle(color: _textLight, fontSize: 13),
                  prefixIcon: const Icon(Icons.search_rounded, color: _primary, size: 20),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, color: _textLight, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _search = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ),

            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: _primary, strokeWidth: 2.5))
                  : _error.isNotEmpty
                      ? Center(child: Text(_error, style: const TextStyle(color: _primaryDark)))
                      : _activeSubTab == 0
                          ? _buildCompanyProductsList(filteredProducts)
                          : _buildCompanySuppliersList(filteredSuppliers),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompanyProductsList(List<Map<String, dynamic>> filtered) {
    if (filtered.isEmpty) {
      return const Center(child: Text('No products found', style: TextStyle(color: _textMuted)));
    }
    return RefreshIndicator(
      color: _primary,
      strokeWidth: 2.5,
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        itemCount: filtered.length,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final p = filtered[i];
          final name = p['productname'] ?? 'Product';
          final cat = (p['category'] ?? '').toString();
          final unit = (p['unit'] ?? '').toString();

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _cardBorder, width: 1.2),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _primarySoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _primaryBorder, width: 0.8),
                  ),
                  child: const Center(
                    child: Icon(Icons.inventory_2_outlined, color: _primaryDark, size: 20),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _textMain),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (cat.isNotEmpty) _pillTag(cat, isPrimary: false),
                          if (unit.isNotEmpty) _pillTag(unit, isPrimary: true),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompanySuppliersList(List<Map<String, dynamic>> filtered) {
    if (filtered.isEmpty) {
      return const Center(child: Text('No suppliers found', style: TextStyle(color: _textMuted)));
    }
    return RefreshIndicator(
      color: _primary,
      strokeWidth: 2.5,
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        itemCount: filtered.length,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final s = filtered[i];
          final name = s['suppliername'] ?? 'Supplier';
          final phone = (s['supplierphonenumber'] ?? '').toString();
          final isConn = (s['isconnected'] ?? 0) == 1;

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isConn ? _primaryBorder : _cardBorder, width: 1.2),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isConn ? _primaryContainer : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isConn ? _primaryBorder : _cardBorder, width: 0.8),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.local_shipping_rounded,
                      color: isConn ? _primaryDark : _textMuted,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _textMain),
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(phone, style: const TextStyle(fontSize: 12, color: _textMuted)),
                      ],
                    ],
                  ),
                ),
                _pillTag(isConn ? 'CONN' : 'LOCAL', isPrimary: isConn),
              ],
            ),
          );
        },
      ),
    );
  }
}
