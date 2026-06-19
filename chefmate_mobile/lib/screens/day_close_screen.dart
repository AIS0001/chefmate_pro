import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/reports_service.dart';
import '../utils/toast.dart';
import '../widgets/reports_bottom_menu.dart';

const _dBg     = Color(0xFFFFFFFF);   // Warm light background
const _dCard   = Color(0xFFFFFFFF);   // White cards
const _dOrange = Color(0xFFD97706);   // Primary orange
const _dText   = Color(0xFF1F2937);   // Dark text
const _dSub    = Color(0xFF4B5563);   // Medium gray
const _dBorder = Color(0xFFE5E7EB);   // Gold border

const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

String _fmtDate(DateTime d) =>
    '${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

String _dispDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

class DayCloseScreen extends StatefulWidget {
  const DayCloseScreen({super.key});
  @override
  State<DayCloseScreen> createState() => _DayCloseScreenState();
}

class _DayCloseScreenState extends State<DayCloseScreen> {
  final _svc = ReportsService.instance;

  DateTime _date = DateTime.now();
  bool _loading = false;
  bool _alreadyClosed = false;
  String _username = '';

  List<Map<String, dynamic>> _bills = [];
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _existing = [];

  // ── helpers ──────────────────────────────────────────────────────────────

  double _n(dynamic v) => double.tryParse('$v') ?? 0;

  // React checks status === '2' for cancelled (not a 'cancelled' column)
  bool _isCancelled(Map<String, dynamic> b) =>
      b['status']?.toString() == '2' || b['cancelled']?.toString() == '1';

  // Gross before discount — mirrors React: subtotal || sub_total || grand_total || total_amount
  double _gross(Map<String, dynamic> b) {
    final sub = _n(b['subtotal'] ?? b['sub_total']);
    if (sub > 0) return sub;
    return _n(b['grand_total'] ?? b['paid_amount'] ?? b['total_amount']);
  }

  double _disc(Map<String, dynamic> b) => _n(b['discount_amount'] ?? b['discount']);

  // ── computed getters ─────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _active =>
      _bills.where((b) => !_isCancelled(b)).toList();

  double get _totalSale     => _active.fold(0.0, (s, b) => s + _gross(b));
  double get _totalDiscount => _active.fold(0.0, (s, b) => s + _disc(b));
  double get _netSale       => _totalSale - _totalDiscount;

  int    get _totalBills     => _active.length;
  int    get _cancelledBills => _bills.where(_isCancelled).length;
  double get _cancelledAmt   =>
      _bills.where(_isCancelled).fold(0.0, (s, b) => s + _gross(b) - _disc(b));

  double _modeTotal(String mode) {
    return _active
        .where((b) => ('${b['payment_mode'] ?? b['payment_method']}').toLowerCase().contains(mode))
        .fold(0.0, (s, b) => s + _gross(b) - _disc(b));
  }

  double get _cashSale   => _modeTotal('cash');
  double get _cardSale   => _modeTotal('card');
  double get _upiSale    => _modeTotal('upi');
  double get _qrSale     => _modeTotal('qr');
  double get _entSale    => _modeTotal('entertainment');
  double get _creditSale => _modeTotal('credit');
  double get _bankSale   => _modeTotal('bank');
  double get _onlineSale => _modeTotal('online');

  int get _totalItems =>
      _items.fold(0, (s, i) => s + (int.tryParse('${i['quantity']}') ?? 0));

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs   = await SharedPreferences.getInstance();
    final dateStr = _fmtDate(_date);
    final results = await Future.wait([
      _svc.fetchBillsForDate(dateStr),
      _svc.fetchOrderItemsForDate(dateStr),
      _svc.fetchDayCloseSummary(dateStr),
    ]);
    if (!mounted) return;
    setState(() {
      _username      = prefs.getString('uname') ?? '';
      _bills         = results[0];
      _items         = results[1];
      _existing      = results[2];
      _alreadyClosed = _existing.isNotEmpty;
      _loading       = false;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(primary: _dOrange),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: _dOrange),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _date = picked);
      _load();
    }
  }

  Future<void> _closeDay() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CloseDaySheet(
        date: _fmtDate(_date),
        cashSales: _cashSale,
        onConfirm: _executeClose,
      ),
    );
  }

  Future<void> _executeClose(Map<String, dynamic> drawerData) async {
    setState(() => _loading = true);
    final now = DateTime.now().toIso8601String();

    // day_close_summary payload — must match React DayClose.jsx saveDayClose() exactly.
    // Columns total_amount, total_discount, credit_sales, canceled_orders,
    // canceled_amount do NOT exist in the table and will cause a 400.
    final summary = {
      'close_date'          : _fmtDate(_date),
      'total_sales'         : _totalSale,
      'net_sales'           : _totalSale,
      'cash_sales'          : _cashSale,
      'card_sales'          : _cardSale,
      'upi_sales'           : _upiSale,
      'qr_sales'            : _qrSale,
      'bank_transfer_sales' : _bankSale,
      'online_sales'        : _onlineSale,
      'entertainment_sales' : _entSale,
      'other_sales'         : 0,
      'total_orders'        : _totalBills,
      'total_items_sold'    : _totalItems,
      'closed_by'           : _username,
      'closing_time'        : now,
      'status'              : 'closed',
      'notes'               : drawerData['notes'] ?? '',
    };

    // cash_drawer payload — mirrors React saveDayClose() cash drawer insert
    final cashDrawer = {
      'open_date'       : _fmtDate(_date),
      'opening_cash'    : drawerData['opening_cash'] ?? 0,
      'closing_cash'    : drawerData['closing_cash'] ?? 0,
      'expected_cash'   : drawerData['expected_cash'] ?? _cashSale,
      'cash_difference' : drawerData['cash_difference'] ?? 0,
      'cash_in'         : drawerData['cash_in'] ?? 0,
      'cash_out'        : drawerData['cash_out'] ?? 0,
      'opened_by'       : null,
      'closed_by'       : _username,
      'opening_time'    : null,
      'closing_time'    : now,
      'status'          : 'closed',
      'notes'           : drawerData['notes'] ?? '',
    };

    final ok = await _svc.saveDayClose(summary, cashDrawer: cashDrawer);
    if (!mounted) return;
    setState(() => _loading = false);
    showTopToast(context, ok ? 'Day closed successfully' : 'Failed to close day', error: !ok);
    if (ok) _load();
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
        title: const Text('Day Close',
            style: TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.calendar_today, color: _dOrange, size: 16),
            label: Text(_dispDate(_date),
                style: const TextStyle(color: _dOrange, fontWeight: FontWeight.w600)),
            onPressed: _pickDate,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _dOrange))
          : RefreshIndicator(
              color: _dOrange,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_alreadyClosed) _closedBanner(),
                  _summaryCard(),
                  const SizedBox(height: 12),
                  _paymentBreakdown(),
                  const SizedBox(height: 12),
                  _orderStats(),
                  const SizedBox(height: 24),
                  if (!_alreadyClosed)
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.lock_clock, color: Colors.white),
                        label: const Text('Close Day',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _dText,
                          disabledBackgroundColor: _dSub,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _bills.isEmpty ? null : _closeDay,
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
      bottomNavigationBar: ReportsBottomMenu(activeRoute: '/reports/dayclose'),
    );
  }

  Widget _closedBanner() => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: Colors.green.shade50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.green.shade200),
    ),
    child: Row(children: [
      const Icon(Icons.check_circle, color: Colors.green),
      const SizedBox(width: 10),
      Text('Day already closed for ${_dispDate(_date)}',
          style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.w600)),
    ]),
  );

  Widget _summaryCard() => _card(
    title: 'Sales Summary',
    child: Column(children: [
      _row('Total Sale',     '฿${_totalSale.toStringAsFixed(2)}', isBold: true),
      _row('Total Discount', '฿${_totalDiscount.toStringAsFixed(2)}', sub: true),
      Divider(color: _dBorder, height: 20),
      _row('Net Sale', '฿${_netSale.toStringAsFixed(2)}', isBold: true, highlight: true),
      if (_cancelledBills > 0) ...[
        const SizedBox(height: 4),
        _row('Cancelled Bills ($_cancelledBills)',
            '฿${_cancelledAmt.toStringAsFixed(2)}', sub: true),
      ],
    ]),
  );

  Widget _paymentBreakdown() {
    final methods = <MapEntry<String, double>>[
      MapEntry('Cash',          _cashSale),
      MapEntry('Card',          _cardSale),
      MapEntry('UPI',           _upiSale),
      MapEntry('QR Code',       _qrSale),
      MapEntry('Credit',        _creditSale),
      MapEntry('Bank Transfer', _bankSale),
      MapEntry('Online',        _onlineSale),
      MapEntry('Entertainment', _entSale),
    ];
    // Always show Cash; hide others when zero
    final visible = methods.where((e) => e.value > 0 || e.key == 'Cash').toList();

    return _card(
      title: 'Payment Breakdown',
      child: Column(
        children: visible
            .map((e) => _row(e.key, '฿${e.value.toStringAsFixed(2)}'))
            .toList(),
      ),
    );
  }

  Widget _orderStats() {
    final avg = _totalBills > 0 ? _netSale / _totalBills : 0.0;
    return _card(
      title: 'Order Statistics',
      child: Column(children: [
        _row('Total Orders',     '$_totalBills'),
        _row('Cancelled Bills',  '$_cancelledBills', sub: true),
        _row('Total Items Sold', '$_totalItems'),
        _row('Avg Order Value',  '฿${avg.toStringAsFixed(2)}'),
      ]),
    );
  }

  Widget _card({required String title, required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _dCard,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 6,
          offset: const Offset(0, 2))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: const TextStyle(
              color: _dText, fontWeight: FontWeight.bold, fontSize: 15)),
      const SizedBox(height: 12),
      child,
    ]),
  );

  Widget _row(String label, String value,
      {bool isBold = false, bool sub = false, bool highlight = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(color: sub ? _dSub : _dText, fontSize: 14)),
            Text(value,
                style: TextStyle(
                  color: highlight ? _dOrange : (sub ? _dSub : _dText),
                  fontWeight:
                      isBold || highlight ? FontWeight.bold : FontWeight.normal,
                  fontSize: isBold || highlight ? 15 : 14,
                )),
          ],
        ),
      );
}

// ── Close Day Form Sheet ──────────────────────────────────────────────────────

class _CloseDaySheet extends StatefulWidget {
  final String date;
  final double cashSales;
  final Future<void> Function(Map<String, dynamic>) onConfirm;
  const _CloseDaySheet({
    required this.date,
    required this.cashSales,
    required this.onConfirm,
  });
  @override
  State<_CloseDaySheet> createState() => _CloseDaySheetState();
}

class _CloseDaySheetState extends State<_CloseDaySheet> {
  final _openingCtrl = TextEditingController(text: '0');
  final _closingCtrl = TextEditingController(text: '0');
  final _cashInCtrl  = TextEditingController(text: '0');
  final _cashOutCtrl = TextEditingController(text: '0');
  final _notesCtrl   = TextEditingController();
  bool _saving = false;

  double get _opening  => double.tryParse(_openingCtrl.text) ?? 0;
  double get _closing  => double.tryParse(_closingCtrl.text) ?? 0;
  double get _cashIn   => double.tryParse(_cashInCtrl.text) ?? 0;
  double get _cashOut  => double.tryParse(_cashOutCtrl.text) ?? 0;

  // Mirror React: actualCash = closingCash + cashOut
  double get _expected => widget.cashSales;
  double get _actual   => _closing + _cashOut;
  double get _diff     => _actual - _expected;

  @override
  void dispose() {
    _openingCtrl.dispose();
    _closingCtrl.dispose();
    _cashInCtrl.dispose();
    _cashOutCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    Navigator.pop(context); // close sheet before async work
    await widget.onConfirm({
      'opening_cash'    : _opening,
      'closing_cash'    : _closing,
      'cash_in'         : _cashIn,
      'cash_out'        : _cashOut,
      'notes'           : _notesCtrl.text.trim(),
      'expected_cash'   : _expected,
      'cash_difference' : _diff,
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: _dBorder, borderRadius: BorderRadius.circular(2)),
            )),
            const SizedBox(height: 14),

            // Title
            Text('Close Day — ${widget.date}',
                style: const TextStyle(
                    color: _dText, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            const Text('Record cash drawer details before closing.',
                style: TextStyle(color: _dSub, fontSize: 12)),
            const SizedBox(height: 14),

            // Warning banner
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                border: Border.all(color: const Color(0xFFFDE68A)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(children: [
                Icon(Icons.warning_amber_rounded,
                    color: Color(0xFFB45309), size: 18),
                SizedBox(width: 8),
                Expanded(child: Text(
                  'Once you close the day, sales data for this date cannot be modified.',
                  style: TextStyle(
                      color: Color(0xFF92400E), fontSize: 12),
                )),
              ]),
            ),
            const SizedBox(height: 16),

            // Cash fields — 2-column grid
            Row(children: [
              Expanded(child: _numField('Opening Cash Amount', _openingCtrl)),
              const SizedBox(width: 12),
              Expanded(child: _numField('Closing Cash Amount', _closingCtrl)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _numField('Cash In (Additional)', _cashInCtrl)),
              const SizedBox(width: 12),
              Expanded(child: _numField('Cash Out (Expenses)', _cashOutCtrl)),
            ]),
            const SizedBox(height: 12),

            // Notes
            _label('Notes'),
            const SizedBox(height: 4),
            TextField(
              controller: _notesCtrl,
              maxLines: 3,
              style: const TextStyle(color: _dText, fontSize: 13),
              decoration: _deco(hint: 'Add any notes for this day close…'),
            ),
            const SizedBox(height: 16),

            // Cash Summary
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _dBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _dBorder),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Cash Summary',
                    style: TextStyle(
                        color: _dOrange,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                _sumRow('Expected Cash:', '฿${_expected.toStringAsFixed(2)}'),
                _sumRow('Actual Cash:', '฿${_actual.toStringAsFixed(2)}'),
                Divider(color: _dBorder, height: 14),
                _sumRow(
                  'Difference:',
                  '฿${_diff.toStringAsFixed(2)}',
                  valueColor: _diff >= 0 ? const Color(0xFF38A169) : const Color(0xFFE53E3E),
                  bold: true,
                ),
              ]),
            ),
            const SizedBox(height: 20),

            // Action buttons
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Cancel'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _dSub,
                    side: BorderSide(color: _dBorder),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(
                          width: 16, height: 16,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.lock_clock,
                          size: 16, color: Colors.white),
                  label: const Text('Close Day',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53E3E),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _numField(String label, TextEditingController ctrl) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _label(label),
      const SizedBox(height: 4),
      TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(color: _dText, fontSize: 13),
        decoration: _deco(),
        onChanged: (_) => setState(() {}), // live cash summary update
      ),
    ],
  );

  Widget _label(String text) => Text(text,
      style: const TextStyle(
          color: _dSub, fontSize: 11, fontWeight: FontWeight.w600));

  InputDecoration _deco({String? hint}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _dSub, fontSize: 12),
    filled: true,
    fillColor: _dBg,
    contentPadding:
        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _dBorder)),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _dBorder)),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _dOrange)),
  );

  Widget _sumRow(String label, String value,
      {Color? valueColor, bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,
                  style: TextStyle(
                      color: _dSub,
                      fontSize: 12,
                      fontWeight:
                          bold ? FontWeight.w700 : FontWeight.normal)),
              Text(value,
                  style: TextStyle(
                      color: valueColor ?? _dText,
                      fontSize: 13,
                      fontWeight:
                          bold ? FontWeight.w700 : FontWeight.w600)),
            ]),
      );
}
