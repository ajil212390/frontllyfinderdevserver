import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/app_back_button.dart';

class AllocateCompaniesScreen extends StatefulWidget {
  final int executiveId;
  final String executiveName;
  final int managerId;

  const AllocateCompaniesScreen({
    super.key,
    required this.executiveId,
    required this.executiveName,
    required this.managerId,
  });

  @override
  State<AllocateCompaniesScreen> createState() => _AllocateCompaniesScreenState();
}

class _AllocateCompaniesScreenState extends State<AllocateCompaniesScreen> {
  bool _isLoading = true;
  bool _isSaving = false;
  List<Map<String, dynamic>> _allCompanies = [];
  Set<int> _selectedCompanyIds = {};
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final rawCompanies = await ApiService.fetchManagerConnectedCompanies(widget.managerId);
      final List<Map<String, dynamic>> companies = List<Map<String, dynamic>>.from(rawCompanies);
      final currentAllocated = await ApiService.fetchAllocatedCompanies(widget.executiveId);

      final allocatedIds = currentAllocated
          .map<int?>((c) => _parseInt(c['company_id'] ?? c['companyid'] ?? c['id']))
          .whereType<int>()
          .toSet();

      if (mounted) {
        setState(() {
          _allCompanies = companies;
          _selectedCompanyIds = allocatedIds;
        });
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error loading companies: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredCompanies {
    if (_searchQuery.trim().isEmpty) return _allCompanies;
    final query = _searchQuery.trim().toLowerCase();
    return _allCompanies.where((c) {
      final name = (c['companyname'] ?? c['company_name'] ?? c['name'] ?? '').toString().toLowerCase();
      final address = (c['companyaddress'] ?? c['address'] ?? '').toString().toLowerCase();
      final location = (c['companylocation'] ?? c['location'] ?? '').toString().toLowerCase();
      final combined = '$name $address $location';
      return combined.contains(query) ||
          query.split(RegExp(r'\s+')).every((term) => combined.contains(term));
    }).toList();
  }

  void _toggleSelectAll(bool select) {
    setState(() {
      if (select) {
        _selectedCompanyIds = _allCompanies
            .map<int?>((c) => _parseInt(c['companyid'] ?? c['company_id'] ?? c['id']))
            .whereType<int>()
            .toSet();
      } else {
        _selectedCompanyIds.clear();
      }
    });
  }

  Future<void> _saveAllocations() async {
    setState(() => _isSaving = true);
    try {
      final success = await ApiService.allocateCompanyToExecutive(
        executiveId: widget.executiveId,
        companyIds: _selectedCompanyIds.toList(),
      );

      if (success && mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Allocations updated successfully!',
          isError: false,
        );
        Navigator.pop(context, true);
      } else if (mounted) {
        CustomSnackBar.show(context: context, message: 'Failed to update allocations', isError: true);
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredCompanies;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: (_isSaving || _isLoading) ? null : _saveAllocations,
                      borderRadius: BorderRadius.circular(16),
                      child: Center(
                        child: _isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                              )
                            : Text(
                                'Save Allocations (${_selectedCompanyIds.length})',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          body: Column(
            children: [
              // ─── Header (Always Visible Immediately) ───────────────────
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 16),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const AppBackButton(),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'ALLOCATE COMPANIES',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.executiveName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1E293B),
                                  letterSpacing: -0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ─── Search & Actions Bar ─────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  children: [
                    // Search bar
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: TextField(
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        decoration: const InputDecoration(
                          hintText: 'Search by store name or address...',
                          hintStyle: TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                          prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF0EA5E9)),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Quick Action pills
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Allocated ${_selectedCompanyIds.length} of ${_allCompanies.length} Stores',
                            style: const TextStyle(
                              color: Color(0xFF1E293B),
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          children: [
                            InkWell(
                              onTap: _isLoading ? null : () => _toggleSelectAll(true),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.02),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.checklist_rounded, size: 14, color: Color(0xFF0EA5E9)),
                                    SizedBox(width: 4),
                                    Text(
                                      'Select All',
                                      style: TextStyle(
                                        color: Color(0xFF1E293B),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: _isLoading ? null : () => _toggleSelectAll(false),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.02),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.clear_all_rounded, size: 14, color: Color(0xFF64748B)),
                                    SizedBox(width: 4),
                                    Text(
                                      'Clear',
                                      style: TextStyle(
                                        color: Color(0xFF1E293B),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ─── Company List or Loader ───────────────────────────────
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: Color(0xFF0EA5E9)),
                      )
                    : filtered.isEmpty
                        ? const Center(
                            child: Text(
                              'No matching stores found.',
                              style: TextStyle(color: Color(0xFF64748B), fontSize: 14, fontWeight: FontWeight.w500),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            physics: const BouncingScrollPhysics(),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final company = filtered[index];
                              final cid = _parseInt(company['companyid'] ?? company['company_id'] ?? company['id']) ?? 0;
                              final isAllocated = _selectedCompanyIds.contains(cid);
                              final compName = (company['companyname'] ?? company['company_name'] ?? company['name'] ?? 'Unknown Company').toString();
                              final compAddr = (company['companyaddress'] ?? company['address'])?.toString();
                              final initialLetter = compName.trim().isNotEmpty ? compName.trim()[0].toUpperCase() : 'S';

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFCBD5E1),
                                    width: 1.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.03),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: CheckboxListTile(
                                  activeColor: const Color(0xFF0EA5E9),
                                  checkboxShape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                  secondary: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFE0F2FE),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        initialLetter,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF0284C7),
                                          fontSize: 17,
                                        ),
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    compName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  subtitle: (compAddr != null && compAddr.isNotEmpty)
                                      ? Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            compAddr,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF64748B),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        )
                                      : null,
                                  value: isAllocated,
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedCompanyIds.add(cid);
                                      } else {
                                        _selectedCompanyIds.remove(cid);
                                      }
                                    });
                                  },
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
}
