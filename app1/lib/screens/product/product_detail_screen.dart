import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'full_screen_image_viewer.dart';
import '../../models/product.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/app_back_button.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;
  final Function(Product) onEdit;
  final VoidCallback onDelete;
  final bool showEditActions;

  const ProductDetailScreen({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onDelete,
    this.showEditActions = false,
  });

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late Product _currentProduct;
  int _activeImageIndex = 0;
  late PageController _pageController;
  String? _companyPhone;

  List<Map<String, dynamic>> _productSuppliers = [];
  bool _isLoadingSuppliers = true;

  @override
  void initState() {
    super.initState();
    _currentProduct = widget.product;
    _pageController = PageController(initialPage: _activeImageIndex);
    _companyPhone = _currentProduct.companyPhone;
    _loadFallbackPhoneIfNeeded();
    _loadProductSuppliers();
  }

  Future<void> _loadProductSuppliers() async {
    if (_currentProduct.id == null) {
      if (mounted) setState(() => _isLoadingSuppliers = false);
      return;
    }
    try {
      final list = await ApiService.getProductSuppliers(_currentProduct.id!);
      if (mounted) {
        setState(() {
          _productSuppliers = list;
          _isLoadingSuppliers = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingSuppliers = false);
    }
  }

  Future<void> _loadFallbackPhoneIfNeeded() async {
    if (_companyPhone == null || _companyPhone!.trim().isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final storedPhone = prefs.getString('companyPhone');
        if (storedPhone != null && storedPhone.trim().isNotEmpty) {
          if (mounted) {
            setState(() {
              _companyPhone = storedPhone.trim();
            });
          }
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    HapticFeedback.lightImpact();
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final String targetNumber = cleanNumber.isNotEmpty ? cleanNumber : phoneNumber;
    final Uri telUri = Uri(scheme: 'tel', path: targetNumber);

    try {
      if (await canLaunchUrl(telUri)) {
        await launchUrl(telUri, mode: LaunchMode.externalApplication);
      } else {
        final Uri directUri = Uri.parse('tel:$targetNumber');
        if (await canLaunchUrl(directUri)) {
          await launchUrl(directUri, mode: LaunchMode.externalApplication);
        } else if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: "Unable to open phone dialer for $phoneNumber",
            isError: true,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: "Could not launch dialer: $e",
          isError: true,
        );
      }
    }
  }

  Future<void> _handleDelete() async {
    bool confirm = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      builder: (BuildContext dialogContext) {
        bool deleting = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Remove from Catalog?',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'This will remove this imported product from your store catalog.',
                      style: TextStyle(fontSize: 15, color: Color(0xFF475569), height: 1.4),
                    ),
                    const SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: deleting ? null : () => Navigator.pop(dialogContext, false),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569), fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: deleting ? null : () async {
                            setDialogState(() => deleting = true);
                            try {
                              final removeId = _currentProduct.customerProductId ?? _currentProduct.id;
                              if (removeId != null) {
                                await ApiService.removeCompanyImportedProduct(removeId);
                              }
                              if (context.mounted) Navigator.pop(dialogContext, true);
                            } catch (e) {
                              setDialogState(() => deleting = false);
                              if (context.mounted) {
                                CustomSnackBar.show(context: context, message: "Couldn't delete product. Try again.", isError: true);
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: deleting 
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                              : const Text('Remove', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }
        );
      },
    ) ?? false;

    if (confirm) {
      widget.onDelete();
      if (mounted) Navigator.pop(context);
    }
  }

  IconData _getCategoryIcon(String? name) {
    if (name == null) return Icons.category_rounded;
    final lower = name.toLowerCase();
    if (lower.contains('grocer') || lower.contains('supermarket')) return Icons.shopping_basket_rounded;
    if (lower.contains('fmcg') || lower.contains('retail')) return Icons.shopping_cart_rounded;
    if (lower.contains('grain') || lower.contains('pulse') || lower.contains('rice') || lower.contains('wheat') || lower.contains('flour') || lower.contains('atta')) return Icons.grain_rounded;
    if (lower.contains('fruit') || lower.contains('vegetable') || lower.contains('organic')) return Icons.eco_rounded;
    if (lower.contains('mobile') || lower.contains('phone')) return Icons.phone_android_rounded;
    if (lower.contains('electronic') || lower.contains('appliance')) return Icons.devices_other_rounded;
    if (lower.contains('computer') || lower.contains('laptop') || lower.contains('tech')) return Icons.computer_rounded;
    if (lower.contains('fashion') || lower.contains('cloth') || lower.contains('garment') || lower.contains('textile') || lower.contains('apparel')) return Icons.checkroom_rounded;
    if (lower.contains('shoe') || lower.contains('footwear')) return Icons.roller_skating_rounded;
    if (lower.contains('oil') || lower.contains('ghee') || lower.contains('fat')) return Icons.water_drop_rounded;
    if (lower.contains('beverage') || lower.contains('drink') || lower.contains('juice') || lower.contains('tea') || lower.contains('coffee')) return Icons.local_cafe_rounded;
    if (lower.contains('water')) return Icons.local_drink_rounded;
    if (lower.contains('bakery') || lower.contains('bread') || lower.contains('cake') || lower.contains('sweet')) return Icons.cake_rounded;
    if (lower.contains('restaurant') || lower.contains('food') || lower.contains('hotel') || lower.contains('cafe') || lower.contains('dining')) return Icons.restaurant_rounded;
    if (lower.contains('dairy') || lower.contains('milk') || lower.contains('cheese') || lower.contains('butter')) return Icons.icecream_rounded;
    if (lower.contains('meat') || lower.contains('fish') || lower.contains('seafood') || lower.contains('chicken') || lower.contains('poultry')) return Icons.set_meal_rounded;
    if (lower.contains('spice') || lower.contains('masala')) return Icons.local_fire_department_rounded;
    if (lower.contains('snack') || lower.contains('biscuit') || lower.contains('cookie') || lower.contains('chips')) return Icons.cookie_rounded;
    if (lower.contains('pharmacy') || lower.contains('medicine') || lower.contains('medical') || lower.contains('health')) return Icons.medical_services_rounded;
    if (lower.contains('beauty') || lower.contains('cosmetic') || lower.contains('makeup')) return Icons.auto_fix_high_rounded;
    if (lower.contains('personal care') || lower.contains('skin') || lower.contains('hair')) return Icons.spa_rounded;
    if (lower.contains('home care') || lower.contains('cleaning') || lower.contains('detergent')) return Icons.cleaning_services_rounded;
    if (lower.contains('hardware') || lower.contains('tool') || lower.contains('construction')) return Icons.hardware_rounded;
    if (lower.contains('electrical') || lower.contains('light')) return Icons.lightbulb_rounded;
    if (lower.contains('furniture') || lower.contains('decor') || lower.contains('interior')) return Icons.chair_rounded;
    if (lower.contains('stationer') || lower.contains('book') || lower.contains('office')) return Icons.menu_book_rounded;
    if (lower.contains('toy') || lower.contains('game') || lower.contains('kid') || lower.contains('baby')) return Icons.toys_rounded;
    if (lower.contains('sport') || lower.contains('gym') || lower.contains('fitness')) return Icons.sports_soccer_rounded;
    if (lower.contains('auto') || lower.contains('car') || lower.contains('bike') || lower.contains('vehicle')) return Icons.directions_car_rounded;
    if (lower.contains('jewelry') || lower.contains('jewel') || lower.contains('gold') || lower.contains('watch')) return Icons.watch_rounded;
    if (lower.contains('pet')) return Icons.pets_rounded;
    if (lower.contains('packet') || lower.contains('courier') || lower.contains('logistics') || lower.contains('transport')) return Icons.local_shipping_rounded;
    return Icons.category_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final hasImages = _currentProduct.images.isNotEmpty;
    final companyName = _currentProduct.companyName ?? '';
    final phoneToDisplay = _companyPhone ?? '';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header (Consistent standard typography & back button)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const AppBackButton(),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Product Details',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.6,
                              height: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 2),
                          Text(
                            'View and manage product information',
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
                const SizedBox(height: 20),

                // Image Gallery Card
                if (hasImages)
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.32,
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(
                          children: [
                            PageView.builder(
                              controller: _pageController,
                              itemCount: _currentProduct.images.length,
                              onPageChanged: (index) {
                                setState(() {
                                  _activeImageIndex = index;
                                });
                              },
                              itemBuilder: (context, index) {
                                final imgPath = _currentProduct.images[index].path;
                                Widget imageWidget = (imgPath.startsWith('http') || imgPath.startsWith('blob:') || imgPath.startsWith('data:'))
                                    ? Image.network(
                                        imgPath,
                                        fit: BoxFit.contain,
                                        loadingBuilder: (context, child, loadingProgress) {
                                          if (loadingProgress == null) return child;
                                          return const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)));
                                        },
                                        errorBuilder: (context, error, stackTrace) => const Icon(Icons.image_not_supported_outlined, color: Colors.grey, size: 60),
                                      )
                                    : (kIsWeb
                                        ? const Icon(Icons.image_not_supported_outlined, color: Colors.grey, size: 60)
                                        : Image.file(
                                            File(imgPath),
                                            fit: BoxFit.contain,
                                            errorBuilder: (context, error, stackTrace) => const Icon(Icons.image_not_supported_outlined, color: Colors.grey, size: 60),
                                          ));
                                return GestureDetector(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => FullScreenImageViewer(
                                          images: _currentProduct.images,
                                          initialIndex: index,
                                        ),
                                        fullscreenDialog: true,
                                      ),
                                    );
                                  },
                                  child: imageWidget,
                                );
                              },
                            ),
                            // Image Count Indicator Pill
                            if (_currentProduct.images.length > 1)
                              Positioned(
                                top: 14,
                                right: 14,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${_activeImageIndex + 1} / ${_currentProduct.images.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            // Navigation Arrows
                            if (_currentProduct.images.length > 1)
                              Positioned.fill(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    IconButton(
                                      icon: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.3),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 14),
                                      ),
                                      onPressed: () {
                                        if (_pageController.hasClients && _pageController.page! > 0) {
                                          _pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                                        }
                                      },
                                    ),
                                    IconButton(
                                      icon: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.3),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 14),
                                      ),
                                      onPressed: () {
                                        if (_pageController.hasClients && _pageController.page! < _currentProduct.images.length - 1) {
                                          _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Image Thumbnails Row
                if (hasImages && _currentProduct.images.length > 1) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _currentProduct.images.length,
                      itemBuilder: (context, index) {
                        final isSelected = index == _activeImageIndex;
                        final imagePath = _currentProduct.images[index].path;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _activeImageIndex = index;
                              if (_pageController.hasClients) _pageController.jumpToPage(index);
                            });
                          },
                          child: Container(
                            width: 48,
                            height: 48,
                            margin: const EdgeInsets.only(right: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFFCBD5E1),
                                width: isSelected ? 2 : 1,
                              ),
                              image: DecorationImage(
                                image: imagePath.startsWith('http')
                                    ? NetworkImage(imagePath) as ImageProvider
                                    : (kIsWeb ? const NetworkImage('https://via.placeholder.com/50') as ImageProvider : FileImage(File(imagePath))),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                if (hasImages) const SizedBox(height: 16),

                // Main Product Info Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category & Date Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Category Tag with dynamic category icon
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0EA5E9).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF0EA5E9).withValues(alpha: 0.2), width: 1),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_getCategoryIcon(_currentProduct.category), size: 15, color: const Color(0xFF0EA5E9)),
                                const SizedBox(width: 6),
                                Text(
                                  _currentProduct.category,
                                  style: const TextStyle(
                                    color: Color(0xFF0EA5E9),
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Date Tag
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded, size: 13, color: Color(0xFF94A3B8)),
                              const SizedBox(width: 5),
                              Text(
                                _currentProduct.date != null && _currentProduct.date!.isNotEmpty 
                                    ? _formatDate(DateTime.tryParse(_currentProduct.date!) ?? DateTime.now()) 
                                    : _formatDate(_currentProduct.createdAt ?? DateTime.now()),
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Product Name
                      Text(
                        _currentProduct.name,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E293B),
                          height: 1.25,
                        ),
                      ),

                      if (_currentProduct.unit != null && _currentProduct.unit!.isNotEmpty && _currentProduct.unit != 'None') ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Unit of Measure',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                _currentProduct.unit!.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0EA5E9),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Suppliers Offering This Product Section
                const SizedBox(height: 16),
                _buildProductSuppliersSection(),

                // Company Info & Contact Card (Shown ONLY on Home Screen view)
                if (!widget.showEditActions) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                      border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.business_rounded,
                                color: Color(0xFF0EA5E9),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'COMPANY',
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    companyName.isNotEmpty ? companyName : 'Company Details',
                                    style: const TextStyle(
                                      color: Color(0xFF1E293B),
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        const SizedBox(height: 16),

                        // Phone Tile & Dialer Button
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.phone_rounded,
                                  color: Color(0xFF0EA5E9),
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Phone Number',
                                      style: TextStyle(
                                        color: Color(0xFF64748B),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    SelectableText(
                                      phoneToDisplay.isNotEmpty ? phoneToDisplay : 'Not Available',
                                      style: TextStyle(
                                        color: phoneToDisplay.isNotEmpty ? const Color(0xFF1E293B) : const Color(0xFF94A3B8),
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (phoneToDisplay.isNotEmpty)
                                ElevatedButton.icon(
                                  onPressed: () => _makePhoneCall(phoneToDisplay),
                                  icon: const Icon(Icons.phone_rounded, size: 16),
                                  label: const Text('Call', style: TextStyle(fontWeight: FontWeight.bold)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0EA5E9),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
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

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
        bottomNavigationBar: widget.showEditActions
            ? Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: const Border(
                    top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: _handleDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text(
                      'Remove from Catalog',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildProductSuppliersSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.local_shipping_rounded,
                  color: Color(0xFF0284C7),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Registered Suppliers',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Suppliers providing this product',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (!_isLoadingSuppliers)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_productSuppliers.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Content
          if (_isLoadingSuppliers)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF0EA5E9)),
                ),
              ),
            )
          else if (_productSuppliers.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Column(
                children: [
                  Icon(Icons.inventory_2_outlined, color: Color(0xFF94A3B8), size: 28),
                  SizedBox(height: 8),
                  Text(
                    'No suppliers registered for this product yet',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _productSuppliers.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final s = _productSuppliers[index];
                final name = (s['name'] ?? 'Supplier').toString();
                final phone = (s['phone'] ?? '').toString();
                final address = (s['address'] ?? '').toString();

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      // Profile circle avatar
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE0F2FE),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'S',
                          style: const TextStyle(
                            color: Color(0xFF0284C7),
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Details
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (phone.isNotEmpty || address.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                phone.isNotEmpty ? phone : address,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
