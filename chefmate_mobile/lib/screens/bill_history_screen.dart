import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/reports_service.dart';
import '../utils/toast.dart';
import '../widgets/reports_bottom_menu.dart';

// ── ChefMate POS Professional Theme ─────────────────────────────────────────
const Color _hBg     = Color(0xFFFFFFFF);   // Warm light background
const Color _hCard   = Color(0xFFFFFFFF);   // White cards
const Color _hBorder = Color(0xFFE5E7EB);   // Gold border
const Color _hText   = Color(0xFF1F2937);   // Dark text
const Color _hSub    = Color(0xFF4B5563);   // Medium gray
const Color _hOrange = Color(0xFFD97706);   // Primary orange
const Color _hGreen  = Color(0xFF16A34A);   // Professional green
const Color _hBlue   = Color(0xFF2563EB);   // Professional blue
const Color _hRed    = Color(0xFFDC2626);   // Professional red
const Color _hPurple = Color(0xFF9333EA);   // Professional purple
const String _hCurr  = '฿';

class BillHistoryScreen extends StatefulWidget {
  final bool showBackButton;
  const BillHistoryScreen({this.showBackButton = true, super.key});
  @override
  State<BillHistoryScreen> createState() => _BillHistoryState();
}

class _BillHistoryState extends State<BillHistoryScreen> {
  List<Map<String, dynamic>> _all    = [];
  List<Map<String, dynamic>> _shown  = [];
  bool  _loading    = true;
  bool  _showActive = true; // false = cancelled
  String _usertype  = '';

  DateTime _from = DateTime.now().subtract(const Duration(days: 30));
  DateTime _to   = DateTime.now();

  String _search   = '';
  String _payFilter = 'All';
  int    _page     = 0;
  static const int _pageSize = 20;

  final _searchCtrl = TextEditingController();

  // Bill details modal
  Map<String, dynamic>? _selectedBill;
  List<Map<String, dynamic>> _billItems = [];
  bool _loadingItems = false;

  final List<String> _payModes = ['All', 'Cash', 'Card', 'QR', 'Entertainment', 'Credit'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final bills = await ReportsService.instance.fetchAllBills();
    if (!mounted) return;
    _all = bills;
    _usertype = prefs.getString('usertype') ?? '';
    _applyFilters();
    setState(() => _loading = false);
  }

  void _applyFilters() {
    final fmtFrom = _fmtIso(_from);
    final fmtTo   = _fmtIso(_to);
    final q = _search.toLowerCase();

    _shown = _all.where((b) {
      final rawDate = b['setup_date']?.toString() ?? b['inv_date']?.toString() ?? '';
      // Use only the date portion (YYYY-MM-DD) so datetime strings like
      // '2026-06-06 15:30:00' don't compare as > '2026-06-06'
      final date = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
      final status  = int.tryParse(b['status']?.toString() ?? '0') ?? 0;
      final isCancelled = status == 2;
      if (_showActive && isCancelled) return false;
      if (!_showActive && !isCancelled) return false;

      if (date.isNotEmpty && (date.compareTo(fmtFrom) < 0 || date.compareTo(fmtTo) > 0)) return false;

      if (_payFilter != 'All') {
        final pm = _normalizeMode(b['payment_mode']?.toString() ?? '');
        if (!pm.contains(_payFilter.toLowerCase())) return false;
      }

      if (q.isNotEmpty) {
        final inv   = (b['inv_number'] ?? b['id'])?.toString().toLowerCase() ?? '';
        final table = (b['table_number'] ?? '').toString().toLowerCase();
        if (!inv.contains(q) && !table.contains(q)) return false;
      }
      return true;
    }).toList();

    _shown.sort((a, b) {
      final da = a['setup_date']?.toString() ?? '';
      final db = b['setup_date']?.toString() ?? '';
      return db.compareTo(da);
    });
    _page = 0;
  }

  String _normalizeMode(String s) => s.toLowerCase().replaceAll(' ', '').replaceAll('_', '');

  Future<void> _fetchAndShowBillDetails(Map<String, dynamic> bill) async {
    setState(() {
      _selectedBill = bill;
      _billItems = [];
      _loadingItems = true;
    });

    try {
      final setupDate = bill['setup_date']?.toString() ?? '';
      final items = await ReportsService.instance.fetchOrderItemsForDate(setupDate);

      // Filter items by invoice number
      final invNumber = bill['inv_number'] ?? bill['id'];
      final filtered = items.where((item) {
        final itemInv = item['invoice_number'] ?? item['invoice_no'];
        return itemInv.toString() == invNumber.toString();
      }).toList();

      if (!mounted) return;
      setState(() {
        _billItems = filtered;
        _loadingItems = false;
      });

      _showBillDetailsModal(bill, filtered);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingItems = false);
      showTopToast(context, 'Failed to load bill details', error: true);
    }
  }

  void _showBillDetailsModal(Map<String, dynamic> bill, List<Map<String, dynamic>> items) {
    showModalBottomSheet(
      context: context,
      isDismissible: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
      ),
      builder: (_) => Container(
        color: _hCard,
        child: Column(
          children: [
            Container(
              height: 40,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: _hBorder)),
              ),
              child: Center(
                child: Text('Bill #${bill['inv_number'] ?? bill['id']}',
                    style: const TextStyle(color: _hText, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Bill Info
                      _buildBillInfoSection(bill),
                      const SizedBox(height: 16),

                      // Items Section
                      const Text('Items', style: TextStyle(color: _hText, fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      if (_loadingItems)
                        const Center(child: CircularProgressIndicator(color: _hOrange))
                      else if (items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: Text('No items found', style: TextStyle(color: _hSub))),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: _hBorder),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            children: items.asMap().entries.map((e) {
                              final item = e.value;
                              final idx = e.key;
                              return Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(item['item_name'] ?? 'Unknown',
                                                  style: const TextStyle(color: _hText, fontSize: 12, fontWeight: FontWeight.w500)),
                                              const SizedBox(height: 2),
                                              Text('Qty: ${item['quantity'] ?? 0}',
                                                  style: const TextStyle(color: _hSub, fontSize: 11)),
                                            ],
                                          ),
                                        ),
                                        Text('฿${(double.tryParse(item['total_price']?.toString() ?? '0') ?? 0).toStringAsFixed(2)}',
                                            style: const TextStyle(color: _hOrange, fontSize: 12, fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  ),
                                  if (idx < items.length - 1) Divider(height: 1, color: _hBorder),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: _hBorder))),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _hOrange,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBillInfoSection(Map<String, dynamic> bill) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _hBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _hBorder),
      ),
      child: Column(
        children: [
          _infRow('Date', bill['setup_date']?.toString() ?? '—'),
          _infRow('Time', bill['inv_time']?.toString() ?? '—'),
          _infRow('Table', bill['table_number']?.toString() ?? '—'),
          _infRow('Payment', bill['payment_mode']?.toString() ?? '—'),
          _infRow('Subtotal', '฿${(double.tryParse(bill['subtotal']?.toString() ?? '0') ?? 0).toStringAsFixed(2)}'),
          _infRow('Discount', '฿${(double.tryParse(bill['discount_amount']?.toString() ?? '0') ?? 0).toStringAsFixed(2)}'),
          _infRow('Tax', '฿${(double.tryParse(bill['tax']?.toString() ?? '0') ?? 0).toStringAsFixed(2)}'),
          _infRow('Grand Total', '฿${(double.tryParse(bill['grand_total']?.toString() ?? '0') ?? 0).toStringAsFixed(2)}', isBold: true),
        ],
      ),
    );
  }

  Widget _infRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: _hSub, fontSize: 12)),
          Text(value,
              style: TextStyle(
                color: _hText,
                fontSize: isBold ? 13 : 12,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              )),
        ],
      ),
    );
  }

  // ── Summary Stats ─────────────────────────────────────────────────────
  double get _totalSale => _shown.fold(0.0,
      (s, b) => s + (double.tryParse(b['grand_total']?.toString() ?? '0') ?? 0));
  double get _totalDiscount => _shown.fold(0.0,
      (s, b) => s + (double.tryParse(b['discount_amount']?.toString() ?? '0') ?? 0));
  double get _entertainment => _shown.where((b) =>
      _normalizeMode(b['payment_mode']?.toString() ?? '').contains('entertainment')).fold(0.0,
      (s, b) => s + (double.tryParse(b['grand_total']?.toString() ?? '0') ?? 0));
  double get _netSale => _totalSale - _entertainment;

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ));

    final pageData = _shown.skip(_page * _pageSize).take(_pageSize).toList();
    final totalPages = (_shown.length / _pageSize).ceil();

    return Scaffold(
      backgroundColor: _hBg,
      appBar: _buildAppBar(),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _hOrange))
          : RefreshIndicator(
              onRefresh: _load,
              color: _hOrange,
              backgroundColor: _hCard,
              child: Column(children: [
                _buildFilters(),
                _buildSummaryCards(),
                _buildTabToggle(),
                Expanded(child: _buildList(pageData)),
                if (totalPages > 1) _buildPagination(totalPages),
              ]),
            ),
      bottomNavigationBar: ReportsBottomMenu(activeRoute: '/reports/billhistory'),
    );
  }

  AppBar _buildAppBar() => AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        leading: widget.showBackButton
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: _hOrange),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: const Text('Bill History',
            style: TextStyle(color: _hText, fontSize: 18, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _hOrange),
            onPressed: _load,
          ),
        ],
      );

  Widget _buildFilters() => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(children: [
          const Divider(height: 1),
          const SizedBox(height: 10),
          // Search
          TextField(
            controller: _searchCtrl,
            style: const TextStyle(color: _hText, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search invoice or table…',
              hintStyle: const TextStyle(color: _hSub, fontSize: 13),
              prefixIcon: const Icon(Icons.search, color: _hSub, size: 18),
              suffixIcon: _search.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: _hSub, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() { _search = ''; _applyFilters(); });
                      })
                  : null,
              filled: true,
              fillColor: _hBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _hBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _hBorder)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _hOrange)),
            ),
            onChanged: (v) => setState(() { _search = v; _applyFilters(); }),
          ),
          const SizedBox(height: 10),
          Row(children: [
            // Date range
            Expanded(
              child: GestureDetector(
                onTap: _pickDateRange,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: _hBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _hBorder),
                  ),
                  child: Row(children: [
                    const Icon(Icons.date_range_rounded, color: _hOrange, size: 16),
                    const SizedBox(width: 6),
                    Text('${_fmtDisp(_from)} — ${_fmtDisp(_to)}',
                        style: const TextStyle(color: _hText, fontSize: 12)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Payment mode
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _hBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _hBorder),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _payFilter,
                  isDense: true,
                  style: const TextStyle(color: _hText, fontSize: 12),
                  dropdownColor: Colors.white,
                  items: _payModes.map((m) => DropdownMenuItem(
                    value: m,
                    child: Text(m, style: const TextStyle(color: _hText, fontSize: 12)),
                  )).toList(),
                  onChanged: (v) => setState(() { _payFilter = v!; _applyFilters(); }),
                ),
              ),
            ),
          ]),
        ]),
      );

  Widget _buildSummaryCards() => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Row(children: [
          _sumCard('Total Sale', _totalSale, _hBlue),
          const SizedBox(width: 8),
          _sumCard('Net Sale', _netSale, _hGreen),
          const SizedBox(width: 8),
          _sumCard('Discount', _totalDiscount, _hRed),
          const SizedBox(width: 8),
          _sumCard('Entertain.', _entertainment, _hPurple),
        ]),
      );

  Widget _sumCard(String label, double val, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Column(children: [
            Text(label, style: const TextStyle(color: _hSub, fontSize: 9), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text('$_hCurr ${val.toStringAsFixed(0)}',
                style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
                overflow: TextOverflow.ellipsis),
          ]),
        ),
      );

  Widget _buildTabToggle() => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          _tabBtn('Active', !_showActive ? _hSub : _hGreen, _showActive, () {
            setState(() { _showActive = true; _applyFilters(); });
          }),
          const SizedBox(width: 8),
          _tabBtn('Cancelled', _showActive ? _hSub : _hRed, !_showActive, () {
            setState(() { _showActive = false; _applyFilters(); });
          }),
          const Spacer(),
          Text('${_shown.length} records', style: const TextStyle(color: _hSub, fontSize: 11)),
        ]),
      );

  Widget _tabBtn(String label, Color color, bool active, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: active ? color.withValues(alpha: 0.12) : _hBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: active ? color : _hBorder),
          ),
          child: Text(label,
              style: TextStyle(color: active ? color : _hSub, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      );

  Widget _buildList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.receipt_long_outlined, color: _hBorder, size: 48),
          const SizedBox(height: 8),
          const Text('No bills found', style: TextStyle(color: _hSub, fontSize: 15)),
        ]),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final b = items[i];
        final isCancelled = (int.tryParse(b['status']?.toString() ?? '0') ?? 0) == 2;
        if (isCancelled || _usertype.toLowerCase() == 'cashier') return _buildBillCard(b);
        // Active bills: swipe left to reveal cancel action (non-cashier only)
        return Dismissible(
          key: ValueKey('bill_${b['id'] ?? b['inv_number'] ?? i}'),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) async {
            final inv = (b['inv_number'] ?? b['id'])?.toString() ?? '-';
            final reason = await _showCancelReasonDialog(inv);
            if (reason == null) return false;
            return await _doCancelBill(b, reason);
          },
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            decoration: BoxDecoration(
              color: _hRed,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.cancel_outlined, color: Colors.white, size: 26),
              SizedBox(height: 4),
              Text('Cancel', style: TextStyle(
                  color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
          child: _buildBillCard(b),
        );
      },
    );
  }

  Widget _buildBillCard(Map<String, dynamic> b) {
    final inv    = (b['inv_number'] ?? b['id'])?.toString() ?? '-';
    final date   = b['setup_date']?.toString() ?? b['inv_date']?.toString() ?? '-';
    final time   = b['inv_time']?.toString() ?? '';
    final table  = b['table_number']?.toString() ?? '-';
    final grand  = double.tryParse(b['grand_total']?.toString() ?? '0') ?? 0;
    final pmode  = b['payment_mode']?.toString() ?? '-';
    final status = int.tryParse(b['status']?.toString() ?? '0') ?? 0;
    final isCancelled = status == 2;

    Color modeColor = _hGreen;
    final nm = _normalizeMode(pmode);
    if (nm.contains('card')) {
      modeColor = _hBlue;
    } else if (nm.contains('qr')) {
      modeColor = const Color(0xFF13C2C2);
    } else if (nm.contains('entertainment')) {
      modeColor = _hPurple;
    } else if (nm.contains('credit')) {
      modeColor = _hRed;
    }

    return GestureDetector(
      onTap: () => _fetchAndShowBillDetails(b),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isCancelled ? _hRed.withValues(alpha: 0.04) : _hCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isCancelled ? _hRed.withValues(alpha: 0.3) : _hBorder),
        ),
        child: Row(children: [
        // Left: invoice + date
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('#$inv',
                style: TextStyle(
                    color: isCancelled ? _hRed : _hOrange,
                    fontSize: 13,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('$date ${time.isNotEmpty ? '· $time' : ''}',
                style: const TextStyle(color: _hSub, fontSize: 11)),
            const SizedBox(height: 2),
            Row(children: [
              const Icon(Icons.table_restaurant_rounded, color: _hSub, size: 12),
              const SizedBox(width: 3),
              Text(table, style: const TextStyle(color: _hSub, fontSize: 11)),
            ]),
          ]),
        ),
        // Right: amount + payment mode
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$_hCurr ${grand.toStringAsFixed(2)}',
              style: TextStyle(
                  color: isCancelled ? _hRed : _hText,
                  fontSize: 15,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isCancelled ? _hRed.withValues(alpha: 0.12) : modeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isCancelled ? 'Cancelled' : pmode,
              style: TextStyle(
                  color: isCancelled ? _hRed : modeColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ]),
      ]),
      ),
    );
  }

  Widget _buildPagination(int total) => Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, color: _hOrange),
            onPressed: _page > 0 ? () => setState(() => _page--) : null,
          ),
          Text('${_page + 1} / $total',
              style: const TextStyle(color: _hText, fontSize: 13, fontWeight: FontWeight.w600)),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded, color: _hOrange),
            onPressed: _page < total - 1 ? () => setState(() => _page++) : null,
          ),
        ]),
      );

  // ── Cancel Bill ───────────────────────────────────────────────────────

  Future<String?> _showCancelReasonDialog(String invNo) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Cancel Bill #$invNo',
            style: const TextStyle(color: _hText, fontWeight: FontWeight.w700, fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Are you sure you want to cancel this bill?',
              style: TextStyle(color: _hSub, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            maxLines: 2,
            style: const TextStyle(color: Colors.black87, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Reason (optional)',
              hintStyle: const TextStyle(color: _hSub, fontSize: 12),
              filled: true,
              fillColor: _hBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _hBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _hBorder)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _hOrange)),
            ),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Keep Bill', style: TextStyle(color: _hSub)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: _hRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Cancel Bill', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<bool> _doCancelBill(Map<String, dynamic> b, String reason) async {
    final id = b['id'] ?? b['inv_number'];
    final ok = await ReportsService.instance.cancelBill(id, reason);
    if (mounted) {
      showTopToast(context, ok ? 'Bill cancelled' : 'Failed to cancel bill', error: !ok);
    }
    if (ok) {
      setState(() {
        // Mark as cancelled (status 2) instead of removing, so it appears in the Cancelled tab
        final idx = _all.indexWhere(
            (x) => (x['id'] ?? x['inv_number'])?.toString() == id?.toString());
        if (idx >= 0) _all[idx] = {..._all[idx], 'status': 2};
        _applyFilters();
      });
    }
    return ok;
  }

  // ── Helpers ───────────────────────────────────────────────────────────
  Future<void> _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'SELECT DATE RANGE',
      builder: (ctx, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(
            primary: _hOrange,
            onPrimary: Colors.white,
            onSurface: _hText,
            surface: Colors.white,
          ),
          datePickerTheme: DatePickerThemeData(
            backgroundColor: Colors.white,
            headerBackgroundColor: _hOrange,
            headerForegroundColor: Colors.white,
            rangePickerBackgroundColor: Colors.white,
            rangeSelectionBackgroundColor: _hOrange.withValues(alpha: 0.12),
            dayStyle: const TextStyle(fontSize: 13),
            yearStyle: const TextStyle(fontSize: 13),
            headerHeadlineStyle: const TextStyle(
                color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
            headerHelpStyle: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: _hOrange),
          ),
        ),
        child: child!,
      ),
    );
    if (range != null) setState(() { _from = range.start; _to = range.end; _applyFilters(); });
  }

  String _fmtIso(DateTime d) => '${d.year}-${_p(d.month)}-${_p(d.day)}';
  String _fmtDisp(DateTime d) {
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month-1]}';
  }
  String _p(int v) => v.toString().padLeft(2, '0');
}
