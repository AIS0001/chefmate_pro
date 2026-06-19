import 'dart:convert';
import 'dart:io';
import 'package:gcprinter/gcprinter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/pos_models.dart';
import '../screens/printer_settings_screen.dart';

const int _kDefaultPort = 9100;

class _ShopInfo {
  final String name;
  final String address;
  final String phone;
  final String taxId;
  final String email;
  _ShopInfo(this.name, this.address, this.phone, this.taxId, this.email);
}

class _PrinterConfig {
  final String ip;
  final int port;
  final int lineWidth;
  final String shopName;
  final String shopAddress;
  final String shopPhone;
  final String shopTaxId;
  final String shopEmail;
  _PrinterConfig(this.ip, this.port, this.lineWidth,
      {required this.shopName,
      required this.shopAddress,
      required this.shopPhone,
      required this.shopTaxId,
      required this.shopEmail});
}

class PrinterService {
  static final PrinterService _i = PrinterService._();
  PrinterService._();
  static PrinterService get instance => _i;

  Future<_ShopInfo> _fetchShopInfo(SharedPreferences prefs) async {
    // Fetch company details from API
    String shopName = prefs.getString('shop_name') ?? 'NightPulse';
    String shopAddress = '';
    String shopPhone = '';
    String shopTaxId = '';
    String shopEmail = '';

    try {
      final token = prefs.getString('token') ?? '';
      // Use same API endpoint as React app: /fetchdata/companyinfo/id/
      final response = await http.get(
        Uri.parse('${const String.fromEnvironment('API_URL', defaultValue: 'http://localhost:3000')}/fetchdata/companyinfo/id/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<dynamic> companyList = [];

        // Handle both response formats: direct list or wrapped in data property
        if (data is List) {
          companyList = data;
        } else if (data is Map && data['data'] is List) {
          companyList = data['data'] as List;
        }

        if (companyList.isNotEmpty) {
          final companyData = companyList[0] as Map<String, dynamic>;
          shopName = companyData['shop_name'] ?? companyData['name'] ?? companyData['company_name'] ?? shopName;
          shopAddress = companyData['address'] ?? '';
          shopPhone = companyData['phone_number'] ?? companyData['phone'] ?? '';
          shopTaxId = companyData['tax_id'] ?? '';
          shopEmail = companyData['email'] ?? '';
        }
      }
    } catch (_) {
      // Fallback to empty strings if API call fails
    }

    return _ShopInfo(shopName, shopAddress, shopPhone, shopTaxId, shopEmail);
  }

  Future<_PrinterConfig?> _fetchConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final type  = prefs.getString(kPrefPrinterType) ?? 'dummy';
      if (type == 'dummy') return null;

      final ip = prefs.getString(kPrefPrinterIp) ?? '';
      if (ip.isEmpty) return null;

      final port  = int.tryParse(prefs.getString(kPrefPrinterPort) ?? '') ?? _kDefaultPort;
      final width = prefs.getString(kPrefPrinterPaperWidth) == '58' ? 32 : 48;
      final shop  = await _fetchShopInfo(prefs);

      return _PrinterConfig(ip, port, width,
        shopName:    shop.name,
        shopAddress: shop.address,
        shopPhone:   shop.phone,
        shopTaxId:   shop.taxId,
        shopEmail:   shop.email,
      );
    } catch (_) {}
    return null;
  }

  // Print KOT via Goodcom built-in POS printer hardware (gcprinter package).
  Future<bool> printKOTGC({
    required int orderNumber,
    required String tableName,
    required List<CartItem> items,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final shop  = await _fetchShopInfo(prefs);
      final now   = DateTime.now();
      final date  = '${_p(now.day)}/${_p(now.month)}/${now.year}';
      final time  = '${_p(now.hour)}:${_p(now.minute)}';

      // First, try to print to kitchen printer IP if configured
      final kitchenIp = prefs.getString('kitchen_printer_ip');
      if (kitchenIp != null && kitchenIp.isNotEmpty) {
        await printKOTToKitchenPrinter(
          orderNumber: orderNumber,
          tableName: tableName,
          items: items,
          kitchenPrinterIp: kitchenIp,
        );
      }

      Gcprinter.drawCustom(shop.name, Gcprinter.fontBigBold, Gcprinter.alignCenter);
      if (shop.address.isNotEmpty) {
        Gcprinter.drawCustom(shop.address, Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      if (shop.phone.isNotEmpty) {
        Gcprinter.drawCustom('Tel: ${shop.phone}', Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      if (shop.taxId.isNotEmpty) {
        Gcprinter.drawCustom('Tax ID: ${shop.taxId}', Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      Gcprinter.drawOneLine();
      Gcprinter.drawCustom('*** KOT ***', Gcprinter.fontMediumBold, Gcprinter.alignCenter);
      Gcprinter.drawOneLine();
      Gcprinter.drawCustom('Order : #$orderNumber', Gcprinter.fontSmall, Gcprinter.alignLeft);
      Gcprinter.drawCustom('Table : $tableName', Gcprinter.fontSmall, Gcprinter.alignLeft);
      Gcprinter.drawCustom('Date  : $date  $time', Gcprinter.fontSmall, Gcprinter.alignLeft);
      Gcprinter.drawOneLine();
      Gcprinter.drawLeftRight('ITEM', 'QTY', Gcprinter.fontSmallBold);
      Gcprinter.drawOneLine();
      for (final c in items) {
        Gcprinter.drawLeftRight(c.displayName, '${c.quantity}', Gcprinter.fontSmall);
      }
      Gcprinter.drawOneLine();
      Gcprinter.drawNewLine();
      Gcprinter.drawCustom('Powered by ChefMate', Gcprinter.fontSmall, Gcprinter.alignCenter);
      Gcprinter.drawCustom('Developed By nCloudnet Softwares Co. Ltd.', Gcprinter.fontSmall, Gcprinter.alignCenter);
      Gcprinter.drawNewLine();
      Gcprinter.printText(true);
      return true;
    } catch (_) {
      return false;
    }
  }

  // Print KOT to a specific kitchen printer IP via network (ESC/POS).
  Future<bool> printKOTToKitchenPrinter({
    required int orderNumber,
    required String tableName,
    required List<CartItem> items,
    required String kitchenPrinterIp,
    int kitchenPrinterPort = 9100,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final shop  = await _fetchShopInfo(prefs);
      final port = int.tryParse(prefs.getString('printer_port_2') ?? '9100') ?? 9100;

      final socket = await Socket.connect(kitchenPrinterIp, port,
          timeout: const Duration(seconds: 6));
      socket.add(_buildKotBytes(
        orderNumber: orderNumber,
        tableName: tableName,
        items: items,
        shopName:    shop.name,
        shopAddress: shop.address,
        shopPhone:   shop.phone,
        shopTaxId:   shop.taxId,
        lineWidth: 48,
      ));
      await socket.flush();
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  // Print invoice via Goodcom built-in POS printer hardware (gcprinter package).
  Future<bool> printInvoiceGC({
    required String tableName,
    required String invoiceNo,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountAmount,
    required double subtotalAfterDiscount,
    required double taxAmount,
    required double roundOff,
    required double grandTotal,
    required String paymentMode,
    double taxRate = 0,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final shop  = await _fetchShopInfo(prefs);
      final now   = DateTime.now();
      final date  = '${_p(now.day)}/${_p(now.month)}/${now.year}';
      final time  = '${_p(now.hour)}:${_p(now.minute)}';
      final isSummary = invoiceNo == 'SUMMARY';

      Gcprinter.drawCustom(shop.name, Gcprinter.fontBigBold, Gcprinter.alignCenter);
      if (shop.address.isNotEmpty) {
        Gcprinter.drawCustom(shop.address, Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      if (shop.phone.isNotEmpty) {
        Gcprinter.drawCustom('Tel: ${shop.phone}', Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      if (shop.email.isNotEmpty) {
        Gcprinter.drawCustom('Email: ${shop.email}', Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      if (shop.taxId.isNotEmpty) {
        Gcprinter.drawCustom('Tax ID: ${shop.taxId}', Gcprinter.fontSmall, Gcprinter.alignCenter);
      }
      Gcprinter.drawOneLine();
      Gcprinter.drawCustom(isSummary ? 'BILL SUMMARY' : 'INVOICE', Gcprinter.fontMediumBold, Gcprinter.alignCenter);
      Gcprinter.drawOneLine();
      Gcprinter.drawCustom('Table : $tableName', Gcprinter.fontSmall, Gcprinter.alignLeft);
      Gcprinter.drawCustom('No    : $invoiceNo', Gcprinter.fontSmall, Gcprinter.alignLeft);
      Gcprinter.drawCustom('Date  : $date  $time', Gcprinter.fontSmall, Gcprinter.alignLeft);
      Gcprinter.drawOneLine();
      Gcprinter.drawText('ITEM', Gcprinter.fontSmallBold, 'QTY', Gcprinter.fontSmallBold, 'TOTAL', Gcprinter.fontSmallBold);
      Gcprinter.drawOneLine();
      for (final it in items) {
        final name  = it['item_name']?.toString() ?? '';
        final qty   = it['quantity']?.toString() ?? '0';
        final total = double.tryParse(it['total_price']?.toString() ?? '0')?.toStringAsFixed(2) ?? '0.00';
        Gcprinter.drawText(name, Gcprinter.fontSmall, qty, Gcprinter.fontSmall, total, Gcprinter.fontSmall);
      }
      Gcprinter.drawOneLine();
      Gcprinter.drawLeftRight('Subtotal:', subtotal.toStringAsFixed(2), Gcprinter.fontSmall);
      if (discountAmount > 0) {
        Gcprinter.drawLeftRight('Discount:', '-${discountAmount.toStringAsFixed(2)}', Gcprinter.fontSmall);
        Gcprinter.drawLeftRight('After Disc:', subtotalAfterDiscount.toStringAsFixed(2), Gcprinter.fontSmall);
      }
      if (taxAmount > 0) {
        Gcprinter.drawLeftRight('Tax (${taxRate.toStringAsFixed(0)}%):', taxAmount.toStringAsFixed(2), Gcprinter.fontSmall);
      }
      if (roundOff.abs() >= 0.01) {
        Gcprinter.drawLeftRight('Round Off:', roundOff.toStringAsFixed(2), Gcprinter.fontSmall);
      }
      Gcprinter.drawOneLine();
      Gcprinter.drawCustom(grandTotal.toStringAsFixed(2), Gcprinter.fontBigBold, Gcprinter.alignCenter);
      Gcprinter.drawOneLine();
      Gcprinter.drawLeftRight('Payment:', paymentMode, Gcprinter.fontSmall);
      Gcprinter.drawOneLine();
      Gcprinter.drawCustom('Thank you for your visit!', Gcprinter.fontSmall, Gcprinter.alignCenter);
      Gcprinter.drawCustom('Powered by ChefMate', Gcprinter.fontSmall, Gcprinter.alignCenter);
      Gcprinter.drawCustom('Developed By nCloudnet Softwares Co. Ltd.', Gcprinter.fontSmall, Gcprinter.alignCenter);
      Gcprinter.drawNewLine();
      Gcprinter.printText(true);
      return true;
    } catch (_) {
      return false;
    }
  }

  // Print KOT to kitchen ESC/POS printer via TCP.
  // If both kitchen and cashier printers are configured, prints to both.
  Future<bool> printKOT({
    required int orderNumber,
    required String tableName,
    required List<CartItem> items,
    String shopName = 'ChefMate',
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final kitchenIp = prefs.getString('kitchen_printer_ip');
      final cfg = await _fetchConfig();

      bool kitchenPrinted = false;
      bool cashierPrinted = false;

      // Print to kitchen printer if configured
      if (kitchenIp != null && kitchenIp.isNotEmpty) {
        kitchenPrinted = await printKOTToKitchenPrinter(
          orderNumber: orderNumber,
          tableName: tableName,
          items: items,
          kitchenPrinterIp: kitchenIp,
        );
      }

      // Print to cashier printer (main printer) if configured
      if (cfg != null) {
        try {
          final socket = await Socket.connect(cfg.ip, cfg.port,
              timeout: const Duration(seconds: 6));
          socket.add(_buildKotBytes(
            orderNumber: orderNumber,
            tableName: tableName,
            items: items,
            shopName:    cfg.shopName,
            shopAddress: cfg.shopAddress,
            shopPhone:   cfg.shopPhone,
            shopTaxId:   cfg.shopTaxId,
            lineWidth: cfg.lineWidth,
          ));
          await socket.flush();
          await socket.close();
          cashierPrinted = true;
        } catch (_) {
          cashierPrinted = false;
        }
      }

      // Return true if at least one printer succeeded, or both are not configured
      return kitchenPrinted || cashierPrinted || (kitchenIp == null && cfg == null);
    } catch (_) {
      return false;
    }
  }

  // Print thermal item price list to ESC/POS printer via TCP.
  Future<bool> printThermalPriceList({
    required List<Map<String, dynamic>> items,
    Map<dynamic, List<Map<String, dynamic>>>? unitsMap,
  }) async {
    final cfg = await _fetchConfig();
    if (cfg == null) return true; // no printer configured — silent skip
    try {
      final socket = await Socket.connect(cfg.ip, cfg.port,
          timeout: const Duration(seconds: 6));
      socket.add(_buildThermalPriceListBytes(
        items: items,
        unitsMap: unitsMap ?? {},
        lineWidth: cfg.lineWidth,
      ));
      await socket.flush();
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  // Print invoice to cashier ESC/POS printer via TCP.
  Future<bool> printInvoice({
    required String tableName,
    required String invoiceNo,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountAmount,
    required double subtotalAfterDiscount,
    required double taxAmount,
    required double roundOff,
    required double grandTotal,
    required String paymentMode,
    String shopName = 'NightPulse',
    double taxRate = 0,
  }) async {
    final cfg = await _fetchConfig();
    if (cfg == null) return true; // no printer configured — silent skip
    try {
      final socket = await Socket.connect(cfg.ip, cfg.port,
          timeout: const Duration(seconds: 6));
      socket.add(_buildInvoiceBytes(
        tableName: tableName,
        invoiceNo: invoiceNo,
        items: items,
        subtotal: subtotal,
        discountAmount: discountAmount,
        subtotalAfterDiscount: subtotalAfterDiscount,
        taxAmount: taxAmount,
        taxRate: taxRate,
        roundOff: roundOff,
        grandTotal: grandTotal,
        paymentMode: paymentMode,
        shopName:    cfg.shopName,
        shopAddress: cfg.shopAddress,
        shopPhone:   cfg.shopPhone,
        shopTaxId:   cfg.shopTaxId,
        shopEmail:   cfg.shopEmail,
        lineWidth: cfg.lineWidth,
      ));
      await socket.flush();
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── ESC/POS byte builders ─────────────────────────────────────────────

  List<int> _buildKotBytes({
    required int orderNumber,
    required String tableName,
    required List<CartItem> items,
    required String shopName,
    required String shopAddress,
    required String shopPhone,
    required String shopTaxId,
    required int lineWidth,
  }) {
    final now  = DateTime.now();
    final date = '${_p(now.day)}/${_p(now.month)}/${now.year}';
    final time = '${_p(now.hour)}:${_p(now.minute)}';
    final div  = '-' * lineWidth;

    return [
      ..._init(),
      // ── Header: company info ──────────────────────────────────────────
      ..._center(), ..._bold(true), ..._sizeDouble(),
      ..._line(shopName),
      ..._sizeNormal(), ..._bold(false),
      if (shopAddress.isNotEmpty) ..._line(shopAddress),
      if (shopPhone.isNotEmpty)   ..._line('Tel: $shopPhone'),
      if (shopTaxId.isNotEmpty)   ..._line('Tax ID: $shopTaxId'),
      ..._line(div),
      ..._center(), ..._bold(true),
      ..._line('*** KOT ***'),
      ..._bold(false), ..._line(div),
      ..._left(),
      ..._line('Order : #$orderNumber'),
      ..._line('Table : $tableName'),
      ..._line('Date  : $date  $time'),
      ..._line(div),
      ..._bold(true),
      ..._line(_col('ITEM', 'QTY', lineWidth)),
      ..._bold(false), ..._line(div),
      for (final c in items) ..._line(_col(c.displayName, '${c.quantity}', lineWidth)),
      ..._line(div),
      ..._line(''), ..._line(''), ..._line(''),
      // Footer
      ..._center(),
      ..._line('Powered by ChefMate'),
      ..._line('Developed By nCloudnet Softwares Co. Ltd.'),
      ..._line(''),
      ..._cut(),
    ];
  }

  List<int> _buildThermalPriceListBytes({
    required List<Map<String, dynamic>> items,
    required Map<dynamic, List<Map<String, dynamic>>> unitsMap,
    required int lineWidth,
  }) {
    final now  = DateTime.now();
    final date = '${_p(now.day)}/${_p(now.month)}/${now.year}';
    final time = '${_p(now.hour)}:${_p(now.minute)}';
    final div  = '-' * lineWidth;

    double toNum(dynamic v) => double.tryParse('$v') ?? 0;
    String formatPrice(double price) => price.toStringAsFixed(2);

    final bytes = <int>[
      ..._init(),
      ..._center(), ..._bold(true), ..._sizeDouble(),
      ..._line('ITEM PRICE LIST'),
      ..._sizeNormal(), ..._bold(false),
      ..._line('Printed: $date $time'),
      ..._line('Total Items: ${items.length}'),
      ..._line(div),
      ..._left(),
    ];

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final itemName = item['iname'] ?? item['name'] ?? '-';
      final itemCode = item['item_code'] ?? item['code'] ?? '-';
      bytes.addAll(_line('${i + 1}. $itemCode $itemName'));

      final units = unitsMap[item['id']] ?? [];

      // Show variant units (non-base units with prices)
      for (final u in units) {
        final price = toNum(u['selling_price'] ?? u['price'] ?? 0);
        final isBase = u['is_base_unit'] == true || u['is_base_unit'] == 1;
        if (price > 0 && !isBase) {
          final unitName = u['unit_name'] ?? u['name'] ?? '-';
          bytes.addAll(_line('   $unitName ... ${formatPrice(price)}'));
        }
      }

      // Show base units
      for (final u in units) {
        final isBase = u['is_base_unit'] == true || u['is_base_unit'] == 1;
        if (isBase) {
          final price = toNum(u['selling_price'] ?? u['price'] ?? 0);
          if (price > 0) {
            final unitName = u['unit_name'] ?? u['name'] ?? 'Bottle';
            bytes.addAll(_line('   $unitName ... ${formatPrice(price)}'));
          }
        }
      }

      // Fallback: if no units, show item's offer price
      if (units.isEmpty) {
        final price = toNum(item['offerprice'] ?? item['selling_price'] ?? 0);
        if (price > 0) {
          final unit = item['unit'] ?? 'Price';
          bytes.addAll(_line('   $unit ... ${formatPrice(price)}'));
        }
      }

      bytes.addAll(_line(''));
    }

    bytes.addAll(_line(div));
    bytes.addAll(_center());
    bytes.addAll(_line('Powered by ChefMate'));
    bytes.addAll(_line(''));
    bytes.addAll(_cut());

    return bytes;
  }

  List<int> _buildInvoiceBytes({
    required String tableName,
    required String invoiceNo,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountAmount,
    required double subtotalAfterDiscount,
    required double taxAmount,
    required double taxRate,
    required double roundOff,
    required double grandTotal,
    required String paymentMode,
    required String shopName,
    required String shopAddress,
    required String shopPhone,
    required String shopTaxId,
    required String shopEmail,
    required int lineWidth,
  }) {
    final now  = DateTime.now();
    final date = '${_p(now.day)}/${_p(now.month)}/${now.year}';
    final time = '${_p(now.hour)}:${_p(now.minute)}';
    final div  = '-' * lineWidth;
    final eq   = '=' * lineWidth;
    final isSummary = invoiceNo == 'SUMMARY';

    // 3-col item row — adapts to paper width
    final nw = lineWidth - 14; // name width leaves room for qty(4) total(8) spaces(2)
    String iRow(String name, String qty, String total) {
      const qw = 4; const tw = 8;
      final n = name.length > nw ? name.substring(0, nw) : name.padRight(nw);
      return '$n ${qty.padLeft(qw)} ${total.padLeft(tw)}';
    }

    String lr(String label, String value) {
      final spaces = lineWidth - label.length - value.length;
      return spaces > 0 ? '$label${' ' * spaces}$value' : '$label $value';
    }

    return [
      ..._init(),
      // ── Header: company info ──────────────────────────────────────────
      ..._center(), ..._bold(true), ..._sizeDouble(),
      ..._line(shopName),
      ..._sizeNormal(), ..._bold(false),
      if (shopAddress.isNotEmpty) ..._line(shopAddress),
      if (shopPhone.isNotEmpty)   ..._line('Tel: $shopPhone'),
      if (shopEmail.isNotEmpty)   ..._line('Email: $shopEmail'),
      if (shopTaxId.isNotEmpty)   ..._line('Tax ID: $shopTaxId'),
      ..._line(div),
      ..._bold(true),
      ..._line(isSummary ? 'BILL SUMMARY' : 'INVOICE'),
      ..._bold(false), ..._line(div),
      // ── Bill details ──────────────────────────────────────────────────
      ..._left(),
      ..._line('Table : $tableName'),
      ..._line('No    : $invoiceNo'),
      ..._line('Date  : $date  $time'),
      ..._line(div),
      ..._bold(true),
      ..._line(iRow('ITEM', 'QTY', 'TOTAL')),
      ..._bold(false), ..._line(div),
      for (final it in items) ...[
        ..._line(iRow(
          it['item_name']?.toString() ?? '',
          it['quantity']?.toString() ?? '0',
          double.tryParse(it['total_price']?.toString() ?? '0')
              ?.toStringAsFixed(2) ?? '0.00',
        )),
      ],
      ..._line(div),
      ..._line(lr('Subtotal:', subtotal.toStringAsFixed(2))),
      if (discountAmount > 0)
        ..._line(lr('Discount:', '-${discountAmount.toStringAsFixed(2)}')),
      if (discountAmount > 0)
        ..._line(lr('After Disc:', subtotalAfterDiscount.toStringAsFixed(2))),
      if (taxAmount > 0)
        ..._line(lr('Tax (${taxRate.toStringAsFixed(0)}%):', taxAmount.toStringAsFixed(2))),
      if (roundOff.abs() >= 0.01)
        ..._line(lr('Round Off:', roundOff.toStringAsFixed(2))),
      ..._line(eq),
      ..._center(), ..._bold(true), ..._sizeDouble(),
      ..._line(grandTotal.toStringAsFixed(2)),
      ..._sizeNormal(), ..._bold(false),
      ..._line(eq),
      ..._left(),
      ..._line(lr('Payment:', paymentMode)),
      ..._line(div),
      // ── Footer ────────────────────────────────────────────────────────
      ..._center(),
      ..._line('Thank you for your visit!'),
      ..._line(div),
      ..._line('Powered by ChefMate'),
      ..._line('Developed By nCloudnet Softwares Co. Ltd.'),
      ..._line(''), ..._line(''), ..._line(''),
      ..._cut(),
    ];
  }

  // ── ESC/POS primitives ────────────────────────────────────────────────

  List<int> _init()        => [0x1B, 0x40];
  List<int> _center()      => [0x1B, 0x61, 0x01];
  List<int> _left()        => [0x1B, 0x61, 0x00];
  List<int> _bold(bool on) => [0x1B, 0x45, on ? 0x01 : 0x00];
  List<int> _sizeDouble()  => [0x1B, 0x21, 0x30];
  List<int> _sizeNormal()  => [0x1B, 0x21, 0x00];
  List<int> _cut()         => [0x1D, 0x56, 0x42, 0x05];

  List<int> _line(String s) => utf8.encode('$s\n');

  String _col(String name, String qty, int lineWidth) {
    const qw = 4;
    final nw = lineWidth - qw - 1;
    final n  = name.length > nw ? name.substring(0, nw) : name.padRight(nw);
    return '$n ${qty.padLeft(qw)}';
  }

  String _p(int v) => v.toString().padLeft(2, '0');
}
