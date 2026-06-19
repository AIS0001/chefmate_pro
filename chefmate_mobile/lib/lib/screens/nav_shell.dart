import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../utils/toast.dart';
import 'account_dashboard_screen.dart';
import 'bill_history_screen.dart';
import 'sales_reports_screen.dart';
import 'printer_settings_screen.dart';

class NavShell extends StatefulWidget {
  final int initialIndex;
  const NavShell({this.initialIndex = 0, super.key});
  @override
  State<NavShell> createState() => _NavShellState();
}

class _NavShellState extends State<NavShell> {
  late int _idx;

  @override
  void initState() {
    super.initState();
    _idx = widget.initialIndex;
  }

  static const _pages = [
    AccountDashboardScreen(),
    BillHistoryScreen(showBackButton: false),
    SalesReportsScreen(showBackButton: false),
    PrinterSettingsScreen(showBackButton: false),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _idx, children: _pages),
      bottomNavigationBar: _NavBar(
        index: _idx,
        onTap: (i) => setState(() => _idx = i),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _NavBar({required this.index, required this.onTap});

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.logout_rounded, color: Color(0xFFE53E3E), size: 20),
          SizedBox(width: 8),
          Text('Logout',
              style: TextStyle(
                  color: Color(0xFF1A202C), fontWeight: FontWeight.w700)),
        ]),
        content: const Text(
          'Are you sure you want to logout?',
          style: TextStyle(color: Color(0xFF718096), fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: Color(0xFF718096))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53E3E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            child: const Text('Logout',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await StorageService.instance.logout();
      if (context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
      }
    } catch (e) {
      if (context.mounted) {
        showTopToast(context, 'Logout failed: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0), width: 0.5)),
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: BottomNavigationBar(
                currentIndex: index,
                onTap: onTap,
                type: BottomNavigationBarType.fixed,
                backgroundColor: Colors.white,
                selectedItemColor: const Color(0xFFFF8008),
                unselectedItemColor: const Color(0xFFA0AEC0),
                selectedFontSize: 10,
                unselectedFontSize: 10,
                elevation: 0,
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.dashboard_rounded, size: 22),
                    label: 'Dashboard',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.receipt_long_rounded, size: 22),
                    label: 'Bills',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.bar_chart_rounded, size: 22),
                    label: 'Reports',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.print_rounded, size: 22),
                    label: 'Printer',
                  ),
                ],
              ),
            ),
            // Logout button
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tooltip(
                message: 'Logout',
                child: IconButton(
                  onPressed: () => _handleLogout(context),
                  icon: const Icon(Icons.logout_rounded, size: 22, color: Color(0xFFE53E3E)),
                  tooltip: 'Logout',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Can be used by any screen to display the same bottom nav bar
/// when accessed outside the NavShell (e.g., pushed directly from a route).
class AppBottomNav extends StatelessWidget {
  final int index;
  const AppBottomNav({required this.index, super.key});

  @override
  Widget build(BuildContext context) {
    return _NavBar(
      index: index,
      onTap: (i) {
        if (i == index) return;
        const routes = [
          '/dashboard/account',
          '/reports/billhistory',
          '/reports/sales',
          '/settings/printer',
        ];
        Navigator.pushReplacementNamed(context, routes[i]);
      },
    );
  }
}
