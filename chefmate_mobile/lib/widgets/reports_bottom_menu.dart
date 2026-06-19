import 'package:flutter/material.dart';

const Color _mbOrange = Color(0xFFFF8008);
const Color _mbText = Color(0xFF1A202C);
const Color _mbSub = Color(0xFF718096);
const Color _mbBorder = Color(0xFFE8EAED);

class ReportsBottomMenu extends StatelessWidget {
  final String activeRoute;

  const ReportsBottomMenu({required this.activeRoute, super.key});

  void _navigate(BuildContext context, String route) {
    if (activeRoute == route) return; // Already on this page
    Navigator.pushReplacementNamed(context, route);
  }

  Widget _menuItem({
    required BuildContext context,
    required String route,
    required IconData icon,
    required String label,
  }) {
    final isActive = activeRoute == route;
    return Expanded(
      child: GestureDetector(
        onTap: () => _navigate(context, route),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isActive ? _mbOrange : _mbSub,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isActive ? _mbOrange : _mbSub,
                fontSize: 10,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 70,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _mbBorder)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            _menuItem(
              context: context,
              route: '/reports/billhistory',
              icon: Icons.receipt_long_rounded,
              label: 'Bill History',
            ),
            _menuItem(
              context: context,
              route: '/reports/itemwise',
              icon: Icons.inventory_2_rounded,
              label: 'Item Wise',
            ),
            _menuItem(
              context: context,
              route: '/reports/additem',
              icon: Icons.add_circle_outline,
              label: 'Add Item',
            ),
            _menuItem(
              context: context,
              route: '/reports/dayclose',
              icon: Icons.lock_clock_rounded,
              label: 'Day Close',
            ),
          ],
        ),
      ),
    );
  }
}
