import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../services/auth_service.dart' show kBaseUrl;
import '../services/storage_service.dart';

String _pad(int v) => v.toString().padLeft(2, '0');

String _fmt(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// Returns the current business/setup date.
///
/// Logic:
///   business_date = last_close_date + 1 day
///   BUT if that computed date is BEFORE today (day close was done long ago),
///   fall back to today — so old stale close records don't backdate new bills.
///
/// Fallback: today when no day-close records exist or on network error.
Future<String> getNextSetupDate() async {
  final now   = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  try {
    final prefs  = await SharedPreferences.getInstance();
    final shopId = prefs.getString('shop_id');
    final token  = await StorageService.instance.getToken();
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };

    // Filter by shop_id so multi-shop setups don't cross-pollute dates
    final shopFilter = shopId != null ? 'shop_id=$shopId' : '';
    final uri = Uri.parse('$kBaseUrl/fetchdata/day_close_summary/close_date/$shopFilter');
    final response = await http.get(uri, headers: headers);

    if (response.statusCode == 200) {
      final body = jsonDecode(response.body);
      final data = body['data'] ?? body;

      if (data is List && data.isNotEmpty) {
        // Sort descending — latest close date first
        data.sort((a, b) {
          final da = DateTime.tryParse(a['close_date']?.toString() ?? '') ?? DateTime(2000);
          final db = DateTime.tryParse(b['close_date']?.toString() ?? '') ?? DateTime(2000);
          return db.compareTo(da);
        });

        final lastCloseStr = data[0]['close_date']?.toString();
        if (lastCloseStr != null) {
          final lastClose = DateTime.tryParse(lastCloseStr.substring(0, 10));
          if (lastClose != null) {
            final nextBizDay = DateTime(
                lastClose.year, lastClose.month, lastClose.day)
                .add(const Duration(days: 1));

            // If the next business day is in the past (stale close record),
            // use today instead of back-dating new bills.
            final effective = nextBizDay.isBefore(today) ? today : nextBizDay;
            return _fmt(effective);
          }
        }
      }
    }
  } catch (_) {}

  // Network error or no records — use today
  return _fmt(today);
}
