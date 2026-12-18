import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../company/company_glass_theme.dart';

class CartScreen extends StatefulWidget {
  final Map<Product, int> cartItems;
  final String companyName;
  final String companyPhone;
  final String companyAddress;
  final int? companyId;
  final int? enduserId;
  final int? buyerCompanyId;
  final String? buyerCompanyName;

  const CartScreen({
    super.key,
    required this.cartItems,
    required this.companyName,
    required this.companyPhone,
    this.companyAddress = '',
    this.companyId,
    this.enduserId,
    this.buyerCompanyId,
    this.buyerCompanyName,
  });

  @override
  State<CartScreen> createState() => _CartScreenState();
}

enum _CartModalStage { confirm, success }

class _CartScreenState extends State<CartScreen> {
  final TextEditingController _noteController = TextEditingController();
  String? _storeLogoUrl;

  int get _totalUnits =>
      widget.cartItems.values.fold<int>(0, (sum, qty) => sum + qty);

  @override
  void initState() {
    super.initState();
    _loadStoreLogo();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadStoreLogo() async {
    final cid = widget.companyId;
    if (cid == null || cid <= 0) return;
    try {
      final details = await CompanyService.fetchCompanyById(cid);
      if (details == null || !mounted) return;
      final url =
          (details['companylogourl'] ?? details['company_logo_url'] ?? '')
              .toString()
              .trim();
      if (url.isNotEmpty) {
        setState(() => _storeLogoUrl = url);
      }
    } catch (_) {}
  }

  String _resolveMediaUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('blob:') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final baseUrl =
        ApiService.baseUrl.replaceAll('/api', '').replaceAll(RegExp(r'/+$'), '');
    if (trimmed.startsWith('/media/')) return '$baseUrl$trimmed';
    if (trimmed.startsWith('media/')) return '$baseUrl/$trimmed';
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/media/$trimmed';
  }

  Widget _buildProductThumb(Product product) {
    final fallback = Center(
      child: Icon(
        Product.getCategoryIcon(
          product.category.trim().isNotEmpty ? product.category : product.name,
        ),
        color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
        size: 26,
      ),
    );

    Widget inner = fallback;
    if (product.images.isNotEmpty) {
      final rawPath = product.images.first.path.trim();
      if (rawPath.startsWith('http') ||
          rawPath.startsWith('blob:') ||
          rawPath.startsWith('data:') ||
          rawPath.startsWith('media/') ||
          rawPath.startsWith('/media/')) {
        inner = Padding(
          padding: const EdgeInsets.all(4),
          child: Image.network(
            _resolveMediaUrl(rawPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        );
      } else if (!kIsWeb && rawPath.isNotEmpty) {
        inner = Padding(
          padding: const EdgeInsets.all(4),
          child: Image.file(
            File(rawPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        );
      }
    }

    return Container(
      width: 60,
      height: 60,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FD),
        borderRadius: BorderRadius.circular(15),
      ),
      child: inner,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final hasItems = widget.cartItems.isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: CompanyGlassTokens.canvasBg,
          body: CompanyGlassScaffoldBackground(
            child: Stack(
              children: [
                CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          topInset + 12,
                          16,
                          14,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeaderSection(),
                            const SizedBox(height: 16),
                            if (widget.buyerCompanyName != null &&
                                widget.buyerCompanyName!.trim().isNotEmpty) ...[
                              _buildBuyerBadgeCard(),
                              const SizedBox(height: 12),
                            ],
                            if (widget.companyName.trim().isNotEmpty) ...[
                              _buildStoreIdentityCard(),
                              const SizedBox(height: 18),
                            ],
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(left: 2),
                                  child: Text(
                                    'ORDER ITEMS',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11.5,
                                      weight: FontWeight.w800,
                                      color: CompanyGlassTokens.blue,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ),
                                if (hasItems)
                                  Text(
                                    '${widget.cartItems.length} product${widget.cartItems.length == 1 ? '' : 's'} · $_totalUnits qty',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 12,
                                      weight: FontWeight.w600,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!hasItems)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyCartState(),
                      )
                    else ...[
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final product =
                                  widget.cartItems.keys.elementAt(index);
                              final qty = widget.cartItems[product]!;
                              return _buildCartItemCard(product, qty);
                            },
                            childCount: widget.cartItems.length,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            6,
                            16,
                            bottomInset + 116,
                          ),
                          child: _buildNoteCard(),
                        ),
                      ),
                    ],
                  ],
                ),
                if (hasItems)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: bottomInset > 0 ? bottomInset + 10 : 18,
                    child: _buildFloatingBottomBar(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderSection() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const GlassBackButton(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ORDER REVIEW',
                style: CompanyGlassTokens.textStyle(
                  color: CompanyGlassTokens.blue,
                  size: 11.5,
                  weight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                'Your Order',
                style: CompanyGlassTokens.textStyle(
                  color: CompanyGlassTokens.ink,
                  size: 28,
                  weight: FontWeight.w800,
                  height: 1.1,
                  letterSpacing: -0.7,
                ),
              ),
            ],
          ),
        ),
        if (widget.cartItems.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: CompanyGlassTokens.shadowColor,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              '$_totalUnits item${_totalUnits == 1 ? '' : 's'}',
              style: CompanyGlassTokens.textStyle(
                size: 12.5,
                weight: FontWeight.w700,
                color: CompanyGlassTokens.blue,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBuyerBadgeCard() {
    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: CompanyGlassTokens.greenSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.storefront_rounded,
              size: 19,
              color: CompanyGlassTokens.green,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ORDERING AS YOUR STORE',
                  style: CompanyGlassTokens.textStyle(
                    color: CompanyGlassTokens.green,
                    size: 10,
                    weight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  widget.buyerCompanyName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 15,
                    weight: FontWeight.w800,
                    color: CompanyGlassTokens.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoreIdentityCard() {
    return GlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          GlassAvatarCircle(
            name: widget.companyName,
            imageUrl: _storeLogoUrl,
            size: 46,
            fontSize: 16,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ORDERING FROM',
                  style: CompanyGlassTokens.textStyle(
                    color: CompanyGlassTokens.blue,
                    size: 10,
                    weight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.companyName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 16.5,
                    weight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                if (widget.companyAddress.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.companyAddress.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 12,
                      color: CompanyGlassTokens.muted,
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

  Widget _buildEmptyCartState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: const BoxDecoration(
                color: CompanyGlassTokens.softBlue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_cart_outlined,
                size: 34,
                color: CompanyGlassTokens.blue,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Your order is empty',
              style: CompanyGlassTokens.textStyle(
                size: 19,
                weight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Add products from ${widget.companyName.isNotEmpty ? widget.companyName : 'the store'} to review and send your order.',
              textAlign: TextAlign.center,
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                color: CompanyGlassTokens.muted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartItemCard(Product product, int qty) {
    final categoryText = product.category.trim();
    final unitText = product.unit?.trim() ?? '';
    final subtitle = [
      if (categoryText.isNotEmpty) categoryText,
      if (unitText.isNotEmpty) unitText,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _buildProductThumb(product),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 15,
                      weight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompanyGlassTokens.textStyle(
                        size: 12,
                        weight: FontWeight.w500,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: CompanyGlassTokens.blue,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        if (qty <= 1) {
                          widget.cartItems.remove(product);
                          CustomSnackBar.show(
                            context: context,
                            message: '${product.name} removed from order',
                            isError: false,
                          );
                        } else {
                          widget.cartItems[product] = qty - 1;
                        }
                      });
                    },
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox(
                      width: 28,
                      height: 32,
                      child: Icon(
                        Icons.remove_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    alignment: Alignment.center,
                    child: Text(
                      '$qty',
                      style: CompanyGlassTokens.textStyle(
                        size: 13.5,
                        weight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => widget.cartItems[product] = qty + 1);
                    },
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox(
                      width: 28,
                      height: 32,
                      child: Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoteCard() {
    return GlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: TextField(
        controller: _noteController,
        maxLines: 2,
        minLines: 1,
        style: CompanyGlassTokens.textStyle(
          size: 14,
          weight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: 'Add a note for the store (optional)',
          hintStyle: CompanyGlassTokens.textStyle(
            size: 13.5,
            color: CompanyGlassTokens.subtle,
          ),
          prefixIcon: const Icon(
            Icons.edit_note_rounded,
            size: 20,
            color: CompanyGlassTokens.blue,
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 34),
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildFloatingBottomBar() {
    return GlassCard(
      borderRadius: 30,
      padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$_totalUnits item${_totalUnits == 1 ? '' : 's'}',
                  style: CompanyGlassTokens.textStyle(
                    size: 16,
                    weight: FontWeight.w800,
                    color: CompanyGlassTokens.ink,
                  ),
                ),
                Text(
                  'Ready to send via chat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 12,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _openConfirmSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              decoration: BoxDecoration(
                color: CompanyGlassTokens.blue,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Confirm Order',
                    style: CompanyGlassTokens.textStyle(
                      size: 14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openConfirmSheet() async {
    FocusScope.of(context).unfocus();
    HapticFeedback.mediumImpact();

    final placed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Confirm Order',
      barrierColor: const Color(0x66141E3C),
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (dialogCtx, anim, secAnim) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: Colors.transparent,
            child: _CartConfirmBottomSheet(
              storeName: widget.companyName,
              productCount: widget.cartItems.length,
              totalUnits: _totalUnits,
              onSubmit: _sendCartOrder,
            ),
          ),
        );
      },
      transitionBuilder: (dialogCtx, anim, secAnim, child) {
        final slideCurve = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutQuint,
          reverseCurve: Curves.easeInCubic,
        );
        final fadeCurve = CurvedAnimation(
          parent: anim,
          curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: fadeCurve,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.35),
              end: Offset.zero,
            ).animate(slideCurve),
            child: child,
          ),
        );
      },
    );

    if (placed == true && mounted) {
      widget.cartItems.clear();
      Navigator.of(context).pop(true);
    }
  }

  Future<bool> _sendCartOrder() async {
    if (widget.companyId == null ||
        (widget.enduserId == null && widget.buyerCompanyId == null)) {
      return false;
    }
    final cartList = widget.cartItems.entries
        .map((e) => {
              'product_id': e.key.globalProductId ?? e.key.id,
              if (e.key.globalProductId != null)
                'global_product_id': e.key.globalProductId,
              if (e.key.customerProductId != null)
                'customer_product_id': e.key.customerProductId,
              if (e.key.supplierProductId != null)
                'supplier_product_id': e.key.supplierProductId,
              'name': e.key.name,
              'qty': e.value,
              'price': e.key.price,
            })
        .toList();

    return ApiService.sendOrderMessage(
      companyId: widget.companyId!,
      enduserId: widget.enduserId ?? 0,
      cartItems: cartList,
      buyerCompanyId: widget.buyerCompanyId,
      note: _noteController.text.trim().isNotEmpty
          ? _noteController.text.trim()
          : null,
    );
  }
}

class _CartConfirmBottomSheet extends StatefulWidget {
  final String storeName;
  final int productCount;
  final int totalUnits;
  final Future<bool> Function() onSubmit;

  const _CartConfirmBottomSheet({
    required this.storeName,
    required this.productCount,
    required this.totalUnits,
    required this.onSubmit,
  });

  @override
  State<_CartConfirmBottomSheet> createState() =>
      _CartConfirmBottomSheetState();
}

class _CartConfirmBottomSheetState extends State<_CartConfirmBottomSheet> {
  _CartModalStage _stage = _CartModalStage.confirm;
  bool _isSubmitting = false;

  Future<void> _handleConfirm() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    HapticFeedback.heavyImpact();

    final ok = await widget.onSubmit();
    if (!mounted) return;
    if (ok) {
      setState(() {
        _isSubmitting = false;
        _stage = _CartModalStage.success;
      });
    } else {
      setState(() => _isSubmitting = false);
      CustomSnackBar.show(
        context: context,
        message: 'Failed to place order. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.of(context).padding.bottom;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(22, 12, 22, safeBottom + 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFCFFFFFF), Color(0xF5EDF3FC)],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: Colors.white, width: 1.4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x28141E3C),
            blurRadius: 28,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _stage == _CartModalStage.confirm
            ? _buildConfirmBody()
            : _buildSuccessBody(),
      ),
    );
  }

  Widget _buildConfirmBody() {
    return Column(
      key: const ValueKey('cart-confirm-body'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 42,
            height: 4.5,
            decoration: BoxDecoration(
              color: const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Place Order?',
          style: CompanyGlassTokens.textStyle(
            size: 21,
            weight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Send ${widget.totalUnits} item${widget.totalUnits == 1 ? '' : 's'} (${widget.productCount} product${widget.productCount == 1 ? '' : 's'}) to ${widget.storeName.isNotEmpty ? widget.storeName : 'the store'}. They will be notified right away.',
          style: CompanyGlassTokens.textStyle(
            size: 13.5,
            color: CompanyGlassTokens.muted,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CompanyGlassTokens.muted,
                  side: const BorderSide(color: Color(0xFFD0D7E6)),
                  padding: const EdgeInsets.symmetric(vertical: 13.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                child: Text(
                  'Cancel',
                  style: CompanyGlassTokens.textStyle(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _handleConfirm,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CompanyGlassTokens.blue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Place Order',
                        style: CompanyGlassTokens.textStyle(
                          size: 14.5,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSuccessBody() {
    return Padding(
      key: const ValueKey('cart-success-body'),
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CartSuccessCheckmark(
            onCompleted: () {
              Future.delayed(const Duration(milliseconds: 650), () {
                if (mounted) Navigator.of(context).pop(true);
              });
            },
          ),
          const SizedBox(height: 18),
          Text(
            'Order Placed!',
            style: CompanyGlassTokens.textStyle(
              size: 22,
              weight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.storeName.isNotEmpty ? widget.storeName : 'Store'} has received your order.',
            textAlign: TextAlign.center,
            style: CompanyGlassTokens.textStyle(
              size: 13.5,
              color: CompanyGlassTokens.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _CartSuccessCheckmark extends StatefulWidget {
  final VoidCallback onCompleted;
  const _CartSuccessCheckmark({required this.onCompleted});

  @override
  State<_CartSuccessCheckmark> createState() => _CartSuccessCheckmarkState();
}

class _CartSuccessCheckmarkState extends State<_CartSuccessCheckmark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward().then((_) {
        if (mounted) widget.onCompleted();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final circleP =
            Curves.easeOutCubic.transform((t / 0.55).clamp(0.0, 1.0));
        final checkP =
            Curves.easeOutCubic.transform(((t - 0.35) / 0.45).clamp(0.0, 1.0));
        final pop = t > 0.72
            ? 1.0 +
                0.08 *
                    Curves.elasticOut
                        .transform(((t - 0.72) / 0.28).clamp(0.0, 1.0))
            : 1.0;

        return Transform.scale(
          scale: pop,
          child: SizedBox(
            width: 88,
            height: 88,
            child: CustomPaint(
              painter: _CartCheckPainter(circleP: circleP, checkP: checkP),
            ),
          ),
        );
      },
    );
  }
}

class _CartCheckPainter extends CustomPainter {
  final double circleP;
  final double checkP;

  _CartCheckPainter({required this.circleP, required this.checkP});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    canvas.drawCircle(
      center,
      maxR * circleP,
      Paint()
        ..color =
            CompanyGlassTokens.softBlue.withValues(alpha: 0.75 * circleP),
    );
    canvas.drawCircle(
      center,
      (maxR - 9) * circleP,
      Paint()..color = CompanyGlassTokens.blue,
    );

    if (checkP > 0) {
      final paint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final p1 = Offset(size.width * 0.32, size.height * 0.51);
      final p2 = Offset(size.width * 0.45, size.height * 0.63);
      final p3 = Offset(size.width * 0.68, size.height * 0.38);

      final path = Path()..moveTo(p1.dx, p1.dy);
      if (checkP <= 0.45) {
        final s = checkP / 0.45;
        path.lineTo(p1.dx + (p2.dx - p1.dx) * s, p1.dy + (p2.dy - p1.dy) * s);
      } else {
        final s = (checkP - 0.45) / 0.55;
        path.lineTo(p2.dx, p2.dy);
        path.lineTo(p2.dx + (p3.dx - p2.dx) * s, p2.dy + (p3.dy - p2.dy) * s);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CartCheckPainter oldDelegate) =>
      oldDelegate.circleP != circleP || oldDelegate.checkP != checkP;
}
