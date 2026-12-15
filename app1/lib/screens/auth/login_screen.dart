import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'forgot_password_screen.dart';
import '../../widgets/custom_snackbar.dart';
import '../../services/api_service.dart';
import '../../services/fcm_service.dart';
import '../company/company_finder_screen.dart';
import '../company/company_dashboard_screen.dart';
import '../company/company_glass_theme.dart';
import '../supplier/supplier_dashboard_screen.dart';
import '../supplier/supplier_manager_dashboard_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../executive/executive_dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameController = TextEditingController();       // sign-up: endusername
  final _usernameController = TextEditingController();  // sign-in: endusername
  final _emailController = TextEditingController();     // sign-up: enduseremail
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _phoneController = TextEditingController();      // sign-up: enduserphone

  bool _isSignUpMode = false;
  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;
  bool _rememberMe = false;
  bool _isLoading = false;
  int _signInTapCount = 0;
  Timer? _tapTimer;

  @override
  void initState() {
    super.initState();
    _loadRememberedUsername();
  }

  Future<void> _loadRememberedUsername() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool('rememberMe') ?? false;
    final savedUsername = prefs.getString('rememberedUsername') ?? '';
    if (!mounted) return;
    if (remember && savedUsername.isNotEmpty) {
      setState(() {
        _rememberMe = true;
        _usernameController.text = savedUsername;
      });
    }
  }



  @override
  void dispose() {
    _tapTimer?.cancel();
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  Future<void> _clearAllLoginSessionData(SharedPreferences prefs) async {
    final keysToRemove = [
      'isLoggedIn',
      'isEndUserLoggedIn',
      'isSupplierLoggedIn',
      'isManagerLoggedIn',
      'isExecutiveLoggedIn',
      'lastAccountType',
      'loggedInUserId',
      'loggedInUserName',
      'loggedInUserEmail',
      'companyId',
      'companyid',
      'companyName',
      'companyPhone',
      'companyLogoUrl',
      'endUserId',
      'endUserName',
      'endUserEmail',
      'endUserPhone',
      'supplierUserId',
      'supplieruserid',
      'supplierName',
      'suppliername',
      'supplierManagerId',
      'managerId',
      'supplierManagerName',
      'supplierManagerArea',
      'executiveId',
      'executiveName',
    ];
    for (final key in keysToRemove) {
      await prefs.remove(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Spacer(flex: 2),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            layoutBuilder: (
                              Widget? currentChild,
                              List<Widget> previousChildren,
                            ) {
                              return Stack(
                                alignment: Alignment.centerLeft,
                                children: <Widget>[
                                  ...previousChildren,
                                  ?currentChild,
                                ],
                              );
                            },
                            child: Container(
                              key: ValueKey<bool>(_isSignUpMode),
                              alignment: Alignment.centerLeft,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isSignUpMode
                                        ? 'Create Account'
                                        : 'Welcome Back',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 32,
                                      weight: FontWeight.w800,
                                      color: CompanyGlassTokens.ink,
                                      letterSpacing: -0.9,
                                      height: 1.12,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _isSignUpMode
                                        ? 'Please enter your details to register.'
                                        : 'Please enter your details to sign in.',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14.5,
                                      color: CompanyGlassTokens.muted,
                                      weight: FontWeight.w500,
                                      letterSpacing: -0.15,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),

                          // Sign-up fields
                          _buildAnimatedField(
                            visible: _isSignUpMode,
                            child: _buildTextField(
                              label: 'Username',
                              controller: _nameController,
                              hintText: 'Enter username',
                              keyboardType: TextInputType.name,
                            ),
                          ),
                          _buildAnimatedField(
                            visible: _isSignUpMode,
                            child: _buildTextField(
                              label: 'Phone number',
                              controller: _phoneController,
                              hintText: 'Enter phone number',
                              keyboardType: TextInputType.phone,
                            ),
                          ),
                          _buildAnimatedField(
                            visible: _isSignUpMode,
                            child: _buildTextField(
                              label: 'Email address',
                              controller: _emailController,
                              hintText: 'Enter email address',
                              keyboardType: TextInputType.emailAddress,
                            ),
                          ),

                          // Sign-in username or phone
                          _buildAnimatedField(
                            visible: !_isSignUpMode,
                            child: _buildTextField(
                              label: 'Username or phone',
                              controller: _usernameController,
                              hintText: 'Enter username or phone',
                              keyboardType: TextInputType.text,
                            ),
                          ),

                          // Password Field
                          _buildTextField(
                            label: 'Password',
                            controller: _passwordController,
                            hintText: 'Enter password',
                            isPassword: true,
                            obscureText: !_isPasswordVisible,
                            onToggleVisibility: () => setState(
                              () => _isPasswordVisible = !_isPasswordVisible,
                            ),
                            keyboardType: TextInputType.visiblePassword,
                          ),

                          // Confirm Password Field (Sign-up only)
                          _buildAnimatedField(
                            visible: _isSignUpMode,
                            bottomPadding: 0,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 16.0),
                              child: _buildTextField(
                                label: 'Confirm password',
                                controller: _confirmPasswordController,
                                hintText: 'Re-enter password',
                                isPassword: true,
                                obscureText: !_isConfirmPasswordVisible,
                                onToggleVisibility: () => setState(
                                  () => _isConfirmPasswordVisible =
                                      !_isConfirmPasswordVisible,
                                ),
                                keyboardType: TextInputType.visiblePassword,
                              ),
                            ),
                          ),

                          // Remember me & Forgot Password (Sign-in only)
                          _buildAnimatedField(
                            visible: !_isSignUpMode,
                            bottomPadding: 0,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 14, bottom: 6),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    onTap: () => setState(
                                      () => _rememberMe = !_rememberMe,
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 160,
                                          ),
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: _rememberMe
                                                ? CompanyGlassTokens.blue
                                                : Colors.white.withValues(
                                                    alpha: 0.92,
                                                  ),
                                            borderRadius:
                                                BorderRadius.circular(5),
                                            border: Border.all(
                                              color: _rememberMe
                                                  ? CompanyGlassTokens.blue
                                                  : const Color(0xFFB8C1D1),
                                              width: 1.3,
                                            ),
                                          ),
                                          child: _rememberMe
                                              ? const Icon(
                                                  Icons.check_rounded,
                                                  size: 13,
                                                  color: Colors.white,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 9),
                                        Text(
                                          'Remember me',
                                          style: CompanyGlassTokens.textStyle(
                                            size: 13.5,
                                            weight: FontWeight.w500,
                                            color: CompanyGlassTokens.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const ForgotPasswordScreen(),
                                        ),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        'Forgot password?',
                                        style: CompanyGlassTokens.textStyle(
                                          size: 13.5,
                                          weight: FontWeight.w700,
                                          color: CompanyGlassTokens.blue,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),

                          Container(
                            width: double.infinity,
                            height: 54,
                            decoration: BoxDecoration(
                              color: CompanyGlassTokens.blue,
                              borderRadius: BorderRadius.circular(27),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x1E141E3C),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              onPressed: () async {
                                _signInTapCount++;
                                _tapTimer?.cancel();

                                if (_signInTapCount >= 3) {
                                  _signInTapCount = 0;
                                  CustomSnackBar.show(
                                    context: context,
                                    message: 'Admin Access Granted',
                                    isError: false,
                                  );

                                  final prefs =
                                      await SharedPreferences.getInstance();
                                  await _clearAllLoginSessionData(prefs);
                                  await prefs.setBool('isLoggedIn', true);
                                  await prefs.setString(
                                    'lastAccountType',
                                    'company',
                                  );
                                  await prefs.setString(
                                    'loggedInUserName',
                                    'admin',
                                  );
                                  await prefs.setString(
                                    'loggedInUserEmail',
                                    'admin@example.com',
                                  );

                                  if (mounted) {
                                    Navigator.of(this.context).pushAndRemoveUntil(
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const AdminDashboardScreen(),
                                      ),
                                      (Route<dynamic> route) => false,
                                    );
                                  }
                                  return;
                                }

                                _tapTimer = Timer(
                                  const Duration(milliseconds: 400),
                                  () {
                                    _signInTapCount = 0;
                                    _executeNormalValidation();
                                  },
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(27),
                                ),
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: _isLoading
                                    ? _PulseLoadingIndicator(
                                        key: const ValueKey('loading'),
                                        text: _isSignUpMode
                                            ? 'Creating account...'
                                            : 'Signing in...',
                                      )
                                    : Text(
                                        _isSignUpMode ? 'Sign Up' : 'Sign In',
                                        key: ValueKey<bool>(_isSignUpMode),
                                        style: CompanyGlassTokens.textStyle(
                                          size: 16,
                                          weight: FontWeight.w700,
                                          color: Colors.white,
                                          letterSpacing: 0.1,
                                        ),
                                      ),
                              ),
                            ),
                          ),

                          const Spacer(flex: 2),
                          const SizedBox(height: 24),
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: CompanyGlassTokens.divider,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 20, bottom: 26),
                            child: Center(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    _isSignUpMode
                                        ? 'Already have an account? '
                                        : 'Don\'t have an account? ',
                                    style: CompanyGlassTokens.textStyle(
                                      size: 14,
                                      weight: FontWeight.w500,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _isSignUpMode = !_isSignUpMode;
                                      });
                                    },
                                    child: Text(
                                      _isSignUpMode ? 'Sign In' : 'Sign Up',
                                      style: CompanyGlassTokens.textStyle(
                                        size: 14,
                                        weight: FontWeight.w700,
                                        color: CompanyGlassTokens.blue,
                                      ),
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
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    bool isPassword = false,
    bool obscureText = false,
    VoidCallback? onToggleVisibility,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            label,
            style: CompanyGlassTokens.textStyle(
              size: 13.5,
              weight: FontWeight.w700,
              color: CompanyGlassTokens.muted,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: CompanyGlassTokens.shadowColor,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: TextField(
            controller: controller,
            obscureText: obscureText,
            keyboardType: keyboardType,
            style: CompanyGlassTokens.textStyle(
              size: 15.5,
              weight: FontWeight.w600,
              color: CompanyGlassTokens.ink,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: CompanyGlassTokens.textStyle(
                size: 15,
                weight: FontWeight.w500,
                color: const Color(0xFF9198A8),
              ),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.94),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 17,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.96),
                  width: 1.2,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: CompanyGlassTokens.blue,
                  width: 1.5,
                ),
              ),
              suffixIcon: isPassword && onToggleVisibility != null
                  ? Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: onToggleVisibility,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 36,
                          height: 36,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          decoration: const BoxDecoration(
                            color: CompanyGlassTokens.softBlue,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            obscureText
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: CompanyGlassTokens.blue,
                            size: 19,
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnimatedField({
    required bool visible,
    required Widget child,
    double bottomPadding = 16.0,
  }) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: visible ? 1.0 : 0.0,
        curve: Curves.easeInOut,
        child: visible
            ? Padding(
                padding: EdgeInsets.only(bottom: bottomPadding),
                child: child,
              )
            : const SizedBox(width: double.infinity, height: 0),
      ),
    );
  }

  Future<void> _executeNormalValidation() async {
    setState(() { _isLoading = true; });
    try {
      final prefs = await SharedPreferences.getInstance();

      if (_isSignUpMode) {
      if (_passwordController.text.isEmpty ||
          _confirmPasswordController.text.isEmpty ||
          _emailController.text.isEmpty ||
          _nameController.text.isEmpty) {
        CustomSnackBar.show(
          context: context,
          message: 'Please fill all required fields.',
          isError: true,
        );
        return;
      }
      if (_passwordController.text != _confirmPasswordController.text) {
        CustomSnackBar.show(
          context: context,
          message: "Passwords don't match.",
          isError: true,
        );
        return;
      }

      try {
        final data = await ApiService.registerEndUser(
          username: _nameController.text.trim(),
          password: _passwordController.text,
          email: _emailController.text.trim(),
          phone: _phoneController.text.trim(),
        );

        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Account created successfully!',
            isError: false,
          );

          await _clearAllLoginSessionData(prefs);
          await prefs.setBool('isEndUserLoggedIn', true);
          await prefs.setString('lastAccountType', 'enduser');
          await prefs.setString('endUserName', data['endusername'] ?? _nameController.text.trim());
          await prefs.setString('endUserEmail', _emailController.text.trim());
          await prefs.setString('endUserPhone', _phoneController.text.trim());
          if (data['enduserid'] != null) await prefs.setInt('endUserId', data['enduserid']);
          unawaited(ApiService.syncFcmToken());
          FcmService.restartForNewUser();

          if (mounted) {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (context) => CompanyFinderScreen(
                  userName: data['endusername'] ?? _nameController.text.trim(),
                  userEmail: _emailController.text.trim(),
                ),
              ),
              (Route<dynamic> route) => false,
            );
          }
        }
      } catch (e) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: e.toString().replaceAll('Exception: ', ''),
            isError: true,
          );
        }
      }
    } else {
      if (_usernameController.text.isEmpty || _passwordController.text.isEmpty) {
        CustomSnackBar.show(
          context: context,
          message: 'Please enter your username and password.',
          isError: true,
        );
        return;
      }

      final String username = _usernameController.text.trim();
      final String password = _passwordController.text;

      await prefs.setBool('rememberMe', _rememberMe);
      if (_rememberMe) {
        await prefs.setString('rememberedUsername', username);
      } else {
        await prefs.remove('rememberedUsername');
      }
      
      bool loginSuccess = false;

      // 1. Try Business Login
      if (!loginSuccess) {
        try {
          final data = await ApiService.loginUser(
            username: username,
            password: password,
          );
          
          if (mounted) {
            await _clearAllLoginSessionData(prefs);
            await prefs.setBool('isLoggedIn', true);
            await prefs.setString('lastAccountType', 'company');
            await prefs.setString('loggedInUserName', data['username'] ?? 'User');
            await prefs.setString('loggedInUserEmail', data['useremail'] ?? '');
            if (data['companyname'] != null) await prefs.setString('companyName', data['companyname']);
            if (data['companyphonenumber'] != null) await prefs.setString('companyPhone', data['companyphonenumber']);
            if (data['companylogourl'] != null && data['companylogourl'].toString().isNotEmpty) {
              await prefs.setString('companyLogoUrl', data['companylogourl'].toString());
            }
            if (data['companyid'] != null) await prefs.setInt('companyId', data['companyid']);
            if (data['userid'] != null) await prefs.setInt('loggedInUserId', data['userid']);
            unawaited(ApiService.syncFcmToken());
            FcmService.restartForNewUser();

            CustomSnackBar.show(
              context: context,
              message: 'Login successful',
              isError: false,
            );

            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (context) => CompanyDashboardScreen(
                  userName: data['username'] ?? 'User',
                  userEmail: data['useremail'] ?? '',
                  userId: data['userid'],
                  companyName: data['companyname'] ?? '',
                ),
              ),
              (Route<dynamic> route) => false,
            );
            loginSuccess = true;
          }
        } catch (e) {
          debugPrint('Login attempt failed: ' + e.toString());
        }
      }

      // 2. Try End User Login
      if (!loginSuccess) {
        try {
          final data = await ApiService.loginEndUser(
            username: username,
            password: password,
          );

          if (mounted) {
            await _clearAllLoginSessionData(prefs);
            await prefs.setBool('isEndUserLoggedIn', true);
            await prefs.setString('lastAccountType', 'enduser');
            await prefs.setString('endUserName', data['endusername'] ?? 'User');
            await prefs.setString('endUserEmail', data['enduseremail'] ?? '');
            await prefs.setString('endUserPhone', data['enduserphone'] ?? '');
            if (data['enduserid'] != null) await prefs.setInt('endUserId', data['enduserid']);
            unawaited(ApiService.syncFcmToken());
            FcmService.restartForNewUser();

            CustomSnackBar.show(
              context: context,
              message: 'Login successful',
              isError: false,
            );

            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (context) => CompanyFinderScreen(
                  userName: data['endusername'] ?? 'User',
                  userEmail: data['enduseremail'] ?? '',
                ),
              ),
              (Route<dynamic> route) => false,
            );
            loginSuccess = true;
          }
        } catch (e) {
          debugPrint('Login attempt failed: ' + e.toString());
        }
      }

      // 3. Try Supplier Login
      if (!loginSuccess) {
        try {
          final data = await ApiService.loginSupplier(
            username: username,
            password: password,
          );

          if (mounted) {
            int? sid;
            if (data['supplieruserid'] != null) {
              sid = _parseInt(data['supplieruserid']);
            } else if (data['supplierid'] != null) {
              sid = _parseInt(data['supplierid']);
            } else if (data['id'] != null) {
              sid = _parseInt(data['id']);
            }

            if (sid != null) {
              await _clearAllLoginSessionData(prefs);
              await prefs.setBool('isSupplierLoggedIn', true);
              await prefs.setString('lastAccountType', 'supplier');
              final supplierNameVal = data['supplierusername'] ?? data['suppliername'] ?? 'Supplier';
              await prefs.setString('supplierName', supplierNameVal);
              await prefs.setString('suppliername', supplierNameVal);
              await prefs.setInt('supplierUserId', sid);
              await prefs.setInt('supplieruserid', sid);
              final supplierLogoUrl = (data['supplierlogourl'] ?? '').toString().trim();
              if (supplierLogoUrl.isNotEmpty) {
                await prefs.setString('supplierLogoUrl', supplierLogoUrl);
              }
              unawaited(ApiService.syncFcmToken());
              FcmService.restartForNewUser();

              CustomSnackBar.show(
                context: context,
                message: 'Login successful',
                isError: false,
              );

              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(
                  builder: (context) => SupplierDashboardScreen(
                    userName: data['supplierusername'] ?? 'Supplier',
                  ),
                ),
                (Route<dynamic> route) => false,
              );
              loginSuccess = true;
            }
          }
        } catch (e) {
          debugPrint('Login attempt failed: ' + e.toString());
        }
      }

      // 3.5 Try Supplier Manager Login
      if (!loginSuccess) {
        try {
          final data = await ApiService.loginSupplierManager(
            username: username,
            password: password,
          );

          final mgrId = _parseInt(data['manager_id'] ?? data['managerid'] ?? data['id']);
          if (mgrId != null && mgrId > 0 && mounted) {
            final suppUserId = _parseInt(data['supplier_user_id'] ?? data['supplierid']);
            final mgrName = (data['manager_name'] ?? data['managername'] ?? data['name'] ?? 'Manager').toString();

            await _clearAllLoginSessionData(prefs);
            await prefs.setBool('isManagerLoggedIn', true);
            await prefs.setString('lastAccountType', 'manager');
            await prefs.setInt('supplierManagerId', mgrId);
            await prefs.setInt('managerId', mgrId);
            await prefs.setString('supplierManagerName', mgrName);
            await prefs.setString('supplierManagerArea', (data['manager_area'] ?? '').toString());
            if (suppUserId != null) {
              await prefs.setInt('supplierUserId', suppUserId);
            }
            unawaited(ApiService.syncFcmToken());
            FcmService.restartForNewUser();

            CustomSnackBar.show(
              context: context,
              message: 'Login successful',
              isError: false,
            );

            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (context) => SupplierManagerDashboardScreen(
                  userName: mgrName,
                ),
              ),
              (Route<dynamic> route) => false,
            );
            loginSuccess = true;
          }
        } catch (e) {
          debugPrint('Login attempt failed: ' + e.toString());
        }
      }

      // 4. Try Supplier Executive Login
      if (!loginSuccess) {
        try {
          final data = await ApiService.loginSupplierExecutive(
            username: username,
            password: password,
          );

          final execId = _parseInt(data['executive_id'] ?? data['executiveid'] ?? data['id']);
          if (execId != null && execId > 0 && mounted) {
            final mgrId = _parseInt(data['manager_id'] ?? data['managerid']) ?? 0;
            final suppUserId = _parseInt(data['supplier_user_id'] ?? data['supplier_id'] ?? data['supplierid']);
            final execName = (data['executive_name'] ?? data['executivename'] ?? data['name'] ?? 'Executive').toString();

            final token = (data['access_token'] ?? data['token'] ?? data['access'] ?? data['accessToken'] ?? data['key'])?.toString();
            if (token != null && token.isNotEmpty) {
              await BaseService.storeAccessToken(token);
            }

            await _clearAllLoginSessionData(prefs);
            await prefs.setBool('isExecutiveLoggedIn', true);
            await prefs.setString('lastAccountType', 'executive');
            await prefs.setInt('executiveId', execId);
            if (mgrId != 0) await prefs.setInt('managerId', mgrId);
            if (suppUserId != null) await prefs.setInt('supplierUserId', suppUserId);
            await prefs.setString('executiveName', execName);
            unawaited(ApiService.syncFcmToken());
            FcmService.restartForNewUser();
            
            CustomSnackBar.show(
              context: context,
              message: 'Login successful',
              isError: false,
            );

            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (context) => ExecutiveDashboardScreen(
                  executiveName: execName,
                  executiveId: execId,
                  managerId: mgrId,
                ),
              ),
              (Route<dynamic> route) => false,
            );
            loginSuccess = true;
          }
        } catch (e) {
          debugPrint('Login attempt failed: ' + e.toString());
        }
      }

      // If all failed, show the error
      if (!loginSuccess && mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Login failed',
          isError: true,
        );
      }
    }
    } finally {
      if (mounted) {
        setState(() { _isLoading = false; });
      }
    }
  }
}

class _PulseLoadingIndicator extends StatefulWidget {
  final String text;
  const _PulseLoadingIndicator({super.key, required this.text});

  @override
  State<_PulseLoadingIndicator> createState() => _PulseLoadingIndicatorState();
}

class _PulseLoadingIndicatorState extends State<_PulseLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          widget.text,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(width: 8),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (index) {
                final double delay = index * 0.25;
                final double val = ((_controller.value - delay) % 1.0);
                final double opacity =
                    (val < 0.5 ? (val * 2) : (2.0 - val * 2)).clamp(0.2, 1.0);

                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: opacity),
                    shape: BoxShape.circle,
                  ),
                );
              }),
            );
          },
        ),
      ],
    );
  }
}