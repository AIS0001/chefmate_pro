import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../utils/toast.dart';

// ChefMate POS Professional Theme - Orange/Gold
const Color kAccent = Color(0xFFD97706);    // Primary orange
const Color kAccent2 = Color(0xFFF59E0B);   // Light orange
const Color kBgDeep = Color(0xFFFFFFFF);    // Warm light background
const Color kBgMid = Color(0xFFFFFFFF);     // White
const Color kBgCard = Color(0xFFFFFFFF);    // White cards
const Color kBgRight = Color(0xFFE5E7EB);   // Gold accent

// Ambient mix-glow accents (blended for depth)
const Color kMixMagenta = Color(0xFFFB923C);
const Color kMixViolet = Color(0xFFFBBF24);
const Color kMixTeal = Color(0xFFE5E7EB);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _unameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _keepLoggedIn = false;
  bool _loading = false;
  bool _obscurePass = true;

  // Dialog states
  bool _showPaymentDialog = false;
  bool _showSuspendedDialog = false;
  String _paymentMessage = '';
  String? _paymentDueDate;
  String? _paymentStatus;

  @override
  void initState() {
    super.initState();
    _checkExistingSession();
  }

  Future<void> _checkExistingSession() async {
    final storage = StorageService.instance;
    final expired = await storage.isTokenExpired();
    if (!expired && mounted) {
      final usertype = await storage.getUsertype();
      _navigateByRole(usertype ?? '');
    }
  }

  void _navigateByRole(String usertype) {
    final route = switch (usertype.toLowerCase()) {
      'admin' || 'manager' => '/dashboard/analytics',
      'account' => '/dashboard/account',
      'cashier' => '/dashboard/cashier',
      _ => '/dashboard/analytics',
    };
    Navigator.pushReplacementNamed(context, route);
  }

  Future<void> _handleLogin() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _loading = true);

    try {
      print('?? [DEBUG LOGIN] Starting login process...');
      print('   Username: ${_unameCtrl.text.trim()}');

      final response = await AuthService.instance.login(
        _unameCtrl.text.trim(),
        _passCtrl.text,
      );

      print('? [DEBUG LOGIN] Login API response received');
      print('   Token: ${response.token.substring(0, 20)}...');
      print('   Full User Object: ${response.user}');

      print('?? [DEBUG LOGIN] Parsed user data:');
      print('   Username: ${response.user.uname}');
      print('   User Type: ${response.user.type}');
      print('   Shop ID: ${response.user.shopId}');
      print('   Shop ID Type: ${response.user.shopId?.runtimeType}');
      print('   Shop Name: ${response.user.shopName}');
      print('   Plan Name: ${response.user.planName}');
      print('   User UUID: ${response.user.userUuid}');

      final storage = StorageService.instance;

      print('?? [DEBUG LOGIN] Saving session to storage...');
      await storage.saveSession(
        token: response.token,
        uname: response.user.uname,
        usertype: response.user.type,
        shopId: response.user.shopId,
        shopName: response.user.shopName,
        planName: response.user.planName,
        keepLoggedIn: _keepLoggedIn,
      );

      // Verify what was stored
      print('? [DEBUG LOGIN] Session saved successfully');
      final prefs = await SharedPreferences.getInstance();
      print('?? [DEBUG LOGIN] Verifying stored data:');
      print('   Stored shop_id: ${prefs.getString('shop_id')}');
      print('   Stored shop_name: ${prefs.getString('shop_name')}');
      print('   Stored uname: ${prefs.getString('uname')}');
      print('   Stored usertype: ${prefs.getString('usertype')}');
      print('   Stored token exists: ${prefs.getString('token') != null}');

      // Store UUID persistently for device identification
      if (response.user.userUuid != null) {
        final existing = await storage.getUuid();
        if (existing == null || existing != response.user.userUuid) {
          await storage.saveUuid(response.user.userUuid!);
        }
      }

      // Fetch latest plan name
      if (response.user.shopId != null) {
        final planName = await AuthService.instance.fetchPlanName(response.token);
        if (planName != null) await storage.savePlanName(planName);
      }

      if (!mounted) return;
      _showSnack('Logged in successfully', success: true);

      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      _navigateByRole(response.user.type);
    } on AuthException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'SHOP_SUSPENDED':
          setState(() => _showSuspendedDialog = true);
        case 'PAYMENT_BLOCKED':
          setState(() {
            _paymentMessage = e.message;
            _paymentDueDate = e.dueDate;
            _paymentStatus = e.status;
            _showPaymentDialog = true;
          });
        default:
          _showSnack(e.message, success: false);
      }
    } catch (e) {
      if (mounted) _showSnack('Connection error. Check server URL.', success: false);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String msg, {required bool success}) {
    if (!mounted) return;
    showTopToast(context, msg, error: !success);
  }

  @override
  void dispose() {
    _unameCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));

    return Scaffold(
      backgroundColor: kBgDeep,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // Full-screen light gradient base
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [kBgDeep, kBgMid, kBgRight],
                stops: [0.0, 0.5, 1.0],
              ),
            ),
          ),
          // Color-mix ambient glows — soft blended blobs of complementary
          // hues layered over the dark base for a richer "mesh gradient" feel
          Positioned(
            top: -80, left: -60,
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.width * 0.9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    kMixViolet.withValues(alpha: 0.30),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -40, right: -100,
            width: MediaQuery.of(context).size.width * 0.85,
            height: MediaQuery.of(context).size.width * 0.85,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    kMixTeal.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).size.height * 0.28,
            left: -120,
            width: MediaQuery.of(context).size.width * 0.8,
            height: MediaQuery.of(context).size.width * 0.8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    kMixMagenta.withValues(alpha: 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Warm orange glow rising from the bottom — the dominant brand hue,
          // blended with the cooler blobs above for a layered color-mix effect
          Positioned(
            bottom: 0, left: 0, right: 0,
            height: MediaQuery.of(context).size.height * 0.6,
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.bottomCenter,
                  radius: 1.3,
                  colors: [
                    kAccent.withValues(alpha: 0.20),
                    kAccent2.withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          // Subtle vignette to keep the mixed colors grounded against the dark theme
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.4,
                colors: [
                  Colors.transparent,
                  kBgDeep.withValues(alpha: 0.55),
                ],
                stops: const [0.5, 1.0],
              ),
            ),
          ),
          // Main layout
          Column(
            children: [
              // ÄÄ Top brand area ÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄ
              Expanded(
                flex: 42,
                child: SafeArea(
                  bottom: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Logo - Bigger size for better visibility
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: kAccent.withValues(alpha: 0.30),
                                blurRadius: 40,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: Image.asset(
                              'assets/images/nightpulse_logo.png',
                              width: 160,
                              height: 160,
                              fit: BoxFit.contain,
                              errorBuilder: (ctx, err, stack) => Container(
                                width: 160,
                                height: 160,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [kAccent, kAccent2],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(28),
                                  boxShadow: [
                                    BoxShadow(
                                        color: kAccent.withValues(alpha: 0.4),
                                        blurRadius: 32,
                                        offset: const Offset(0, 8)),
                                  ],
                                ),
                                child: const Icon(Icons.restaurant_rounded,
                                    color: Colors.white, size: 80),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        // App name - Bigger and bolder
                        const Text(
                          'ChefMate',
                          style: TextStyle(
                            color: Color(0xFF1A1A1A),
                            fontSize: 42,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'POS',
                          style: TextStyle(
                            color: kAccent,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Tagline
                        const Text(
                          'Point of Sale Management System',
                          style: TextStyle(
                            color: Color(0xFF555555),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ÄÄ Bottom card area ÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄ
              Expanded(
                flex: 58,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: kBgCard,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(32)),
                    border: Border.all(
                        color: kAccent.withValues(alpha: 0.10), width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 40,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Drag handle
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 20),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD4C4B4).withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        // Sign In heading
                        const Text('Sign In',
                            style: TextStyle(
                                color: Color(0xFF111827),
                                fontSize: 26,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          'Welcome back! Ready to manage?',
                          style: TextStyle(
                              color: const Color(0xFF374151).withValues(alpha: 0.7),
                              fontSize: 13),
                        ),
                        const SizedBox(height: 24),
                        _buildForm(),
                        const SizedBox(height: 20),
                        // Footer brand
                        Center(
                          child: Text(
                            'ChefMate ? A CloudNet Softwares Brand',
                            style: TextStyle(
                              color: const Color(0xFF4B5563).withValues(alpha: 0.6),
                              fontSize: 11,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Center(
                          child: Text(
                            'v1.2',
                            style: TextStyle(
                              color: const Color(0xFF6B7280).withValues(alpha: 0.7),
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_showPaymentDialog) _buildPaymentOverlay(),
          if (_showSuspendedDialog) _buildSuspendedOverlay(),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Username field
          _buildTextField(
            controller: _unameCtrl,
            hint: 'Username',
            prefixIcon: Icons.person_outline_rounded,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Username is required' : null,
          ),
          const SizedBox(height: 14),
          // Password field
          _buildTextField(
            controller: _passCtrl,
            hint: 'Password',
            prefixIcon: Icons.lock_outline_rounded,
            obscure: _obscurePass,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePass
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: kAccent,
                size: 20,
              ),
              onPressed: () => setState(() => _obscurePass = !_obscurePass),
            ),
            validator: (v) =>
                (v == null || v.isEmpty) ? 'Password is required' : null,
          ),
          // Forgot password
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {},
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Forgot Password?',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 8),
          // Keep logged in
          GestureDetector(
            onTap: () => setState(() => _keepLoggedIn = !_keepLoggedIn),
            child: Row(children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _keepLoggedIn ? kAccent : Colors.transparent,
                  border: Border.all(
                      color: _keepLoggedIn
                          ? kAccent
                          : const Color(0xFFD4C4B4),
                      width: 1.5),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: _keepLoggedIn
                    ? const Icon(Icons.check_rounded,
                        color: Colors.white, size: 14)
                    : null,
              ),
              const SizedBox(width: 10),
              Text('Keep me logged in',
                  style: TextStyle(
                      color: const Color(0xFF374151).withValues(alpha: 0.8),
                      fontSize: 13)),
            ]),
          ),
          const SizedBox(height: 24),
          // Sign In button
          SizedBox(
            width: double.infinity,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [kAccent, kAccent2],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                      color: kAccent.withValues(alpha: 0.35),
                      blurRadius: 20,
                      offset: const Offset(0, 6)),
                ],
              ),
              child: ElevatedButton(
                onPressed: _loading ? null : _handleLogin,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Sign In',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4)),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded,
                              color: Colors.white, size: 18),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData prefixIcon,
    bool obscure = false,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      style: const TextStyle(color: Color(0xFF111827), fontSize: 14),
      validator: validator,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            TextStyle(color: const Color(0xFF4B5563).withValues(alpha: 0.6), fontSize: 14),
        prefixIcon: Icon(prefixIcon,
            color: const Color(0xFFB45309).withValues(alpha: 0.6), size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: const Color(0xFFF5F3F0),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: const Color(0xFFD4C4B4).withValues(alpha: 0.5), width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kAccent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: Color(0xFFEF4444), width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: Color(0xFFEF4444), width: 1.5),
        ),
        errorStyle:
            const TextStyle(color: Color(0xFFEF4444), fontSize: 11),
      ),
    );
  }

  // ?”€?”€ Payment Blocked Overlay ?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€
  Widget _buildPaymentOverlay() {
    return _buildOverlay(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: const Color(0xFFD97706).withValues(alpha: 0.2), blurRadius: 20)],
            ),
            child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 36),
          ),
          const SizedBox(height: 20),
          const Text('Payment Required',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF1F2937))),
          const SizedBox(height: 6),
          Text('Your subscription payment is overdue',
              style: TextStyle(color: Colors.grey[600], fontSize: 13)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Text(_paymentMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13)),
          ),
          if (_paymentDueDate != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Text('Due Date: $_paymentDueDate',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Color(0xFF92400E), fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ],
          if (_paymentStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              'Status: ${_paymentStatus!.replaceAll('_', ' ')}',
              style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => setState(() => _showPaymentDialog = false),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Renew Subscription', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() {
              _showPaymentDialog = false;
              _paymentMessage = '';
              _paymentDueDate = null;
              _paymentStatus = null;
            }),
            child: const Text('Close', style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }

  // ?”€?”€ Shop Suspended Overlay ?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€?”€
  Widget _buildSuspendedOverlay() {
    return _buildOverlay(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: const Color(0xFFDC2626).withValues(alpha: 0.15), blurRadius: 20)],
            ),
            child: const Center(child: Text('????', style: TextStyle(fontSize: 32))),
          ),
          const SizedBox(height: 20),
          const Text('Account Suspended',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF1F2937))),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: const Column(
              children: [
                Text('Your account has been suspended.',
                    style: TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('For more information, please contact the technical team.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF991B1B), fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: const Text(
              '??“? Technical Support: +66-948712350',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => setState(() => _showSuspendedDialog = false),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverlay({required Widget child}) {
    return GestureDetector(
      onTap: () => setState(() {
        _showPaymentDialog = false;
        _showSuspendedDialog = false;
      }),
      child: Container(
        color: Colors.black.withValues(alpha: 0.6),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(28),
              constraints: const BoxConstraints(maxWidth: 480),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 40),
                ],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

