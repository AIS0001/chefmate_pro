import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

const Color _dBg     = Color(0xFFFFFFFF);   // Warm light background
const Color _dCard   = Color(0xFFFFFFFF);   // White cards
const Color _dOrange = Color(0xFFD97706);   // Primary orange
const Color _dText   = Color(0xFF1F2937);   // Dark text
const Color _dSub    = Color(0xFF4B5563);   // Medium gray
const Color _dBorder = Color(0xFFE5E7EB);   // Gold border
const Color _dGreen  = Color(0xFF16A34A);   // Professional green

/// CODE128 barcode preview + 50mm x 25mm thermal label print, mirroring
/// `BarcodeModal.jsx`.
class BarcodeScreen extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const BarcodeScreen({required this.items, super.key});

  double _num(dynamic v) => double.tryParse('$v') ?? 0;

  Future<void> _printLabels(BuildContext context) async {
    final doc = pw.Document();
    final barcode = Barcode.code128();

    for (final item in items) {
      final id = '${item['id'] ?? ''}';
      final name = '${item['iname'] ?? ''}';
      final price = _num(item['offerprice'] ?? item['mrp']);
      final unit = '${item['unit'] ?? ''}';
      final svg = barcode.toSvg(id, width: 160, height: 50, drawText: true, fontHeight: 9);

      doc.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(50 * PdfPageFormat.mm, 25 * PdfPageFormat.mm, marginAll: 1 * PdfPageFormat.mm),
          build: (ctx) => pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                name,
                maxLines: 1,
                overflow: pw.TextOverflow.clip,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
              ),
              pw.Expanded(child: pw.Center(child: pw.SvgImage(svg: svg))),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('฿${price.toStringAsFixed(2)}',
                      style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                  pw.Text(unit, style: const pw.TextStyle(fontSize: 6)),
                ],
              ),
            ],
          ),
        ),
      );
    }

    await Printing.layoutPdf(
      onLayout: (_) async => doc.save(),
      name: 'item_barcodes.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _dBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: _dText, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Barcode Labels', style: TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Thermal Printer Label Size: 50mm × 25mm',
                style: TextStyle(color: _dText, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 2),
            Text('Items loaded: ${items.length}', style: const TextStyle(color: _dSub, fontSize: 11)),
          ]),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('No items selected', style: TextStyle(color: _dSub)))
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 2.0,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _labelCard(items[i]),
                ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: items.isEmpty ? null : () => _printLabels(context),
              icon: const Icon(Icons.print_rounded),
              label: const Text('Print Thermal Labels'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _dGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _labelCard(Map<String, dynamic> item) {
    final id = '${item['id'] ?? ''}';
    final price = _num(item['offerprice'] ?? item['mrp']);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _dCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _dBorder),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('${item['iname'] ?? ''}',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 11)),
        Expanded(
          child: Center(
            child: BarcodeWidget(
              data: id,
              barcode: Barcode.code128(),
              drawText: true,
              color: _dText,
              style: const TextStyle(fontSize: 9),
              errorBuilder: (_, _) => const Text('Invalid ID', style: TextStyle(color: _dSub, fontSize: 10)),
            ),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('฿${price.toStringAsFixed(2)}', style: const TextStyle(color: _dOrange, fontWeight: FontWeight.bold, fontSize: 11)),
          Text('${item['unit'] ?? ''}', style: const TextStyle(color: _dSub, fontSize: 10)),
        ]),
      ]),
    );
  }
}
