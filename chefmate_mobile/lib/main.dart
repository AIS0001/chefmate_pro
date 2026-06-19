import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/cashier_dashboard_screen.dart';
import 'screens/pos_screen.dart';
import 'screens/check_bill_screen.dart';
import 'screens/bill_history_screen.dart';
import 'screens/day_close_screen.dart';
import 'screens/kyotee_commission_screen.dart';
import 'screens/item_wise_summary_screen.dart';
import 'screens/sales_reports_screen.dart';
import 'screens/printer_settings_screen.dart';
import 'screens/edit_profile_screen.dart';
import 'screens/item_management_screen.dart';
import 'screens/nav_shell.dart';
import 'screens/item_form_screen.dart';

void main() {
  runApp(const NightPulseApp());
}

class NightPulseApp extends StatelessWidget {
  const NightPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChefMate POS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.light(
          primary: const Color(0xFFD97706),
          secondary: const Color(0xFFF59E0B),
          surface: const Color(0xFFFFFFFF),
        ),
        fontFamily: 'Roboto',
        useMaterial3: true,
      ),
      initialRoute: '/',
      routes: {
        '/':                       (_) => const SplashScreen(),
        '/login':                  (_) => const LoginScreen(),
        '/dashboard/analytics':    (_) => const _PlaceholderScreen('Analytics Dashboard'),
        '/dashboard/account':      (_) => const NavShell(),
        '/dashboard/cashier':      (_) => const CashierDashboardScreen(),
        '/sale/pos-ant':           (_) => const PosScreen(),
        '/sale/checkbill':         (_) => const CheckBillScreen(),
        '/reports/sales':          (_) => const SalesReportsScreen(),
        '/reports/billhistory':    (_) => const BillHistoryScreen(),
        '/reports/dayclose':       (_) => const DayCloseScreen(),
        '/reports/kyotee':         (_) => const KyoteeCommissionScreen(),
        '/reports/itemwise':       (_) => const ItemWiseSummaryScreen(),
        '/reports/additem':        (_) => const ItemFormScreen(),
        '/settings/printer':        (_) => const PrinterSettingsScreen(),
        '/profile/edit':            (_) => const EditProfileScreen(),
        '/inventory/items':        (_) => const ItemManagementScreen(),
        '/settings/kyotees':       (_) => const _PlaceholderScreen('Manage Kayotees'),
        '/support/tickets':        (_) => const _PlaceholderScreen('Support Tickets'),
      },
    );
  }
}

class _PlaceholderScreen extends StatelessWidget {
  final String title;
  const _PlaceholderScreen(this.title);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF18181C),
      appBar: AppBar(
        title: Text(title, style: const TextStyle(color: Color(0xFFFF8008))),
        backgroundColor: const Color(0xFF090A0F),
        iconTheme: const IconThemeData(color: Color(0xFFFF8008)),
      ),
      body: Center(
        child: Text(
          title,
          style: const TextStyle(color: Colors.white54, fontSize: 18),
        ),
      ),
    );
  }
}
