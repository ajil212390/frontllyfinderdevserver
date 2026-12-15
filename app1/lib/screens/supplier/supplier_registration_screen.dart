import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/app_back_button.dart';

class SupplierRegistrationScreen extends StatefulWidget {
  final String? initialSearchQuery;
  final int? companyUserId;
  final Map<String, dynamic>? prefillSupplier; // pre-fill from unregistered local supplier

  const SupplierRegistrationScreen({
    super.key,
    this.initialSearchQuery,
    this.companyUserId,
    this.prefillSupplier,
  });

  @override
  State<SupplierRegistrationScreen> createState() => _SupplierRegistrationScreenState();
}

class _SupplierRegistrationScreenState extends State<SupplierRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  
  final _phoneController = TextEditingController();
  final _gstController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _coordinatesController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _isFetchingLocation = false;

  // Reference supplier from company ledger
  Map<String, dynamic>? _referenceSupplier;
  bool _isSearchingReference = false;
  bool _isDismissed = false;
  String _lastCheckedPhone = '';
  String _lastCheckedGst = '';
  
  @override
  void initState() {
    super.initState();

    _phoneController.addListener(_onPhoneOrGstChanged);
    _gstController.addListener(_onPhoneOrGstChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialSearchQuery != null && widget.initialSearchQuery!.isNotEmpty) {
        final q = widget.initialSearchQuery!.trim();
        if (_isValidPhone(q)) {
          _phoneController.text = q;
        } else if (_isValidGst(q)) {
          _gstController.text = q;
        }
        _checkReferenceSupplier(
          phone: _isValidPhone(q) ? q : null,
          gstn: _isValidGst(q) ? q : null,
        );
      }
    });
  }

  void _onPhoneOrGstChanged() {
    final p = _phoneController.text.trim();
    final g = _gstController.text.trim();
    if (_isValidPhone(p) && p != _lastCheckedPhone) {
      _lastCheckedPhone = p;
      _checkReferenceSupplier(phone: p);
    } else if (_isValidGst(g) && g != _lastCheckedGst) {
      _lastCheckedGst = g;
      _checkReferenceSupplier(gstn: g);
    }
  }

  Future<void> _checkReferenceSupplier({String? phone, String? gstn}) async {
    final p = phone?.trim();
    final g = gstn?.trim();
    final validPhone = p != null && _isValidPhone(p);
    final validGst = g != null && _isValidGst(g);

    if (!validPhone && !validGst) return;

    if (mounted) setState(() => _isSearchingReference = true);
    try {
      final result = await ApiService.searchLocalSupplier(
        phone: validPhone ? p : null,
        gstn: validGst ? g : null,
        companyUserId: widget.companyUserId,
      );
      if (mounted) {
        setState(() {
          if (result != null && result['isconnected'] == false) {
            _referenceSupplier = result;
            _isDismissed = false;
          } else {
            _referenceSupplier = null;
          }
          _isSearchingReference = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearchingReference = false);
    }
  }

  void _applyReferenceSupplier() {
    if (_referenceSupplier == null) return;
    HapticFeedback.mediumImpact();
    final s = _referenceSupplier!;
    final name = (s['name'] ?? '').toString();
    final phone = (s['phone'] ?? '').toString();
    final gst = (s['gst_number'] ?? '').toString();
    final email = (s['email'] ?? '').toString();
    final address = (s['address'] ?? '').toString();
    final coords = (s['location_coordinates'] ?? '').toString();

    setState(() {
      if (name.isNotEmpty) _nameController.text = name;
      if (phone.isNotEmpty) _phoneController.text = phone;
      if (gst.isNotEmpty) _gstController.text = gst;
      if (email.isNotEmpty) _emailController.text = email;
      if (address.isNotEmpty) _addressController.text = address;
      if (coords.isNotEmpty) _coordinatesController.text = coords;
      _referenceSupplier = null; // Disappears from the screen on tap
      _isDismissed = true;
    });

    CustomSnackBar.show(
      context: context,
      message: 'Details auto-filled from $name!',
      isError: false,
    );
  }

  @override
  void dispose() {
    _phoneController.removeListener(_onPhoneOrGstChanged);
    _gstController.removeListener(_onPhoneOrGstChanged);
    _phoneController.dispose();
    _gstController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _coordinatesController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool _isValidPhone(String value) {
    return value.length == 10 && RegExp(r'^\d{10}$').hasMatch(value);
  }

  bool _isValidGst(String value) {
    return value.length == 15 && RegExp(r'^[0-9A-Za-z]{15}$').hasMatch(value);
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isFetchingLocation = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Location services are disabled. Please enable GPS.',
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

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: 'Location permission permanently denied. Please enable in settings.',
            isError: true,
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

      setState(() {
        _coordinatesController.text =
            '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
      });

      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'GPS Coordinates captured successfully!',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Failed to get location: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isFetchingLocation = false);
    }
  }



  void _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final response = await ApiService.onboardSupplier({
        'username': _usernameController.text.trim(),
        'password': _passwordController.text.trim(),
        'name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
        'gst_number': _gstController.text.trim(),
        'email': _emailController.text.trim(),
        'location_coordinates': _coordinatesController.text.trim().isNotEmpty
            ? _coordinatesController.text.trim()
            : null,
        'companyid': widget.companyUserId,
        'userid': widget.companyUserId,
      });

      if (mounted) {
        final supplierId = response['supplierid'] ?? response['supplier_id'] ?? response['supplier_user_id'] ?? response['id'];
        if (supplierId != null || response['success'] == true) {
          _showSuccessPopup(_usernameController.text.trim(), _passwordController.text.trim());
        } else {
          CustomSnackBar.show(
            context: context,
            message: 'Failed to extract supplier ID from response',
            isError: true,
          );
          Navigator.pop(context, true);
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
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessPopup(String username, String password) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            Navigator.pop(ctx);
            Navigator.pop(context, true);
          },
          child: _AnimatedSuccessSheet(
            username: username,
            password: password,
            onDone: () {
              Navigator.pop(ctx);
              Navigator.pop(context, true);
            },
            onShareSms: () => _shareViaSms(username, password),
            onShareWhatsapp: () => _shareViaWhatsapp(username, password),
            onShareOther: () => _shareViaOther(username, password),
            credentialRow: _credentialRow,
            shareBtn: _shareBtn,
          ),
        );
      },
    );
  }

  Widget _credentialRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, fontWeight: FontWeight.w600)),
        Text(value, style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _shareBtn(IconData icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  String _buildMessage(String username, String password) {
    return 'Welcome to our platform! 🚀\n\nYou have been registered as a supplier.\nPlease download the app and login with:\n\nUsername: $username\nPassword: $password\n\nLooking forward to doing business with you!';
  }

  void _shareViaSms(String username, String password) async {
    final msg = _buildMessage(username, password);
    final phone = _phoneController.text;
    final Uri smsUri = Uri(scheme: 'sms', path: phone, queryParameters: {'body': msg});
    try {
      await launchUrl(smsUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) CustomSnackBar.show(context: context, message: 'Could not open SMS app', isError: true);
    }
  }

  void _shareViaWhatsapp(String username, String password) async {
    final msg = _buildMessage(username, password);
    final phone = _phoneController.text;
    final cleanPhone = phone.startsWith('+') ? phone.substring(1) : '91$phone';
    final Uri whatsappUri = Uri.parse('https://wa.me/$cleanPhone?text=${Uri.encodeComponent(msg)}');
    try {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) CustomSnackBar.show(context: context, message: 'Could not open WhatsApp', isError: true);
    }
  }

  void _shareViaOther(String username, String password) {
    Share.share(_buildMessage(username, password));
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0EA5E9)),
                ),
              )
            : CustomScrollView(
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, topInset + 16, 16, 12),
                      child: Row(
                        children: [
                          const AppBackButton(),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Supplier Registration',
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: -0.6,
                                    height: 1.1,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Register a new supplier network',
                                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
                    sliver: SliverToBoxAdapter(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_isSearchingReference) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                margin: const EdgeInsets.only(bottom: 16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: const Row(
                                  children: [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0EA5E9)),
                                    ),
                                    SizedBox(width: 10),
                                    Text('Checking company records...', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                                  ],
                                ),
                              ),
                            ] else if (_referenceSupplier != null && !_isDismissed) ...[
                              _buildReferenceCard(),
                              const SizedBox(height: 16),
                            ],

                            _buildSectionCard(
                              title: 'Business Details',
                              children: [
                                _buildPremiumTextField(
                                  controller: _nameController,
                                  label: 'Supplier Name',
                                  icon: Icons.storefront_rounded,
                                  validator: (v) => v!.isEmpty ? 'Enter supplier name' : null,
                                ),
                                const SizedBox(height: 16),
                                _buildPremiumTextField(
                                  controller: _phoneController,
                                  label: 'Phone Number',
                                  icon: Icons.phone_rounded,
                                  prefixText: '+91 ',
                                  keyboardType: TextInputType.phone,
                                  maxLength: 10,
                                  validator: (v) => v!.length != 10 ? 'Enter 10 digit phone number' : null,
                                ),
                                const SizedBox(height: 16),
                                _buildPremiumTextField(
                                  controller: _gstController,
                                  label: 'GST Number',
                                  icon: Icons.receipt_long_rounded,
                                  maxLength: 15,
                                  textCapitalization: TextCapitalization.characters,
                                ),
                                const SizedBox(height: 16),
                                _buildPremiumTextField(
                                  controller: _emailController,
                                  label: 'Email Address (Optional)',
                                  icon: Icons.email_rounded,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                                const SizedBox(height: 16),
                                _buildPremiumTextField(
                                  controller: _addressController,
                                  label: 'Full Address',
                                  icon: Icons.location_on_rounded,
                                  maxLines: 2,
                                ),
                                const SizedBox(height: 16),
                                _buildPremiumTextField(
                                  controller: _coordinatesController,
                                  label: 'Coordinates (e.g. 10.513205, 76.197028)',
                                  icon: Icons.pin_drop_rounded,
                                  suffixIcon: _isFetchingLocation
                                      ? const Padding(
                                          padding: EdgeInsets.all(12.0),
                                          child: SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Color(0xFF0EA5E9),
                                            ),
                                          ),
                                        )
                                      : IconButton(
                                          icon: const Icon(Icons.my_location_rounded, color: Color(0xFF0EA5E9)),
                                          tooltip: 'Capture Current GPS Coordinates',
                                          onPressed: _getCurrentLocation,
                                        ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            _buildSectionCard(
                              title: 'Security & Credentials',
                              children: [
                                _buildPremiumTextField(
                                  controller: _usernameController,
                                  label: 'Username',
                                  icon: Icons.person_rounded,
                                  validator: (v) => v!.isEmpty ? 'Enter username' : null,
                                ),
                                const SizedBox(height: 16),
                                _buildPremiumTextField(
                                  controller: _passwordController,
                                  label: 'Password',
                                  icon: Icons.lock_rounded,
                                  obscureText: true,
                                  validator: (v) => v!.isEmpty ? 'Enter password' : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 36),
                            _buildSubmitButton(),
                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildReferenceCard() {
    final s = _referenceSupplier!;
    final name = (s['name'] ?? 'Supplier').toString();
    final phone = (s['phone'] ?? '').toString();
    final gst = (s['gst_number'] ?? '').toString();
    final address = (s['address'] ?? '').toString();

    String refLabel;
    if (_lastCheckedGst.isNotEmpty && _lastCheckedGst == gst) {
      refLabel = 'Reference: GST ($gst)';
    } else if (_lastCheckedPhone.isNotEmpty && _lastCheckedPhone == phone) {
      refLabel = 'Reference: Phone (+91 $phone)';
    } else if (gst.isNotEmpty) {
      refLabel = 'Reference: GST ($gst)';
    } else if (phone.isNotEmpty) {
      refLabel = 'Reference: Phone (+91 $phone)';
    } else {
      refLabel = 'Reference: Ledger Record';
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFBAE6FD),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _applyReferenceSupplier,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: Reference Badge + dismiss button
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        refLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0284C7),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => setState(() {
                        _referenceSupplier = null;
                        _isDismissed = true;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.04),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF64748B)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Name & details with standard profile avatar (light blue bg + blue letter)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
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
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (phone.isNotEmpty || gst.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                if (phone.isNotEmpty)
                                  Text(
                                    '+91 $phone',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                if (phone.isNotEmpty && gst.isNotEmpty)
                                  const Text('•', style: TextStyle(color: Color(0xFF94A3B8))),
                                if (gst.isNotEmpty)
                                  Text(
                                    gst,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                              ],
                            ),
                          if (address.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              address,
                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Tap to Auto-fill Pill Button (Left lighter blue to right darker blue gradient, no glow)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.touch_app_rounded, color: Colors.white, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Tap to Auto-fill Details',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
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

  Widget _buildSectionCard({required String title, required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _submit,
          borderRadius: BorderRadius.circular(16),
          child: const Center(
            child: Text(
              'Complete Onboarding',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }



  Widget _buildPremiumTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? prefixText,
    TextInputType? keyboardType,
    int? maxLength,
    int maxLines = 1,
    bool obscureText = false,
    String? Function(String?)? validator,
    TextCapitalization textCapitalization = TextCapitalization.none,
    Widget? suffixIcon,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      maxLines: maxLines,
      obscureText: obscureText,
      validator: validator,
      textCapitalization: textCapitalization,
      enableSuggestions: false,
      autofillHints: null,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
      decoration: InputDecoration(
        hintText: label,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500, fontSize: 15),
        prefixText: prefixText,
        prefixStyle: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 15),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 18, right: 12),
          child: Icon(icon, color: const Color(0xFF94A3B8), size: 22),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        counterText: '',
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF0EA5E9), width: 2.0),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 2.0),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      ),
    );
  }
}

// ─── Animated Success Bottom Sheet ────────────────────────────────────────────

class _AnimatedSuccessSheet extends StatefulWidget {
  final String username;
  final String password;
  final VoidCallback onDone;
  final VoidCallback onShareSms;
  final VoidCallback onShareWhatsapp;
  final VoidCallback onShareOther;
  final Widget Function(String, String) credentialRow;
  final Widget Function(IconData, String, Color, VoidCallback) shareBtn;

  const _AnimatedSuccessSheet({
    required this.username,
    required this.password,
    required this.onDone,
    required this.onShareSms,
    required this.onShareWhatsapp,
    required this.onShareOther,
    required this.credentialRow,
    required this.shareBtn,
  });

  @override
  State<_AnimatedSuccessSheet> createState() => _AnimatedSuccessSheetState();
}

class _AnimatedSuccessSheetState extends State<_AnimatedSuccessSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _iconScale;
  late final Animation<double> _iconRotate;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _cardFade;
  late final Animation<Offset> _cardSlide;
  late final Animation<double> _shareFade;
  late final Animation<Offset> _shareSlide;
  late final Animation<double> _btnFade;
  late final Animation<Offset> _btnSlide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _iconScale = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.50, curve: Curves.elasticOut),
    );
    _iconRotate = Tween<double>(begin: -0.2, end: 0.0).animate(
      CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.50, curve: Curves.elasticOut)),
    );
    _titleFade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.15, 0.50, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.15, 0.50, curve: Curves.easeOutQuart)));
    _cardFade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.30, 0.65, curve: Curves.easeOut),
    );
    _cardSlide = Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.30, 0.65, curve: Curves.easeOutQuart)));
    _shareFade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.45, 0.80, curve: Curves.easeOut),
    );
    _shareSlide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.45, 0.80, curve: Curves.easeOutQuart)));
    _btnFade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.60, 1.0, curve: Curves.easeOut),
    );
    _btnSlide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.60, 1.0, curve: Curves.easeOutQuart)));

    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _buildLightCredentialRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 13, fontWeight: FontWeight.w600)),
        Text(value, style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _buildShareBtn(IconData icon, String label, List<Color> gradient, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Color(0xFF475569), fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final navBarPadding = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(
        22,
        18,
        22,
        (navBarPadding > 0 ? navBarPadding : 16.0) + 16.0,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Bouncing check icon (No glow) ──
          ScaleTransition(
            scale: _iconScale,
            child: RotationTransition(
              turns: _iconRotate,
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_circle_rounded, color: Color(0xFF0EA5E9), size: 34),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ── Title fade + slide ──
          FadeTransition(
            opacity: _titleFade,
            child: SlideTransition(
              position: _titleSlide,
              child: const Text(
                'Supplier Onboarded Successfully!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), height: 1.2, letterSpacing: -0.4),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Light Credentials Card ──
          FadeTransition(
            opacity: _cardFade,
            child: SlideTransition(
              position: _cardSlide,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                ),
                child: Column(
                  children: [
                    _buildLightCredentialRow('Username', widget.username),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1, color: Color(0xFFE2E8F0)),
                    ),
                    _buildLightCredentialRow('Password', widget.password),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Share section fade in ──
          FadeTransition(
            opacity: _shareFade,
            child: SlideTransition(
              position: _shareSlide,
              child: Column(
                children: [
                  const Text('Share Login Credentials', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF64748B), letterSpacing: 0.3)),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildShareBtn(Icons.sms_rounded, 'Message', const [Color(0xFF0EA5E9), Color(0xFF0284C7)], widget.onShareSms),
                      const SizedBox(width: 36),
                      _buildShareBtn(Icons.share_rounded, 'Other', const [Color(0xFF94A3B8), Color(0xFF64748B)], widget.onShareOther),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ── Done button slide + fade ──
          FadeTransition(
            opacity: _btnFade,
            child: SlideTransition(
              position: _btnSlide,
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ElevatedButton(
                    onPressed: widget.onDone,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Return to Dashboard', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.3)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
