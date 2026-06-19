import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../services/printer_service.dart';

/// Print helpers for the Item Management screen — mirrors the
/// Print / Thermal-print actions available on the React `newItem.jsx` page.
class ItemExportUtils {
  static String _stamp() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}-${two(now.minute)}-${two(now.second)}';
  }

  static String _now() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(now.day)}/${two(now.month)}/${now.year} ${two(now.hour)}:${two(now.minute)}';
  }

  static double _num(dynamic v) => double.tryParse('$v') ?? 0;

  // ── PDF table (print) ────────────────────────────────────────────────

  static Future<Uint8List> _buildTablePdf(List<Map<String, dynamic>> items) async {
    final doc = pw.Document();

    const headers = ['ID', 'Item Code', 'Item Name', 'Unit', 'Tax', 'MRP', 'Offer Price', 'Description'];
    final rows = items.map((it) => [
          '${it['id'] ?? ''}',
          '${it['item_code'] ?? ''}',
          '${it['iname'] ?? ''}',
          '${it['unit'] ?? ''}',
          '${it['tax'] ?? 0}%',
          _num(it['mrp']).toStringAsFixed(2),
          _num(it['offerprice']).toStringAsFixed(2),
          '${it['description'] ?? ''}',
        ]).toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        header: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Items Report', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('Generated on: ${_now()}', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 8),
          ],
        ),
        build: (ctx) => [
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(fontSize: 8, color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF17A2B8)),
            cellStyle: const pw.TextStyle(fontSize: 7),
            cellPadding: const pw.EdgeInsets.all(3),
            cellAlignments: const {
              0: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
              6: pw.Alignment.centerRight,
            },
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> printTable(List<Map<String, dynamic>> items) async {
    final bytes = await _buildTablePdf(items);
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'items_${_stamp()}.pdf');
  }

  // ── Thermal item-price-list print (80mm roll) ───────────────────────

  /// [unitsMap] maps item id -> list of stock unit rows (from
  /// `/stock/units/:id`) so per-variant prices can be shown, mirroring
  /// `printThermalHTML` in the React page.
  /// Uses ESC/POS protocol to print directly to configured thermal printer.
  static Future<void> printThermal(
    List<Map<String, dynamic>> items,
    Map<dynamic, List<Map<String, dynamic>>> unitsMap,
  ) async {
    final ok = await PrinterService.instance.printThermalPriceList(
      items: items,
      unitsMap: unitsMap,
    );
    if (!ok) {
      throw Exception('Failed to send to thermal printer - check printer connection');
    }
  }

}
