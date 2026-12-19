import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';
import 'import_supplier_products_screen.dart';

/// Full-screen Supplier Profile view matching `CompanyStoreProfileScreen`:
/// expands the supplier photo seamlessly above the supplier name, status pills,
/// quick actions (Call, Directions, Add product), SUPPLIER DETAILS card, and
/// Disconnect Supplier option.
class SupplierProfileScreen extends StatefulWidget {
  final int supplierIdentifier; // supplier_user_id or local supplier_id
  final String initialName;
  final String? initialLogoUrl;
  final String? initialPhone;
  final String? initialEmail;
  final String? initialAddress;
  final String? initialGst;
  final bool canDisconnect;
  final bool? initialIsConnected;
  final String? initialConnectionStatus;
  final int? initialTotalProducts;
  final int? initialImportedCount;

  const SupplierProfileScreen({
    super.key,
    required this.supplierIdentifier,
    required this.initialName,
    this.initialLogoUrl,
    this.initialPhone,
    this.initialEmail,
    this.initialAddress,
    this.initialGst,
    this.canDisconnect = true,
    this.initialIsConnected,
    this.initialConnectionStatus,
    this.initialTotalProducts,
    this.initialImportedCount,
  });

  @override
  State<SupplierProfileScreen> createState() => _SupplierProfileScreenState();
}

class _SupplierProfileScreenState extends State<SupplierProfileScreen> {
  bool _isLoading = true;
  bool _isDisconnecting = false;
  Map<String, dynamic> _supplier = {};

  @override
  void initState() {
    super.initState();
    _supplier = {
      'name': widget.initialName,
      'supplierlogourl': widget.initialLogoUrl,
      'phone': widget.initialPhone ?? '',
      'email': widget.initialEmail ?? '',
      'address': widget.initialAddress ?? '',
      'gst_number': widget.initialGst ?? '',
      if (widget.initialIsConnected != null)
        'is_connected': widget.initialIsConnected,
      if (widget.initialConnectionStatus != null)
        'connection_status': widget.initialConnectionStatus,
      if (widget.initialTotalProducts != null)
        'total_products': widget.initialTotalProducts,
      if (widget.initialImportedCount != null)
        'imported_count': widget.initialImportedCount,
    };
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final resp = await ApiService.fetchSupplierCatalogForImport(
        widget.supplierIdentifier,
        preview: true,
      );
      if (!mounted) return;
      final info = resp['supplier'];
      final products = resp['products'];
      if (info is Map) {
        final merged = Map<String, dynamic>.from(info);
        if (!merged.containsKey('is_connected') &&
            resp.containsKey('is_connected')) {
          merged['is_connected'] = resp['is_connected'];
        }
        if (!merged.containsKey('connection_status') &&
            resp.containsKey('connection_status')) {
          merged['connection_status'] = resp['connection_status'];
        }
        if (!merged.containsKey('total_products') && products is List) {
          merged['total_products'] = products.length;
        }
        setState(() {
          _supplier = merged;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String get _rawMapCoords =>
      (_supplier['location_coordinates'] ?? _supplier['location'] ?? '')
          .toString()
          .trim();

  bool get _hasValidDirectionsCoords {
    final parts = _rawMapCoords.split(',');
    if (parts.length != 2) return false;
    return double.tryParse(parts[0].trim()) != null &&
        double.tryParse(parts[1].trim()) != null;
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.isEmpty) return;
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

  void _openFullPhotoViewer(String url, String name) {
    if (url.isEmpty) return;
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (context, animation, secondaryAnimation) {
          return _SupplierPhotoViewerPage(
            imageUrl: url,
            supplierName: name.isNotEmpty ? name : 'Supplier Photo',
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

  Future<void> _confirmAndDisconnect() async {
    final name = (_supplier['name'] ?? widget.initialName).toString();
    final importedCount = (_supplier['imported_count'] as num?)?.toInt() ?? 0;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Disconnect Supplier?',
          style: CompanyGlassTokens.textStyle(
            size: 18.5,
            weight: FontWeight.w800,
          ),
        ),
        content: Text(
          importedCount > 0
              ? 'Disconnecting "$name" will remove all $importedCount imported product${importedCount == 1 ? '' : 's'} of this supplier from your company catalog.'
              : 'Disconnecting "$name" will remove all products of this supplier selected by your company.',
          style: CompanyGlassTokens.textStyle(
            size: 14,
            color: CompanyGlassTokens.muted,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: CompanyGlassTokens.textStyle(
                size: 14,
                weight: FontWeight.w700,
                color: CompanyGlassTokens.muted,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: CompanyGlassTokens.red,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              'Disconnect',
              style: CompanyGlassTokens.textStyle(
                size: 14,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _isDisconnecting = true);
    try {
      await ApiService.disconnectSupplier(widget.supplierIdentifier);
      if (!mounted) return;
      CustomSnackBar.show(
        context: context,
        message: 'Disconnected "$name" and removed imported products.',
        isError: false,
      );
      Navigator.pop(context, 'disconnected');
    } catch (e) {
      if (mounted) {
        setState(() => _isDisconnecting = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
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
    final double headerHeight = topInset + 176;
    final rawName = (_supplier['name'] ?? widget.initialName).toString().trim();
    final displayTitle = rawName.isNotEmpty ? rawName : 'Supplier Profile';
    final logoUrl = (_supplier['supplierlogourl'] ?? '').toString().trim();
    final phone = (_supplier['phone'] ?? '').toString().trim();
    final email = (_supplier['email'] ?? '').toString().trim();
    final address = (_supplier['address'] ?? '').toString().trim();
    final gst = (_supplier['gst_number'] ?? '').toString().trim();
    final totalProducts = (_supplier['total_products'] as num?)?.toInt() ?? 0;
    final importedCount = (_supplier['imported_count'] as num?)?.toInt() ?? 0;
    final isConnected = _supplier['is_connected'] == true;
    final hasPhoto = logoUrl.isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: RefreshIndicator(
            onRefresh: _loadDetails,
            color: CompanyGlassTokens.blue,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.only(bottom: bottomInset + 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Header Photo Showcase: fixed landscape height even for
                  // vertical/portrait photos (matches Company Profile header)
                  SizedBox(
                    height: headerHeight,
                    width: double.infinity,
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (hasPhoto)
                            GestureDetector(
                              onTap: () =>
                                  _openFullPhotoViewer(logoUrl, displayTitle),
                              child: ShaderMask(
                                shaderCallback: (bounds) =>
                                    const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFFFFFFF),
                                    Color(0xFFFFFFFF),
                                    Color(0xB8FFFFFF),
                                    Color(0x00FFFFFF),
                                  ],
                                  stops: [0.0, 0.72, 0.89, 1.0],
                                ).createShader(bounds),
                                blendMode: BlendMode.dstIn,
                                child: Hero(
                                  tag:
                                      'supplier-photo-${widget.supplierIdentifier}',
                                  child: Image.network(
                                    logoUrl,
                                    width: double.infinity,
                                    height: headerHeight,
                                    fit: BoxFit.cover,
                                    alignment: Alignment.center,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            _buildNoPhotoBackdrop(displayTitle),
                                  ),
                                ),
                              ),
                            )
                          else
                            _buildNoPhotoBackdrop(displayTitle),

                          // Floating Back Button
                          Positioned(
                            top: topInset + 10,
                            left: 16,
                            child: const GlassBackButton(),
                          ),

                          // Floating View Photo button (top-right when photo exists)
                          if (hasPhoto)
                            Positioned(
                              top: topInset + 10,
                              right: 16,
                              child: GestureDetector(
                                onTap: () => _openFullPhotoViewer(
                                  logoUrl,
                                  displayTitle,
                                ),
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
                                        'View photo',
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
                  ),

                  // Supplier Name & Status Badge directly below the enlarged image
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Hero(
                          tag: 'supplier-title-${widget.supplierIdentifier}',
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
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isConnected
                                    ? CompanyGlassTokens.greenSoft
                                    : CompanyGlassTokens.softBlue,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: isConnected
                                          ? CompanyGlassTokens.green
                                          : CompanyGlassTokens.blue,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isConnected
                                        ? 'Connected Supplier'
                                        : 'Not Connected',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 12.5,
                                      weight: FontWeight.w700,
                                      color: isConnected
                                          ? CompanyGlassTokens.green
                                          : CompanyGlassTokens.blue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!_isLoading)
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
                                  '$totalProducts catalog · $importedCount imported',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 12.5,
                                    weight: FontWeight.w700,
                                    color: CompanyGlassTokens.blue,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Smooth staggered reveal for action pills & supplier details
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
                              // Action Buttons Row (Call, Directions, Add/View products)
                              Row(
                                children: [
                                  if (phone.isNotEmpty) ...[
                                    Expanded(
                                      flex: 2,
                                      child: _buildActionPill(
                                        icon: Icons.call_outlined,
                                        label: 'Call',
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          _callPhone(phone);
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
                                    if (isConnected)
                                      Expanded(
                                        flex: 3,
                                        child: _buildActionPill(
                                          icon: Icons.add_rounded,
                                          label: 'Add product',
                                          isPrimary: true,
                                          onTap: () async {
                                            HapticFeedback.lightImpact();
                                            final changed =
                                                await Navigator.push<bool>(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ImportSupplierProductsScreen(
                                                  supplierIdentifier: widget
                                                      .supplierIdentifier,
                                                  supplierName: displayTitle,
                                                  supplierLogoUrl: logoUrl,
                                                ),
                                              ),
                                            );
                                            if (changed == true) {
                                              _loadDetails();
                                            }
                                          },
                                        ),
                                      )
                                    else
                                      Expanded(
                                        flex: 3,
                                        child: _buildActionPill(
                                          icon: Icons.visibility_outlined,
                                          label: 'View products',
                                          isPrimary: true,
                                          onTap: () async {
                                            HapticFeedback.lightImpact();
                                            await Navigator.push<bool>(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ImportSupplierProductsScreen(
                                                  supplierIdentifier: widget
                                                      .supplierIdentifier,
                                                  supplierName: displayTitle,
                                                  supplierLogoUrl: logoUrl,
                                                  readOnlyPreview: true,
                                                  initialConnectionStatus:
                                                      (_supplier['connection_status'] ??
                                                              'none')
                                                          .toString(),
                                                ),
                                              ),
                                            );
                                            _loadDetails();
                                          },
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 24),

                              Text(
                                'SUPPLIER DETAILS',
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
                                      label: 'Supplier Name',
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
                                      value: address.isNotEmpty
                                          ? address
                                          : 'Address not available',
                                    ),
                                    if (phone.isNotEmpty) ...[
                                      const Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: CompanyGlassTokens.divider,
                                      ),
                                      _buildDetailRow(
                                        icon: Icons.phone_outlined,
                                        label: 'Phone Number',
                                        value: phone,
                                        onTap: () => _callPhone(phone),
                                      ),
                                    ],
                                    if (email.isNotEmpty) ...[
                                      const Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: CompanyGlassTokens.divider,
                                      ),
                                      _buildDetailRow(
                                        icon: Icons.mail_outline_rounded,
                                        label: 'Email',
                                        value: email,
                                      ),
                                    ],
                                    if (gst.isNotEmpty) ...[
                                      const Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: CompanyGlassTokens.divider,
                                      ),
                                      _buildDetailRow(
                                        icon: Icons.receipt_long_outlined,
                                        label: 'GST Number',
                                        value: gst,
                                      ),
                                    ],
                                    if (!_isLoading) ...[
                                      const Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: CompanyGlassTokens.divider,
                                      ),
                                      _buildDetailRow(
                                        icon: Icons.inventory_2_outlined,
                                        label: 'Catalog',
                                        value:
                                            '$totalProducts product${totalProducts == 1 ? '' : 's'} · $importedCount imported',
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              if (widget.canDisconnect && isConnected) ...[
                                const SizedBox(height: 18),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: _isDisconnecting
                                        ? null
                                        : _confirmAndDisconnect,
                                    icon: _isDisconnecting
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: CompanyGlassTokens.red,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.link_off_rounded,
                                            size: 18,
                                            color: CompanyGlassTokens.red,
                                          ),
                                    label: Text(
                                      'Disconnect Supplier',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 14.5,
                                        weight: FontWeight.w700,
                                        color: CompanyGlassTokens.red,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: CompanyGlassTokens.red,
                                      side: BorderSide(
                                        color: CompanyGlassTokens.red
                                            .withValues(alpha: 0.35),
                                        width: 1.2,
                                      ),
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.92),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 15,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(22),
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
              if (icon != null)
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

/// Full-screen zoomable photo viewer opened from the Supplier Profile header
/// photo or "View photo" button.
class _SupplierPhotoViewerPage extends StatelessWidget {
  final String imageUrl;
  final String supplierName;

  const _SupplierPhotoViewerPage({
    required this.imageUrl,
    required this.supplierName,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xF50B111E),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    Icons.broken_image_outlined,
                    size: 54,
                    color: Colors.white.withValues(alpha: 0.6),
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
                      supplierName,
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
                  'Pinch to zoom',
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
