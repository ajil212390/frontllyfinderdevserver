import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../profile_screen.dart';
import 'take_order_screen.dart';
import 'executive_messages_screen.dart';

class ExecutiveDashboardScreen extends StatefulWidget {
  final String executiveName;
  final int executiveId;
  final int managerId;

  const ExecutiveDashboardScreen({
    super.key,
    required this.executiveName,
    required this.executiveId,
    required this.managerId,
  });

  @override
  State<ExecutiveDashboardScreen> createState() => _ExecutiveDashboardScreenState();
}

class _ExecutiveDashboardScreenState extends State<ExecutiveDashboardScreen> with SingleTickerProviderStateMixin {
  TabController? _tabController;
  bool _isLoading = true;
  List<dynamic> _companies = [];
  List<dynamic> _myOrders = [];
  String _searchQuery = '';
  String _orderSearchQuery = '';
  bool _hasUnreadMessages = false;

  bool _isNearestSortSelected = false;
  bool _isLocationLoading = false;
  Position? _currentPosition;

  int? _selectedCompanyIdForOrders;
  String? _selectedCompanyNameForOrders;
  String _companyOrdersFilter = 'All'; // 'All', 'Store', 'Field'

  String _formatOrderDate(dynamic dateVal) {
    if (dateVal == null) return '';
    try {
      final dt = DateTime.parse(dateVal.toString()).toLocal();
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final day = dt.day;
      final month = months[dt.month - 1];
      final year = dt.year;
      final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '$day $month $year, $hour:$minute $period';
    } catch (_) {
      return dateVal.toString();
    }
  }

  void _openCompanyOrders(int compId, String compName) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCompanyIdForOrders = compId;
      _selectedCompanyNameForOrders = compName;
      _companyOrdersFilter = 'All';
    });
  }

  void _closeCompanyOrders() {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCompanyIdForOrders = null;
      _selectedCompanyNameForOrders = null;
      _companyOrdersFilter = 'All';
    });
  }

  Map<int, Map<String, dynamic>> get _groupedOrdersByCompany {
    final Map<int, Map<String, dynamic>> map = {};
    for (final order in _myOrders) {
      final compId = _parseInt(order['company_id']);
      final compName = (order['company_name'] ?? order['companyname'] ?? order['name'] ?? 'Unknown Company').toString();
      final key = compId > 0 ? compId : compName.hashCode;
      if (!map.containsKey(key)) {
        map[key] = {
          'company_id': compId,
          'company_name': compName,
          'key': key,
          'orders': <dynamic>[],
        };
      }
      (map[key]!['orders'] as List<dynamic>).add(order);
    }
    return map;
  }

  List<Map<String, dynamic>> get _filteredCompanyOrderGroups {
    final groups = _groupedOrdersByCompany.values.toList();
    if (_orderSearchQuery.trim().isEmpty) return groups;
    final q = _orderSearchQuery.toLowerCase().trim();
    return groups.where((group) {
      final cName = group['company_name'].toString().toLowerCase();
      if (cName.contains(q)) return true;
      final orders = group['orders'] as List<dynamic>;
      return orders.any((o) {
        final orderId = (o['order_id'] ?? o['id'] ?? '').toString().toLowerCase();
        final items = o['items'] as List<dynamic>? ?? [];
        return orderId.contains(q) || items.any((i) => (i['product_name'] ?? '').toString().toLowerCase().contains(q));
      });
    }).toList();
  }

  List<dynamic> _getOrdersForCompany(int compKey) {
    final group = _groupedOrdersByCompany[compKey];
    if (group == null) return [];
    return group['orders'] as List<dynamic>;
  }



  int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  Future<Set<int>> _getDeletedOrderIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('deleted_executive_orders_${widget.executiveId}') ?? [];
      return list.map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toSet();
    } catch (_) {
      return {};
    }
  }


  TabController get _effectiveTabController {
    if (_tabController == null) {
      _tabController = TabController(length: 2, vsync: this);
      _tabController!.animation?.addListener(() {
        if (_tabController!.index == 0 && _selectedCompanyIdForOrders != null) {
          _selectedCompanyIdForOrders = null;
          _selectedCompanyNameForOrders = null;
        }
        if (mounted) setState(() {});
      });
    }
    return _tabController!;
  }

  @override
  void initState() {
    super.initState();
    ApiService.syncFcmToken();
    _initTabController();
    _loadDashboardData();
    _initLocationSilently();
  }

  void _initTabController() {
    _tabController ??= TabController(length: 2, vsync: this)
      ..animation?.addListener(() {
        if (_tabController!.index == 0 && _selectedCompanyIdForOrders != null) {
          _selectedCompanyIdForOrders = null;
          _selectedCompanyNameForOrders = null;
        }
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    try {
      final deletedIds = await _getDeletedOrderIds();
      final comps = await ApiService.fetchAllocatedCompanies(widget.executiveId);
      final ords = await ApiService.fetchExecutiveOrders(widget.executiveId);
      if (mounted) {
        setState(() {
          _companies = comps;
          _myOrders = ords.where((o) {
            final rawId = o['order_id'] ?? o['id'] ?? o['orderid'];
            final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '') ?? 0;
            return id > 0 && !deletedIds.contains(id);
          }).toList();
        });
      }
      _checkUnreadMessages();
    } catch (e) {
      debugPrint("Error loading executive dashboard: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkUnreadMessages() async {
    try {
      final convs = await ChatService.getExecutiveConversations(widget.executiveId);
      final unread = convs.any((c) => c['has_unread'] == true || (c['unread_count'] != null && (c['unread_count'] as num) > 0));
      if (mounted) {
        setState(() => _hasUnreadMessages = unread);
      }
    } catch (_) {}
  }

  Future<void> _initLocationSilently() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.always || permission == LocationPermission.whileInUse) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
        );
        if (mounted) {
          setState(() {
            _currentPosition = pos;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleNearestSorting() async {
    if (_isNearestSortSelected) {
      setState(() {
        _isNearestSortSelected = false;
      });
      return;
    }

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showLocationAlert('Location services are turned off on your device. Please turn on GPS to enable nearby sorting.');
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _showLocationAlert('Location permission was denied. Please allow location access to sort stores by nearest distance.');
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      _showLocationAlert('Location permission is permanently denied in your app settings. Please enable location permissions in settings.');
      return;
    }

    setState(() {
      _isLocationLoading = true;
    });
    try {
      Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) {
        setState(() {
          _currentPosition = pos;
          _isNearestSortSelected = true;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Beat plan sorted by nearest stores!',
          isError: false,
        );
      }
    } catch (e) {
      _showLocationAlert('Could not fetch your current GPS coordinates. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isLocationLoading = false;
        });
      }
    }
  }

  void _showLocationAlert(String message) {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.location_off_rounded, color: Colors.redAccent, size: 26),
                  SizedBox(width: 10),
                  Text(
                    'Location Required',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: const TextStyle(fontSize: 15, color: Color(0xFF475569), height: 1.4),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569), fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await Geolocator.openLocationSettings();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0EA5E9),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Enable', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  double? _calculateDistance(String? locationString) {
    if (_currentPosition == null || locationString == null || locationString.trim().isEmpty) {
      return null;
    }
    try {
      final parts = locationString.split(',');
      if (parts.length == 2) {
        final lat = double.parse(parts[0].trim());
        final lng = double.parse(parts[1].trim());
        final distanceInMeters = Geolocator.distanceBetween(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          lat,
          lng,
        );
        return distanceInMeters / 1000.0;
      }
    } catch (_) {}
    return null;
  }

  String _formatDistance(double? distance) {
    if (distance == null) return '';
    if (distance >= 1000) {
      return '${(distance / 1000).toStringAsFixed(1)}k km';
    } else if (distance >= 100) {
      return '${distance.toStringAsFixed(0)} km';
    } else {
      return '${distance.toStringAsFixed(1)} km';
    }
  }

  Future<void> _openGoogleMapsNavigation(String? locationString) async {
    if (locationString == null || locationString.trim().isEmpty) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Location coordinates not set for this store.',
          isError: true,
        );
      }
      return;
    }

    try {
      final parts = locationString.split(',');
      if (parts.length == 2) {
        final lat = parts[0].trim();
        final lng = parts[1].trim();

        final Uri mapsUrl = Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
        );

        if (await canLaunchUrl(mapsUrl)) {
          await launchUrl(mapsUrl, mode: LaunchMode.externalApplication);
        } else {
          final Uri fallbackUrl = Uri.parse('https://maps.google.com/?q=$lat,$lng');
          await launchUrl(fallbackUrl, mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not launch Google Maps navigation.',
          isError: true,
        );
      }
    }
  }

  Future<void> _makeCall(String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanPhone.isEmpty) return;
    final Uri url = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  List<dynamic> get _filteredCompanies {
    List<dynamic> filtered;
    if (_searchQuery.trim().isEmpty) {
      filtered = List.from(_companies);
    } else {
      final q = _searchQuery.trim().toLowerCase();
      filtered = _companies.where((c) {
        final name = (c['company_name'] ?? c['companyname'] ?? c['name'] ?? '').toString().toLowerCase();
        final addr = (c['address'] ?? c['companyaddress'] ?? '').toString().toLowerCase();
        final loc = (c['company_location'] ?? c['companylocation'] ?? c['location'] ?? '').toString().toLowerCase();
        final combined = '$name $addr $loc';
        return combined.contains(q) ||
            q.split(RegExp(r'\s+')).every((term) => combined.contains(term));
      }).toList();
    }

    if (_isNearestSortSelected && _currentPosition != null) {
      filtered.sort((a, b) {
        final locA = (a['company_location'] ?? a['companylocation'] ?? a['location'])?.toString();
        final locB = (b['company_location'] ?? b['companylocation'] ?? b['location'])?.toString();
        final distA = _calculateDistance(locA) ?? double.infinity;
        final distB = _calculateDistance(locB) ?? double.infinity;
        return distA.compareTo(distB);
      });
    }

    return filtered;
  }

  Widget _headerIconBtn(IconData icon, String tooltip, VoidCallback onTap, {bool isDestructive = false, bool hasBadge = false}) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: isDestructive ? const Color(0xFFFEE2E2) : const Color(0xFFE0F2FE),
        shape: BoxShape.circle,
        border: Border.all(
          color: isDestructive ? const Color(0xFFFECACA) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(
                  icon,
                  color: isDestructive ? Colors.redAccent : const Color(0xFF0284C7),
                  size: 21,
                ),
                if (hasBadge)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0EA5E9),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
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

  Widget _buildSegmentedTabBar() {
    final tc = _effectiveTabController;
    final double animValue = tc.animation?.value ?? tc.index.toDouble();
    final double clampedVal = animValue.clamp(0.0, 1.0);
    final double alignX = -1.0 + (clampedVal * 2.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Fluid Gliding Active Pill (Clean, no glow)
          Align(
            alignment: Alignment(alignX, 0.0),
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Container(
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          // Interactive Tab Labels
          Row(
            children: [
              _buildTabButton(
                index: 0,
                title: 'Beat Plan',
                icon: Icons.storefront_rounded,
                animValue: clampedVal,
              ),
              _buildTabButton(
                index: 1,
                title: 'My Orders',
                icon: Icons.history_rounded,
                animValue: clampedVal,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required int index,
    required String title,
    required IconData icon,
    required double animValue,
  }) {
    final double selectionFactor = index == 0 ? (1.0 - animValue) : animValue;
    final Color textColor = Color.lerp(const Color(0xFF64748B), Colors.white, selectionFactor)!;
    final Color iconColor = Color.lerp(const Color(0xFF64748B), Colors.white, selectionFactor)!;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          _effectiveTabController.animateTo(
            index,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        },
        child: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedCompanyIdForOrders == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_selectedCompanyIdForOrders != null) {
          _closeCompanyOrders();
          return;
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
              backgroundColor: const Color(0xFFF8FAFC),
              elevation: 0,
              scrolledUnderElevation: 0,
              toolbarHeight: 76,
              titleSpacing: 20,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'EXECUTIVE DASHBOARD',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0284C7),
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.executiveName.isNotEmpty ? widget.executiveName : 'Your Account',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.8,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
              actions: [
                _headerIconBtn(Icons.forum_rounded, 'Messages', () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ExecutiveMessagesScreen(
                        executiveId: widget.executiveId,
                        executiveName: widget.executiveName,
                        allocatedCompanies: _companies,
                      ),
                    ),
                  ).then((_) => _checkUnreadMessages());
                }, hasBadge: _hasUnreadMessages),
                const SizedBox(width: 8),
                _headerIconBtn(Icons.manage_accounts_rounded, 'Profile', () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ProfileScreen(
                        userName: widget.executiveName,
                        userEmail: 'Field Executive Account',
                        fromHomeScreen: false,
                      ),
                    ),
                  );
                }),
                const SizedBox(width: 16),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(58),
                child: _buildSegmentedTabBar(),
              ),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
          : RefreshIndicator(
              onRefresh: _loadDashboardData,
              color: const Color(0xFF0EA5E9),
              child: TabBarView(
                controller: _effectiveTabController,
                children: [
                    // Tab 1: Beat Plan (Allocated Companies)
                    Column(
                      children: [
                        // Search field & Nearest First Sort Bar
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.04),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: TextField(
                                    textAlignVertical: TextAlignVertical.center,
                                    onChanged: (val) => setState(() => _searchQuery = val),
                                    decoration: const InputDecoration(
                                      hintText: 'Search companies...',
                                      hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
                                      prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  ),
                                ),
                              ),
                               const SizedBox(width: 10),
                              // Nearest First Sort Toggle Button
                              GestureDetector(
                                onTap: _toggleNearestSorting,
                                child: Container(
                                  height: 34,
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    gradient: _isNearestSortSelected
                                        ? const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)])
                                        : null,
                                    color: _isNearestSortSelected ? null : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: _isNearestSortSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_isLocationLoading)
                                        const SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9)),
                                          ),
                                        )
                                      else
                                        Icon(
                                          _isNearestSortSelected
                                              ? Icons.my_location_rounded
                                              : Icons.near_me_outlined,
                                          size: 14,
                                          color: _isNearestSortSelected ? Colors.white : const Color(0xFF0284C7),
                                        ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _isLocationLoading
                                            ? 'Locating...'
                                            : 'Nearest First',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: _isNearestSortSelected ? FontWeight.w800 : FontWeight.w700,
                                          color: _isNearestSortSelected ? Colors.white : const Color(0xFF1E293B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_isNearestSortSelected)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F9FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFBAE6FD)),
                              ),
                              child: Row(
                                children: const [
                                  Icon(Icons.route_rounded, size: 15, color: Color(0xFF0284C7)),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Beat Plan active: Stores sorted from nearest to farthest',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0369A1),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: _filteredCompanies.isEmpty
                              ? Center(
                                  child: Text(
                                    _companies.isEmpty ? 'No stores assigned yet.' : 'No stores match your search.',
                                    style: const TextStyle(fontSize: 14, color: Colors.black54),
                                  ),
                                )
                              : ListView.builder(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  itemCount: _filteredCompanies.length,
                                  itemBuilder: (context, index) {
                                    final company = _filteredCompanies[index];
                                    final companyId = _parseInt(company['company_id'] ?? company['companyid'] ?? company['id']);
                                    final compSupplierId = _parseInt(company['supplier_id'] ?? company['supplierid'] ?? company['supplier_user_id'] ?? company['supplieruserid']);
                                    final companyName = (company['company_name'] ?? company['companyname'] ?? company['name'] ?? 'Store').toString();
                                    final companyPhone = (company['company_phone'] ?? company['companyphonenumber'] ?? company['phone'])?.toString() ?? '';
                                    final companyAddr = (company['company_address'] ?? company['companyaddress'] ?? company['address'] ?? 'No address listed').toString();
                                    final companyLoc = (company['company_location'] ?? company['companylocation'] ?? company['location'])?.toString() ?? '';
                                    final double? distance = _calculateDistance(companyLoc);
                                    final String distanceStr = _formatDistance(distance);
                                    final String supplierName = (company['supplier_name'] ?? company['suppliername'] ?? '').toString();

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.05),
                                            blurRadius: 14,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14.0),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                // Store Avatar
                                                Container(
                                                  width: 50,
                                                  height: 50,
                                                  decoration: const BoxDecoration(
                                                    color: Color(0xFFE0F2FE),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: Text(
                                                    companyName.isNotEmpty ? companyName[0].toUpperCase() : 'S',
                                                    style: const TextStyle(
                                                      color: Color(0xFF0284C7),
                                                      fontWeight: FontWeight.w900,
                                                      fontSize: 20,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                // Store Name & Details
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Row(
                                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Expanded(
                                                            child: Column(
                                                              crossAxisAlignment: CrossAxisAlignment.start,
                                                              children: [
                                                                Text(
                                                                  companyName,
                                                                  style: const TextStyle(
                                                                    fontSize: 17,
                                                                    fontWeight: FontWeight.w900,
                                                                    color: Color(0xFF0F172A),
                                                                    letterSpacing: -0.5,
                                                                  ),
                                                                  maxLines: 1,
                                                                  overflow: TextOverflow.ellipsis,
                                                                ),
                                                                if (supplierName.isNotEmpty) ...[
                                                                  const SizedBox(height: 2),
                                                                  Text(
                                                                    supplierName,
                                                                    style: const TextStyle(
                                                                      fontSize: 12,
                                                                      fontWeight: FontWeight.w700,
                                                                      color: Color(0xFF0284C7),
                                                                    ),
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          ),
                                                          // Phone button
                                                          if (companyPhone.isNotEmpty)
                                                            GestureDetector(
                                                              onTap: () => _makeCall(companyPhone),
                                                              child: Container(
                                                                padding: const EdgeInsets.all(7),
                                                                decoration: BoxDecoration(
                                                                  color: const Color(0xFFF1F5F9),
                                                                  shape: BoxShape.circle,
                                                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                                                ),
                                                                child: const Icon(
                                                                  Icons.phone_rounded,
                                                                  size: 17,
                                                                  color: Color(0xFF0284C7),
                                                                ),
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Row(
                                                        children: [
                                                          Icon(
                                                            Icons.location_on_rounded,
                                                            size: 14,
                                                            color: Colors.black.withValues(alpha: 0.45),
                                                          ),
                                                          const SizedBox(width: 4),
                                                          Expanded(
                                                            child: Text(
                                                              companyAddr,
                                                              style: TextStyle(
                                                                fontSize: 12.5,
                                                                color: Colors.black.withValues(alpha: 0.6),
                                                                fontWeight: FontWeight.w500,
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
                                              ],
                                            ),
                                            const SizedBox(height: 14),
                                            // Action Bar (Distance, Directions, Take Order)
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              crossAxisAlignment: CrossAxisAlignment.center,
                                              children: [
                                                // Left: Distance & Directions
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  crossAxisAlignment: CrossAxisAlignment.center,
                                                  children: [
                                                    if (distanceStr.isNotEmpty)
                                                      Container(
                                                        height: 32,
                                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                                        alignment: Alignment.center,
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFF8FAFC),
                                                          borderRadius: BorderRadius.circular(8),
                                                          border: Border.all(color: const Color(0xFFE2E8F0)),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            const Icon(Icons.near_me_rounded, size: 13, color: Color(0xFF64748B)),
                                                            const SizedBox(width: 4),
                                                            Text(
                                                              distanceStr,
                                                              style: const TextStyle(
                                                                fontSize: 12,
                                                                fontWeight: FontWeight.w700,
                                                                color: Color(0xFF475569),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    if (companyLoc.trim().isNotEmpty) ...[
                                                      const SizedBox(width: 6),
                                                      GestureDetector(
                                                        onTap: () => _openGoogleMapsNavigation(companyLoc),
                                                        child: Container(
                                                          height: 32,
                                                          width: 32,
                                                          alignment: Alignment.center,
                                                          decoration: BoxDecoration(
                                                            color: const Color(0xFFEFF6FF),
                                                            borderRadius: BorderRadius.circular(8),
                                                            border: Border.all(color: const Color(0xFFBFDBFE)),
                                                            boxShadow: [],
                                                          ),
                                                          child: const Tooltip(
                                                            message: 'Directions',
                                                            child: Icon(
                                                              Icons.directions_rounded,
                                                              size: 17,
                                                              color: Color(0xFF0284C7),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(width: 8),
                                                // Right: Take Order Button
                                                Container(
                                                  decoration: BoxDecoration(
                                                    gradient: const LinearGradient(
                                                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                                                    ),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: ElevatedButton.icon(
                                                    onPressed: () async {
                                                      await Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (context) => TakeOrderScreen(
                                                            companyId: companyId,
                                                            companyName: companyName,
                                                            supplierId: compSupplierId,
                                                            supplierName: supplierName,
                                                            managerId: widget.managerId,
                                                            executiveId: widget.executiveId,
                                                          ),
                                                        ),
                                                      );
                                                      _loadDashboardData();
                                                    },
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.transparent,
                                                      shadowColor: Colors.transparent,
                                                      foregroundColor: Colors.white,
                                                      elevation: 0,
                                                      minimumSize: Size.zero,
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                                    ),
                                                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 15),
                                                    label: const Text(
                                                      'Take Order',
                                                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),

                    // Tab 2: My Orders (Grouped by Company & Dedicated Orders Section)
                    Column(
                      children: [
                        if (_selectedCompanyIdForOrders == null) ...[
                          // Search field for Orders / Companies
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: TextField(
                                textAlignVertical: TextAlignVertical.center,
                                onChanged: (val) => setState(() => _orderSearchQuery = val),
                                decoration: const InputDecoration(
                                  hintText: 'Search companies...',
                                  hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
                                  prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: _filteredCompanyOrderGroups.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.inventory_2_outlined, size: 56, color: Colors.grey.shade400),
                                        const SizedBox(height: 12),
                                        Text(
                                          _myOrders.isEmpty
                                              ? 'You have not submitted any orders yet.'
                                              : 'No companies match your search.',
                                          style: const TextStyle(fontSize: 14, color: Colors.black54, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  )
                                : ListView.builder(
                                    physics: const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                                    itemCount: _filteredCompanyOrderGroups.length,
                                    itemBuilder: (context, index) {
                                      final group = _filteredCompanyOrderGroups[index];
                                      final compName = group['company_name'] as String;
                                      final key = group['key'] as int;
                                      final orders = group['orders'] as List<dynamic>;
                                      final latestOrder = orders.isNotEmpty ? orders.first : null;
                                      final latestDate = latestOrder != null ? _formatOrderDate(latestOrder['created_at']) : '';

                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 14),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.05),
                                              blurRadius: 14,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Material(
                                          color: Colors.transparent,
                                          borderRadius: BorderRadius.circular(20),
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(20),
                                            onTap: () => _openCompanyOrders(key, compName),
                                            child: Padding(
                                              padding: const EdgeInsets.all(16),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 50,
                                                    height: 50,
                                                    decoration: const BoxDecoration(
                                                      color: Color(0xFFE0F2FE),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    alignment: Alignment.center,
                                                    child: Text(
                                                      compName.isNotEmpty ? compName[0].toUpperCase() : 'S',
                                                      style: const TextStyle(
                                                        color: Color(0xFF0284C7),
                                                        fontWeight: FontWeight.w900,
                                                        fontSize: 20,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 14),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Text(
                                                          compName,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 16,
                                                            color: Color(0xFF1E293B),
                                                          ),
                                                        ),
                                                        const SizedBox(height: 4),
                                                        Row(
                                                          children: [
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                              decoration: BoxDecoration(
                                                                color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                                                                borderRadius: BorderRadius.circular(6),
                                                              ),
                                                              child: Text(
                                                                '${orders.length} ${orders.length == 1 ? "Order" : "Orders"}',
                                                                style: const TextStyle(
                                                                  fontSize: 11.5,
                                                                  fontWeight: FontWeight.w800,
                                                                  color: Color(0xFF0284C7),
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        if (latestDate.isNotEmpty) ...[
                                                          const SizedBox(height: 3),
                                                          Text(
                                                            'Latest: $latestDate',
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: const TextStyle(
                                                              fontSize: 11,
                                                              color: Color(0xFF94A3B8),
                                                              fontWeight: FontWeight.w500,
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.all(8),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFF8FAFC),
                                                      borderRadius: BorderRadius.circular(10),
                                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                                    ),
                                                    child: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF0284C7)),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ] else ...[
                          // Dedicated Section for Company Orders
                          _buildDedicatedCompanyOrdersView(_selectedCompanyIdForOrders!),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildDedicatedCompanyOrdersView(int compKey) {
    final companyOrders = _getOrdersForCompany(compKey);
    final compName = _selectedCompanyNameForOrders ?? 'Company Orders';

    final filteredOrders = companyOrders.where((o) {
      final bool isStore = o['is_company_order'] == true ||
          o['order_source'] == 'company' ||
          (o['source_label'] != null &&
              o['source_label'].toString().toLowerCase().contains('company'));
      if (_companyOrdersFilter == 'Store') return isStore;
      if (_companyOrdersFilter == 'Field') return !isStore;
      return true;
    }).toList();

    return Expanded(
      child: Column(
        children: [
          // Header Card with Back Button & Company Title
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _closeCompanyOrders,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.arrow_back_rounded, size: 18, color: Color(0xFF1E293B)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          compName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${companyOrders.length} ${companyOrders.length == 1 ? "order" : "orders"} submitted',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Filter Selector (All / Order from Store / Taken by Executive)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _buildCompanyOrderFilterChip(
                    label: 'All',
                    isSelected: _companyOrdersFilter == 'All',
                    onTap: () => setState(() => _companyOrdersFilter = 'All'),
                  ),
                  const SizedBox(width: 8),
                  _buildCompanyOrderFilterChip(
                    label: 'Order from Store',
                    isSelected: _companyOrdersFilter == 'Store',
                    onTap: () => setState(() => _companyOrdersFilter = 'Store'),
                  ),
                  const SizedBox(width: 8),
                  _buildCompanyOrderFilterChip(
                    label: 'Taken by me',
                    isSelected: _companyOrdersFilter == 'Field',
                    onTap: () => setState(() => _companyOrdersFilter = 'Field'),
                  ),
                ],
              ),
            ),
          ),

          // Orders List
          Expanded(
            child: filteredOrders.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        Text(
                          _companyOrdersFilter == 'Store'
                              ? 'No orders from store for this company.'
                              : (_companyOrdersFilter == 'Field'
                                  ? 'No orders taken by you for this company.'
                                  : 'No orders found for this company.'),
                          style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: filteredOrders.length,
                    itemBuilder: (context, index) {
                      final order = filteredOrders[index];
                      final parsedId = _parseInt(order['order_id'] ?? order['id'] ?? order['orderid']);
                      final int orderId = parsedId != 0 ? parsedId : (index + 1);
                      final items = order['items'] as List<dynamic>? ?? [];
                      final bool isVerified = order['is_location_verified'] == true;
                      final bool isCompanyOrder = order['is_company_order'] == true ||
                          order['order_source'] == 'company' ||
                          (order['source_label'] != null &&
                              order['source_label'].toString().toLowerCase().contains('company'));
                      final String orderStatus = (order['status'] ?? '').toString();
                      final formattedDate = _formatOrderDate(order['created_at']);

                      return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Order Header: Order ID & Date on top
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.circular(19),
                                    topRight: Radius.circular(19),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFF0EA5E9).withValues(alpha: 0.25)),
                                      ),
                                      child: Text(
                                        'Order #$orderId',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF0284C7),
                                          fontSize: 13,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Row(
                                        children: [
                                          const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF64748B)),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              formattedDate.isNotEmpty ? formattedDate : 'Just now',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF64748B),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Sub-header with order source badge & hint
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isCompanyOrder) ...[
                                          const Text(
                                            'Order from Store',
                                            style: TextStyle(
                                              color: Color(0xFF0284C7),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          if (orderStatus.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: orderStatus == 'Approved'
                                                    ? const Color(0xFFDCFCE7)
                                                    : (orderStatus == 'Declined'
                                                        ? const Color(0xFFFEE2E2)
                                                        : const Color(0xFFFEF3C7)),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                orderStatus,
                                                style: TextStyle(
                                                  color: orderStatus == 'Approved'
                                                      ? const Color(0xFF15803D)
                                                      : (orderStatus == 'Declined'
                                                          ? const Color(0xFFB91C1C)
                                                          : const Color(0xFFB45309)),
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ] else ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                            decoration: BoxDecoration(
                                              color: isVerified ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              isVerified ? 'On Site' : 'Off Site',
                                              style: TextStyle(
                                                color: isVerified ? const Color(0xFF059669) : const Color(0xFF64748B),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const Text(
                                      'Hold order to delete',
                                      style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(height: 10, color: Color(0xFFF1F5F9)),
                              // Products list
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'PRODUCTS (${items.length})',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF64748B),
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ...items.map<Widget>((item) {
                                      final qty = item['quantity'] ?? 1;
                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 6),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFE2E8F0)),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item['product_name'] ?? 'Product',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13.5,
                                                  color: Color(0xFF1E293B),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                              decoration: BoxDecoration(
                                                gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)]),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                'Qty: $qty',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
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
    );
  }

  Widget _buildCompanyOrderFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0284C7) : Colors.white,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
            width: 1.2,
          ),
          boxShadow: isSelected
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

}
