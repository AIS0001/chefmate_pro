import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';
import 'storage_service.dart';

class ReportsService {
  static final ReportsService _i = ReportsService._();
  ReportsService._();
  static ReportsService get instance => _i;

  Future<Map<String, String>> _headers() async {
    final token = await StorageService.instance.getToken();
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Future<Map<String, String>> _shopParams() async {
    final prefs  = await SharedPreferences.getInstance();
    final shopId = prefs.getString('shop_id');
    return shopId != null ? {'shop_id': shopId} : {};
  }

  Uri _uri(String path, [Map<String, String>? params]) {
    final uri = Uri.parse('$kBaseUrl$path');
    return params != null && params.isNotEmpty
        ? uri.replace(queryParameters: params)
        : uri;
  }

  Future<List<Map<String, dynamic>>> _getList(String path,
      [Map<String, String>? extra]) async {
    try {
      final sp  = await _shopParams();
      final all = <String, String>{...sp, if (extra != null) ...extra};
      final res = await http.get(
        _uri(path, all.isEmpty ? null : all),
        headers: await _headers(),
      );
      if (res.statusCode != 200) return [];
      final body = jsonDecode(res.body);
      if (body is List) return List<Map<String, dynamic>>.from(body);
      if (body is Map) {
        final d = body['data'];
        if (d is List) return List<Map<String, dynamic>>.from(d);
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>?> _getMap(String path,
      [Map<String, String>? extra]) async {
    try {
      final sp  = await _shopParams();
      final all = <String, String>{...sp, if (extra != null) ...extra};
      final res = await http.get(
        _uri(path, all.isEmpty ? null : all),
        headers: await _headers(),
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        return (body['data'] as Map<String, dynamic>?) ?? body;
      }
    } catch (_) {}
    return null;
  }

  // ── Dashboard ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> fetchDashboardMetrics() =>
      _getMap('/analytics/dashboard');

  Future<List<Map<String, dynamic>>> fetchDailySalesTrend() =>
      _getList('/analytics/daily-sales-trend');

  Future<Map<String, dynamic>?> fetchFoodLiquorSale() =>
      _getMap('/analytics/food-liquor-sale');

  // ── Bill History ──────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchAllBills() =>
      _getList('/fetchdata/final_bill/setup_date/');

  // ── Day Close ─────────────────────────────────────────────────────────
  // URL format mirrors React fetchData():
  //   new URLSearchParams({ setup_date, shop_id }).toString()
  //   → /fetchdata/final_bill/id/setup_date=YYYY-MM-DD&shop_id=X
  // All WHERE params must be in the PATH segment, not as query params,
  // because the backend parses the path wildcard as WHERE conditions.

  Future<String> _shopSeg() async {
    final prefs  = await SharedPreferences.getInstance();
    final shopId = prefs.getString('shop_id');
    return shopId != null ? '&shop_id=$shopId' : '';
  }

  Future<List<Map<String, dynamic>>> fetchBillsForDate(String date) async {
    final enc  = Uri.encodeComponent(date);
    final shop = await _shopSeg();
    return _getList('/fetchdata/final_bill/id/setup_date=$enc$shop');
  }

  Future<List<Map<String, dynamic>>> fetchOrderItemsForDate(String date) async {
    final enc  = Uri.encodeComponent(date);
    final shop = await _shopSeg();
    return _getList('/fetchdata/order_items/id/setup_date=$enc$shop');
  }

  Future<List<Map<String, dynamic>>> fetchDayCloseSummary(String date) async {
    final enc  = Uri.encodeComponent(date);
    final shop = await _shopSeg();
    return _getList('/fetchdata/day_close_summary/id/close_date=$enc$shop');
  }

  /// Cancels a bill the same way the web app does: POST /stock/cancel-bill/:id,
  /// which reverts the stock deducted for it and marks the bill + its
  /// order_items cancelled in one backend transaction (see
  /// stockController.cancelBillStock). [isCreditBill] mirrors React's
  /// confirmCancelBill - credit-paid bills also get their ledger entry removed.
  Future<bool> cancelBill(dynamic billId, String reason, {bool isCreditBill = false}) async {
    try {
      final r = await http.post(
        _uri('/stock/cancel-bill/$billId'),
        headers: await _headers(),
        body: jsonEncode({'reason': reason.isEmpty ? 'Cancelled' : reason}),
      );
      if (r.statusCode != 200) return false;

      if (isCreditBill) {
        try {
          await http.delete(
            _uri('/deletebyid/ledger_entries/transaction_id/$billId'),
            headers: await _headers(),
          );
        } catch (_) {
          // Non-fatal - bill is still cancelled, same as React's behavior.
        }
      }

      return true;
    } catch (_) {}
    return false;
  }

  Future<bool> saveDayClose(Map<String, dynamic> data,
      {Map<String, dynamic>? cashDrawer}) async {
    try {
      final sp      = await _shopParams();
      final headers = await _headers();
      final summaryBody = jsonEncode({...sp, ...data});
      final summaryUri  = _uri('/insertdata/day_close_summary');

      print('📅 [DAY-CLOSE] POST $summaryUri');
      print('📅 [DAY-CLOSE] shop_params: $sp');
      print('📅 [DAY-CLOSE] summary body: $summaryBody');

      final res = await http.post(summaryUri, headers: headers, body: summaryBody);

      print('📅 [DAY-CLOSE] summary status: ${res.statusCode}');
      print('📅 [DAY-CLOSE] summary response: ${res.body}');

      if (res.statusCode == 200 || res.statusCode == 201) {
        if (cashDrawer != null) {
          try {
            final drawerBody = jsonEncode({...sp, ...cashDrawer});
            final drawerUri  = _uri('/insertdata/cash_drawer');

            print('💰 [DAY-CLOSE] POST $drawerUri');
            print('💰 [DAY-CLOSE] drawer body: $drawerBody');

            final dr = await http.post(drawerUri, headers: headers, body: drawerBody);

            print('💰 [DAY-CLOSE] drawer status: ${dr.statusCode}');
            print('💰 [DAY-CLOSE] drawer response: ${dr.body}');
          } catch (e) {
            print('💰 [DAY-CLOSE] drawer error: $e');
          }
        }
        return true;
      }

      print('❌ [DAY-CLOSE] Failed — unexpected status ${res.statusCode}');
    } catch (e, st) {
      print('❌ [DAY-CLOSE] Exception: $e');
      print('❌ [DAY-CLOSE] Stack: $st');
    }
    return false;
  }

  // ── Kyotee Commission ─────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchKyotees() =>
      _getList('/kyotees/list');

  Future<List<Map<String, dynamic>>> fetchKyoteeCommissions({
    required String fromDate,
    required String toDate,
    int? kyoteeId,
  }) =>
      _getList('/kyotee-commissions/report', {
        'from_date': fromDate,
        'to_date': toDate,
        if (kyoteeId != null) 'kyotee_id': '$kyoteeId',
      });

  // ── Item Wise Summary ─────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchItemsForDate(String date) async {
    final enc  = Uri.encodeComponent(date);
    final shop = await _shopSeg();
    return _getList('/fetchdata/order_items/id/setup_date=$enc$shop');
  }

  Future<List<Map<String, dynamic>>> fetchCategories() =>
      _getList('/fetchdata/categories/id/');
}
