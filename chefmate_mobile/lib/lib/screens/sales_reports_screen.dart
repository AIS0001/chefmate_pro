import 'package:flutter/material.dart';

const _dBg     = Color(0xFFF5F6FA);
const _dCard   = Color(0xFFFFFFFF);
const _dOrange = Color(0xFFFF8008);
const _dText   = Color(0xFF1A202C);
const _dSub    = Color(0xFF718096);

class SalesReportsScreen extends StatelessWidget {
  final bool showBackButton;
  const SalesReportsScreen({this.showBackButton = true, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _dBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: showBackButton
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, color: _dText, size: 20),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: const Text('Sales Reports', style: TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionLabel('Transactions'),
          const SizedBox(height: 8),
          _reportCard(
            context,
            icon: Icons.receipt_long,
            color: const Color(0xFF4CAF50),
            title: 'Bill History',
            subtitle: 'View and filter all bills',
            route: '/reports/billhistory',
          ),
          const SizedBox(height: 10),
          _reportCard(
            context,
            icon: Icons.lock_clock,
            color: const Color(0xFF2196F3),
            title: 'Day Close',
            subtitle: 'Daily summary and close day',
            route: '/reports/dayclose',
          ),
          const SizedBox(height: 20),
          _sectionLabel('Analysis'),
          const SizedBox(height: 8),
          _reportCard(
            context,
            icon: Icons.inventory_2_outlined,
            color: _dOrange,
            title: 'Item Wise Summary',
            subtitle: 'Sales breakdown per item',
            route: '/reports/itemwise',
          ),
          const SizedBox(height: 10),
          _reportCard(
            context,
            icon: Icons.people_outline,
            color: const Color(0xFF9C27B0),
            title: 'Kyotee Commission',
            subtitle: 'Commission earned per kyotee',
            route: '/reports/kyotee',
          ),
          const SizedBox(height: 20),
          _sectionLabel('Dashboard'),
          const SizedBox(height: 8),
          _reportCard(
            context,
            icon: Icons.bar_chart,
            color: const Color(0xFF00BCD4),
            title: 'Account Dashboard',
            subtitle: 'Analytics, trends and KPIs',
            route: '/dashboard/account',
          ),
          const SizedBox(height: 20),
          _sectionLabel('Inventory'),
          const SizedBox(height: 8),
          _reportCard(
            context,
            icon: Icons.add_circle_outline,
            color: const Color(0xFF4CAF50),
            title: 'Add New Item',
            subtitle: 'Quick add items to inventory',
            route: '/reports/additem',
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Text(label.toUpperCase(),
        style: const TextStyle(color: _dSub, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2));
  }

  Widget _reportCard(BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String route,
  }) {
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, route),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _dCard,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(color: _dSub, fontSize: 13)),
          ])),
          const Icon(Icons.chevron_right, color: _dSub),
        ]),
      ),
    );
  }
}
