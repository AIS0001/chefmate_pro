import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../utils/toast.dart';

const Color _eBg     = Color(0xFF090A0F);
const Color _eCard   = Color(0xFF18181C);
const Color _eBorder = Color(0xFF2A2A35);
const Color _eText   = Colors.white;
const Color _eSub    = Color(0xFF8B8B8B);
const Color _eAccent = Color(0xFFFF8008);

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  Map<String, dynamic>? _user;
  int? _userId;
  bool _loading       = true;
  bool _saving        = false;
  bool _obscureNew    = true;
  bool _obscureConfirm = true;
  String _error       = '';

  final _newPassCtrl     = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  @override
  void dispose() {
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<Map<String, String>> _headers() async {
    final token = await StorageService.instance.getToken();
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Future<void> _loadUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uname = prefs.getString('uname') ?? '';
      if (uname.isEmpty) { setState(() => _loading = false); return; }

      final res = await http.get(
        Uri.parse('$kBaseUrl/fetchdata/users/id/uname=$uname'),
        headers: await _headers(),
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final List raw = body is List ? body : (body['data'] is List ? body['data'] as List : []);
        if (raw.isNotEmpty) {
          final u = raw.first as Map<String, dynamic>;
          setState(() {
            _user   = u;
            _userId = int.tryParse(u['id']?.toString() ?? '');
          });
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _changePassword() async {
    final np = _newPassCtrl.text.trim();
    final cp = _confirmPassCtrl.text.trim();

    if (np.isEmpty) { setState(() => _error = 'Please enter a new password'); return; }
    if (np.length < 6) { setState(() => _error = 'Password must be at least 6 characters'); return; }
    if (np != cp) { setState(() => _error = 'Passwords do not match'); return; }
    if (_userId == null) { _snack('User not found. Please re-login.', error: true); return; }

    setState(() { _saving = true; _error = ''; });
    try {
      final res = await http.put(
        Uri.parse('$kBaseUrl/updatedata1/users/id/$_userId'),
        headers: await _headers(),
        body: jsonEncode({'pass': np}),
      );
      if (res.statusCode == 200) {
        _newPassCtrl.clear();
        _confirmPassCtrl.clear();
        _snack('Password updated successfully!', error: false);
      } else {
        _snack('Failed to update password', error: true);
      }
    } catch (_) {
      _snack('Network error. Check your connection.', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String msg, {required bool error}) {
    if (!mounted) return;
    showTopToast(context, msg, error: error);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _eBg,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: _eText, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('My Profile',
            style: TextStyle(color: _eText, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _eAccent))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                _profileCard(),
                const SizedBox(height: 16),
                _changePasswordCard(),
                const SizedBox(height: 24),
              ]),
            ),
    );
  }

  Widget _profileCard() {
    final u = _user;
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(
              color: _eAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _eAccent.withValues(alpha: 0.3)),
            ),
            child: const Icon(Icons.person_rounded, color: _eAccent, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u?['uname']?.toString() ?? '—',
                style: const TextStyle(color: _eText, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(u?['email']?.toString() ?? '—',
                style: const TextStyle(color: _eSub, fontSize: 12)),
          ])),
        ]),
        const SizedBox(height: 14),
        _infoRow(Icons.phone_rounded, 'Contact', u?['contact']?.toString() ?? '—'),
        _infoRow(Icons.access_time_rounded, 'Last Login', u?['last_loggedin']?.toString() ?? '—'),
      ]),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(children: [
      Icon(icon, color: _eSub, size: 15),
      const SizedBox(width: 8),
      Text('$label: ', style: const TextStyle(color: _eSub, fontSize: 13)),
      Expanded(child: Text(value,
          style: const TextStyle(color: _eText, fontSize: 13, fontWeight: FontWeight.w600),
          overflow: TextOverflow.ellipsis)),
    ]),
  );

  Widget _changePasswordCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.lock_outline_rounded, color: _eAccent, size: 18),
          SizedBox(width: 8),
          Text('Change Password',
              style: TextStyle(color: _eText, fontSize: 15, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 14),
        _passField('New Password', _newPassCtrl, _obscureNew,
            () => setState(() => _obscureNew = !_obscureNew)),
        const SizedBox(height: 12),
        _passField('Confirm New Password', _confirmPassCtrl, _obscureConfirm,
            () => setState(() => _obscureConfirm = !_obscureConfirm)),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_error, style: const TextStyle(color: Color(0xFFFF4D4F), fontSize: 12)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity, height: 48,
          child: ElevatedButton(
            onPressed: _saving ? null : _changePassword,
            style: ElevatedButton.styleFrom(
              backgroundColor: _eAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: _saving
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Update Password',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ),
      ]),
    );
  }

  Widget _passField(String label, TextEditingController ctrl, bool obscure, VoidCallback toggle) =>
      TextField(
        controller: ctrl,
        obscureText: obscure,
        style: const TextStyle(color: _eText, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: _eSub, fontSize: 13),
          suffixIcon: IconButton(
            icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: _eSub, size: 18),
            onPressed: toggle,
          ),
          filled: true,
          fillColor: const Color(0xFF0D0D12),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: _eBorder),
              borderRadius: BorderRadius.circular(10)),
          focusedBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: _eAccent),
              borderRadius: BorderRadius.circular(10)),
        ),
      );

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _eCard,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _eBorder),
    ),
    child: child,
  );
}
