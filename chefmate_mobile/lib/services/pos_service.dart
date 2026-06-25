import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/pos_models.dart';
import '../services/storage_service.dart';
import 'auth_service.dart';

class PosService {
  static final PosService _i = PosService._();
  PosService._();
  static PosService get instance => _i;

  Future<Map<String, String>> _headers() async {
    final token = await StorageService.instance.getToken();
    final prefs = await SharedPreferences.getInstance();
    final shopId = prefs.getString('shop_id');
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
      if (shopId != null) 'x-shop-id': shopId,
    };
  }

  Uri _uri(String path, [Map<String, String>? params]) {
    final uri = Uri.parse('$kBaseUrl$path');
    return (params != null && params.isNotEmpty)
        ? uri.replace(queryParameters: params)
        : uri;
  }

  Future<List<Map<String, dynamic>>> _getList(String path,
      [Map<String, String>? params]) async {
    final res =
        await http.get(_uri(path, params), headers: await _headers());
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is List) return List<Map<String, dynamic>>.from(body);
    if (body is Map && body['data'] is List) {
      return List<Map<String, dynamic>>.from(body['data'] as List);
    }
    return [];
  }

  // ── Initial Data ──────────────────────────────────────────────────────

  Future<List<PosCategory>> fetchCategories() async {
    // Route: GET /fetchdata/:tblname/:orderby/*whereParams
    final list = await _getList('/fetchdata/categories/id/');
    return list.map(PosCategory.fromJson).toList();
  }

  Future<List<PosTable>> fetchTables({bool onlyOccupied = false}) async {
    final path = onlyOccupied
        ? '/fetchdata/tablelist/id/status=1'
        : '/fetchdata/tablelist/id/';
    final list = await _getList(path);
    return list.map(PosTable.fromJson).toList();
  }

  Future<List<Map<String, dynamic>>> fetchOrderItems(String tableName) async {
    final enc = Uri.encodeComponent(tableName);
    final prefs = await SharedPreferences.getInstance();
    final shopId = prefs.getString('shop_id');

    print('📋 [DEBUG ORDER ITEMS] Fetching items for table: $tableName');
    print('   Encoded table name: $enc');
    print('   Shop ID: $shopId');

    // Use the EXACT React format: table_number=TABLE%20NAME&status=1&shop_id=ID
    // NO quotes around table name!
    print('   Attempting API call...');

    // Format 1: Exact React format - URL encoded table name without quotes
    var url = '/fetchdata/order_items/id/table_number=$enc&status=1&shop_id=$shopId';
    print('   API URL: $url');
    var items = await _getList(url);

    if (items.isEmpty) {
      print('   No items found with shop_id filter');

      // Fallback: Try without shop_id (in case backend doesn't filter by it)
      url = '/fetchdata/order_items/id/table_number=$enc&status=1';
      print('   Retrying without shop_id: $url');
      items = await _getList(url);

      if (items.isEmpty) {
        print('   Still no items - trying fetch all with client-side filter');
        // Format 3: Fetch all and filter client-side as last resort
        url = '/fetchdata/order_items/id/';
        final allItems = await _getList(url);
        print('   Total items in database: ${allItems.length}');

        // Filter client-side: exact match on table_number with status=1
        items = allItems.where((item) {
          final itemTableNumber = item['table_number']?.toString() ?? '';
          return itemTableNumber == tableName && item['status'].toString() == '1';
        }).toList();

        print('   After client-side filter: ${items.length} items');
      }
    }

    print('   ✅ Final items found: ${items.length}');
    if (items.isNotEmpty) {
      for (var item in items) {
        print('      - ${item['item_name']}: qty=${item['quantity']}, table=${item['table_number']}, status=${item['status']}');
      }
    }

    return items;
  }

  Future<Map<String, dynamic>?> fetchTaxConfig() async {
    final list = await _getList('/fetchdata/taxes/id/status=active');
    return list.isNotEmpty ? list.first : null;
  }

  // Save bill — returns {billId, invNumber} or null on error.
  Future<Map<String, dynamic>?> saveBillFull({
    required String tableNumber,
    required double subtotal,
    required String discountType,
    required double discountValue,
    required double discountAmount,
    required double subtotalAfterDiscount,
    required double tax,
    required double totalAmount,
    required double roundOff,
    required double grandTotal,
    required String paymentMode,
    required String setupDate,
    String remark = '',
  }) async {
    final prefs  = await SharedPreferences.getInstance();
    final shopId = int.tryParse(prefs.getString('shop_id') ?? '');
    final res = await http.post(
      _uri('/savebill'),
      headers: await _headers(),
      body: jsonEncode({
        'customer_id': null,
        if (shopId != null) 'shop_id': shopId,
        'tablenumber': tableNumber,
        'subtotal': subtotal.toStringAsFixed(2),
        'discount_type': discountType,
        'discount_value': discountValue,
        'discount_amount': discountAmount.toStringAsFixed(2),
        'subtotal_afterdiscount': subtotalAfterDiscount.toStringAsFixed(2),
        'tax': tax.toStringAsFixed(2),
        'total_amount': totalAmount.toStringAsFixed(2),
        'round_off': roundOff.toStringAsFixed(2),
        'grand_total': grandTotal.toStringAsFixed(2),
        'payment_mode': paymentMode,
        'status': 0,
        'setup_date': setupDate,
        'remark': remark,
      }),
    );
    if (res.statusCode == 200 || res.statusCode == 201) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return {
        'billId': body['bill_id'],
        'invNumber': body['inv_number']?.toString() ?? body['bill_id']?.toString() ?? '',
      };
    }
    return null;
  }

  Future<void> updateOrderItemsAfterBill(
      String tableName, String invoiceNumber, String setupDate) async {
    final prefs = await SharedPreferences.getInstance();
    final shopId = int.tryParse(prefs.getString('shop_id') ?? '');
    await http.put(
      _uri('/updatedata/order_items'),
      headers: await _headers(),
      body: jsonEncode({
        if (shopId != null) 'shop_id': shopId,
        'updatedFields': {
          'status': 0,
          'invoice_number': invoiceNumber,
          'setup_date': setupDate,
        },
        'where': {'table_number': tableName, 'status': 1},
      }),
    );
  }

  Future<int> fetchMaxOrderNumber(String username) async {
    // Route: GET /getmaxordernumber/:tbl/:col1/:val1/:field — already returns max+1
    final res = await http.get(
      _uri('/getmaxordernumber/orders/userid/$username/order_number'),
      headers: await _headers(),
    );
    if (res.statusCode != 200) return 1;
    final body = jsonDecode(res.body);
    final raw = body['data'] ?? 1;
    return int.tryParse(raw.toString()) ?? 1;
  }

  // ── Lazy Category Data ────────────────────────────────────────────────

  Future<List<PosSubCategory>> fetchSubCategories(int catId) async {
    // whereParams is URLSearchParams encoded as path segment
    final list = await _getList('/fetchdata/subcategory/id/cat_id=$catId');
    return list.map(PosSubCategory.fromJson).toList();
  }

  Future<List<PosItem>> fetchItemsByCategory(int catId) async {
    // Route: GET /fetchdatafromtwotables/:tbl1/:tbl2/:col1/:col2/:orderby?where=...
    // where value wrapped in single quotes: catid='5'
    final list = await _getList(
      '/fetchdatafromtwotables/items/item_images/id/product_id/t1.id',
      {'where': "catid='$catId'"},
    );
    return list
        .where((j) =>
            j['iname'] != null &&
            (j['product_id'] ?? j['id']) != null)
        .map(PosItem.fromJson)
        .toList();
  }

  // ── Units ─────────────────────────────────────────────────────────────

  Future<List<PosUnit>> fetchUnits(int productId) async {
    final res = await http.get(
        _uri('/stock/units/$productId'), headers: await _headers());
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    final raw = body['data'] ?? body;
    if (raw is! List) return [];
    return List<Map<String, dynamic>>.from(raw)
        .map(PosUnit.fromJson)
        .toList();
  }

  // ── Order & KOT ───────────────────────────────────────────────────────

  Future<bool> saveOrder({
    required String username,
    required int orderNumber,
    required String tableNumber,
    required double totalAmount,
    required List<CartItem> items,
    required String setupDate,
    int? tableCatId,
  }) async {
    final headers = await _headers();

    final orderItems = items
        .map((item) => {
              'order_number': orderNumber,
              'table_number': tableNumber,
              'item_name': item.displayName,
              'quantity':
                  double.parse(item.quantity.toStringAsFixed(2)),
              'price': item.price,
              'total_amount':
                  double.parse(item.lineTotal.toStringAsFixed(2)),
              'status': '1',
              'uom': item.unitName,
              'weight_based': 0,
              'setup_date': setupDate,
              'item_type': item.itemType,
              'item_group': item.itemGroup ?? item.itemType,
              'category_id': item.categoryId,
              'category_name': item.categoryName,
              'subcategory_id': item.subcategoryId,
              'table_cat_id': tableCatId,
            })
        .toList();

    print('💾 [DEBUG SAVE ORDER] Saving order items:');
    print('   Order Number: $orderNumber');
    print('   Table: $tableNumber');
    print('   Table Cat ID (parameter): $tableCatId');
    print('   Items Count: ${orderItems.length}');
    for (var item in orderItems) {
      print('      - ${item['item_name']}: qty=${item['quantity']}, status=${item['status']}');
      print('        category_id=${item['category_id']}, subcategory_id=${item['subcategory_id']}, table_cat_id=${item['table_cat_id']}');
    }

    final orderRes = await http.post(
      _uri('/insertdata/orders'),
      headers: headers,
      body: jsonEncode({
        'userid': username,
        'order_number': orderNumber,
        'table_number': tableNumber,
        'total_amount': totalAmount,
        'status': '1',
      }),
    );

    print('   Order Response Status: ${orderRes.statusCode}');

    // Add shop_id to request if available (needed for multi-shop support)
    final prefs = await SharedPreferences.getInstance();
    final shopId = int.tryParse(prefs.getString('shop_id') ?? '');

    print('   Shop ID for request: $shopId');

    final itemsRes = await http.post(
      _uri('/insertdatabulk/order_items'),
      headers: headers,
      body: jsonEncode({
        if (shopId != null) 'shop_id': shopId,
        'items': orderItems,
      }),
    );

    print('   Items Response Status: ${itemsRes.statusCode}');
    print('   Items Response Body: ${itemsRes.body}');

    if (itemsRes.statusCode == 200) {
      final body = jsonDecode(itemsRes.body);
      final success = body['success'] == true;
      print('   ✅ Items saved. Success: $success');
      return success;
    } else {
      print('   ❌ Items save failed. Status: ${itemsRes.statusCode}');
      print('   Error: ${itemsRes.body}');
      // Also return false if items endpoint fails
      return false;
    }
  }

  Future<bool> saveBill({
    required String tableNumber,
    required double subtotal,
    required double subtotalAfterDiscount,
    required double tax,
    required String discountType,
    required double discountValue,
    required double roundOff,
    required double grandTotal,
    required String paymentMode,
    required String setupDate,
    int? customerId,
  }) async {
    final prefs  = await SharedPreferences.getInstance();
    final shopId = int.tryParse(prefs.getString('shop_id') ?? '');
    final res = await http.post(
      _uri('/savebill'),
      headers: await _headers(),
      body: jsonEncode({
        'customer_id': customerId,
        if (shopId != null) 'shop_id': shopId,
        'tablenumber': tableNumber,
        'subtotal': subtotal,
        'subtotal_afterdiscount': subtotalAfterDiscount,
        'tax': tax,
        'discount_type': discountType,
        'discount_value': discountValue,
        'round_off': roundOff,
        'grand_total': grandTotal,
        'payment_mode': paymentMode,
        'status': 'Paid',
        'setup_date': setupDate,
      }),
    );
    return res.statusCode == 200 || res.statusCode == 201;
  }

  Future<void> updateTableStatus(String tableName, int status) async {
    final prefs = await SharedPreferences.getInstance();
    final shopIdStr = prefs.getString('shop_id');
    final shopId = shopIdStr != null ? int.tryParse(shopIdStr) : null;

    print('🔧 [DEBUG API] updateTableStatus called: $tableName → status: $status');
    print('   URL: ${_uri('/updatedata/tablelist')}');
    print('   Shop ID String from prefs: "$shopIdStr"');
    print('   Shop ID Parsed: $shopId');

    final requestBody = {
      if (shopId != null) 'shop_id': shopId,
      'updatedFields': {'status': status},
      'where': {'name': tableName},
    };
    print('   Request Body: $requestBody');

    final response = await http.put(
      _uri('/updatedata/tablelist'),
      headers: await _headers(),
      body: jsonEncode(requestBody),
    );
    print('   Response Status: ${response.statusCode}');
    if (response.statusCode != 200) {
      print('   ❌ ERROR Response: ${response.body}');
    } else {
      print('   ✅ SUCCESS: Table status updated');
    }
  }

  // ── Kyotee ───────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchKyotees() async {
    try {
      final res = await http.get(_uri('/kyotees/list'), headers: await _headers());
      if (res.statusCode != 200) return [];
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['success'] != true) return [];
      final raw = body['data'];
      if (raw is! List) return [];
      return List<Map<String, dynamic>>.from(raw)
          .where((k) => k['status'] == 'active')
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> addKyotee(String name, {String phone = ''}) async {
    try {
      final res = await http.post(
        _uri('/kyotees/create'),
        headers: await _headers(),
        body: jsonEncode({'name': name.trim(), 'phone': phone, 'status': 'active'}),
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        if (body['success'] == true) return body['data'] as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveKyoteeCommissions({
    required int orderNumber,
    required String tableName,
    required String setupDate,
    required String username,
    required List<Map<String, dynamic>> assignments,
  }) async {
    if (assignments.isEmpty) return;
    try {
      await http.post(
        _uri('/kyotee-commissions/bulk-save'),
        headers: await _headers(),
        body: jsonEncode({
          'commissions': assignments.map((a) => {
                'kyotee_id': a['kyoteeId'],
                'kyotee_name': a['kyoteeName'],
                'item_id': a['itemId'],
                'item_name': a['itemName'],
                'order_number': orderNumber,
                'table_number': tableName,
                'sale_amount': a['saleAmount'],
                'commission_rate': 0,
                'commission_amount': a['commissionAmount'],
                'sale_date': setupDate,
                'setup_date': setupDate,
                'userid': username,
              }).toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> deductStock({
    required int productId,
    required int unitId,
    required double quantity,
    required int referenceId,
    required String tableNumber,
  }) async {
    await http.post(
      _uri('/stock/remove'),
      headers: await _headers(),
      body: jsonEncode({
        'productId': productId,
        'unitId': unitId,
        'quantity': quantity,
        'referenceType': 'SALE',
        'referenceId': referenceId,
        'notes':
            'Sale - Order #$referenceId - Table: $tableNumber',
      }),
    );
  }

  // order_items only persists item_name/catid/subcatid/quantity (no
  // product_id or unit_id - see insertdatabulk in the backend), so the item
  // sold has to be re-resolved by name + category before stock can be
  // deducted at bill time.
  Future<List<Map<String, dynamic>>> _findItemsByNameAndCategory(
      String name, int? catId, int? subcatId) async {
    final enc = Uri.encodeComponent(name);
    var path = '/fetchdata/items/id/iname=$enc';
    if (catId != null) path += '&catid=$catId';
    if (subcatId != null) path += '&subcatid=$subcatId';
    return _getList(path);
  }

  /// Deducts stock for every stockable item in a paid bill.
  /// Returns the names of items that couldn't be auto-deducted (not found,
  /// not stockable, or sold in an ambiguous unit) so the caller can warn
  /// the user instead of silently under/over-deducting.
  ///
  /// Each deduction is logged with `referenceId` = the order_items row's
  /// own `order_id` (falling back to [billId] if absent), matching how the
  /// React POS tags sale deductions (by order number, not final_bill.id -
  /// final_bill has no stored link back to the order). Cancelling a bill
  /// later resolves stock to reverse through that same order_id, so this
  /// has to stay consistent.
  Future<List<String>> deductStockForBill({
    required List<Map<String, dynamic>> orderItems,
    required int billId,
    required String tableNumber,
  }) async {
    final skipped = <String>[];

    for (final row in orderItems) {
      final name = row['item_name']?.toString() ?? '';
      final quantity = double.tryParse(row['quantity']?.toString() ?? '') ?? 0;
      if (name.isEmpty || quantity <= 0) continue;

      final referenceId = int.tryParse(row['order_id']?.toString() ?? '') ?? billId;
      final catId = int.tryParse(row['catid']?.toString() ?? '');
      final subcatId = int.tryParse(row['subcatid']?.toString() ?? '');

      try {
        var matches = await _findItemsByNameAndCategory(name, catId, subcatId);
        if (matches.isEmpty && catId != null) {
          // Subcategory match too strict (e.g. row predates subcatid) - retry by category only.
          matches = await _findItemsByNameAndCategory(name, catId, null);
        }

        if (matches.length != 1) {
          skipped.add(name);
          continue;
        }

        final item = matches.first;
        final isStockable = item['isstockable'] == 1 ||
            item['isstockable'] == true ||
            '${item['isstockable']}' == '1';
        if (!isStockable) continue;

        final productId = int.tryParse(item['id']?.toString() ?? '');
        if (productId == null) {
          skipped.add(name);
          continue;
        }

        final units = await fetchUnits(productId);
        if (units.length != 1) {
          // Multiple sale units (convertible/multiple) and the original uom
          // sold isn't persisted on order_items - can't deduct without
          // risking the wrong unit, so leave it for manual adjustment.
          skipped.add(name);
          continue;
        }

        await deductStock(
          productId: productId,
          unitId: units.first.id,
          quantity: quantity,
          referenceId: referenceId,
          tableNumber: tableNumber,
        );
      } catch (_) {
        skipped.add(name);
      }
    }

    return skipped;
  }
}
