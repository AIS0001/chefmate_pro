import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/login_response.dart';

// Change this to your actual backend base URL.
// Android emulator: http://10.0.2.2:PORT  |  Physical device: http://192.168.1.X:PORT
//const String kBaseUrl = 'http://10.0.2.2:4402/api';
const String kBaseUrl = 'https://www.chefmateproapi.livecloudnet.com/api';

class AuthException implements Exception {
  final String message;
  final String? code;
  final String? dueDate;
  final String? status;

  AuthException(this.message, {this.code, this.dueDate, this.status});
}

class AuthService {
  static final AuthService _instance = AuthService._();
  AuthService._();
  static AuthService get instance => _instance;

  Future<String?> _tryGetMac() async {
    try {
      final res = await http
          .get(Uri.parse('$kBaseUrl/device/machine-mac'))
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        return body['data']?['mac'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Future<LoginResponse> login(String uname, String pass) async {
    final Map<String, dynamic> payload = {
      'uname': uname,
      'pass': pass,
    };

    final mac = await _tryGetMac();
    if (mac != null) {
      payload['mac_address'] = mac;
      payload['device_name'] = '${Platform.operatingSystem} Flutter';
    }

    print('🌐 [DEBUG AUTH] Making login request to: $kBaseUrl/login');
    print('   Payload: ${jsonEncode(payload)}');

    final res = await http.post(
      Uri.parse('$kBaseUrl/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    print('🌐 [DEBUG AUTH] Login response status: ${res.statusCode}');
    print('🌐 [DEBUG AUTH] Login response body: ${res.body}');

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      print('🌐 [DEBUG AUTH] Decoded response: $decoded');
      print('🌐 [DEBUG AUTH] Data field: ${decoded['data']}');
      return LoginResponse.fromJson(decoded);
    }

    final body = _tryDecode(res.body);
    final code = body?['code'] as String?;
    final error = body?['error'] as String?;

    if (res.statusCode == 401) {
      throw AuthException('Invalid Username or Password', code: 'INVALID_CREDS');
    }
    if (res.statusCode == 403 && code == 'DEVICE_MISMATCH') {
      throw AuthException(error ?? 'Device mismatch.', code: code);
    }
    if (res.statusCode == 403 && code == 'SHOP_SUSPENDED') {
      throw AuthException('Shop suspended.', code: code);
    }
    if (res.statusCode == 403 && code == 'PAYMENT_BLOCKED') {
      throw AuthException(
        error ?? 'Subscription payment overdue.',
        code: code,
        dueDate: body?['dueDate'] as String?,
        status: body?['status'] as String?,
      );
    }
    throw AuthException(error ?? 'Invalid login credentials.');
  }

  Future<String?> fetchPlanName(String token) async {
    try {
      final res = await http.get(
        Uri.parse('$kBaseUrl/shop/profile'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        return body['data']?['plan_name'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Map<String, dynamic>? _tryDecode(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }
}
