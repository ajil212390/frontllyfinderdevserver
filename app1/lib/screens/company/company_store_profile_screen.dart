import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import 'company_glass_theme.dart';

/// Full-screen Store / Company public profile page opened smoothly from the
/// store products header (`HomeScreen`), expanding the store photo above the
/// company name and human-readable details (without exposing raw coordinates).
class CompanyStoreProfileScreen extends StatefulWidget {
  final int companyId;
  final String companyName;
  final String? companyPhone;
  final String? companyAddress;
  final String? companyLogoUrl;
  final VoidCallback? onMessageTap;

  const CompanyStoreProfileScreen({
    super.key,
    required this.companyId,
    required this.companyName,
    this.companyPhone,
    this.companyAddress,
    this.companyLogoUrl,
    this.onMessageTap,
  });

  @override
  State<CompanyStoreProfileScreen> createState() =>
      _CompanyStoreProfileScreenState();
}

class _CompanyStoreProfileScreenState extends State<CompanyStoreProfileScreen> {
  late String _companyName = widget.companyName;
  late String _companyPhone = (widget.companyPhone ?? '').trim();
  late String _companyAddress = (widget.companyAddress ?? '').trim();
  late String _companyLogoUrl = (widget.companyLogoUrl ?? '').trim();
  List<String> _galleryUrls = [];
  int _activePhotoIndex = 0;
  late final PageController _heroPageController = PageController();
  String _categoryName = '';
  String _rawMapCoords = ''; // Used only for launching Directions; never shown.

  @override
  void dispose() {
    _heroPageController.dispose();
    super.dispose();
  }

  List<String> get _allPhotos {
    final seen = <String>{};
    final result = <String>[];
    if (_companyLogoUrl.isNotEmpty && seen.add(_companyLogoUrl)) {
      result.add(_companyLogoUrl);
    }
    for (final url in _galleryUrls) {
      final t = url.trim();
      if (t.isNotEmpty && seen.add(t)) {
        result.add(t);
      }
    }
    return result;
  }

  @override
  void initState() {
    super.initState();
    _loadLatestCompanyDetails();
  }

  Future<void> _loadLatestCompanyDetails() async {
    if (widget.companyId <= 0) return;
    try {
      final results = await Future.wait([
        CompanyService.fetchCompanyById(widget.companyId),
        CompanyService.fetchCompanyCategories(),
      ]);
      final details = results[0] as Map<String, dynamic>?;
      final categories = results[1] as List<Map<String, dynamic>>;
      if (details == null || !mounted) return;

      final fetchedName =
          (details['companyname'] ?? details['company_name'] ?? '')
              .toString()
              .trim();
      final fetchedPhone =
          (details['companyphonenumber'] ?? details['company_phone'] ?? '')
              .toString()
              .trim();
      final fetchedAddress =
          (details['companyaddress'] ?? details['address'] ?? '')
              .toString()
              .trim();
      final fetchedLogo =
          (details['companylogourl'] ?? details['company_logo_url'] ?? '')
              .toString()
              .trim();
      final fetchedCoords =
          (details['companylocation'] ?? '').toString().trim();
      final List<String> fetchedGallery = [];
      if (details['companyphotourls'] is List) {
        for (final item in details['companyphotourls'] as List) {
          final s = item?.toString().trim() ?? '';
          if (s.isNotEmpty) fetchedGallery.add(s);
        }
      } else if (details['companyimages'] is List) {
        for (final item in details['companyimages'] as List) {
          if (item is Map) {
            final s = (item['url'] ?? '').toString().trim();
            if (s.isNotEmpty) fetchedGallery.add(s);
          }
        }
      } else {
        final fallback = await CompanyService.fetchCompanyImages(widget.companyId);
        for (final item in fallback) {
          final s = (item['url'] ?? '').toString().trim();
          if (s.isNotEmpty) fetchedGallery.add(s);
        }
      }
      final catId = details['categoryid'] ?? details['category_id'];

      String resolvedCategory = '';
      if (catId != null) {
        for (final cat in categories) {
          if ((cat['categoryid'] ?? cat['id']) == catId) {
            resolvedCategory =
                (cat['categoryname'] ?? cat['name'] ?? '').toString().trim();
            break;
          }
        }
      }

      if (mounted) {
        setState(() {
          if (fetchedName.isNotEmpty) _companyName = fetchedName;
          if (fetchedPhone.isNotEmpty) _companyPhone = fetchedPhone;
          if (fetchedAddress.isNotEmpty) _companyAddress = fetchedAddress;
          if (fetchedLogo.isNotEmpty) _companyLogoUrl = fetchedLogo;
          _galleryUrls = fetchedGallery;
          if (resolvedCategory.isNotEmpty) _categoryName = resolvedCategory;
          if (fetchedCoords.isNotEmpty) _rawMapCoords = fetchedCoords;
        });
      }
    } catch (_) {
      // Silently preserve initial passed-in details if refresh fails.
    }
  }

  bool get _hasValidDirectionsCoords {
    final parts = _rawMapCoords.split(',');
    if (parts.length != 2) return false;
    return double.tryParse(parts[0].trim()) != null &&
        double.tryParse(parts[1].trim()) != null;
  }

  Future<void> _makeCall() async {
    final cleanPhone = _companyPhone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanPhone.isEmpty) return;
    final uri = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      CustomSnackBar.show(
        context: context,
        message: 'Could not open dialer for $_companyPhone',
        isError: true,
      );
    }
  }

  Future<void> _openDirections() async {
    final parts = _rawMapCoords.split(',');
    if (parts.length != 2) return;
    final lat = parts[0].trim();
    final lng = parts[1].trim();
    try {
      final mapsUrl = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
      );
      if (await canLaunchUrl(mapsUrl)) {
        await launchUrl(mapsUrl, mode: LaunchMode.externalApplication);
      } else {
        final fallbackUrl = Uri.parse('https://maps.google.com/?q=$lat,$lng');
        await launchUrl(fallbackUrl, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not open Maps navigation.',
          isError: true,
        );
      }
    }
  }

  void _openFullPhotoViewer([int? initialIndex]) {
    final photos = _allPhotos;
    if (photos.isEmpty) return;
    final startIdx =
        (initialIndex ?? _activePhotoIndex).clamp(0, photos.length - 1);
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (context, animation, secondaryAnimation) {
          return _StorePhotoViewerPage(
            imageUrls: photos,
            initialIndex: startIdx,
            storeName: _companyName.isNotEmpty ? _companyName : 'Store Photos',
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
      ),
    );
  }

  Widget _heroTitleShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    return Material(
      type: MaterialType.transparency,
      child: toHeroContext.widget,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final photos = _allPhotos;
    final hasPhoto = photos.isNotEmpty;
    final displayTitle =
        _companyName.isNotEmpty ? _companyName : 'Store Profile';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.only(bottom: bottomInset + 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Expanded Store Image / Swipeable Gallery (or clean initial showcase)
                SizedBox(
                  height: hasPhoto ? 310 : topInset + 178,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasPhoto)
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFFFFFFF),
                              Color(0xFFFFFFFF),
                              Color(0xB8FFFFFF),
                              Color(0x00FFFFFF),
                            ],
                            stops: [0.0, 0.74, 0.90, 1.0],
                          ).createShader(bounds),
                          blendMode: BlendMode.dstIn,
                          child: photos.length == 1
                              ? GestureDetector(
                                  onTap: () => _openFullPhotoViewer(0),
                                  child: Hero(
                                    tag:
                                        'company-store-photo-${widget.companyId}',
                                    child: Image.network(
                                      photos.first,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          _buildNoPhotoBackdrop(displayTitle),
                                    ),
                                  ),
                                )
                              : PageView.builder(
                                  controller: _heroPageController,
                                  itemCount: photos.length,
                                  onPageChanged: (idx) => setState(
                                    () => _activePhotoIndex = idx,
                                  ),
                                  itemBuilder: (_, idx) {
                                    final img = Image.network(
                                      photos[idx],
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          _buildNoPhotoBackdrop(displayTitle),
                                    );
                                    return GestureDetector(
                                      onTap: () => _openFullPhotoViewer(idx),
                                      child: idx == 0
                                          ? Hero(
                                              tag:
                                                  'company-store-photo-${widget.companyId}',
                                              child: img,
                                            )
                                          : img,
                                    );
                                  },
                                ),
                        )
                      else
                        _buildNoPhotoBackdrop(displayTitle),

                      if (photos.length > 1)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 24,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(photos.length, (i) {
                              final active = i == _activePhotoIndex;
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                width: active ? 18 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: active
                                      ? CompanyGlassTokens.blue
                                      : CompanyGlassTokens.ink
                                          .withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              );
                            }),
                          ),
                        ),

                      // Floating Back Button
                      Positioned(
                        top: topInset + 10,
                        left: 16,
                        child: const GlassBackButton(),
                      ),

                      // Floating View Photo(s) button (top-right when photo exists)
                      if (hasPhoto)
                        Positioned(
                          top: topInset + 10,
                          right: 16,
                          child: GestureDetector(
                            onTap: () => _openFullPhotoViewer(),
                            child: Container(
                              height: 42,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(21),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xF5FFFFFF),
                                    Color(0xCCFFFFFF),
                                  ],
                                ),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x16141E3C),
                                    blurRadius: 12,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.open_in_full_rounded,
                                    size: 16,
                                    color: CompanyGlassTokens.ink,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    photos.length > 1
                                        ? 'View photos (${photos.length})'
                                        : 'View photo',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 13,
                                      weight: FontWeight.w700,
                                      color: CompanyGlassTokens.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Company Name & Category directly below the enlarged image
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Hero(
                        tag: 'company-store-title-${widget.companyId}',
                        flightShuttleBuilder: _heroTitleShuttle,
                        child: Material(
                          type: MaterialType.transparency,
                          child: Text(
                            displayTitle,
                            style: CompanyGlassTokens.textStyle(
                              size: 28,
                              weight: FontWeight.w800,
                              color: CompanyGlassTokens.ink,
                              height: 1.15,
                              letterSpacing: -0.7,
                            ),
                          ),
                        ),
                      ),
                      if (_categoryName.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: CompanyGlassTokens.softBlue,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _categoryName,
                            style: CompanyGlassTokens.textStyle(
                              size: 12.5,
                              weight: FontWeight.w700,
                              color: CompanyGlassTokens.blue,
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 20),

                      // Smooth staggered reveal for action pills & company details
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) {
                          return Opacity(
                            opacity: value,
                            child: Transform.translate(
                              offset: Offset(0, 18 * (1 - value)),
                              child: child,
                            ),
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Action Buttons Row (Call, Directions, Message)
                            Row(
                              children: [
                                if (_companyPhone.isNotEmpty) ...[
                                  Expanded(
                                    flex: 2,
                                    child: _buildActionPill(
                                      icon: Icons.call_outlined,
                                      label: 'Call',
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        _makeCall();
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (_hasValidDirectionsCoords) ...[
                                  Expanded(
                                    flex: 3,
                                    child: _buildActionPill(
                                      icon: Icons.directions_rounded,
                                      label: 'Directions',
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        _openDirections();
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (widget.onMessageTap != null)
                                  Expanded(
                                    flex: 3,
                                    child: _buildActionPill(
                                      iconWidget: const MessagesChatBubblesIcon(
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                      label: 'Message',
                                      isPrimary: true,
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        Navigator.of(context).pop();
                                        widget.onMessageTap!.call();
                                      },
                                    ),
                                  ),
                              ],
                            ),

                            const SizedBox(height: 24),
                            Text(
                              'COMPANY DETAILS',
                              style: CompanyGlassTokens.textStyle(
                                size: 11.5,
                                weight: FontWeight.w800,
                                color: CompanyGlassTokens.blue,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 10),

                            GlassCard(
                              borderRadius: 26,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: Column(
                                children: [
                                  _buildDetailRow(
                                    icon: Icons.storefront_rounded,
                                    label: 'Company Name',
                                    value: displayTitle,
                                  ),
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: CompanyGlassTokens.divider,
                                  ),
                                  _buildDetailRow(
                                    icon: Icons.location_on_outlined,
                                    label: 'Address',
                                    value: _companyAddress.isNotEmpty
                                        ? _companyAddress
                                        : 'Address not available',
                                  ),
                                  if (_companyPhone.isNotEmpty) ...[
                                    const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: CompanyGlassTokens.divider,
                                    ),
                                    _buildDetailRow(
                                      icon: Icons.phone_outlined,
                                      label: 'Phone Number',
                                      value: _companyPhone,
                                      onTap: _makeCall,
                                    ),
                                  ],
                                  if (_categoryName.isNotEmpty) ...[
                                    const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: CompanyGlassTokens.divider,
                                    ),
                                    _buildDetailRow(
                                      icon: Icons.category_outlined,
                                      label: 'Category',
                                      value: _categoryName,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (photos.length > 1) ...[
                              const SizedBox(height: 22),
                              Text(
                                'PHOTOS (${photos.length})',
                                style: CompanyGlassTokens.textStyle(
                                  size: 11.5,
                                  weight: FontWeight.w800,
                                  color: CompanyGlassTokens.blue,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 92,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: photos.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (_, idx) => GestureDetector(
                                    onTap: () => _openFullPhotoViewer(idx),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Image.network(
                                        photos[idx],
                                        width: 92,
                                        height: 92,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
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
    );
  }

  Widget _buildNoPhotoBackdrop(String title) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE7EFFD),
            Color(0xFFF3F6FC),
            CompanyGlassTokens.canvasBg,
          ],
        ),
      ),
      alignment: Alignment.center,
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 22),
      child: GlassAvatarCircle(
        name: title,
        size: 86,
        fontSize: 30,
      ),
    );
  }

  Widget _buildActionPill({
    IconData? icon,
    Widget? iconWidget,
    required String label,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isPrimary
              ? CompanyGlassTokens.blue
              : Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(20),
          border: isPrimary
              ? null
              : Border.all(color: Colors.white, width: 1.2),
          boxShadow: isPrimary
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x12141E3C),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (iconWidget != null)
                iconWidget
              else if (icon != null)
                Icon(
                  icon,
                  size: 17,
                  color: isPrimary ? Colors.white : CompanyGlassTokens.blue,
                ),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: CompanyGlassTokens.textStyle(
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: isPrimary ? Colors.white : CompanyGlassTokens.blue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: CompanyGlassTokens.softBlue,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: CompanyGlassTokens.blue,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: CompanyGlassTokens.textStyle(
                    size: 12,
                    weight: FontWeight.w600,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: CompanyGlassTokens.textStyle(
                    size: 15,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.ink,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: row,
      );
    }
    return row;
  }
}

/// Full-screen swipeable & zoomable photo viewer opened from the Store Profile
/// header photo or "View photos" button.
class _StorePhotoViewerPage extends StatefulWidget {
  final List<String> imageUrls;
  final int initialIndex;
  final String storeName;

  const _StorePhotoViewerPage({
    required this.imageUrls,
    required this.initialIndex,
    required this.storeName,
  });

  @override
  State<_StorePhotoViewerPage> createState() => _StorePhotoViewerPageState();
}

class _StorePhotoViewerPageState extends State<_StorePhotoViewerPage> {
  late final PageController _pageController =
      PageController(initialPage: widget.initialIndex);
  late int _currentIndex = widget.initialIndex;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final total = widget.imageUrls.length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xF50B111E),
        body: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: total,
              onPageChanged: (idx) => setState(() => _currentIndex = idx),
              itemBuilder: (_, idx) => Center(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Image.network(
                    widget.imageUrls[idx],
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.broken_image_outlined,
                      size: 54,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: topInset + 12,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                          width: 1.1,
                        ),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      total > 1
                          ? '${widget.storeName} (${_currentIndex + 1}/$total)'
                          : widget.storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompanyGlassTokens.textStyle(
                        size: 16,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: bottomInset + 18,
              child: Center(
                child: Text(
                  total > 1 ? 'Swipe photos · Pinch to zoom' : 'Pinch to zoom',
                  style: CompanyGlassTokens.textStyle(
                    size: 12,
                    weight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
