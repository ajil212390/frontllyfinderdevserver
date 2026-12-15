import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/custom_snackbar.dart';
import 'auth/confirm_logout_screen.dart';
import 'auth/change_password_screen.dart';
import 'product/my_products_screen.dart';
import 'company/company_dashboard_screen.dart';
import 'company/company_finder_screen.dart';
import 'company/company_glass_theme.dart';
import 'order_history_screen.dart';
import 'ledger/enduser_store_bills_screen.dart';
import '../widgets/frontlly_coin_badge.dart';
import '../services/api_service.dart';
import 'wallet/token_history_screen.dart';

class ProfileScreen extends StatefulWidget {
  final String userName;
  final String userEmail;
  final bool fromHomeScreen;
  final bool showBackButton;

  const ProfileScreen({
    super.key,
    required this.userName,
    required this.userEmail,
    this.fromHomeScreen = true,
    this.showBackButton = true,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late String _displayName = widget.userName;
  late String _displayEmail = widget.userEmail;

  bool _isCompany = false;
  bool _isEndUser = false;
  bool _isSupplier = false;

  int _coinsBalance = 0;
  int _premiumTokensBalance = 0;
  bool _isVerifiedCustomer = true;
  int _completedOrdersCount = 0;
  int _enduserId = 0;
  int _companyId = 0;
  int _supplierId = 0;
  String? _companyLogoUrl;
  String? _supplierLogoUrl;
  bool _isUploadingSupplierLogo = false;

  @override
  void initState() {
    super.initState();
    _loadLoggedInUser();
  }

  /// Pulls the real signed-in identity out of SharedPreferences so the
  /// profile always reflects whoever is actually logged in — checking the
  /// company (`Users` table) session first, then the `enduser` session —
  /// rather than trusting only whatever was passed into the widget.
  Future<void> _loadLoggedInUser() async {
    final prefs = await SharedPreferences.getInstance();

    bool isCompanyLoggedIn = prefs.getBool('isLoggedIn') ?? false;
    bool isEndUserLoggedIn = prefs.getBool('isEndUserLoggedIn') ?? false;
    bool isSupplierLoggedIn = prefs.getBool('isSupplierLoggedIn') ?? false;
    bool isExecutiveLoggedIn = prefs.getBool('isExecutiveLoggedIn') ?? false;

    String? name;
    String? email;

    if (widget.userEmail == 'Supplier Account') {
      name = prefs.getString('supplierName') ?? widget.userName;
      email = widget.userEmail;
      isCompanyLoggedIn = false;
      isEndUserLoggedIn = false;
      isSupplierLoggedIn = true;
    } else if (widget.userEmail == 'Field Executive Account' || isExecutiveLoggedIn) {
      name = prefs.getString('executiveName') ?? widget.userName;
      email = 'Field Executive Account';
      isCompanyLoggedIn = false;
      isEndUserLoggedIn = false;
      isSupplierLoggedIn = false;
    } else if (isCompanyLoggedIn) {
      name = prefs.getString('loggedInUserName');
      email = prefs.getString('loggedInUserEmail');
    } else if (isEndUserLoggedIn) {
      name = prefs.getString('endUserName');
      email = prefs.getString('endUserEmail');
    } else if (isSupplierLoggedIn) {
      name = prefs.getString('supplierName');
      email = '';
    }

    final euId = prefs.getInt('endUserId') ?? prefs.getInt('userId') ?? prefs.getInt('enduserid') ?? 0;
    final compId = prefs.getInt('companyId') ?? prefs.getInt('companyid') ?? prefs.getInt('userId') ?? 0;
    final suppId = prefs.getInt('supplierUserId') ?? prefs.getInt('supplierId') ?? prefs.getInt('userId') ?? 0;
    final cachedLogoUrl =
        isCompanyLoggedIn ? prefs.getString('companyLogoUrl') : null;
    final cachedSupplierLogoUrl =
        isSupplierLoggedIn ? prefs.getString('supplierLogoUrl') : null;

    if (mounted) {
      setState(() {
        _isCompany = isCompanyLoggedIn;
        _isEndUser = isEndUserLoggedIn;
        _isSupplier = isSupplierLoggedIn;
        _enduserId = euId;
        _companyId = compId;
        _supplierId = suppId;
        _companyLogoUrl =
            (cachedLogoUrl != null && cachedLogoUrl.isNotEmpty)
                ? cachedLogoUrl
                : null;
        _supplierLogoUrl = (cachedSupplierLogoUrl != null &&
                cachedSupplierLogoUrl.isNotEmpty)
            ? cachedSupplierLogoUrl
            : null;
        _displayName = (name != null && name.isNotEmpty) ? name : _displayName;
        _displayEmail = (email != null && email.isNotEmpty) ? email : _displayEmail;
      });
    }

    if (isEndUserLoggedIn && euId > 0) {
      _fetchWallet(euId);
    } else if (isCompanyLoggedIn && compId > 0) {
      _fetchCompanyWallet(compId);
      _refreshCompanyLogo(compId, prefs);
    } else if (isSupplierLoggedIn && suppId > 0) {
      _fetchSupplierWallet(suppId);
      _refreshSupplierLogo(suppId, prefs);
    }
  }

  Future<void> _refreshCompanyLogo(
      int compId, SharedPreferences prefs) async {
    final details = await CompanyService.fetchCompanyById(compId);
    if (details == null || !mounted) return;
    final logoUrl = (details['companylogourl'] ?? '').toString().trim();
    if (logoUrl.isNotEmpty) {
      await prefs.setString('companyLogoUrl', logoUrl);
    } else {
      await prefs.remove('companyLogoUrl');
    }
    if (mounted) {
      setState(() {
        _companyLogoUrl = logoUrl.isNotEmpty ? logoUrl : null;
      });
    }
  }

  Future<void> _refreshSupplierLogo(
      int suppId, SharedPreferences prefs) async {
    final details = await ApiService.fetchSupplierProfile(supplierUserId: suppId);
    if (details == null || !mounted) return;
    final logoUrl = (details['supplierlogourl'] ?? '').toString().trim();
    if (logoUrl.isNotEmpty) {
      await prefs.setString('supplierLogoUrl', logoUrl);
    } else {
      await prefs.remove('supplierLogoUrl');
    }
    if (mounted) {
      setState(() {
        _supplierLogoUrl = logoUrl.isNotEmpty ? logoUrl : null;
      });
    }
  }

  Future<void> _pickAndUploadSupplierLogo(ImageSource source) async {
    if (_isUploadingSupplierLogo) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1024,
      );
      if (picked == null) return;
      if (mounted) setState(() => _isUploadingSupplierLogo = true);
      final prefs = await SharedPreferences.getInstance();
      final resp = await ApiService.updateSupplierProfile(
        supplierUserId: _supplierId > 0 ? _supplierId : null,
        logoFilePath: picked.path,
      );
      final newLogoUrl = (resp['supplierlogourl'] ?? '').toString().trim();
      if (newLogoUrl.isNotEmpty) {
        await prefs.setString('supplierLogoUrl', newLogoUrl);
      }
      if (mounted) {
        setState(() {
          _supplierLogoUrl =
              newLogoUrl.isNotEmpty ? newLogoUrl : _supplierLogoUrl;
          _isUploadingSupplierLogo = false;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Supplier profile picture updated!',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingSupplierLogo = false);
        CustomSnackBar.show(
          context: context,
          message: 'Failed to upload photo: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _removeSupplierLogo() async {
    if (_isUploadingSupplierLogo) return;
    if (mounted) setState(() => _isUploadingSupplierLogo = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await ApiService.updateSupplierProfile(
        supplierUserId: _supplierId > 0 ? _supplierId : null,
        removeLogo: true,
      );
      await prefs.remove('supplierLogoUrl');
      if (mounted) {
        setState(() {
          _supplierLogoUrl = null;
          _isUploadingSupplierLogo = false;
        });
        CustomSnackBar.show(
          context: context,
          message: 'Profile picture removed.',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingSupplierLogo = false);
        CustomSnackBar.show(
          context: context,
          message: 'Failed to remove photo: $e',
          isError: true,
        );
      }
    }
  }

  void _showSupplierPhotoOptions() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final bottomInset = MediaQuery.of(sheetCtx).padding.bottom;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD5DCE8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Supplier Profile Picture',
                style: CompanyGlassTokens.textStyle(
                  size: 18,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: CompanyGlassTokens.blue,
                ),
                title: Text(
                  'Choose from gallery',
                  style: CompanyGlassTokens.textStyle(
                    size: 15,
                    weight: FontWeight.w700,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _pickAndUploadSupplierLogo(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_camera_outlined,
                  color: CompanyGlassTokens.blue,
                ),
                title: Text(
                  'Take photo',
                  style: CompanyGlassTokens.textStyle(
                    size: 15,
                    weight: FontWeight.w700,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _pickAndUploadSupplierLogo(ImageSource.camera);
                },
              ),
              if (_supplierLogoUrl != null && _supplierLogoUrl!.isNotEmpty)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: CompanyGlassTokens.red,
                  ),
                  title: Text(
                    'Remove photo',
                    style: CompanyGlassTokens.textStyle(
                      size: 15,
                      weight: FontWeight.w700,
                      color: CompanyGlassTokens.red,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _removeSupplierLogo();
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _fetchCompanyWallet(int compId) async {
    if (compId <= 0) return;
    try {
      final standardBal = await WalletService.getBalance(
        role: UserRole.company,
        id: compId,
        tokenType: TokenType.standard,
      );
      final premiumBal = await WalletService.getBalance(
        role: UserRole.company,
        id: compId,
        tokenType: TokenType.premium,
      );
      if (mounted) {
        setState(() {
          _coinsBalance = standardBal;
          _premiumTokensBalance = premiumBal;
        });
      }
    } catch (e) {
      debugPrint('Error fetching company wallet: $e');
    }
  }

  Future<void> _fetchSupplierWallet(int suppId) async {
    if (suppId <= 0) return;
    try {
      final standardBal = await WalletService.getBalance(
        role: UserRole.supplier,
        id: suppId,
        tokenType: TokenType.standard,
      );
      final premiumBal = await WalletService.getBalance(
        role: UserRole.supplier,
        id: suppId,
        tokenType: TokenType.premium,
      );
      if (mounted) {
        setState(() {
          _coinsBalance = standardBal;
          _premiumTokensBalance = premiumBal;
        });
      }
    } catch (e) {
      debugPrint('Error fetching supplier wallet: $e');
    }
  }

  Future<void> _fetchWallet(int euId) async {
    if (euId <= 0) return;
    try {
      final data = await ApiService.fetchEndUserWallet(euId);
      if (data != null && mounted) {
        setState(() {
          _coinsBalance = (data['coins_balance'] as num?)?.toInt() ?? _coinsBalance;
          _isVerifiedCustomer = data['is_verified_customer'] == true || data['is_verified_customer'] == 1;
          _completedOrdersCount = (data['completed_orders_count'] as num?)?.toInt() ?? _completedOrdersCount;
        });
      }
    } catch (e) {
      debugPrint('Error fetching wallet: $e');
    }
  }

  void _showRechargeModal(BuildContext context) {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.enduser,
      id: _enduserId,
      currentBalance: _coinsBalance,
      tokenType: TokenType.standard,
      onSuccess: (newBalance, amount) {
        if (mounted) {
          setState(() => _coinsBalance = newBalance);
        }
      },
    );
  }

  void _showCompanyStandardRechargeModal(BuildContext context) {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.company,
      id: _companyId,
      currentBalance: _coinsBalance,
      tokenType: TokenType.standard,
      onSuccess: (newBalance, amount) {
        if (mounted) {
          setState(() => _coinsBalance = newBalance);
        }
      },
    );
  }

  void _showCompanyPremiumRechargeModal(BuildContext context) {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.company,
      id: _companyId,
      currentBalance: _premiumTokensBalance,
      tokenType: TokenType.premium,
      onSuccess: (newBalance, amount) {
        if (mounted) {
          setState(() => _premiumTokensBalance = newBalance);
        }
      },
    );
  }

  void _showSupplierStandardRechargeModal(BuildContext context) {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.supplier,
      id: _supplierId,
      currentBalance: _coinsBalance,
      tokenType: TokenType.standard,
      onSuccess: (newBalance, amount) {
        if (mounted) {
          setState(() => _coinsBalance = newBalance);
        }
      },
    );
  }

  void _showSupplierPremiumRechargeModal(BuildContext context) {
    FrontllyRechargeModal.show(
      context,
      role: UserRole.supplier,
      id: _supplierId,
      currentBalance: _premiumTokensBalance,
      tokenType: TokenType.premium,
      onSuccess: (newBalance, amount) {
        if (mounted) {
          setState(() => _premiumTokensBalance = newBalance);
        }
      },
    );
  }

  void _showNavigationConfirmation(BuildContext context, bool fromHomeScreen) {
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
              Text(
                fromHomeScreen ? 'Switch to Company Dashboard' : 'Switch to Product Finder',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 12),
              Text(
                fromHomeScreen
                    ? 'Are you sure you want to go to the Company Dashboard?'
                    : 'Are you sure you want to go to the Product Finder?',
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
                      Navigator.pop(ctx); // close dialog
                      
                      final prefs = await SharedPreferences.getInstance();
                      
                      if (fromHomeScreen) {
                        // Navigate to Company Dashboard
                        final userId = prefs.getInt('loggedInUserId') ?? 0;
                        final companyName = prefs.getString('companyName') ?? '';
                        
                        if (mounted) {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(
                              builder: (context) => CompanyDashboardScreen(
                                userName: _displayName,
                                userEmail: _displayEmail,
                                userId: userId,
                                companyName: companyName,
                              ),
                            ),
                            (Route<dynamic> route) => false,
                          );
                        }
                      } else {
                        // Navigate to Company Finder
                        if (mounted) {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(
                              builder: (context) => CompanyFinderScreen(
                                userName: _displayName,
                                userEmail: _displayEmail,
                              ),
                            ),
                            (Route<dynamic> route) => false,
                          );
                        }
                      }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0EA5E9),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Confirm', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

  String _formatWhole(int value) {
    return formatInr(value.toDouble()).replaceFirst('₹', '');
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
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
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

  Widget _buildRowDivider() {
    return const Padding(
      padding: EdgeInsets.only(left: 58),
      child: Divider(
        height: 1,
        thickness: 1,
        color: CompanyGlassTokens.divider,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final headlineName =
        _displayName.isNotEmpty ? _displayName : 'Your Account';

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
                    // Clean Header matching Company Profile & Messages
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

                    // Profile Identity Card (clean circular avatar matching Company Profile)
                    BlendedProfileIdentityCard(
                      headlineName: headlineName,
                      secondaryLine:
                          _displayEmail.isNotEmpty ? _displayEmail : null,
                      badgeText: _isEndUser
                          ? (_isVerifiedCustomer
                              ? 'Verified customer · $_completedOrdersCount orders'
                              : '$_completedOrdersCount orders completed')
                          : null,
                      badgeBgColor: _isVerifiedCustomer
                          ? CompanyGlassTokens.softBlue
                          : const Color(0xFFEDF0F7),
                      badgeTextColor: _isVerifiedCustomer
                          ? CompanyGlassTokens.blue
                          : CompanyGlassTokens.muted,
                      imageUrl: _isCompany
                          ? _companyLogoUrl
                          : (_isSupplier ? _supplierLogoUrl : null),
                      isUploading: _isSupplier && _isUploadingSupplierLogo,
                      onEditPhoto:
                          _isSupplier ? _showSupplierPhotoOptions : null,
                      useCircularAvatar: true,
                    ),
                    const SizedBox(height: 14),

                    // Token Wallets
                    if (_isEndUser) ...[
                      _buildTokenWalletCard(
                        eyebrow: 'FRONTLLY TOKENS',
                        balance: _coinsBalance,
                        subtitle: _isVerifiedCustomer
                            ? 'Standard wallet · Verified customer'
                            : 'Standard token balance',
                        accentColor: CompanyGlassTokens.blue,
                        softBg: CompanyGlassTokens.softBlue,
                        onRecharge: () => _showRechargeModal(context),
                        onHistory: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TokenHistoryScreen(
                                role: UserRole.enduser,
                                userId: _enduserId,
                                userName: _displayName,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 22),
                    ] else if (_isCompany) ...[
                      Row(
                        children: [
                          Expanded(
                            child: _buildTokenWalletCard(
                              eyebrow: 'STORE TOKENS',
                              balance: _coinsBalance,
                              subtitle: 'Standard balance',
                              accentColor: CompanyGlassTokens.blue,
                              softBg: CompanyGlassTokens.softBlue,
                              onRecharge: () =>
                                  _showCompanyStandardRechargeModal(context),
                              onHistory: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TokenHistoryScreen(
                                      role: UserRole.company,
                                      userId: _companyId,
                                      userName: _displayName,
                                      initialTokenType: TokenType.standard,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTokenWalletCard(
                              eyebrow: 'PREMIUM B2B',
                              balance: _premiumTokensBalance,
                              subtitle: 'Due extensions',
                              accentColor: const Color(0xFFC25710),
                              softBg: const Color(0xFFFFF3E6),
                              onRecharge: () =>
                                  _showCompanyPremiumRechargeModal(context),
                              onHistory: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TokenHistoryScreen(
                                      role: UserRole.company,
                                      userId: _companyId,
                                      userName: _displayName,
                                      initialTokenType: TokenType.premium,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                    ] else if (_isSupplier) ...[
                      Row(
                        children: [
                          Expanded(
                            child: _buildTokenWalletCard(
                              eyebrow: 'SUPPLIER TOKENS',
                              balance: _coinsBalance,
                              subtitle: 'Standard balance',
                              accentColor: CompanyGlassTokens.blue,
                              softBg: CompanyGlassTokens.softBlue,
                              onRecharge: () =>
                                  _showSupplierStandardRechargeModal(context),
                              onHistory: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TokenHistoryScreen(
                                      role: UserRole.supplier,
                                      userId: _supplierId,
                                      userName: _displayName,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTokenWalletCard(
                              eyebrow: 'PREMIUM B2B',
                              balance: _premiumTokensBalance,
                              subtitle: 'Earned extensions',
                              accentColor: const Color(0xFFC25710),
                              softBg: const Color(0xFFFFF3E6),
                              onRecharge: () =>
                                  _showSupplierPremiumRechargeModal(context),
                              onHistory: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TokenHistoryScreen(
                                      role: UserRole.supplier,
                                      userId: _supplierId,
                                      userName: _displayName,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                    ],

                    if (_isCompany) ...[
                      _sectionLabel('WORKSPACE & DATA'),
                      _buildDetailRow(
                        icon: Icons.receipt_long_rounded,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: 'Token passbook & history',
                        subtitle: 'Standard & Premium transactions',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TokenHistoryScreen(
                                role: UserRole.company,
                                userId: _companyId,
                                userName: _displayName,
                              ),
                            ),
                          );
                        },
                      ),
                      _buildRowDivider(),
                      _buildDetailRow(
                        icon: Icons.grid_view_rounded,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: 'My products',
                        subtitle: 'View and manage catalog items',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MyProductsScreen(),
                            ),
                          );
                        },
                      ),
                      _buildRowDivider(),
                      _buildDetailRow(
                        icon: widget.fromHomeScreen
                            ? Icons.dashboard_rounded
                            : Icons.search_rounded,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: widget.fromHomeScreen
                            ? 'Company dashboard'
                            : 'Product finder',
                        subtitle: widget.fromHomeScreen
                            ? 'Switch back to company workspace'
                            : 'Discover stores and products',
                        onTap: () => _showNavigationConfirmation(
                          context,
                          widget.fromHomeScreen,
                        ),
                      ),
                      const SizedBox(height: 22),
                    ],

                    if (_isSupplier) ...[
                      _sectionLabel('WORKSPACE & DATA'),
                      _buildDetailRow(
                        icon: Icons.receipt_long_rounded,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: 'Token earnings & history',
                        subtitle: 'Track gained tokens from company commitments',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TokenHistoryScreen(
                                role: UserRole.supplier,
                                userId: _supplierId,
                                userName: _displayName,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 22),
                    ],

                    if (_isEndUser) ...[
                      _sectionLabel('MY DATA'),
                      _buildDetailRow(
                        icon: Icons.history_rounded,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: 'Token passbook & history',
                        subtitle: 'View standard token transactions and recharges',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TokenHistoryScreen(
                                role: UserRole.enduser,
                                userId: _enduserId,
                                userName: _displayName,
                              ),
                            ),
                          );
                        },
                      ),
                      _buildRowDivider(),
                      _buildDetailRow(
                        icon: Icons.receipt_long_rounded,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: 'Store bills & outstanding',
                        subtitle: 'View your live bills and summary across stores',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => EndUserStoreBillsScreen(
                                userName: _displayName,
                                userEmail: _displayEmail,
                              ),
                            ),
                          );
                        },
                      ),
                      _buildRowDivider(),
                      _buildDetailRow(
                        icon: Icons.shopping_bag_outlined,
                        iconColor: CompanyGlassTokens.blue,
                        iconBg: CompanyGlassTokens.softBlue,
                        title: 'Order history',
                        subtitle: 'Track all your past and active orders',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const OrderHistoryScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 22),
                    ],

                    _sectionLabel('SECURITY'),
                    _buildDetailRow(
                      icon: Icons.lock_outline_rounded,
                      iconColor: CompanyGlassTokens.muted,
                      iconBg: const Color(0xFFE7ECF6),
                      title: 'Change password',
                      subtitle: 'Update account credentials',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChangePasswordScreen(
                              userEmail: _displayEmail,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    // Sign out glass pill card matching CompanyProfileScreen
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
                                  'Sign out securely from this device',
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
}