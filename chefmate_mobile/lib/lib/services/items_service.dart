import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';
import 'storage_service.dart';

class ItemsService {
  static final ItemsService _i = ItemsService._();
  ItemsService._();
  static ItemsService get instance => _i;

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

  // ── Items ─────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchItems() => _getList('/fetchdata/items/id/');

  Future<List<Map<String, dynamic>>> fetchCategories() => _getList('/fetchdata/categories/id/');

  Future<List<Map<String, dynamic>>> fetchSubcategories({String? catId}) {
    final extra = catId != null ? {'cat_id': catId} : null;
    return _getList('/fetchdata/subcategory/id/', extra);
  }

  Future<List<Map<String, dynamic>>> fetchTaxes() => _getList('/fetchdata/taxes/id/');

  Future<List<Map<String, dynamic>>> fetchUnits() => _getList('/fetchdata/units/id/');

  Future<String?> fetchNextItemCode() async {
    try {
      final res = await http.get(_uri('/getnextitemcode'), headers: await _headers());
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final code = body?['data']?['next_item_code'];
        return code?.toString();
      }
    } catch (_) {}
    return null;
  }

  /// Creates a new item. Returns the new item's id, or throws on failure
  /// so the caller can surface the real backend error to the user.
  Future<int?> insertItem(Map<String, dynamic> payload) async {
    final sp = await _shopParams();
    final uri = _uri('/insertdata/items', sp.isEmpty ? null : sp);
    debugPrint('📤 [insertItem] POST $uri');
    debugPrint('📤 [insertItem] payload: ${jsonEncode(payload)}');
    try {
      final res = await http.post(
        uri,
        headers: await _headers(),
        body: jsonEncode(payload),
      );
      debugPrint('📥 [insertItem] status: ${res.statusCode}');
      debugPrint('📥 [insertItem] body: ${res.body}');
      if (res.statusCode == 200 || res.statusCode == 201) {
        final body = jsonDecode(res.body);
        final id = body?['id'] ?? body?['data']?['id'] ?? body?['insertId'];
        if (id is int) return id;
        final parsed = int.tryParse(id?.toString() ?? '');
        if (parsed != null) return parsed;
        debugPrint('⚠️ [insertItem] success status but no id in response body');
        return null;
      }
      final err = _tryDecode(res.body);
      throw Exception(err?['message'] ?? 'HTTP ${res.statusCode}: ${res.body}');
    } catch (e) {
      debugPrint('❌ [insertItem] error: $e');
      rethrow;
    }
  }

  /// Updates an item. Returns true on confirmed success, or throws on
  /// failure so the caller can surface the real backend error to the user.
  Future<bool> updateItem(dynamic id, Map<String, dynamic> updatedFields) async {
    final sp = await _shopParams();
    final uri = _uri('/updatedata/items', sp.isEmpty ? null : sp);
    final payload = {
      'updatedFields': updatedFields,
      'where': {'id': id},
    };
    debugPrint('📤 [updateItem] PUT $uri');
    debugPrint('📤 [updateItem] payload: ${jsonEncode(payload)}');
    try {
      final res = await http.put(
        uri,
        headers: await _headers(),
        body: jsonEncode(payload),
      );
      debugPrint('📥 [updateItem] status: ${res.statusCode}');
      debugPrint('📥 [updateItem] body: ${res.body}');
      if (res.statusCode == 200) return true;
      final err = _tryDecode(res.body);
      throw Exception(err?['message'] ?? 'HTTP ${res.statusCode}: ${res.body}');
    } catch (e) {
      debugPrint('❌ [updateItem] error: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> deleteItem(dynamic itemId) async {
    try {
      final res = await http.delete(_uri('/deleteitem/$itemId'), headers: await _headers());
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        return {'success': true, ...?(body is Map<String, dynamic> ? body : null)};
      }
      final body = _tryDecode(res.body);
      return {'success': false, 'message': body?['message'] ?? 'HTTP ${res.statusCode} error'};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> deleteBulkItems(List<dynamic> itemIds) async {
    try {
      final res = await http.post(
        _uri('/deleteitems/bulk'),
        headers: await _headers(),
        body: jsonEncode({'ids': itemIds, 'columnName': 'id'}),
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        return {
          'success': true,
          'affectedRows': body?['affectedRows'] ?? body?['data']?['affectedRows'] ?? itemIds.length,
        };
      }
      final body = _tryDecode(res.body);
      return {'success': false, 'message': body?['message'] ?? 'HTTP ${res.statusCode} error'};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  // ── Stock units / variants ───────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchUnitsForItem(dynamic productId) async {
    try {
      final res = await http.get(_uri('/stock/units/$productId'), headers: await _headers());
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final list = body is List ? body : body?['data'];
        if (list is List) return List<Map<String, dynamic>>.from(list);
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>?> createUnit(Map<String, dynamic> payload) async {
    try {
      final res = await http.post(
        _uri('/stock/units/create'),
        headers: await _headers(),
        body: jsonEncode(payload),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final body = jsonDecode(res.body);
        return (body?['data'] as Map<String, dynamic>?) ?? body as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> createVariant(Map<String, dynamic> payload) async {
    try {
      final res = await http.post(
        _uri('/stock/variants/create'),
        headers: await _headers(),
        body: jsonEncode(payload),
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateProductUnit(dynamic unitId, Map<String, dynamic> updatedFields) async {
    try {
      final res = await http.put(
        _uri('/updatedata/product_units'),
        headers: await _headers(),
        body: jsonEncode({
          'updatedFields': updatedFields,
          'where': {'id': unitId},
        }),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> populateStockConversions(dynamic productId) async {
    try {
      await http.post(
        _uri('/stock/populate-conversions/$productId'),
        headers: await _headers(),
        body: jsonEncode({}),
      );
    } catch (_) {}
  }

  // ── Item images ───────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchItemImages(dynamic productId) =>
      _getList('/fetchdata/item_images/id/', {'product_id': '$productId'});

  Future<bool> uploadItemImages(dynamic productId, List<File> images) async {
    if (images.isEmpty) return true;
    final sp  = await _shopParams();
    final uri = _uri('/addnewproduct/item_images', sp.isEmpty ? null : sp);
    debugPrint('📤 [uploadItemImages] POST $uri (productId=$productId, files=${images.length})');
    try {
      final token = await StorageService.instance.getToken();
      final req   = http.MultipartRequest('POST', uri);
      req.headers['Authorization'] = 'Bearer $token';
      req.fields['product_id'] = '$productId';
      for (final img in images) {
        final mimeType = lookupMimeType(img.path) ?? 'image/jpeg';
        debugPrint('📤 [uploadItemImages] file: ${img.path} ($mimeType)');
        req.files.add(await http.MultipartFile.fromPath(
          'images',
          img.path,
          contentType: MediaType.parse(mimeType),
        ));
      }
      final streamed = await req.send();
      final res = await http.Response.fromStream(streamed);
      debugPrint('📥 [uploadItemImages] status: ${res.statusCode}');
      debugPrint('📥 [uploadItemImages] body: ${res.body}');
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('❌ [uploadItemImages] error: $e');
      return false;
    }
  }

  String resolveImageUrl(Map<String, dynamic> img) {
    final raw = (img['filename'] ?? img['file_name'] ?? img['path'] ?? img['image_url'] ?? '').toString();
    if (raw.isEmpty) return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    final name = raw.replaceAll('\\', '/').split('/').last;
    final base = kBaseUrl.replaceFirst(RegExp(r'/api/?$'), '');
    return '$base/uploads/$name';
  }

  Map<String, dynamic>? _tryDecode(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }
}
