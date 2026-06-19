import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/toast.dart';

const Color _dbOrange = Color(0xFFFF8008);
const Color _dbSub = Color(0xFF718096);
const Color _dbBorder = Color(0xFFE8EAED);
const Color _dbRed = Color(0xFFE53E3E);

class DashboardBottomMenu extends StatelessWidget {
  final VoidCallback onLogout;

  const DashboardBottomMenu({required this.onLogout, super.key});

  Future<void> _handleLogout(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      await prefs.remove('uname');
      if (context.mounted) {
        showTopToast(context, 'Logged out successfully!', error: false);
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
      height: 70,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _dbBorder)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _handleLogout(context),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      color: _dbRed,
                      size: 24,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Logout',
                      style: TextStyle(
                        color: _dbRed,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
