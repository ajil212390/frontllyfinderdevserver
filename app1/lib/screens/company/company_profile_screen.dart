import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/frontlly_coin_badge.dart';
import '../auth/change_password_screen.dart';
import '../auth/confirm_logout_screen.dart';
import '../home_screen.dart';
import '../product/my_products_screen.dart';
import '../wallet/token_history_screen.dart';
import 'company_glass_theme.dart';

/// Liquid Glass Profile screen matching the Company Dashboard design system.
class CompanyProfileScreen extends StatefulWidget {
  final String userName;
  final String userEmail;
  final String companyName;
  final bool showBackButton;

  const CompanyProfileScreen({
    super.key,
    this.userName = '',
    this.userEmail = '',
    this.companyName = '',
    this.showBackButton = true,
  });

  @override
  State<CompanyProfileScreen> createState() => _CompanyProfileScreenState();
}

class _CompanyProfileScreenState extends State<CompanyProfileScreen> {
  late String _displayName = widget.userName;
  late String _displayEmail = widget.userEmail;
  late String _companyName =
      widget.companyName.isNotEmpty ? widget.companyName : 'Not set';
  String _companyPhone = 'Not set';
  String _companyGst = 'Not set';
  int? _companyCategoryId;
  String _companyCategoryName = 'Not set';
  List<Map<String, dynamic>> _companyCategories = [];
  String? _companyLogoUrl;
  bool _isUploadingLogo = false;
  List<Map<String, dynamic>> _companyGallery = [];
  bool _isUploadingGallery = false;
  int _companyCoinsBalance = 0;
  int _companyPremiumBalance = 0;
  int _companyId = 0;

  @override
  void initState() {
    super.initState();
    _loadLoggedInUser();
  }

  /// Reads the signed-in company user from SharedPreferences.
  Future<void> _loadLoggedInUser() async {
    final prefs = await SharedPreferences.getInstance();
    final isCompanyLoggedIn = prefs.getBool('isLoggedIn') ?? false;
    if (!isCompanyLoggedIn) return;

    final name = prefs.getString('loggedInUserName');
    final email = prefs.getString('loggedInUserEmail');
    final companyName = prefs.getString('companyName');
    final companyPhone = prefs.getString('companyPhone');
    final companyGst = prefs.getString('companyGstNumber');
    final companyLogoUrl = prefs.getString('companyLogoUrl');
    final compId = prefs.getInt('companyId') ??
        prefs.getInt('companyid') ??
        prefs.getInt('loggedInUserId') ??
        prefs.getInt('userId') ??
        0;

    if (mounted) {
      setState(() {
        _companyId = compId;
        _displayName = (name != null && name.isNotEmpty) ? name : _displayName;
        _displayEmail =
            (email != null && email.isNotEmpty) ? email : _displayEmail;
        _companyName = (companyName != null && companyName.isNotEmpty)
            ? companyName
            : _companyName;
        _companyPhone = (companyPhone != null && companyPhone.isNotEmpty)
            ? companyPhone
            : _companyPhone;
        _companyGst = (companyGst != null && companyGst.isNotEmpty)
            ? companyGst
            : _companyGst;
        if (companyLogoUrl != null && companyLogoUrl.isNotEmpty) {
          _companyLogoUrl = companyLogoUrl;
        }
      });
    }

    if (compId > 0) {
      _fetchCompanyWallet(compId);
      _fetchCompanyPremiumWallet(compId);
      _refreshCompanyDetails(compId, prefs);
    }
  }

  Future<void> _refreshCompanyDetails(
      int compId, SharedPreferences prefs) async {
    final results = await Future.wait([
      CompanyService.fetchCompanyById(compId),
      CompanyService.fetchCompanyCategories(),
    ]);
    final details = results[0] as Map<String, dynamic>?;
    final cats = results[1] as List<Map<String, dynamic>>;
    if (!mounted) return;
    if (details == null) {
      setState(() => _companyCategories = cats);
      return;
    }
    final logoUrl = (details['companylogourl'] ?? '').toString().trim();
    final gstVal = (details['companygstnumber'] ?? '').toString().trim();
    final rawCatId = details['company_category_id'] ?? details['categoryid'];
    final catId = rawCatId is int ? rawCatId : int.tryParse(rawCatId?.toString() ?? '');
    String catName = (details['company_category_name'] ?? details['categoryname'] ?? '').toString().trim();
    if (catName.isEmpty && catId != null) {
      for (final cat in cats) {
        final cid = cat['company_category_id'] ?? cat['categoryid'] ?? cat['id'];
        if ((cid is int ? cid : int.tryParse(cid?.toString() ?? '')) == catId) {
          catName = (cat['company_category_name'] ?? cat['categoryname'] ?? cat['name'] ?? '').toString().trim();
          break;
        }
      }
    }
    if (logoUrl.isNotEmpty) {
      await prefs.setString('companyLogoUrl', logoUrl);
    } else {
      await prefs.remove('companyLogoUrl');
    }
    if (gstVal.isNotEmpty) {
      await prefs.setString('companyGstNumber', gstVal);
    }
    List<Map<String, dynamic>> gallery = [];
    if (details['companyimages'] is List) {
      gallery = (details['companyimages'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } else {
      gallery = await CompanyService.fetchCompanyImages(compId);
    }
    if (mounted) {
      setState(() {
        _companyLogoUrl = logoUrl.isNotEmpty ? logoUrl : null;
        if (gstVal.isNotEmpty) _companyGst = gstVal;
        _companyCategories = cats;
        _companyCategoryId = catId;
        _companyCategoryName = catName.isNotEmpty ? catName : 'Not set';
        _companyGallery = gallery;
      });
    }
  }

  Future<void> _showCategoryPickerSheet() async {
    final cats = _companyCategories.isNotEmpty
        ? _companyCategories
        : await CompanyService.fetchCompanyCategories();
    if (!mounted || cats.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottomPad = MediaQuery.of(ctx).padding.bottom;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20, (bottomPad > 0 ? bottomPad : 16) + 12),
          decoration: const BoxDecoration(
            color: Color(0xFFF6F8FD),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0D7E6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Select Store Category',
                style: CompanyGlassTokens.textStyle(size: 18, weight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              for (final cat in cats) ...[
                Builder(
                  builder: (_) {
                    final rawId = cat['company_category_id'] ?? cat['categoryid'] ?? cat['id'];
                    final cid = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
                    final cname = (cat['company_category_name'] ?? cat['categoryname'] ?? cat['name'] ?? '').toString().trim();
                    final selected = cid != null && cid == _companyCategoryId;
                    return ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      tileColor: selected ? CompanyGlassTokens.softBlue : Colors.white,
                      leading: Icon(
                        cname.toLowerCase().contains('electronic')
                            ? Icons.devices_other_rounded
                            : Icons.cake_rounded,
                        color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.muted,
                      ),
                      title: Text(
                        cname,
                        style: CompanyGlassTokens.textStyle(
                          weight: selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? CompanyGlassTokens.blue : CompanyGlassTokens.ink,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(Icons.check_circle_rounded, color: CompanyGlassTokens.blue)
                          : null,
                      onTap: cid == null
                          ? null
                          : () async {
                              Navigator.pop(ctx);
                              final prefs = await SharedPreferences.getInstance();
                              final userId = prefs.getInt('loggedInUserId') ?? _companyId;
                              if (userId <= 0) return;
                              try {
                                await ApiService.updateCompany(
                                  userId: userId,
                                  companyCategoryId: cid,
                                );
                                if (mounted) {
                                  setState(() {
                                    _companyCategoryId = cid;
                                    _companyCategoryName = cname;
                                  });
                                  CustomSnackBar.show(
                                    context: context,
                                    message: 'Store category updated to $cname',
                                    isError: false,
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  CustomSnackBar.show(
                                    context: context,
                                    message: 'Failed to update category: $e',
                                    isError: true,
                                  );
                                }
                              }
                            },
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickAndUploadLogo(ImageSource source) async {
    if (_isUploadingLogo) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1024,
      );
      if (picked == null) return;

      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('loggedInUserId');
      if (userId == null) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Unable to find user session. Please log in again.',
            isError: true,
          );
        }
        return;
      }

      if (mounted) setState(() => _isUploadingLogo = true);
      final resp = await ApiService.updateCompany(
        userId: userId,
        logoFilePath: picked.path,
      );
      final newLogoUrl = (resp['companylogourl'] ?? '').toString().trim();
      if (newLogoUrl.isNotEmpty) {
        await prefs.setString('companyLogoUrl', newLogoUrl);
      }
      if (mounted) {
        setState(() {
          _companyLogoUrl = newLogoUrl.isNotEmpty ? newLogoUrl : _companyLogoUrl;
          _isUploadingLogo = false;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Company profile picture updated!',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingLogo = false);
        CustomSnackBar.show(
          context: context,
          message: 'Failed to upload photo: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _removeCompanyLogo() async {
    if (_isUploadingLogo) return;
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('loggedInUserId');
    if (userId == null) return;

    if (mounted) setState(() => _isUploadingLogo = true);
    try {
      await ApiService.updateCompany(userId: userId, removeLogo: true);
      await prefs.remove('companyLogoUrl');
      if (mounted) {
        setState(() {
          _companyLogoUrl = null;
          _isUploadingLogo = false;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Company profile picture removed.',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingLogo = false);
        CustomSnackBar.show(
          context: context,
          message: 'Failed to remove photo: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _pickAndUploadGalleryMulti() async {
    if (_isUploadingGallery) return;
    try {
      final picker = ImagePicker();
      final pickedList = await picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1440,
      );
      if (pickedList.isEmpty) return;

      if (mounted) setState(() => _isUploadingGallery = true);
      final updated = await CompanyService.uploadCompanyImages(
        filePaths: pickedList.map((e) => e.path).toList(),
      );
      if (mounted) {
        setState(() {
          _companyGallery = updated;
          _isUploadingGallery = false;
        });
        CustomSnackBar.show(
          context: context,
          message:
              '${pickedList.length} company photo${pickedList.length == 1 ? '' : 's'} added!',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingGallery = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  Future<void> _pickAndUploadGalleryCamera() async {
    if (_isUploadingGallery) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1440,
      );
      if (picked == null) return;

      if (mounted) setState(() => _isUploadingGallery = true);
      final updated = await CompanyService.uploadCompanyImages(
        filePaths: [picked.path],
      );
      if (mounted) {
        setState(() {
          _companyGallery = updated;
          _isUploadingGallery = false;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Company photo added!',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingGallery = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  Future<void> _deleteGalleryImage(int imageId) async {
    if (_isUploadingGallery) return;
    HapticFeedback.lightImpact();
    setState(() => _isUploadingGallery = true);
    try {
      final updated = await CompanyService.deleteCompanyImage(imageId);
      if (mounted) {
        setState(() {
          _companyGallery = updated;
          _isUploadingGallery = false;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Company photo removed.',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingGallery = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  void _showGalleryPickerSheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          MediaQuery.of(ctx).padding.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add Company Photos',
              style: CompanyGlassTokens.textStyle(
                size: 20,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Show multiple store interior, product display, or storefront photos',
              style: CompanyGlassTokens.textStyle(
                size: 13,
                color: CompanyGlassTokens.muted,
              ),
            ),
            const SizedBox(height: 16),
            _buildDetailRow(
              icon: Icons.photo_library_rounded,
              iconColor: CompanyGlassTokens.blue,
              iconBg: CompanyGlassTokens.softBlue,
              title: 'Select multiple photos',
              subtitle: 'Pick one or more photos from gallery',
              onTap: () {
                Navigator.pop(ctx);
                _pickAndUploadGalleryMulti();
              },
            ),
            if (!kIsWeb) ...[
              const Padding(
                padding: EdgeInsets.only(left: 58),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: CompanyGlassTokens.divider,
                ),
              ),
              _buildDetailRow(
                icon: Icons.camera_alt_rounded,
                iconColor: CompanyGlassTokens.blue,
                iconBg: CompanyGlassTokens.softBlue,
                title: 'Take a photo',
                subtitle: 'Capture a photo with camera',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadGalleryCamera();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openGalleryPreview(int initialIndex) {
    final seen = <String>{};
    final urls = <String>[];
    if (_companyLogoUrl != null && _companyLogoUrl!.isNotEmpty) {
      if (seen.add(_companyLogoUrl!)) urls.add(_companyLogoUrl!);
    }
    for (final item in _companyGallery) {
      final u = (item['url'] ?? '').toString().trim();
      if (u.isNotEmpty && seen.add(u)) urls.add(u);
    }
    if (urls.isEmpty) return;
    HapticFeedback.lightImpact();
    final pageCtrl = PageController(
      initialPage: initialIndex.clamp(0, urls.length - 1),
    );
    var currentIdx = initialIndex.clamp(0, urls.length - 1);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xF00B111E),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: pageCtrl,
                itemCount: urls.length,
                onPageChanged: (idx) => setDialogState(() => currentIdx = idx),
                itemBuilder: (_, idx) => InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Center(
                    child: Image.network(urls[idx], fit: BoxFit.contain),
                  ),
                ),
              ),
              Positioned(
                top: MediaQuery.of(ctx).padding.top + 12,
                left: 16,
                right: 16,
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Company Photos (${currentIdx + 1}/${urls.length})',
                      style: CompanyGlassTokens.textStyle(
                        size: 16,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ).then((_) => pageCtrl.dispose());
  }

  void _showLogoPickerSheet() {
    HapticFeedback.lightImpact();
    final hasLogo = _companyLogoUrl != null && _companyLogoUrl!.isNotEmpty;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          MediaQuery.of(ctx).padding.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Company Photos',
              style: CompanyGlassTokens.textStyle(
                size: 20,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              hasLogo
                  ? 'Add more store photos or replace your main profile picture'
                  : 'Shown on Nearby Stores, chats, and your company profile',
              style: CompanyGlassTokens.textStyle(
                size: 13,
                color: CompanyGlassTokens.muted,
              ),
            ),
            const SizedBox(height: 16),
            if (hasLogo) ...[
              _buildDetailRow(
                icon: Icons.add_photo_alternate_rounded,
                iconColor: CompanyGlassTokens.blue,
                iconBg: CompanyGlassTokens.softBlue,
                title: 'Add more store photos',
                subtitle: 'Keep current photo & add to storefront gallery',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadGalleryMulti();
                },
              ),
              const Padding(
                padding: EdgeInsets.only(left: 58),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: CompanyGlassTokens.divider,
                ),
              ),
            ],
            _buildDetailRow(
              icon: Icons.photo_library_rounded,
              iconColor: CompanyGlassTokens.blue,
              iconBg: CompanyGlassTokens.softBlue,
              title: hasLogo
                  ? 'Replace main profile photo'
                  : 'Choose from gallery',
              subtitle: hasLogo
                  ? 'Select a new circular avatar photo from device'
                  : 'Select a logo or store photo from device',
              onTap: () {
                Navigator.pop(ctx);
                _pickAndUploadLogo(ImageSource.gallery);
              },
            ),
            if (!kIsWeb) ...[
              const Padding(
                padding: EdgeInsets.only(left: 58),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: CompanyGlassTokens.divider,
                ),
              ),
              _buildDetailRow(
                icon: Icons.camera_alt_rounded,
                iconColor: CompanyGlassTokens.blue,
                iconBg: CompanyGlassTokens.softBlue,
                title: hasLogo ? 'Take new profile photo' : 'Take a photo',
                subtitle: 'Use camera to capture store front or logo',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadLogo(ImageSource.camera);
                },
              ),
            ],
            if (hasLogo) ...[
              const Padding(
                padding: EdgeInsets.only(left: 58),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: CompanyGlassTokens.divider,
                ),
              ),
              _buildDetailRow(
                icon: Icons.delete_outline_rounded,
                iconColor: CompanyGlassTokens.red,
                iconBg: CompanyGlassTokens.redSoft,
                title: 'Remove current photo',
                subtitle: 'Revert to company initials badge',
                onTap: () {
                  Navigator.pop(ctx);
                  _removeCompanyLogo();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _fetchCompanyWallet(int compId) async {
    try {
      final bal =
          await WalletService.getBalance(role: UserRole.company, id: compId);
      if (mounted) {
        setState(() => _companyCoinsBalance = bal);
      }
    } catch (e) {
      debugPrint('Error fetching company wallet: $e');
    }
  }

  Future<void> _fetchCompanyPremiumWallet(int compId) async {
    try {
      final bal = await WalletService.getBalance(
        role: UserRole.company,
        id: compId,
        tokenType: TokenType.premium,
      );
      if (mounted) {
        setState(() => _companyPremiumBalance = bal);
      }
    } catch (e) {
      debugPrint('Error fetching company premium wallet: $e');
    }
  }

  void _showCompanyRechargeModal() {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.company,
      id: _companyId,
      currentBalance: _companyCoinsBalance,
      onSuccess: (newBalance, amount) {
        setState(() => _companyCoinsBalance = newBalance);
      },
    );
  }

  void _showCompanyPremiumRechargeModal() {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.company,
      id: _companyId,
      currentBalance: _companyPremiumBalance,
      tokenType: TokenType.premium,
      onSuccess: (newBalance, amount) {
        setState(() => _companyPremiumBalance = newBalance);
      },
    );
  }

  void _openTokenHistory(TokenType tokenType) {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TokenHistoryScreen(
          role: UserRole.company,
          userId: _companyId,
          userName: _displayName,
          initialTokenType: tokenType,
        ),
      ),
    );
  }

  void _showEditDialog(String title, String currentValue, String prefKey) {
    final controller =
        TextEditingController(text: currentValue == 'Not set' ? '' : currentValue);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          MediaQuery.of(ctx).viewInsets.bottom +
              MediaQuery.of(ctx).padding.bottom +
              18,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF6F8FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D7E6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Edit $title',
              style: CompanyGlassTokens.textStyle(size: 20, weight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x12141E3C),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                controller: controller,
                style: CompanyGlassTokens.textStyle(
                  size: 15.5,
                  weight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: title,
                  labelStyle: CompanyGlassTokens.textStyle(
                    size: 13.5,
                    color: CompanyGlassTokens.muted,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CompanyGlassTokens.muted,
                      side: const BorderSide(color: Color(0xFFD0D7E6)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      var newText = controller.text.trim();
                      if (newText.isEmpty) return;
                      if (prefKey == 'companyGstNumber') {
                        newText = newText
                            .toUpperCase()
                            .replaceAll(RegExp(r'[^A-Z0-9]'), '');
                        if (newText.isEmpty) return;
                      }
                      final prefs = await SharedPreferences.getInstance();
                      final userId = prefs.getInt('loggedInUserId');
                      int reconciledCount = 0;

                      if (userId != null) {
                        try {
                          if (prefKey == 'companyName') {
                            await ApiService.updateCompany(
                              userId: userId,
                              companyName: newText,
                            );
                          } else if (prefKey == 'companyPhone') {
                            await ApiService.updateCompany(
                              userId: userId,
                              companyPhone: newText,
                            );
                          } else if (prefKey == 'companyGstNumber') {
                            final resp = await ApiService.updateCompany(
                              userId: userId,
                              companyGstNumber: newText,
                            );
                            newText = (resp['companygstnumber'] ?? newText)
                                .toString()
                                .trim();
                            reconciledCount =
                                (resp['reconciled_bills_count'] as num?)
                                        ?.toInt() ??
                                    0;
                          }
                        } catch (e) {
                          if (mounted) {
                            CustomSnackBar.show(
                              context: context,
                              message: 'Failed to update: $e',
                              isError: true,
                            );
                          }
                          return;
                        }
                      }

                      await prefs.setString(prefKey, newText);
                      if (mounted) {
                        setState(() {
                          if (prefKey == 'companyName') _companyName = newText;
                          if (prefKey == 'companyPhone') _companyPhone = newText;
                          if (prefKey == 'companyGstNumber') {
                            _companyGst = newText;
                          }
                        });
                        final msg = reconciledCount > 0
                            ? 'GST updated! $reconciledCount supplier bill${reconciledCount == 1 ? '' : 's'} linked automatically.'
                            : '$title updated successfully!';
                        CustomSnackBar.show(
                          context: context,
                          message: msg,
                          isError: false,
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CompanyGlassTokens.blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                    child: Text(
                      'Save',
                      style: CompanyGlassTokens.textStyle(
                        size: 15,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatWhole(int value) {
    return formatInr(value.toDouble()).replaceFirst('₹', '');
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final hasCompanyName =
        _companyName.isNotEmpty && _companyName != 'Not set';
    final headlineName = hasCompanyName
        ? _companyName
        : (_displayName.isNotEmpty ? _displayName : 'Your Company');
    final secondaryLine = _displayEmail.isNotEmpty
        ? (_displayName.isNotEmpty && hasCompanyName
            ? '$_displayName · $_displayEmail'
            : _displayEmail)
        : _displayName;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: RefreshIndicator(
            onRefresh: _loadLoggedInUser,
            color: CompanyGlassTokens.blue,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  topInset + 14,
                  16,
                  widget.showBackButton ? 36 : 115,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Clean Header matching Messages & Bills due
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (widget.showBackButton) ...[
                          const GlassBackButton(),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Text(
                            'Profile',
                            style: CompanyGlassTokens.textStyle(
                              size: 29,
                              weight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Profile Identity Card (clean circular company photo + camera button)
                    BlendedProfileIdentityCard(
                      headlineName: headlineName,
                      secondaryLine: secondaryLine,
                      badgeText:
                          (_companyPhone.isNotEmpty && _companyPhone != 'Not set')
                              ? _companyPhone
                              : null,
                      imageUrl: _companyLogoUrl,
                      useCircularAvatar: true,
                      isUploading: _isUploadingLogo,
                      onEditPhoto: _showLogoPickerSheet,
                    ),
                    const SizedBox(height: 14),

                    // Liquid Glass Token Wallets Row
                    Row(
                      children: [
                        Expanded(
                          child: _buildTokenWalletCard(
                            eyebrow: 'STORE TOKENS',
                            balance: _companyCoinsBalance,
                            subtitle: 'Standard balance',
                            accentColor: CompanyGlassTokens.blue,
                            softBg: CompanyGlassTokens.softBlue,
                            onRecharge: _showCompanyRechargeModal,
                            onHistory: () =>
                                _openTokenHistory(TokenType.standard),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildTokenWalletCard(
                            eyebrow: 'PREMIUM B2B',
                            balance: _companyPremiumBalance,
                            subtitle: 'Due extensions',
                            accentColor: const Color(0xFFC25710),
                            softBg: const Color(0xFFFFF3E6),
                            onRecharge: _showCompanyPremiumRechargeModal,
                            onHistory: () =>
                                _openTokenHistory(TokenType.premium),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    _sectionLabel('COMPANY DETAILS'),
                    _buildDetailRow(
                      icon: Icons.add_a_photo_outlined,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: 'Company profile picture',
                      subtitle: (_companyLogoUrl != null &&
                              _companyLogoUrl!.isNotEmpty)
                          ? 'Main avatar · Tap to replace or add gallery photos'
                          : 'Add a store logo or photo',
                      trailingPill: (_companyLogoUrl != null &&
                              _companyLogoUrl!.isNotEmpty)
                          ? 'Change'
                          : 'Upload',
                      onTap: _isUploadingLogo ? () {} : _showLogoPickerSheet,
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.collections_outlined,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: 'Store gallery photos',
                      subtitle: _isUploadingGallery
                          ? 'Uploading photos...'
                          : _companyGallery.isEmpty
                              ? 'Add multiple store photos'
                              : '${_companyGallery.length} extra photo${_companyGallery.length == 1 ? '' : 's'} added',
                      trailingPill: _isUploadingGallery ? '...' : 'Add',
                      onTap:
                          _isUploadingGallery ? () {} : _showGalleryPickerSheet,
                    ),
                    if ((_companyLogoUrl != null &&
                            _companyLogoUrl!.isNotEmpty) ||
                        _companyGallery.isNotEmpty ||
                        _isUploadingGallery) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(56, 4, 2, 12),
                        child: SizedBox(
                          height: 80,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            children: [
                              if (_companyLogoUrl != null &&
                                  _companyLogoUrl!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: GestureDetector(
                                    onTap: () => _openGalleryPreview(0),
                                    child: Stack(
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          child: Image.network(
                                            _companyLogoUrl!,
                                            width: 76,
                                            height: 76,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        Positioned(
                                          left: 4,
                                          bottom: 4,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xBF0F172A),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: const Text(
                                              'Main',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              for (int idx = 0;
                                  idx < _companyGallery.length;
                                  idx++) ...[
                                Builder(
                                  builder: (ctx) {
                                    final item = _companyGallery[idx];
                                    final url =
                                        (item['url'] ?? '').toString().trim();
                                    final imgId =
                                        (item['id'] as num?)?.toInt();
                                    final previewIdx =
                                        (_companyLogoUrl != null &&
                                                _companyLogoUrl!.isNotEmpty)
                                            ? idx + 1
                                            : idx;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 10),
                                      child: GestureDetector(
                                        onTap: () =>
                                            _openGalleryPreview(previewIdx),
                                        child: Stack(
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              child: Image.network(
                                                url,
                                                width: 76,
                                                height: 76,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) =>
                                                    Container(
                                                  width: 76,
                                                  height: 76,
                                                  color:
                                                      const Color(0xFFE7ECF6),
                                                  child: const Icon(
                                                    Icons
                                                        .broken_image_outlined,
                                                    size: 20,
                                                    color: CompanyGlassTokens
                                                        .muted,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (imgId != null)
                                              Positioned(
                                                top: 4,
                                                right: 4,
                                                child: GestureDetector(
                                                  onTap: () =>
                                                      _deleteGalleryImage(
                                                    imgId,
                                                  ),
                                                  child: Container(
                                                    width: 22,
                                                    height: 22,
                                                    decoration:
                                                        const BoxDecoration(
                                                      color: Color(0xB80F172A),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(
                                                      Icons.close_rounded,
                                                      size: 13,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                              GestureDetector(
                                onTap: _isUploadingGallery
                                    ? null
                                    : _showGalleryPickerSheet,
                                child: Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    color: CompanyGlassTokens.softBlue,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: const Color(0xFFD6E3FA),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: _isUploadingGallery
                                      ? const Center(
                                          child: SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: CompanyGlassTokens.blue,
                                            ),
                                          ),
                                        )
                                      : const Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.add_rounded,
                                              size: 24,
                                              color: CompanyGlassTokens.blue,
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Add',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: CompanyGlassTokens.blue,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.business_rounded,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: hasCompanyName ? _companyName : 'Add company name',
                      subtitle: 'Business display name',
                      trailingPill: 'Edit',
                      onTap: () => _showEditDialog(
                        'Company Name',
                        _companyName,
                        'companyName',
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.phone_outlined,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: _companyPhone != 'Not set'
                          ? _companyPhone
                          : 'Add phone number',
                      subtitle: 'Primary contact number',
                      trailingPill: 'Edit',
                      onTap: () => _showEditDialog(
                        'Phone Number',
                        _companyPhone,
                        'companyPhone',
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.badge_outlined,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: _companyGst != 'Not set'
                          ? _companyGst
                          : 'Add GST Number',
                      subtitle: 'Used to receive supplier bills automatically',
                      trailingPill: _companyGst != 'Not set' ? 'Edit' : 'Add',
                      onTap: () => _showEditDialog(
                        'GST Number',
                        _companyGst,
                        'companyGstNumber',
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.category_outlined,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: _companyCategoryName != 'Not set'
                          ? _companyCategoryName
                          : 'Select store category',
                      subtitle: 'Shown on End User store finder',
                      trailingPill: _companyCategoryName != 'Not set' ? 'Change' : 'Select',
                      onTap: _showCategoryPickerSheet,
                    ),
                    const SizedBox(height: 22),

                    _sectionLabel('WORKSPACE & DATA'),
                    _buildDetailRow(
                      icon: Icons.receipt_long_rounded,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: 'Token history & passbook',
                      subtitle: 'Standard & Premium transactions',
                      onTap: () => _openTokenHistory(TokenType.standard),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.grid_view_rounded,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: 'My products',
                      subtitle: 'View and manage catalog items',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const MyProductsScreen(),
                          ),
                        );
                      },
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 58),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: CompanyGlassTokens.divider,
                      ),
                    ),
                    _buildDetailRow(
                      icon: Icons.search_rounded,
                      iconColor: CompanyGlassTokens.blue,
                      iconBg: CompanyGlassTokens.softBlue,
                      title: 'Frontlly finder',
                      subtitle: 'Discover stores and products',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (_) => HomeScreen(
                              userName: _displayName,
                              userEmail: _displayEmail,
                            ),
                          ),
                          (route) => false,
                        );
                      },
                    ),
                    const SizedBox(height: 22),

                    _sectionLabel('SECURITY'),
                    _buildDetailRow(
                      icon: Icons.lock_outline_rounded,
                      iconColor: CompanyGlassTokens.muted,
                      iconBg: const Color(0xFFE7ECF6),
                      title: 'Change password',
                      subtitle: 'Update account credentials',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ChangePasswordScreen(userEmail: _displayEmail),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    // Sign out glass pill card
                    GlassCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        LogoutDialog.show(context);
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(
                              color: CompanyGlassTokens.redSoft,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.logout_rounded,
                              color: CompanyGlassTokens.red,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sign out',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 15.5,
                                    weight: FontWeight.w700,
                                    color: CompanyGlassTokens.red,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'Log out of this company session',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 12.5,
                                    color: CompanyGlassTokens.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: CompanyGlassTokens.red,
                            size: 20,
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
      ),
    );
  }

  Widget _buildTokenWalletCard({
    required String eyebrow,
    required int balance,
    required String subtitle,
    required Color accentColor,
    required Color softBg,
    required VoidCallback onRecharge,
    required VoidCallback onHistory,
  }) {
    return GlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      onTap: onHistory,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 10.5,
                    weight: FontWeight.w800,
                    color: accentColor,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onHistory,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: softBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.history_rounded,
                    size: 16,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _formatWhole(balance),
              style: CompanyGlassTokens.textStyle(
                size: 27,
                weight: FontWeight.w800,
                color: CompanyGlassTokens.ink,
                height: 1.08,
                letterSpacing: -0.6,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: CompanyGlassTokens.textStyle(
              size: 12,
              color: CompanyGlassTokens.muted,
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: onRecharge,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                '+ Recharge',
                style: CompanyGlassTokens.textStyle(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Text(
        text,
        style: CompanyGlassTokens.textStyle(
          size: 11.5,
          weight: FontWeight.w800,
          color: CompanyGlassTokens.blue,
          letterSpacing: 0.7,
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    String? trailingPill,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 15.5,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (trailingPill != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFFFFF), Color(0xFFF1F5FD)],
                  ),
                  border: Border.all(color: Colors.white, width: 1.2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14141E3C),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  trailingPill,
                  style: CompanyGlassTokens.textStyle(
                    size: 13,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
              )
            else
              const Icon(
                Icons.chevron_right_rounded,
                color: CompanyGlassTokens.muted,
                size: 22,
              ),
          ],
        ),
      ),
    );
  }
}
