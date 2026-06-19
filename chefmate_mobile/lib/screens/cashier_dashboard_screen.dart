import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/storage_service.dart';

// Card accent colors - ChefMate POS Professional Theme
const Color kPOS = Color(0xFFD97706);      // Orange/Gold for POS
const Color kReports = Color(0xFF2563EB);  // Blue for Reports
const Color kSupport = Color(0xFF16A34A);  // Green for Support
const Color kDashboard = Color(0xFF9333EA); // Purple for Dashboard
const Color kLogout = Color(0xFFDC2626);   // Red for Logout

// Brand - ChefMate Professional Colors
const Color kAccent = Color(0xFFD97706);   // Primary: Warm Orange
const Color kBgDeep = Color(0xFFFFFFFF);   // Light gold/cream
const Color kBgMid = Color(0xFFFFFFFF);    // White
const Color kBgCard = Color(0xFFFFFFFF);   // White
const Color kBorder = Color(0xFFE5E7EB);   // Light gold border

class CashierDashboardScreen extends StatefulWidget {
  const CashierDashboardScreen({super.key});

  @override
  State<CashierDashboardScreen> createState() => _CashierDashboardScreenState();
}

class _CashierDashboardScreenState extends State<CashierDashboardScreen>
    with SingleTickerProviderStateMixin {
  String _timeStr = '';
  late Timer _timer;
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _updateTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateTime());

    _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
  }

  void _updateTime() {
    final now = DateTime.now();
    final h = now.hour.toString().padLeft(2, '0');
    final m = now.minute.toString().padLeft(2, '0');
    final s = now.second.toString().padLeft(2, '0');
    if (mounted) setState(() => _timeStr = '$h:$m:$s');
  }

  String get _todayLabel {
    final now = DateTime.now();
    const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[now.weekday % 7]}, ${months[now.month - 1]} ${now.day}, ${now.year}';
  }

  Future<void> _handleLogout() async {
    final confirmed = await _showLogoutDialog();
    if (!confirmed) return;
    await StorageService.instance.logout();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  Future<bool> _showLogoutDialog() async {
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kBgCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: kBorder),
        ),
        title: const Text('Logout', style: TextStyle(color: Color(0xFF1F2937), fontWeight: FontWeight.w700)),
        content: const Text(
          'Are you sure you want to end this cashier session?',
          style: TextStyle(color: Color(0xFF6B7280)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF4B5563))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: kLogout,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Logout', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ) ?? false;
  }

  @override
  void dispose() {
    _timer.cancel();
    _fadeCtrl.dispose();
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
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildWelcomeBanner(),
                    const SizedBox(height: 24),
                    _buildSectionLabel('Quick Actions'),
                    const SizedBox(height: 14),
                    _buildActionGrid(),
                    const SizedBox(height: 28),
                    _buildSectionLabel('Session Info'),
                    const SizedBox(height: 14),
                    _buildInfoStrip(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            _buildBottomNav(),
          ],
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        border: Border(
          bottom: BorderSide(color: kAccent.withValues(alpha: 0.2), width: 1),
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 12),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kAccent, Color(0xFFFF5100)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.nightlife, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cashier Dashboard',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _todayLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.pushNamed(context, '/profile/edit'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kAccent.withValues(alpha: 0.35)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_outline_rounded, color: kAccent, size: 16),
                      SizedBox(width: 6),
                      Text('Profile', style: TextStyle(color: kAccent, fontSize: 13, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Welcome Banner ────────────────────────────────────────────────────
  Widget _buildWelcomeBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [kAccent.withValues(alpha: 0.12), kBgCard],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kAccent.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: kAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kAccent.withValues(alpha: 0.3)),
            ),
            child: const Icon(Icons.person_outline_rounded, color: kAccent, size: 28),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Welcome, Cashier!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Select an action below to continue',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label.toUpperCase(),
      style: TextStyle(
        color: kAccent.withValues(alpha: 0.7),
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.5,
      ),
    );
  }

  // ── Action Grid ───────────────────────────────────────────────────────
  Widget _buildActionGrid() {
    final cards = [
      _ActionCard(
        id: 'pos',
        title: 'Point of Sale',
        description: 'Process orders & collect payments',
        icon: Icons.point_of_sale_rounded,
        color: kPOS,
        buttonLabel: 'Open POS',
        route: '/sale/pos-ant',
      ),
      _ActionCard(
        id: 'reports',
        title: 'Sales Reports',
        description: 'Bill history & daily totals',
        icon: Icons.bar_chart_rounded,
        color: kReports,
        buttonLabel: 'View Reports',
        route: '/reports/billhistory',
      ),
      _ActionCard(
        id: 'printer',
        title: 'Printer Settings',
        description: 'Configure Wi-Fi thermal printer',
        icon: Icons.print_rounded,
        color: const Color(0xFF13C2C2),
        buttonLabel: 'Configure',
        route: '/settings/printer',
      ),
      _ActionCard(
        id: 'support',
        title: 'Support Tickets',
        description: 'Raise & track support requests',
        icon: Icons.headset_mic_outlined,
        color: kSupport,
        buttonLabel: 'Open Support',
        route: '/support/tickets',
      ),
      _ActionCard(
        id: 'logout',
        title: 'Logout',
        description: 'End this cashier session securely',
        icon: Icons.logout_rounded,
        color: kLogout,
        buttonLabel: 'Logout',
        route: null,
        onTap: _handleLogout,
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 14,
      mainAxisSpacing: 14,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 0.82,
      children: cards.map((c) => _buildActionCard(c)).toList(),
    );
  }

  Widget _buildActionCard(_ActionCard card) {
    return GestureDetector(
      onTap: card.onTap ?? () => Navigator.pushNamed(context, card.route!),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: card.color.withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header with icon and color accent
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: card.color.withValues(alpha: 0.1),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
                border: Border(
                  bottom: BorderSide(color: card.color.withValues(alpha: 0.3), width: 2),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [card.color, card.color.withValues(alpha: 0.7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(card.icon, color: Colors.white, size: 32),
                  ),
                ],
              ),
            ),
            // Content area
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text(
                      card.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF1F2937),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      card.description,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF6B7280),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Bottom button
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [card.color, card.color.withValues(alpha: 0.85)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    card.buttonLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Info Strip ────────────────────────────────────────────────────────
  Widget _buildInfoStrip() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kBgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          _infoTile(Icons.access_time_rounded, 'Current Time', _timeStr, Colors.white),
          _vertDivider(),
          _infoTile(Icons.circle, 'System', 'Active', kSupport),
          _vertDivider(),
          _infoTile(Icons.verified_user_outlined, 'Session', 'Active', kReports),
          _vertDivider(),
          _infoTile(Icons.info_outline_rounded, 'Version', 'v1.2.0', Colors.white54),
        ],
      ),
    );
  }

  Widget _infoTile(IconData icon, String label, String value, Color valueColor) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: valueColor, size: 16),
          const SizedBox(height: 5),
          Text(label,
              style: TextStyle(color: const Color(0xFF4B5563).withValues(alpha: 0.7), fontSize: 10)),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(color: valueColor, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _vertDivider() {
    return Container(width: 1, height: 40, color: kBorder);
  }

  // ── Bottom Nav ────────────────────────────────────────────────────────
  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: kBgCard,
        border: Border(top: BorderSide(color: kBorder)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 12)],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(Icons.home_rounded, 'Home', isActive: true, onTap: () {}),
              _navItem(Icons.point_of_sale_rounded, 'POS', color: kPOS,
                  onTap: () => Navigator.pushNamed(context, '/sale/pos-ant')),
              _navItem(Icons.receipt_long_rounded, 'Bill', color: kReports,
                  onTap: () => Navigator.pushNamed(context, '/sale/checkbill')),
              _navItem(Icons.print_rounded, 'Printer', color: const Color(0xFF13C2C2),
                  onTap: () => Navigator.pushNamed(context, '/settings/printer')),
              _navItem(Icons.logout_rounded, 'Logout', color: kLogout,
                  onTap: _handleLogout),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, {
    bool isActive = false,
    Color? color,
    required VoidCallback onTap,
  }) {
    final c = color ?? (isActive ? kAccent : const Color(0xFF6B7280));
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: isActive
            ? BoxDecoration(
                color: kAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kAccent.withValues(alpha: 0.25)),
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: c, size: 22),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _ActionCard {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final String buttonLabel;
  final String? route;
  final VoidCallback? onTap;

  const _ActionCard({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.buttonLabel,
    this.route,
    this.onTap,
  });
}
