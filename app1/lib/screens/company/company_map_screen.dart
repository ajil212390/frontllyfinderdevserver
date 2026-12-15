import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../widgets/custom_snackbar.dart';
import '../home_screen.dart';
import 'company_glass_theme.dart';

class CompanyMapScreen extends StatefulWidget {
  final List<Map<String, dynamic>> companies;
  final List<Map<String, dynamic>> categories;
  final Position? currentPosition;
  final String userName;
  final String userEmail;

  const CompanyMapScreen({
    super.key,
    required this.companies,
    required this.categories,
    this.currentPosition,
    required this.userName,
    required this.userEmail,
  });

  @override
  State<CompanyMapScreen> createState() => _CompanyMapScreenState();
}

class _CompanyMapScreenState extends State<CompanyMapScreen> with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final TextEditingController _placeSearchController = TextEditingController();
  final FocusNode _placeFocusNode = FocusNode();

  // Selected place from search
  LatLng? _searchedPlaceLocation;
  String? _searchedPlaceName;
  bool _isSearchingPlace = false;
  List<Map<String, dynamic>> _placeSuggestions = [];
  Timer? _debounceTimer;

  // Selected store on map
  Map<String, dynamic>? _selectedCompany;

  // User's current GPS location
  LatLng? _userLocation;
  bool _isLocatingUser = false;

  // Companies that have valid GPS coordinates
  List<Map<String, dynamic>> _validCompanies = [];

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(
      begin: 1.0,
      end: 1.15,
    ).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));

    if (widget.currentPosition != null) {
      _userLocation = LatLng(
        widget.currentPosition!.latitude,
        widget.currentPosition!.longitude,
      );
    }
    _parseCompanies();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _debounceTimer?.cancel();
    _placeSearchController.dispose();
    _placeFocusNode.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _parseCompanies() {
    final List<Map<String, dynamic>> valid = [];
    for (final comp in widget.companies) {
      final loc = _parseLocation(comp['companylocation'] ?? comp['location']);
      if (loc != null) {
        final compCopy = Map<String, dynamic>.from(comp);
        compCopy['_latLng'] = loc;
        valid.add(compCopy);
      }
    }
    setState(() {
      _validCompanies = valid;
      if (_validCompanies.isNotEmpty && _selectedCompany == null) {
        _selectedCompany = _validCompanies.first;
      }
    });
  }

  static LatLng? _parseLocation(dynamic loc) {
    if (loc == null) return null;
    final str = loc.toString().trim();
    if (str.isEmpty) return null;
    final parts = str.split(',');
    if (parts.length == 2) {
      final lat = double.tryParse(parts[0].trim());
      final lng = double.tryParse(parts[1].trim());
      if (lat != null && lng != null && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180) {
        return LatLng(lat, lng);
      }
    }
    return null;
  }

  // Smooth animated move
  void _animatedMapMove(LatLng destLocation, double destZoom) {
    final camera = _mapController.camera;
    final latTween = Tween<double>(begin: camera.center.latitude, end: destLocation.latitude);
    final lngTween = Tween<double>(begin: camera.center.longitude, end: destLocation.longitude);
    final zoomTween = Tween<double>(begin: camera.zoom, end: destZoom);

    final controller = AnimationController(
      duration: const Duration(milliseconds: 650),
      vsync: this,
    );
    final Animation<double> animation = CurvedAnimation(
      parent: controller,
      curve: Curves.fastOutSlowIn,
    );

    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });

    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  double? _getDistanceTo(LatLng? target) {
    if (target == null) return null;
    final refPoint = _searchedPlaceLocation ?? _userLocation;
    if (refPoint == null) return null;

    final distanceInMeters = Geolocator.distanceBetween(
      refPoint.latitude,
      refPoint.longitude,
      target.latitude,
      target.longitude,
    );
    return distanceInMeters / 1000.0;
  }

  List<Map<String, dynamic>> get _sortedCompanies {
    final refPoint = _searchedPlaceLocation ?? _userLocation;
    if (refPoint == null || _validCompanies.isEmpty) {
      return List.from(_validCompanies);
    }

    final List<Map<String, dynamic>> unvisited = List.from(_validCompanies);
    final List<Map<String, dynamic>> path = [];

    LatLng currentPoint = refPoint;

    while (unvisited.isNotEmpty) {
      unvisited.sort((a, b) {
        final LatLng? locA = a['_latLng'];
        final LatLng? locB = b['_latLng'];
        if (locA == null) return 1;
        if (locB == null) return -1;
        final distA = Geolocator.distanceBetween(currentPoint.latitude, currentPoint.longitude, locA.latitude, locA.longitude);
        final distB = Geolocator.distanceBetween(currentPoint.latitude, currentPoint.longitude, locB.latitude, locB.longitude);
        return distA.compareTo(distB);
      });

      final nearest = unvisited.removeAt(0);
      path.add(nearest);
      if (nearest['_latLng'] != null) {
        currentPoint = nearest['_latLng'] as LatLng;
      }
    }

    return path;
  }

  // Search Places using Nominatim API & Local addresses
  Future<void> _onSearchQueryChanged(String query) async {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _placeSuggestions = [];
        _isSearchingPlace = false;
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 400), () async {
      setState(() {
        _isSearchingPlace = true;
      });

      List<Map<String, dynamic>> results = [];

      // 1. Search locally within company addresses/names first (instant!)
      final qLower = trimmed.toLowerCase();
      for (final comp in _validCompanies) {
        final cName = (comp['companyname'] ?? comp['name'] ?? '').toString();
        final cAddr = (comp['companyaddress'] ?? comp['address'] ?? '').toString();
        if (cName.toLowerCase().contains(qLower) || cAddr.toLowerCase().contains(qLower)) {
          final LatLng loc = comp['_latLng'];
          results.add({
            'display_name': '$cName, $cAddr',
            'lat': loc.latitude,
            'lon': loc.longitude,
            'is_store': true,
            'company': comp,
          });
        }
      }

      // 2. Search OpenStreetMap Nominatim for global/local places
      try {
        final url = Uri.parse(
          'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(trimmed)}&format=json&addressdetails=1&limit=5',
        );
        final response = await http.get(
          url,
          headers: {'User-Agent': 'FlutterCompanyFinderApp/1.0'},
        ).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final List data = json.decode(response.body);
          for (final item in data) {
            final lat = double.tryParse(item['lat']?.toString() ?? '');
            final lon = double.tryParse(item['lon']?.toString() ?? '');
            if (lat != null && lon != null) {
              results.add({
                'display_name': item['display_name'] ?? trimmed,
                'lat': lat,
                'lon': lon,
                'is_store': false,
              });
            }
          }
        }
      } catch (_) {
        // Fallback to local results if network/geocoding fails
      }

      if (mounted) {
        setState(() {
          _placeSuggestions = results;
          _isSearchingPlace = false;
        });
      }
    });
  }

  void _selectPlaceSuggestion(Map<String, dynamic> item) {
    final lat = item['lat'] as double;
    final lon = item['lon'] as double;
    final targetLatLng = LatLng(lat, lon);
    final placeName = item['display_name'].toString().split(',').first.trim();

    setState(() {
      _searchedPlaceLocation = targetLatLng;
      _searchedPlaceName = placeName;
      _placeSearchController.text = placeName;
      _placeSuggestions = [];
      _placeFocusNode.unfocus();

      if (item['is_store'] == true && item['company'] != null) {
        _selectedCompany = item['company'];
      } else {
        // Automatically select the nearest company to this searched place
        final sorted = _sortedCompanies;
        if (sorted.isNotEmpty) {
          _selectedCompany = sorted.first;
        }
      }
    });

    _animatedMapMove(targetLatLng, 14.0);

    if (mounted) {
      CustomSnackBar.show(
        context: context,
        message: 'Showing stores near "$placeName"',
        isError: false,
      );
    }
  }

  Future<void> _locateUser() async {
    setState(() => _isLocatingUser = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Please enable GPS on your device.',
            isError: true,
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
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

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

      final userLatLng = LatLng(pos.latitude, pos.longitude);
      if (mounted) {
        setState(() {
          _userLocation = userLatLng;
          // Clear searched place to focus on user's current GPS location
          _searchedPlaceLocation = null;
          _searchedPlaceName = null;
          _placeSearchController.clear();
          final sorted = _sortedCompanies;
          if (sorted.isNotEmpty) {
            _selectedCompany = sorted.first;
          }
        });
        _animatedMapMove(userLatLng, 14.0);
        CustomSnackBar.show(
          context: context,
          message: 'Centered to your current location',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not fetch your GPS coordinates.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isLocatingUser = false);
    }
  }

  void _fitAllStores() {
    if (_validCompanies.isEmpty) return;

    final points = _validCompanies.map((c) => c['_latLng'] as LatLng).toList();
    if (_userLocation != null) points.add(_userLocation!);
    if (_searchedPlaceLocation != null) points.add(_searchedPlaceLocation!);

    if (points.length == 1) {
      _animatedMapMove(points.first, 14.0);
      return;
    }

    try {
      final bounds = LatLngBounds.fromPoints(points);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(40, 160, 40, 220),
        ),
      );
    } catch (_) {
      _animatedMapMove(points.first, 12.0);
    }
  }

  List<String> _extractCompanyPhotos(Map<String, dynamic> company) {
    final seen = <String>{};
    final urls = <String>[];
    final primary =
        (company['companylogourl'] ?? company['company_logo_url'] ?? '')
            .toString()
            .trim();
    if (primary.isNotEmpty && seen.add(primary)) {
      urls.add(primary);
    }
    final photoList = company['companyphotourls'];
    if (photoList is List) {
      for (final p in photoList) {
        final s = p?.toString().trim() ?? '';
        if (s.isNotEmpty && seen.add(s)) urls.add(s);
      }
    }
    final imgObjs = company['companyimages'];
    if (imgObjs is List) {
      for (final item in imgObjs) {
        if (item is Map) {
          final s = (item['url'] ?? '').toString().trim();
          if (s.isNotEmpty && seen.add(s)) urls.add(s);
        }
      }
    }
    return urls;
  }

  void _openStoreDetails(Map<String, dynamic> company) {
    final companyName = (company['companyname'] ?? company['company_name'] ?? company['name'] ?? 'Store').toString();
    final companyPhone = (company['companyphonenumber'] ?? company['company_phone'] ?? company['phone'])?.toString() ?? '';
    final companyAddress = (company['companyaddress'] ?? company['address'] ?? 'No address').toString();
    final rawCid = company['companyid'] ?? company['company_id'] ?? company['id'];
    final cid = rawCid is int ? rawCid : int.tryParse(rawCid?.toString() ?? '');
    final photos = _extractCompanyPhotos(company);
    final logoUrl = photos.isNotEmpty ? photos.first : null;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HomeScreen(
          userName: widget.userName,
          userEmail: widget.userEmail,
          companyId: cid,
          companyName: companyName,
          companyPhone: companyPhone,
          companyAddress: companyAddress,
          companyLogoUrl: logoUrl,
        ),
      ),
    );
  }

  Future<void> _openGoogleMapsNavigation(String? locationString) async {
    if (locationString == null || locationString.trim().isEmpty) {
      CustomSnackBar.show(
        context: context,
        message: 'Location coordinates not set for this store.',
        isError: true,
      );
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
          await launchUrl(mapsUrl);
        }
      }
    } catch (_) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not open navigation app.',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Determine initial center
    LatLng initialCenter = const LatLng(10.5132, 76.1970); // default Thrissur/Kerala
    if (_userLocation != null) {
      initialCenter = _userLocation!;
    } else if (_validCompanies.isNotEmpty) {
      initialCenter = _validCompanies.first['_latLng'] as LatLng;
    }

    final selectedPhotos =
        _selectedCompany != null ? _extractCompanyPhotos(_selectedCompany!) : <String>[];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFEDF2FA),
        body: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── LIQUID GLASS VECTOR MAP VIEW ──
              Positioned.fill(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: initialCenter,
                    initialZoom: 12.5,
                    minZoom: 3.0,
                    maxZoom: 18.0,
                    backgroundColor: const Color(0xFFEDF2FA),
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all,
                    ),
                    onTap: (tapPosition, point) {
                      _placeFocusNode.unfocus();
                      if (_placeSuggestions.isNotEmpty) {
                        setState(() => _placeSuggestions = []);
                      }
                    },
                  ),
                  children: [
                    // Real map tiles with all street/place names & pastel Liquid Glass tone
                    ColorFiltered(
                      colorFilter: const ColorFilter.matrix(<double>[
                        0.78, 0.20, 0.02, 0, 0,
                        0.06, 0.92, 0.02, 0, 0,
                        0.06, 0.20, 0.74, 0, 0,
                        0, 0, 0, 1, 0,
                      ]),
                      child: TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.app1',
                      ),
                    ),

                    // Markers Layer
                    MarkerLayer(
                      markers: [
                        ..._validCompanies.map((company) {
                          final LatLng pos = company['_latLng'];
                          final isSelected = _selectedCompany != null &&
                              (_selectedCompany!['companyid'] ??
                                      _selectedCompany!['id']) ==
                                  (company['companyid'] ?? company['id']);
                          final storeName = (company['companyname'] ??
                                  company['company_name'] ??
                                  company['name'] ??
                                  'Store')
                              .toString()
                              .trim();
                          final photos = _extractCompanyPhotos(company);
                          final thumbUrl =
                              photos.isNotEmpty ? photos.first : null;

                          return Marker(
                            point: pos,
                            width: 162,
                            height: 68,
                            alignment: Alignment.topCenter,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedCompany = company;
                                });
                                _animatedMapMove(pos, 15.0);
                              },
                              child: _buildBlueCompanyMarker(
                                storeName,
                                isSelected,
                                thumbUrl: thumbUrl,
                              ),
                            ),
                          );
                        }),

                        if (_searchedPlaceLocation != null)
                          Marker(
                            point: _searchedPlaceLocation!,
                            width: 130,
                            height: 65,
                            alignment: Alignment.topCenter,
                            child: _buildSearchedPlaceMarker(
                              _searchedPlaceName ?? 'Searched Place',
                            ),
                          ),

                        if (_userLocation != null)
                          Marker(
                            point: _userLocation!,
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            child: _buildUserLocationMarker(),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── TOP BAR & SEARCH OVERLAY ──
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTopSearchBar(),
                      if (_placeSuggestions.isNotEmpty)
                        _buildPlaceSuggestionsList(),
                    ],
                  ),
                ),
              ),

              // ── FLOATING CONTROLS (Right side) ──
              Positioned(
                right: 16,
                bottom: _selectedCompany != null
                    ? (selectedPhotos.isNotEmpty ? 286 : 210)
                    : 30,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildMapActionButton(
                      icon: Icons.fullscreen_rounded,
                      tooltip: 'View all stores',
                      onTap: _fitAllStores,
                    ),
                    const SizedBox(height: 10),
                    _buildMapActionButton(
                      icon: _isLocatingUser
                          ? Icons.hourglass_top_rounded
                          : Icons.my_location_rounded,
                      tooltip: 'My location',
                      color: CompanyGlassTokens.blue,
                      onTap: _locateUser,
                    ),
                    const SizedBox(height: 10),
                    _buildMapActionButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Zoom in',
                      onTap: () {
                        final zoom = _mapController.camera.zoom;
                        _mapController.move(
                          _mapController.camera.center,
                          (zoom + 1).clamp(3.0, 18.0),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildMapActionButton(
                      icon: Icons.remove_rounded,
                      tooltip: 'Zoom out',
                      onTap: () {
                        final zoom = _mapController.camera.zoom;
                        _mapController.move(
                          _mapController.camera.center,
                          (zoom - 1).clamp(3.0, 18.0),
                        );
                      },
                    ),
                  ],
                ),
              ),

              // ── BOTTOM STORE CARD ──
              if (_selectedCompany != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 16,
                  child: SafeArea(
                    top: false,
                    child: _buildBottomStoreCard(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Blue Company Marker Pin + Place/Store Label ──
  Widget _buildBlueCompanyMarker(
    String storeName,
    bool isSelected, {
    String? thumbUrl,
  }) {
    final hasThumb = thumbUrl != null && thumbUrl.isNotEmpty;
    final pin = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 154),
          padding: EdgeInsets.fromLTRB(hasThumb ? 4 : 9, 4, 9, 4),
          decoration: BoxDecoration(
            color: isSelected
                ? CompanyGlassTokens.blue
                : Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? Colors.white : const Color(0xFFD5E1F3),
              width: 1.2,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x22141E3C),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasThumb) ...[
                ClipOval(
                  child: Image.network(
                    thumbUrl,
                    width: 20,
                    height: 20,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  storeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 11,
                    weight: FontWeight.w700,
                    color: isSelected ? Colors.white : CompanyGlassTokens.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 1),
        Icon(
          Icons.location_on_rounded,
          color: CompanyGlassTokens.blue,
          size: isSelected ? 36 : 30,
          shadows: const [
            Shadow(
              color: Color(0x30141E3C),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
      ],
    );

    if (isSelected) {
      return ScaleTransition(
        scale: _pulseAnimation,
        child: pin,
      );
    }

    return pin;
  }

  // ── Searched Place Marker ──
  Widget _buildSearchedPlaceMarker(String name) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: CompanyGlassTokens.red,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white, width: 1.4),
            boxShadow: const [
              BoxShadow(
                color: CompanyGlassTokens.shadowColor,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.place_rounded, color: Colors.white, size: 12),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 11,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: CompanyGlassTokens.red,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(
                color: CompanyGlassTokens.shadowColor,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: const Icon(
            Icons.pin_drop_rounded,
            color: Colors.white,
            size: 14,
          ),
        ),
      ],
    );
  }

  // ── User's GPS Location Marker ──
  Widget _buildUserLocationMarker() {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: CompanyGlassTokens.blue,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: CompanyGlassTokens.shadowColor,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
    );
  }

  // ── Top Search Bar ──
  Widget _buildTopSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          const GlassBackButton(),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.white, width: 1.2),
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
                  Expanded(
                    child: TextField(
                      controller: _placeSearchController,
                      focusNode: _placeFocusNode,
                      onChanged: _onSearchQueryChanged,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (val) {
                        if (_placeSuggestions.isNotEmpty) {
                          _selectPlaceSuggestion(_placeSuggestions.first);
                        }
                      },
                      style: CompanyGlassTokens.textStyle(
                        color: CompanyGlassTokens.ink,
                        size: 14.5,
                        weight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search place, city, or area',
                        hintStyle: CompanyGlassTokens.textStyle(
                          color: const Color(0xFF8C94A6),
                          size: 14,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_isSearchingPlace)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: CompanyGlassTokens.blue,
                        ),
                      ),
                    )
                  else if (_placeSearchController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(
                        Icons.clear_rounded,
                        color: CompanyGlassTokens.muted,
                        size: 19,
                      ),
                      onPressed: () {
                        setState(() {
                          _placeSearchController.clear();
                          _searchedPlaceLocation = null;
                          _searchedPlaceName = null;
                          _placeSuggestions = [];
                        });
                      },
                    ),
                  GestureDetector(
                    onTap: () {
                      if (_placeSuggestions.isNotEmpty) {
                        _selectPlaceSuggestion(_placeSuggestions.first);
                      } else if (_placeSearchController.text.trim().isNotEmpty) {
                        _onSearchQueryChanged(_placeSearchController.text.trim());
                      }
                    },
                    child: Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: const BoxDecoration(
                        color: CompanyGlassTokens.blue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.search_rounded,
                        color: Colors.white,
                        size: 18,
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

  // ── Place Suggestions Overlay ──
  Widget _buildPlaceSuggestionsList() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: CompanyGlassTokens.deepShadowColor,
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: _placeSuggestions.length,
          separatorBuilder: (context, index) => const Divider(
            height: 1,
            color: CompanyGlassTokens.divider,
          ),
          itemBuilder: (context, index) {
            final item = _placeSuggestions[index];
            final isStore = item['is_store'] == true;
            final title = item['display_name'].toString();
            final storeMap = item['company'] as Map<String, dynamic>?;
            final storePhotos = storeMap != null
                ? _extractCompanyPhotos(storeMap)
                : const <String>[];

            return ListTile(
              dense: true,
              leading: storePhotos.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        storePhotos.first,
                        width: 34,
                        height: 34,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: CompanyGlassTokens.softBlue,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: CompanyGlassTokens.blue,
                            size: 17,
                          ),
                        ),
                      ),
                    )
                  : Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isStore
                            ? CompanyGlassTokens.softBlue
                            : CompanyGlassTokens.redSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isStore
                            ? Icons.storefront_rounded
                            : Icons.location_on_rounded,
                        color: isStore
                            ? CompanyGlassTokens.blue
                            : CompanyGlassTokens.red,
                        size: 17,
                      ),
                    ),
              title: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CompanyGlassTokens.textStyle(
                  size: 13,
                  weight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                isStore ? 'Store location' : 'Place / Area',
                style: CompanyGlassTokens.textStyle(
                  size: 11.5,
                  color: isStore
                      ? CompanyGlassTokens.blue
                      : CompanyGlassTokens.muted,
                  weight: FontWeight.w600,
                ),
              ),
              onTap: () => _selectPlaceSuggestion(item),
            );
          },
        ),
      ),
    );
  }

  // ── Floating Map Action Button (+, -, GPS, Fit) ──
  Widget _buildMapActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? color,
  }) {
    return Tooltip(
      message: tooltip,
      child: GlassCard(
        borderRadius: 16,
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            icon,
            color: color ?? CompanyGlassTokens.ink,
            size: 21,
          ),
        ),
      ),
    );
  }

  // ── Bottom Store Card / Carousel ──
  Widget _buildBottomStoreCard() {
    final company = _selectedCompany!;
    final name =
        (company['companyname'] ?? company['name'] ?? 'Store').toString();
    final address =
        (company['companyaddress'] ?? company['address'] ?? 'No address listed')
            .toString();
    final LatLng? loc = company['_latLng'];
    final dist = _getDistanceTo(loc);

    String distanceLabel = '';
    if (dist != null) {
      final placeShort = _searchedPlaceName != null
          ? (_searchedPlaceName!.split(',').first.trim())
          : null;
      final prefix =
          (placeShort != null && placeShort.isNotEmpty) ? '$placeShort · ' : '';
      if (dist >= 1000) {
        distanceLabel = '$prefix${(dist / 1000).toStringAsFixed(1)}k km away';
      } else if (dist >= 100) {
        distanceLabel = '$prefix${dist.toStringAsFixed(0)} km away';
      } else {
        distanceLabel = '$prefix${dist.toStringAsFixed(1)} km away';
      }
    }

    final sorted = _sortedCompanies;
    final currentIndex = sorted.indexWhere((c) =>
        (c['companyid'] ?? c['id']) == (company['companyid'] ?? company['id']));

    final hasCoords = company['companylocation'] != null &&
        company['companylocation'].toString().trim().isNotEmpty;
    final photos = _extractCompanyPhotos(company);
    final cid = company['companyid'] ?? company['company_id'] ?? company['id'] ?? name;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GlassCard(
        borderRadius: 26,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (photos.isNotEmpty)
                _MapStorePhotoBanner(
                  key: ValueKey('map-banner-$cid-${photos.length}'),
                  photos: photos,
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  photos.isNotEmpty ? 4 : 16,
                  18,
                  16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (sorted.length > 1)
                          GestureDetector(
                            onTap: () {
                              final prev = sorted[currentIndex > 0
                                  ? currentIndex - 1
                                  : sorted.length - 1];
                              setState(() => _selectedCompany = prev);
                              _animatedMapMove(prev['_latLng'], 15.0);
                            },
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: CompanyGlassTokens.softBlue,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.chevron_left_rounded,
                                color: CompanyGlassTokens.blue,
                                size: 22,
                              ),
                            ),
                          ),
                        if (sorted.length > 1) const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            textAlign: sorted.length > 1
                                ? TextAlign.center
                                : TextAlign.start,
                            overflow: TextOverflow.ellipsis,
                            style: CompanyGlassTokens.textStyle(
                              size: 18,
                              weight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        if (sorted.length > 1) const SizedBox(width: 8),
                        if (sorted.length > 1)
                          GestureDetector(
                            onTap: () {
                              final next = sorted[currentIndex < sorted.length - 1
                                  ? currentIndex + 1
                                  : 0];
                              setState(() => _selectedCompany = next);
                              _animatedMapMove(next['_latLng'], 15.0);
                            },
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: CompanyGlassTokens.softBlue,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.chevron_right_rounded,
                                color: CompanyGlassTokens.blue,
                                size: 22,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 15,
                          color: CompanyGlassTokens.muted,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CompanyGlassTokens.textStyle(
                              size: 13,
                              color: CompanyGlassTokens.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (distanceLabel.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.softBlue,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.near_me_rounded,
                              size: 14,
                              color: CompanyGlassTokens.blue,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                distanceLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CompanyGlassTokens.textStyle(
                                  size: 12.5,
                                  weight: FontWeight.w700,
                                  color: CompanyGlassTokens.blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (hasCoords) ...[
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _openGoogleMapsNavigation(
                                company['companylocation'],
                              ),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: CompanyGlassTokens.softBlue,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.directions_rounded,
                                      size: 17,
                                      color: CompanyGlassTokens.blue,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Directions',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 13.5,
                                        weight: FontWeight.w700,
                                        color: CompanyGlassTokens.blue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: hasCoords ? 1 : 2,
                          child: GestureDetector(
                            onTap: () => _openStoreDetails(company),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: CompanyGlassTokens.blue,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'View Store',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13.5,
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
}

class _MapStorePhotoBanner extends StatefulWidget {
  final List<String> photos;

  const _MapStorePhotoBanner({super.key, required this.photos});

  @override
  State<_MapStorePhotoBanner> createState() => _MapStorePhotoBannerState();
}

class _MapStorePhotoBannerState extends State<_MapStorePhotoBanner> {
  final PageController _controller = PageController();
  int _activeIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    return SizedBox(
      height: 108,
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
            child: photos.length == 1
                ? Image.network(
                    photos.first,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: const Color(0xFFE9F1FD),
                    ),
                  )
                : PageView.builder(
                    controller: _controller,
                    itemCount: photos.length,
                    onPageChanged: (idx) => setState(() => _activeIndex = idx),
                    itemBuilder: (_, idx) => Image.network(
                      photos[idx],
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(0xFFE9F1FD),
                      ),
                    ),
                  ),
          ),
          if (photos.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 10,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(photos.length, (i) {
                  final active = i == _activeIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: active ? 16 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: active
                          ? CompanyGlassTokens.blue
                          : CompanyGlassTokens.ink.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}
