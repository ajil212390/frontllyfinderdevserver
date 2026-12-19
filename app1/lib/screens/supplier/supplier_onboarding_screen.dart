import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../chat/chat_screen.dart';
import '../company/company_glass_theme.dart';
import 'import_supplier_products_screen.dart';
import 'supplier_profile_screen.dart';

/// Opened from Company Dashboard Menu -> "Import products".
/// Follows the clean Home Store-finder Liquid Glass card & section style.
class SupplierOnboardingScreen extends StatefulWidget {
  final String companyName;
  final int? userId;

  const SupplierOnboardingScreen({
    super.key,
    required this.companyName,
    this.userId,
  });

  @override
  State<SupplierOnboardingScreen> createState() =>
      _SupplierOnboardingScreenState();
}

class _SupplierOnboardingScreenState extends State<SupplierOnboardingScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _availableSuppliers = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _statusFilter = 'all'; // 'all', 'accepted', 'pending', 'available'
  bool _isNearestSortSelected = false;
  bool _isLocationLoading = false;
  Position? _currentPosition;
  int? _requestingSupplierUserId;

  @override
  void initState() {
    super.initState();
    _fetchAvailableSuppliers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchAvailableSuppliers() async {
    if (_availableSuppliers.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final list = await ApiService.getAvailableSuppliers(
        companyUserId: widget.userId,
      );
      if (mounted) {
        setState(() {
          _availableSuppliers = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  double? _calculateDistance(String? locationString) {
    if (_currentPosition == null ||
        locationString == null ||
        locationString.trim().isEmpty) {
      return null;
    }
    try {
      final parts = locationString.split(',');
      if (parts.length == 2) {
        final lat = double.tryParse(parts[0].trim());
        final lng = double.tryParse(parts[1].trim());
        if (lat != null && lng != null) {
          return Geolocator.distanceBetween(
                _currentPosition!.latitude,
                _currentPosition!.longitude,
                lat,
                lng,
              ) /
              1000.0;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _toggleNearestSort() async {
    HapticFeedback.selectionClick();
    if (_isNearestSortSelected) {
      setState(() => _isNearestSortSelected = false);
      return;
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Location services are disabled. Please turn on GPS.',
          isError: true,
        );
      }
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Location permission denied.',
            isError: true,
          );
        }
        return;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Location permission permanently denied.',
          isError: true,
        );
      }
      return;
    }

    setState(() => _isLocationLoading = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (mounted) {
        setState(() {
          _currentPosition = pos;
          _isNearestSortSelected = true;
        });
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Failed to get GPS coordinates: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isLocationLoading = false);
    }
  }

  List<Map<String, dynamic>> get _searchedSuppliers {
    final q = _searchQuery.trim().toLowerCase();
    final list = _availableSuppliers.where((s) {
      if (q.isEmpty) return true;
      final name = (s['name'] ?? '').toString().toLowerCase();
      final phone = (s['phone'] ?? '').toString().toLowerCase();
      final gst = (s['gst_number'] ?? '').toString().toLowerCase();
      final address = (s['address'] ?? '').toString().toLowerCase();
      return name.contains(q) ||
          phone.contains(q) ||
          gst.contains(q) ||
          address.contains(q);
    }).toList();

    if (_isNearestSortSelected && _currentPosition != null) {
      list.sort((a, b) {
        final distA = _calculateDistance(
              a['location_coordinates']?.toString(),
            ) ??
            double.infinity;
        final distB = _calculateDistance(
              b['location_coordinates']?.toString(),
            ) ??
            double.infinity;
        return distA.compareTo(distB);
      });
    }
    return list;
  }

  List<Map<String, dynamic>> get _displaySuppliers {
    final base = _searchedSuppliers;
    if (_statusFilter == 'all') return base;
    return base.where((s) {
      final conn = (s['connection_status'] ?? 'none').toString();
      if (_statusFilter == 'accepted') return conn == 'accepted';
      if (_statusFilter == 'pending') return conn == 'pending';
      return conn != 'accepted' && conn != 'pending';
    }).toList();
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.isEmpty) return;
    HapticFeedback.lightImpact();
    final uri = Uri.parse('tel:$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      CustomSnackBar.show(
        context: context,
        message: 'Could not open dialer for $phone',
        isError: true,
      );
    }
  }

  Future<void> _sendRequest(Map<String, dynamic> supplier) async {
    final suId = (supplier['supplier_user_id'] ?? supplier['id']) as int?;
    if (suId == null) return;
    final name = (supplier['name'] ?? 'Supplier').toString();

    HapticFeedback.mediumImpact();
    setState(() => _requestingSupplierUserId = suId);
    try {
      final resp = await ApiService.sendSupplierConnectionRequest(suId);
      if (!mounted) return;
      final convId = (resp['conversation_id'] as num?)?.toInt() ?? 0;
      CustomSnackBar.show(
        context: context,
        message: 'Connection request sent to $name.',
        isError: false,
      );
      await _fetchAvailableSuppliers();
      if (!mounted || convId <= 0 || widget.userId == null) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: convId,
            companyId: widget.userId!,
            supplierId: (supplier['supplier_id'] as num?)?.toInt(),
            supplierUserId: suId,
            titleName: name,
            senderType: 'company',
            targetPhone: (supplier['phone'] ?? '').toString(),
            isDirectSupplierConv: true,
            initialConnectionStatus:
                (resp['connection_status'] ?? 'pending').toString(),
          ),
        ),
      );
      _fetchAvailableSuppliers();
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _requestingSupplierUserId = null);
    }
  }

  Future<void> _openDirectChat(Map<String, dynamic> supplier) async {
    final convId = (supplier['conversation_id'] as num?)?.toInt() ?? 0;
    final suId = (supplier['supplier_user_id'] ?? supplier['id']) as int?;
    final name = (supplier['name'] ?? 'Supplier').toString();
    if (widget.userId == null || convId <= 0) {
      await _sendRequest(supplier);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: convId,
          companyId: widget.userId!,
          supplierId: (supplier['supplier_id'] as num?)?.toInt(),
          supplierUserId: suId,
          titleName: name,
          senderType: 'company',
          targetPhone: (supplier['phone'] ?? '').toString(),
          isDirectSupplierConv: true,
          initialConnectionStatus:
              (supplier['connection_status'] ?? 'none').toString(),
        ),
      ),
    );
    _fetchAvailableSuppliers();
  }

  Future<void> _openImportScreen(Map<String, dynamic> supplier) async {
    final suId =
        ((supplier['supplier_user_id'] ?? supplier['id']) as num?)?.toInt();
    if (suId == null) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ImportSupplierProductsScreen(
          supplierIdentifier: suId,
          supplierName: (supplier['name'] ?? 'Supplier').toString(),
          supplierLogoUrl: (supplier['supplierlogourl'] ?? '').toString(),
        ),
      ),
    );
    if (changed == true) _fetchAvailableSuppliers();
  }

  Future<void> _openPreviewScreen(Map<String, dynamic> supplier) async {
    final suId =
        ((supplier['supplier_user_id'] ?? supplier['id']) as num?)?.toInt();
    if (suId == null) return;
    HapticFeedback.selectionClick();
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ImportSupplierProductsScreen(
          supplierIdentifier: suId,
          supplierName: (supplier['name'] ?? 'Supplier').toString(),
          supplierLogoUrl: (supplier['supplierlogourl'] ?? '').toString(),
          readOnlyPreview: true,
          initialConnectionStatus:
              (supplier['connection_status'] ?? 'none').toString(),
        ),
      ),
    );
    _fetchAvailableSuppliers();
  }

  void _openSupplierProfile(Map<String, dynamic> s) {
    final suId = ((s['supplier_user_id'] ?? s['id']) as num?)?.toInt();
    if (suId == null) return;
    final name = (s['name'] ?? 'Supplier').toString();
    final logo = (s['supplierlogourl'] ?? '').toString().trim();
    final addr = (s['address'] ?? '').toString().trim();
    final phone = (s['phone'] ?? '').toString().trim();
    final connStatus = (s['connection_status'] ?? 'none').toString();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SupplierProfileScreen(
          supplierIdentifier: suId,
          initialName: name,
          initialLogoUrl: logo.isNotEmpty ? logo : null,
          initialPhone: phone,
          initialEmail: (s['email'] ?? '').toString(),
          initialAddress: addr,
          initialGst: (s['gst_number'] ?? '').toString(),
          canDisconnect: connStatus == 'accepted',
          initialIsConnected: connStatus == 'accepted',
          initialConnectionStatus: connStatus,
          initialTotalProducts: (s['products_count'] as num?)?.toInt(),
        ),
      ),
    ).then((res) {
      if (res == 'disconnected') {
        _fetchAvailableSuppliers();
      }
    });
  }

  Widget _buildFilterTabs(List<Map<String, dynamic>> searched) {
    final pendingCount = searched
        .where((s) => (s['connection_status'] ?? 'none') == 'pending')
        .length;
    final connectedCount = searched
        .where((s) => (s['connection_status'] ?? 'none') == 'accepted')
        .length;
    final availableCount = searched.length - pendingCount - connectedCount;

    return Container(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: CompanyGlassTokens.divider, width: 1),
        ),
      ),
      child: SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            _buildFilterTab(
              keyValue: 'all',
              label: 'All Suppliers',
              icon: Icons.grid_view_rounded,
              count: searched.length,
            ),
            _buildFilterTab(
              keyValue: 'accepted',
              label: 'Connected',
              icon: Icons.check_circle_outline_rounded,
              count: connectedCount,
            ),
            _buildFilterTab(
              keyValue: 'pending',
              label: 'Pending',
              icon: Icons.schedule_rounded,
              count: pendingCount,
            ),
            _buildFilterTab(
              keyValue: 'available',
              label: 'Available',
              icon: Icons.storefront_outlined,
              count: availableCount,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTab({
    required String keyValue,
    required String label,
    required IconData icon,
    required int count,
  }) {
    final isSelected = _statusFilter == keyValue;
    return GestureDetector(
      onTap: () {
        if (isSelected) return;
        HapticFeedback.selectionClick();
        setState(() => _statusFilter = keyValue);
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(right: 18),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? CompanyGlassTokens.blue : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? CompanyGlassTokens.blue
                  : CompanyGlassTokens.muted,
            ),
            const SizedBox(width: 6),
            Text(
              '$label ($count)',
              style: CompanyGlassTokens.textStyle(
                color: isSelected
                    ? CompanyGlassTokens.blue
                    : CompanyGlassTokens.muted,
                size: 13.5,
                weight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTag(String connStatus) {
    if (connStatus == 'accepted') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3),
        decoration: BoxDecoration(
          color: CompanyGlassTokens.softBlue,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          'Connected',
          style: CompanyGlassTokens.textStyle(
            size: 10.5,
            weight: FontWeight.w700,
            color: CompanyGlassTokens.blue,
          ),
        ),
      );
    }
    if (connStatus == 'pending') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E6),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          'Pending',
          style: CompanyGlassTokens.textStyle(
            size: 10.5,
            weight: FontWeight.w700,
            color: const Color(0xFFC25710),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildSingleActionButton(
    Map<String, dynamic> s,
    String connStatus,
    bool isRequesting,
  ) {
    if (connStatus == 'accepted') {
      return GestureDetector(
        onTap: () => _openImportScreen(s),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: CompanyGlassTokens.blue,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Add Products',
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: Colors.white,
              ),
            ],
          ),
        ),
      );
    }

    if (connStatus == 'pending') {
      return GestureDetector(
        onTap: () => _openDirectChat(s),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: CompanyGlassTokens.softBlue,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Open Chat',
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  weight: FontWeight.w700,
                  color: CompanyGlassTokens.blue,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: CompanyGlassTokens.blue,
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => _openPreviewScreen(s),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: CompanyGlassTokens.softBlue,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.visibility_outlined,
                  size: 15,
                  color: CompanyGlassTokens.blue,
                ),
                const SizedBox(width: 5),
                Text(
                  'View',
                  style: CompanyGlassTokens.textStyle(
                    size: 13,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: isRequesting ? null : () => _sendRequest(s),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: CompanyGlassTokens.blue,
              borderRadius: BorderRadius.circular(20),
            ),
            child: isRequesting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Send Request',
                        style: CompanyGlassTokens.textStyle(
                          size: 13,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildSupplierCard(Map<String, dynamic> s) {
    final suId = ((s['supplier_user_id'] ?? s['id']) as num?)?.toInt();
    final name = (s['name'] ?? 'Supplier').toString();
    final logo = (s['supplierlogourl'] ?? '').toString().trim();
    final addr = (s['address'] ?? '').toString().trim();
    final phone = (s['phone'] ?? '').toString().trim();
    final prodCount = (s['products_count'] as num?)?.toInt() ?? 0;
    final connStatus = (s['connection_status'] ?? 'none').toString();
    final isRequesting = suId != null && _requestingSupplierUserId == suId;
    final distance = _calculateDistance(s['location_coordinates']?.toString());

    String distanceStr = '';
    if (distance != null) {
      if (distance >= 1000) {
        distanceStr = '${(distance / 1000).toStringAsFixed(1)}k km';
      } else if (distance >= 100) {
        distanceStr = '${distance.toStringAsFixed(0)} km';
      } else {
        distanceStr = '${distance.toStringAsFixed(1)} km';
      }
    }

    final addressDisplay = addr.isNotEmpty ? addr : 'No address listed';
    final productsDisplay = '$prodCount product${prodCount == 1 ? '' : 's'}';
    final initial = Text(
      name.isNotEmpty ? name[0].toUpperCase() : 'S',
      style: CompanyGlassTokens.textStyle(
        color: CompanyGlassTokens.blue,
        weight: FontWeight.w800,
        size: 20,
      ),
    );

    if (logo.isNotEmpty) {
      return Padding(
        key: ValueKey('supplier-card-${suId ?? name}'),
        padding: const EdgeInsets.only(bottom: 14),
        child: GlassCard(
          borderRadius: 22,
          padding: EdgeInsets.zero,
          onTap: () => _openSupplierProfile(s),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 128,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFFFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0xA6FFFFFF),
                            Color(0x00FFFFFF),
                          ],
                          stops: [0.0, 0.72, 0.88, 1.0],
                        ).createShader(bounds),
                        blendMode: BlendMode.dstIn,
                        child: Image.network(
                          logo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFE9F1FD), Color(0xFFF6F9FF)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (phone.isNotEmpty)
                        Positioned(
                          top: 12,
                          right: 14,
                          child: GestureDetector(
                            onTap: () => _callPhone(phone),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.call_outlined,
                                size: 17,
                                color: CompanyGlassTokens.blue,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              style: CompanyGlassTokens.textStyle(
                                size: 18,
                                weight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (connStatus == 'accepted' ||
                              connStatus == 'pending') ...[
                            const SizedBox(width: 8),
                            _buildStatusTag(connStatus),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: CompanyGlassTokens.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              [
                                addressDisplay,
                                if (distanceStr.isNotEmpty) distanceStr,
                                productsDisplay,
                              ].join(' · '),
                              style: CompanyGlassTokens.textStyle(
                                size: 12.5,
                                weight: FontWeight.w600,
                                color: CompanyGlassTokens.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Spacer(),
                          _buildSingleActionButton(
                            s,
                            connStatus,
                            isRequesting,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      key: ValueKey('supplier-card-${suId ?? name}'),
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(18),
        onTap: () => _openSupplierProfile(s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFF1F5FD), Color(0xFFE3EBFB)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white,
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x120F172A),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: initial,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              style: CompanyGlassTokens.textStyle(
                                size: 18,
                                weight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (connStatus == 'accepted' ||
                              connStatus == 'pending') ...[
                            const SizedBox(width: 8),
                            _buildStatusTag(connStatus),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.softBlue,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          productsDisplay,
                          style: CompanyGlassTokens.textStyle(
                            size: 11.5,
                            weight: FontWeight.w700,
                            color: CompanyGlassTokens.blue,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 15,
                            color: CompanyGlassTokens.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              distanceStr.isNotEmpty
                                  ? '$addressDisplay · $distanceStr'
                                  : addressDisplay,
                              style: CompanyGlassTokens.textStyle(
                                size: 12,
                                color: CompanyGlassTokens.muted,
                                weight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (phone.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _callPhone(phone),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: CompanyGlassTokens.softBlue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.call_outlined,
                        size: 19,
                        color: CompanyGlassTokens.blue,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Spacer(),
                _buildSingleActionButton(s, connStatus, isRequesting),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final searched = _searchedSuppliers;
    final suppliers = _displaySuppliers;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: RefreshIndicator(
              onRefresh: _fetchAvailableSuppliers,
              color: CompanyGlassTokens.blue,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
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
                                child: Text(
                                  'Import Products',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 24,
                                    weight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(25),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.96),
                                width: 1.2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: CompanyGlassTokens.shadowColor,
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 16),
                                const Icon(
                                  Icons.search_rounded,
                                  color: CompanyGlassTokens.muted,
                                  size: 21,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    onChanged: (v) =>
                                        setState(() => _searchQuery = v),
                                    style: CompanyGlassTokens.textStyle(
                                      color: CompanyGlassTokens.ink,
                                      size: 14.5,
                                      weight: FontWeight.w600,
                                    ),
                                    decoration: InputDecoration(
                                      hintText:
                                          'Search suppliers, phone, area',
                                      hintStyle: CompanyGlassTokens.textStyle(
                                        color: const Color(0xFF8C94A6),
                                        size: 14,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (_searchQuery.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      color: CompanyGlassTokens.muted,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildFilterTabs(searched),
                        const SizedBox(height: 14),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            bottomInset + 28,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'SUPPLIERS (${suppliers.length})',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11.5,
                                      weight: FontWeight.w800,
                                      color: CompanyGlassTokens.muted,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: _isLocationLoading
                                        ? null
                                        : _toggleNearestSort,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _isNearestSortSelected
                                            ? CompanyGlassTokens.blue
                                            : Colors.white.withValues(
                                                alpha: 0.94,
                                              ),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: _isNearestSortSelected
                                              ? CompanyGlassTokens.blue
                                              : Colors.white,
                                          width: 1.2,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x10141E3C),
                                            blurRadius: 10,
                                            offset: Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          if (_isLocationLoading)
                                            const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(CompanyGlassTokens.blue),
                                              ),
                                            )
                                          else
                                            Icon(
                                              _isNearestSortSelected
                                                  ? Icons.my_location_rounded
                                                  : Icons.near_me_outlined,
                                              size: 15,
                                              color: _isNearestSortSelected
                                                  ? Colors.white
                                                  : CompanyGlassTokens.ink,
                                            ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _isLocationLoading
                                                ? 'Locating...'
                                                : 'Nearest First',
                                            style: CompanyGlassTokens.textStyle(
                                              size: 13,
                                              weight: FontWeight.w700,
                                              color: _isNearestSortSelected
                                                  ? Colors.white
                                                  : CompanyGlassTokens.ink,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_isLoading)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 40),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        CompanyGlassTokens.blue,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 200),
                                  switchInCurve: Curves.easeOut,
                                  switchOutCurve: Curves.easeIn,
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                    opacity: animation,
                                    child: child,
                                  ),
                                  child: suppliers.isEmpty
                                      ? Container(
                                          key: ValueKey(
                                            'empty-$_statusFilter-$_searchQuery',
                                          ),
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 52,
                                            horizontal: 20,
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                width: 76,
                                                height: 76,
                                                decoration: const BoxDecoration(
                                                  color: CompanyGlassTokens
                                                      .softBlue,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.search_off_rounded,
                                                  size: 36,
                                                  color:
                                                      CompanyGlassTokens.blue,
                                                ),
                                              ),
                                              const SizedBox(height: 20),
                                              Text(
                                                'No suppliers found',
                                                style:
                                                    CompanyGlassTokens.textStyle(
                                                  size: 20,
                                                  weight: FontWeight.w800,
                                                  letterSpacing: -0.4,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                'We couldn\'t find any suppliers matching your filters.',
                                                textAlign: TextAlign.center,
                                                style:
                                                    CompanyGlassTokens.textStyle(
                                                  size: 13.5,
                                                  color:
                                                      CompanyGlassTokens.muted,
                                                  height: 1.4,
                                                ),
                                              ),
                                              if (_searchQuery.isNotEmpty ||
                                                  _statusFilter != 'all') ...[
                                                const SizedBox(height: 22),
                                                GestureDetector(
                                                  onTap: () {
                                                    setState(() {
                                                      _searchQuery = '';
                                                      _searchController.clear();
                                                      _statusFilter = 'all';
                                                    });
                                                  },
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 22,
                                                      vertical: 11,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: CompanyGlassTokens
                                                          .blue,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        20,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'Clear Filters',
                                                      style: CompanyGlassTokens
                                                          .textStyle(
                                                        color: Colors.white,
                                                        size: 14,
                                                        weight: FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        )
                                      : ListView.builder(
                                          key: ValueKey(
                                            'supplier-list-$_statusFilter-$_searchQuery-$_isNearestSortSelected',
                                          ),
                                          padding: EdgeInsets.zero,
                                          shrinkWrap: true,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          itemCount: suppliers.length,
                                          itemBuilder: (context, index) =>
                                              _buildSupplierCard(
                                            suppliers[index],
                                          ),
                                        ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
