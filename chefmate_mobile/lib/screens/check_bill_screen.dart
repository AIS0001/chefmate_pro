import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/pos_models.dart';
import '../services/pos_service.dart';
import '../services/printer_service.dart';
import '../utils/toast.dart';
import '../utils/setup_date_utils.dart';

// ── ChefMate POS Professional Theme ──────────────────────────────────────────
const Color _kBg      = Color(0xFFFFFFFF);   // Warm light background
const Color _kCard    = Color(0xFFFFFFFF);   // White cards
const Color _kBorder  = Color(0xFFE5E7EB);   // Gold border
const Color _kText    = Color(0xFF1F2937);   // Dark gray text
const Color _kSub     = Color(0xFF4B5563);   // Medium gray text
const Color _kAccent  = Color(0xFFD97706);   // Primary orange
const Color _kGreen   = Color(0xFF16A34A);   // Professional green
const Color _kBlue    = Color(0xFF2563EB);   // Professional blue
const Color _kRed     = Color(0xFFDC2626);   // Professional red
const Color _kPurple  = Color(0xFF9333EA);   // Professional purple
const Color _kTeal    = Color(0xFF0891B2);   // Professional teal
const Color _kOrange  = Color(0xFFF59E0B);   // Light orange
const String _kCurr   = '฿';

// Payment mode config: label, color
const _kPayModes = [
  ('Cash',          _kGreen),
  ('Card',          _kBlue),
  ('QR',            _kTeal),
  ('Entertainment', _kOrange),
  ('Credit',        _kPurple),
];

class CheckBillScreen extends StatefulWidget {
  const CheckBillScreen({super.key});
  @override
  State<CheckBillScreen> createState() => _CheckBillScreenState();
}

class _CheckBillScreenState extends State<CheckBillScreen> {
  List<PosTable> _tables = [];
  PosTable?      _selectedTable;
  List<Map<String, dynamic>> _items = [];

  double _taxRate     = 0;
  bool   _taxIncluded = false;

  bool    _loading   = true;
  bool    _saving    = false;
  bool    _printingGC = false;
  bool    _billSaved = false;
  String? _invoiceNo;

  String _discType  = 'percentage';
  double _discValue = 0;
  String _payMode   = 'Cash';
  double _received  = 0;
  String _remark    = '';
  String _shopName  = 'NightPulse';

  final _discCtrl   = TextEditingController(text: '0');
  final _recCtrl    = TextEditingController();
  final _remarkCtrl = TextEditingController();

  // ── Computed totals ────────────────────────────────────────────────────

  double get _subtotal => _items.fold(
      0, (s, i) => s + (double.tryParse(i['total_price']?.toString() ?? '0') ?? 0));

  double get _discAmount {
    if (_discValue <= 0) return 0;
    final sub = _subtotal;
    return _discType == 'percentage'
        ? (sub * _discValue / 100).clamp(0.0, sub)
        : _discValue.clamp(0.0, sub);
  }

  double get _afterDiscount => _subtotal - _discAmount;

  double get _taxAmount {
    if (_taxRate <= 0) return 0;
    return _taxIncluded
        ? _afterDiscount * _taxRate / (100 + _taxRate)
        : _afterDiscount * _taxRate / 100;
  }

  double get _totalBeforeRound =>
      _taxIncluded ? _afterDiscount : _afterDiscount + _taxAmount;

  double get _roundOff =>
      _totalBeforeRound.round() - _totalBeforeRound;

  double get _grandTotal => _totalBeforeRound.round().toDouble();

  double get _change => _received - _grandTotal;

  // ── Lifecycle ──────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _discCtrl.dispose();
    _recCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final prefs  = await SharedPreferences.getInstance();
    // Fetch only occupied tables for Check Bill screen
    final tables = await PosService.instance.fetchTables(onlyOccupied: true);
    final tax    = await PosService.instance.fetchTaxConfig();
    if (!mounted) return;
    setState(() {
      _shopName    = prefs.getString('shop_name') ?? 'NightPulse';
      _tables      = tables;
      _taxRate     = double.tryParse(tax?['taxvalue']?.toString() ?? '0') ?? 0;
      _taxIncluded = tax?['included']?.toString() == 'true';
      _loading     = false;
    });
  }

  Future<void> _onTableTap(PosTable table) async {
    if (_selectedTable?.id == table.id) return;

    print('📋 [DEBUG TABLE SELECT] Table selected: ${table.name}');

    setState(() {
      _selectedTable = table;
      _items     = [];
      _billSaved = false;
      _invoiceNo = null;
      _discValue = 0;
      _received  = 0;
      _discCtrl.text = '0';
      _recCtrl.clear();
    });

    print('🔄 [DEBUG TABLE SELECT] Fetching order items for: ${table.name}');
    final items = await PosService.instance.fetchOrderItems(table.name);

    print('✅ [DEBUG TABLE SELECT] Fetched ${items.length} items');
    for (var item in items) {
      print('   - ${item['item_name']}: qty=${item['quantity']}, total=${item['total_price']}');
    }

    if (mounted) {
      setState(() => _items = items);
      print('✅ [DEBUG TABLE SELECT] State updated with items');
    }
  }

  Future<void> _saveBill() async {
    if (_selectedTable == null || _items.isEmpty) return;
    setState(() => _saving = true);
    try {
      // Get business date from database (last day close + 1), not current system date
      final setupDate = await getNextSetupDate();
      final result = await PosService.instance.saveBillFull(
        tableNumber:           _selectedTable!.name,
        subtotal:              _subtotal,
        discountType:          _discType,
        discountValue:         _discValue,
        discountAmount:        _discAmount,
        subtotalAfterDiscount: _afterDiscount,
        tax:                   _taxAmount,
        totalAmount:           _totalBeforeRound,
        roundOff:              _roundOff,
        grandTotal:            _grandTotal,
        paymentMode:           _payMode,
        setupDate:             setupDate,
        remark:                _remark,
      );

      if (result == null) {
        _snack('Failed to save bill', error: true); return;
      }

      final invNo = result['invNumber'] as String? ?? '';
      final billId = int.tryParse('${result['billId']}');
      print('💾 [DEBUG BILL] Bill saved with invoice: $invNo');

      await PosService.instance.updateOrderItemsAfterBill(
          _selectedTable!.name, invNo, setupDate);
      await PosService.instance.updateTableStatus(_selectedTable!.name, 0);

      if (billId != null) {
        final skippedItems = await PosService.instance.deductStockForBill(
          orderItems: _items,
          billId: billId,
          tableNumber: _selectedTable!.name,
        );
        if (skippedItems.isNotEmpty) {
          _snack(
            'Stock not auto-adjusted for: ${skippedItems.join(', ')} - update manually',
            error: true,
          );
        }
      } else {
        print('⚠️ [DEBUG BILL] No numeric bill id returned - skipping stock deduction');
      }

      // Fetch only occupied tables to refresh the list
      final tables = await PosService.instance.fetchTables(onlyOccupied: true);
      if (!mounted) return;

      // IMPORTANT: Set invoice number BEFORE clearing selected table
      // so _printInvoice() can access both values
      print('🖨️ [DEBUG BILL] Printing invoice before clearing state...');
      setState(() {
        _billSaved = true;
        _invoiceNo = invNo;
      });

      _snack('Bill saved! Invoice #$invNo', error: false);

      // Ask which printer to use, then print BEFORE clearing table and items
      await _choosePrinterAndPrint();

      // NOW clear the state after printing is done
      if (!mounted) return;
      setState(() {
        _tables    = tables;
        _selectedTable = null; // Clear selected table after printing
        _items = [];
      });
      print('✅ [DEBUG BILL] Bill processing complete');
    } catch (e) {
      _snack('Error: ${e.toString()}', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printInvoice() async {
    print('🖨️ [DEBUG PRINT] _printInvoice() called');
    print('   Invoice No: $_invoiceNo');
    print('   Selected Table: ${_selectedTable?.name}');
    print('   Items Count: ${_items.length}');

    if (_invoiceNo == null || _selectedTable == null) {
      print('❌ [DEBUG PRINT] Missing required data:');
      print('   Invoice No is null: ${_invoiceNo == null}');
      print('   Selected Table is null: ${_selectedTable == null}');
      return;
    }

    print('✅ [DEBUG PRINT] All data present, sending to printer...');
    _snack('Sending to printer…', error: false);

    final ok = await PrinterService.instance.printInvoice(
      tableName:             _selectedTable!.name,
      invoiceNo:             _invoiceNo!,
      items:                 _items,
      subtotal:              _subtotal,
      discountAmount:        _discAmount,
      subtotalAfterDiscount: _afterDiscount,
      taxAmount:             _taxAmount,
      taxRate:               _taxRate,
      roundOff:              _roundOff,
      grandTotal:            _grandTotal,
      paymentMode:           _payMode,
      shopName:              _shopName,
    );

    print('🖨️ [DEBUG PRINT] Printer result: $ok');
    if (mounted) {
      _snack(ok ? 'Invoice printed!' : 'Printer not reachable', error: !ok);
    }
  }

  // Shows a printer-choice dialog (WiFi vs GC) and prints the invoice via the
  // selected printer. Used right after a bill is saved.
  Future<void> _choosePrinterAndPrint() async {
    if (_invoiceNo == null || _selectedTable == null) return;

    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (ctx) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Select Printer',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: _kText, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('Choose where to print invoice #$_invoiceNo',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _kSub, fontSize: 12)),
              const SizedBox(height: 20),
              _printerChoiceButton(
                label: 'WiFi Printer',
                icon: Icons.wifi_rounded,
                color: _kOrange,
                onTap: () => Navigator.pop(ctx, 'wifi'),
              ),
              const SizedBox(height: 10),
              _printerChoiceButton(
                label: 'GC Printer',
                icon: Icons.print_rounded,
                color: _kTeal,
                onTap: () => Navigator.pop(ctx, 'gc'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(ctx, null),
                child: const Text('Skip', style: TextStyle(color: _kSub)),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == 'wifi') {
      await _printInvoice();
    } else if (choice == 'gc') {
      await _printInvoiceGC();
    }
  }

  Widget _printerChoiceButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 14, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Future<void> _printSummary() async {
    if (_selectedTable == null || _items.isEmpty) return;
    // Show printer choice dialog before printing summary
    await _choosePrinterAndPrintSummary();
  }

  Future<void> _choosePrinterAndPrintSummary() async {
    if (_selectedTable == null || _items.isEmpty) return;

    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (ctx) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Print Bill Summary',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: _kText, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Choose printer to print bill summary',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _kSub, fontSize: 12)),
              const SizedBox(height: 20),
              _printerChoiceButton(
                label: 'WiFi Printer',
                icon: Icons.wifi_rounded,
                color: _kOrange,
                onTap: () => Navigator.pop(ctx, 'wifi'),
              ),
              const SizedBox(height: 10),
              _printerChoiceButton(
                label: 'GC Printer',
                icon: Icons.print_rounded,
                color: _kTeal,
                onTap: () => Navigator.pop(ctx, 'gc'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(ctx, null),
                child: const Text('Skip', style: TextStyle(color: _kSub)),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == 'wifi') {
      await _printSummaryWiFi();
    } else if (choice == 'gc') {
      await _printSummaryGC();
    }
  }

  Future<void> _printSummaryWiFi() async {
    if (_selectedTable == null || _items.isEmpty) return;
    _snack('Sending bill summary to WiFi printer…', error: false);
    final ok = await PrinterService.instance.printInvoice(
      tableName:             _selectedTable!.name,
      invoiceNo:             'SUMMARY',
      items:                 _items,
      subtotal:              _subtotal,
      discountAmount:        _discAmount,
      subtotalAfterDiscount: _afterDiscount,
      taxAmount:             _taxAmount,
      taxRate:               _taxRate,
      roundOff:              _roundOff,
      grandTotal:            _grandTotal,
      paymentMode:           _payMode,
      shopName:              _shopName,
    );
    if (mounted) {
      _snack(ok ? 'Bill summary printed!' : 'Printer not reachable', error: !ok);
    }
  }

  Future<void> _printSummaryGC() async {
    if (_selectedTable == null || _items.isEmpty) return;
    _snack('Sending bill summary to GC printer…', error: false);
    final ok = await PrinterService.instance.printInvoice(
      tableName:             _selectedTable!.name,
      invoiceNo:             'SUMMARY',
      items:                 _items,
      subtotal:              _subtotal,
      discountAmount:        _discAmount,
      subtotalAfterDiscount: _afterDiscount,
      taxAmount:             _taxAmount,
      taxRate:               _taxRate,
      roundOff:              _roundOff,
      grandTotal:            _grandTotal,
      paymentMode:           _payMode,
      shopName:              _shopName,
    );
    if (mounted) {
      _snack(ok ? 'Bill summary printed!' : 'GC printer not reachable', error: !ok);
    }
  }

  // Same as _printInvoice, but prints via the Goodcom built-in printer (gcprinter)
  // instead of the WiFi/LAN ESC/POS printer.
  Future<void> _printInvoiceGC() async {
    if (_invoiceNo == null || _selectedTable == null) return;

    setState(() => _printingGC = true);
    _snack('Sending to GC printer…', error: false);
    try {
      final ok = await PrinterService.instance.printInvoiceGC(
        tableName:             _selectedTable!.name,
        invoiceNo:             _invoiceNo!,
        items:                 _items,
        subtotal:              _subtotal,
        discountAmount:        _discAmount,
        subtotalAfterDiscount: _afterDiscount,
        taxAmount:             _taxAmount,
        taxRate:               _taxRate,
        roundOff:              _roundOff,
        grandTotal:            _grandTotal,
        paymentMode:           _payMode,
      );
      if (mounted) {
        _snack(ok ? 'Invoice printed!' : 'GC printer not available', error: !ok);
      }
    } finally {
      if (mounted) setState(() => _printingGC = false);
    }
  }

  void _snack(String msg, {required bool error}) {
    if (!mounted) return;
    showTopToast(context, msg, error: error);
  }

  // ── BUILD ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
    return Scaffold(
      backgroundColor: _kBg,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _kAccent))
          : RefreshIndicator(
              onRefresh: _refreshCheckBillPage,
              color: _kAccent,
              backgroundColor: _kCard,
              child: Column(children: [
                _buildHeader(),
                _buildTablesRow(),
                Expanded(
                  child: _selectedTable == null
                      ? _buildEmptyState()
                      : _buildContent(),
                ),
                if (_selectedTable != null) _buildActionBar(),
              ]),
            ),
    );
  }

  // ── Refresh Handler ────────────────────────────────────────────────────
  Future<void> _refreshCheckBillPage() async {
    await _init();
  }

  // ── Header ─────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kBorder),
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: _kText, size: 16),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Check Bill',
                    style: TextStyle(
                        color: _kText, fontSize: 17, fontWeight: FontWeight.w800)),
                if (_selectedTable != null)
                  Text('Table: ${_selectedTable!.name}',
                      style: const TextStyle(color: _kAccent, fontSize: 12)),
              ]),
            ),
            GestureDetector(
              onTap: () => Navigator.pushNamed(context, '/reports/billhistory'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kBorder),
                ),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.history_rounded, color: _kSub, size: 15),
                  SizedBox(width: 4),
                  Text('History', style: TextStyle(color: _kSub, fontSize: 12)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Tables Row ─────────────────────────────────────────────────────────
  Widget _buildTablesRow() {
    final occupied = _tables.where((t) => !t.isFree).toList();
    return Container(
      height: 72,
      color: _kCard,
      child: occupied.isEmpty
          ? const Center(
              child: Text('No occupied tables', style: TextStyle(color: _kSub, fontSize: 12)))
          : ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemCount: occupied.length,
              itemBuilder: (_, i) {
                final t = occupied[i];
                final sel = _selectedTable?.id == t.id;
                return GestureDetector(
                  onTap: () => _onTableTap(t),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: sel
                          ? _kAccent.withValues(alpha: 0.18)
                          : _kRed.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: sel ? _kAccent : _kRed.withValues(alpha: 0.4),
                        width: sel ? 1.5 : 1,
                      ),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(t.name,
                          style: TextStyle(
                              color: sel ? _kAccent : _kRed,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      const Text('Busy',
                          style: TextStyle(
                              color: _kRed,
                              fontSize: 10,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ),
                );
              },
            ),
    );
  }

  // ── Empty state ────────────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.table_restaurant_rounded,
            color: _kBorder, size: 56),
        const SizedBox(height: 12),
        const Text('Select a table to load the bill',
            style: TextStyle(color: _kSub, fontSize: 15)),
        const SizedBox(height: 4),
        const Text('Tap any table above',
            style: TextStyle(color: _kBorder, fontSize: 12)),
      ]),
    );
  }

  // ── Content (scrollable) ───────────────────────────────────────────────
  Widget _buildContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(children: [
        _buildItemsCard(),
        const SizedBox(height: 12),
        _buildDiscountCard(),
        const SizedBox(height: 12),
        _buildTotalsCard(),
        const SizedBox(height: 12),
        _buildChangeCard(),
        const SizedBox(height: 12),
        _buildPaymentCard(),
        const SizedBox(height: 12),
        _buildRemarkCard(),
        const SizedBox(height: 8),
      ]),
    );
  }

  Widget _buildItemsCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.receipt_long_rounded, color: _kBlue, size: 16),
          const SizedBox(width: 6),
          const Text('Bill Items',
              style: TextStyle(color: _kText, fontSize: 14, fontWeight: FontWeight.w700)),
          const Spacer(),
          Text('${_items.length} items',
              style: const TextStyle(color: _kSub, fontSize: 11)),
        ]),
        const SizedBox(height: 10),
        if (_items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: Text('No active orders for this table',
                  style: TextStyle(color: _kSub, fontSize: 13)),
            ),
          )
        else ...[
          // Header row
          Row(children: [
            Expanded(
                flex: 5,
                child: Text('Item',
                    style: TextStyle(color: _kSub, fontSize: 11, fontWeight: FontWeight.w600))),
            SizedBox(
                width: 36,
                child: Text('Qty',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _kSub, fontSize: 11, fontWeight: FontWeight.w600))),
            SizedBox(
                width: 70,
                child: Text('Total',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: _kSub, fontSize: 11, fontWeight: FontWeight.w600))),
          ]),
          Divider(color: _kBorder, height: 10),
          ...(_items.map((it) {
            final name  = it['item_name']?.toString() ?? '';
            final qty   = it['quantity']?.toString() ?? '0';
            final total = double.tryParse(it['total_price']?.toString() ?? '0') ?? 0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(
                    flex: 5,
                    child: Text(name,
                        style: const TextStyle(color: _kText, fontSize: 13))),
                SizedBox(
                    width: 36,
                    child: Text(qty,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: _kAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w700))),
                SizedBox(
                    width: 70,
                    child: Text('$_kCurr ${total.toStringAsFixed(2)}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: _kText, fontSize: 13))),
              ]),
            );
          })),
        ],
      ]),
    );
  }

  Widget _buildDiscountCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.discount_outlined, color: _kOrange, size: 16),
          SizedBox(width: 6),
          Text('Discount',
              style: TextStyle(
                  color: _kText, fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _discCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: _kText, fontSize: 14),
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: const TextStyle(color: _kSub),
                filled: true,
                fillColor: _kBg,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: _kBorder)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: _kBorder)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: _kAccent)),
              ),
              onChanged: (v) => setState(() => _discValue = double.tryParse(v) ?? 0),
            ),
          ),
          const SizedBox(width: 10),
          // % / Fixed toggle
          Row(children: [
            _typeChip('%', 'percentage'),
            const SizedBox(width: 6),
            _typeChip(_kCurr, 'fixed'),
          ]),
        ]),
      ]),
    );
  }

  Widget _typeChip(String label, String value) {
    final sel = _discType == value;
    return GestureDetector(
      onTap: () => setState(() => _discType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? _kAccent.withValues(alpha: 0.18) : _kBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: sel ? _kAccent : _kBorder),
        ),
        child: Text(label,
            style: TextStyle(
                color: sel ? _kAccent : _kSub,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildTotalsCard() {
    return _card(
      child: Column(children: [
        _totRow('Subtotal', _subtotal),
        if (_discAmount > 0) _totRow('Discount', -_discAmount, color: _kGreen),
        if (_discAmount > 0) _totRow('After Discount', _afterDiscount),
        if (_taxAmount > 0)
          _totRow('Tax (${_taxRate.toStringAsFixed(0)}%)', _taxAmount),
        if (_roundOff.abs() >= 0.01) _totRow('Round Off', _roundOff),
        Divider(color: _kBorder, height: 18),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Grand Total',
              style: TextStyle(
                  color: _kAccent, fontSize: 15, fontWeight: FontWeight.w800)),
          Text('$_kCurr ${_grandTotal.toStringAsFixed(2)}',
              style: const TextStyle(
                  color: _kAccent, fontSize: 18, fontWeight: FontWeight.w800)),
        ]),
      ]),
    );
  }

  Widget _totRow(String label, double val, {Color? color}) {
    final c = color ?? _kText;
    final disp = val < 0
        ? '-$_kCurr ${(-val).toStringAsFixed(2)}'
        : '$_kCurr ${val.toStringAsFixed(2)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(color: _kSub, fontSize: 13)),
        Text(disp, style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _buildChangeCard() {
    final changeColor = _change >= 0 ? _kGreen : _kRed;
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.payments_outlined, color: _kGreen, size: 16),
          SizedBox(width: 6),
          Text('Change Calculator',
              style: TextStyle(
                  color: _kText, fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        TextField(
          controller: _recCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: _kText, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Amount received',
            hintStyle: const TextStyle(color: _kSub),
            prefixText: '$_kCurr ',
            prefixStyle: const TextStyle(color: _kAccent, fontSize: 14),
            filled: true,
            fillColor: _kBg,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kAccent)),
          ),
          onChanged: (v) => setState(() => _received = double.tryParse(v) ?? 0),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: changeColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: changeColor.withValues(alpha: 0.4)),
          ),
          child: Column(children: [
            Text('Change',
                style: TextStyle(color: _kSub, fontSize: 12)),
            const SizedBox(height: 4),
            Text('$_kCurr ${_change.toStringAsFixed(2)}',
                style: TextStyle(
                    color: changeColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w800)),
          ]),
        ),
      ]),
    );
  }

  Widget _buildPaymentCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.credit_card_outlined, color: _kAccent, size: 16),
          SizedBox(width: 6),
          Text('Payment Method',
              style: TextStyle(
                  color: _kText, fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _kPayModes.map((m) {
            final (label, color) = m;
            final sel = _payMode == label;
            return GestureDetector(
              onTap: _billSaved ? null : () => setState(() => _payMode = label),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? color.withValues(alpha: 0.18) : _kBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: sel ? color : _kBorder,
                      width: sel ? 1.5 : 1),
                ),
                child: Text(label,
                    style: TextStyle(
                        color: sel ? color : _kSub,
                        fontSize: 13,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
              ),
            );
          }).toList(),
        ),
      ]),
    );
  }

  Widget _buildRemarkCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.notes_rounded, color: _kSub, size: 16),
          SizedBox(width: 6),
          Text('Remark',
              style: TextStyle(
                  color: _kText, fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        TextField(
          controller: _remarkCtrl,
          enabled: !_billSaved,
          maxLines: 2,
          style: const TextStyle(color: _kText, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Optional note on the bill…',
            hintStyle: const TextStyle(color: _kSub, fontSize: 12),
            filled: true,
            fillColor: _kBg,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kAccent)),
            disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: _kBorder.withValues(alpha: 0.4))),
          ),
          onChanged: (v) => _remark = v,
        ),
      ]),
    );
  }

  // ── Action Bar ─────────────────────────────────────────────────────────
  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: _kCard,
        border: Border(top: BorderSide(color: _kBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Row(children: [
          if (!_billSaved) ...[
            Expanded(
              child: _actionButton(
                label: 'Bill Summary',
                icon: Icons.print_outlined,
                color: _kAccent,
                enabled: _items.isNotEmpty,
                onTap: _printSummary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionButton(
                label: 'Save Bill',
                icon: Icons.check_circle_outline_rounded,
                color: _kGreen,
                loading: _saving,
                enabled: _items.isNotEmpty,
                onTap: _saveBill,
              ),
            ),
          ] else ...[
            Expanded(
              child: _actionButton(
                label: 'Print Invoice',
                icon: Icons.print_rounded,
                color: _kOrange,
                onTap: _printInvoice,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionButton(
                label: 'GC Print',
                icon: Icons.print_rounded,
                color: _kTeal,
                loading: _printingGC,
                onTap: _printInvoiceGC,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionButton(
                label: 'New Bill',
                icon: Icons.add_circle_outline_rounded,
                color: _kBlue,
                onTap: () => setState(() {
                  _selectedTable = null;
                  _items         = [];
                  _billSaved     = false;
                  _invoiceNo     = null;
                  _discValue     = 0;
                  _received      = 0;
                  _remark        = '';
                  _discCtrl.text = '0';
                  _recCtrl.clear();
                  _remarkCtrl.clear();
                }),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool loading = false,
    bool enabled = true,
  }) {
    final active = enabled && !loading;
    return GestureDetector(
      onTap: active ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.15) : _kBorder.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: active ? color.withValues(alpha: 0.5) : _kBorder),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (loading)
            SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(color: color, strokeWidth: 2))
          else
            Icon(icon, color: active ? color : _kSub, size: 18),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: active ? color : _kSub,
                  fontSize: 14,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  // ── Helper ─────────────────────────────────────────────────────────────
  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: child,
      );
}
