import 'package:shared_preferences/shared_preferences.dart';

/// Mirrors the web app's localStorage/sessionStorage split.
/// keepLoggedIn=true  → SharedPreferences (persistent)
/// keepLoggedIn=false → in-memory map (cleared when app is killed)
class StorageService {
  static final StorageService _instance = StorageService._();
  StorageService._();
  static StorageService get instance => _instance;

  final Map<String, String> _session = {};

  Future<void> saveSession({
    required String token,
    required String uname,
    required String usertype,
    String? shopId,
    String? shopName,
    String? planName,
    required bool keepLoggedIn,
  }) async {
    final expiration = DateTime.now()
        .add(Duration(days: keepLoggedIn ? 7 : 3))
        .millisecondsSinceEpoch
        .toString();

    final prefs = await SharedPreferences.getInstance();

    // Always save shop_id and shop_name to SharedPreferences for system-wide use
    // (These are needed by POS screen even if keepLoggedIn is false)
    if (shopId != null) {
      print('💾 [DEBUG STORAGE] Saving shop_id to SharedPreferences: $shopId');
      await prefs.setString('shop_id', shopId);
    }
    if (shopName != null) {
      print('💾 [DEBUG STORAGE] Saving shop_name to SharedPreferences: $shopName');
      await prefs.setString('shop_name', shopName);
    }

    if (keepLoggedIn) {
      print('💾 [DEBUG STORAGE] keepLoggedIn=true, saving all session data to SharedPreferences');
      prefs.setString('token', token);
      prefs.setString('expirationTime', expiration);
      prefs.setString('uname', uname);
      prefs.setString('usertype', usertype);
      if (planName != null) prefs.setString('shop_plan_name', planName);
    } else {
      print('💾 [DEBUG STORAGE] keepLoggedIn=false, saving session to in-memory map');
      _session['token'] = token;
      _session['expirationTime'] = expiration;
      _session['uname'] = uname;
      _session['usertype'] = usertype;
      if (planName != null) _session['shop_plan_name'] = planName;
      // Shop ID and name are already saved to SharedPreferences above
    }

    print('✅ [DEBUG STORAGE] Session save complete');
  }

  Future<void> savePlanName(String planName) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey('token')) {
      prefs.setString('shop_plan_name', planName);
    } else {
      _session['shop_plan_name'] = planName;
    }
  }

  Future<void> saveUuid(String uuid) async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setString('user_uuid', uuid);
  }

  Future<String?> getUuid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('user_uuid');
  }

  Future<String?> getToken() async {
    if (_session.containsKey('token')) return _session['token'];
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }

  Future<String?> getUsertype() async {
    if (_session.containsKey('usertype')) return _session['usertype'];
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('usertype');
  }

  Future<int?> getExpiration() async {
    String? raw;
    if (_session.containsKey('expirationTime')) {
      raw = _session['expirationTime'];
    } else {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString('expirationTime');
    }
    return raw != null ? int.tryParse(raw) : null;
  }

  Future<bool> isTokenExpired() async {
    final token = await getToken();
    if (token == null) return true;
    final exp = await getExpiration();
    if (exp == null) return true;
    return DateTime.now().millisecondsSinceEpoch > exp;
  }

  Future<void> logout() async {
    _session.clear();
    final prefs = await SharedPreferences.getInstance();
    for (final key in ['token', 'expirationTime', 'uname', 'usertype',
      'shop_id', 'shop_name', 'shop_plan_name']) {
      prefs.remove(key);
    }
  }
}
