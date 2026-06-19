import 'package:flutter/material.dart';
import '../services/reports_service.dart';
import '../widgets/reports_bottom_menu.dart';

const _dBg     = Color(0xFFF5F6FA);
const _dCard   = Color(0xFFFFFFFF);
const _dOrange = Color(0xFFFF8008);
const _dText   = Color(0xFF1A202C);
const _dSub    = Color(0xFF718096);
const _dBorder = Color(0xFFE2E8F0);

const _iwMonths = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

String _iwFmt(DateTime d) =>
    '${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

String _iwDisp(DateTime d) => '${d.day} ${_iwMonths[d.month - 1]} ${d.year}';

class ItemWiseSummaryScreen extends StatefulWidget {
  const ItemWiseSummaryScreen({super.key});
  @override
  State<ItemWiseSummaryScreen> createState() => _ItemWiseSummaryScreenState();
}

class _ItemWiseSummaryScreenState extends State<ItemWiseSummaryScreen> {
  final _svc = ReportsService.instance;

  DateTime _from = DateTime.now().subtract(const Duration(days: 6));
  DateTime _to   = DateTime.now();

  List<Map<String, dynamic>> _categories = [];
  String? _selectedCategory;
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _rawItems = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final cats = await _svc.fetchCategories();
    if (!mounted) return;
    setState(() => _categories = cats);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final allItems = <Map<String, dynamic>>[];
    DateTime cur = _from;
    while (!cur.isAfter(_to)) {
      final items = await _svc.fetchItemsForDate(_iwFmt(cur));
      allItems.addAll(items);
      cur = cur.add(const Duration(days: 1));
    }
    if (!mounted) return;
    setState(() {
      _rawItems = allItems;
      _loading  = false;
    });
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      builder: (ctx, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(primary: _dOrange),
        ),
        child: child!,
      ),
    );
    if (range != null) {
      setState(() { _from = range.start; _to = range.end; });
      _load();
    }
  }

  double _n(dynamic v) => double.tryParse('$v') ?? 0;

  List<_ItemRow> get _aggregated {
    final m = <String, _ItemRow>{};
    for (final item in _rawItems) {
      final name = '${item['item_name'] ?? item['name'] ?? 'Unknown'}';
      final cat  = '${item['category'] ?? item['category_name'] ?? ''}';
      if (_selectedCategory != null && cat != _selectedCategory) continue;
      if (_searchQuery.isNotEmpty && !name.toLowerCase().contains(_searchQuery.toLowerCase())) continue;
      final qty   = int.tryParse('${item['quantity']}') ?? 0;
      // Use total_price if available (actual amount paid), otherwise calculate from unit price
      final itemTotal = _n(item['total_price'] ?? item['total'] ?? ((_n(item['item_price'] ?? item['unit_price'] ?? item['price'] ?? 0)) * qty));
      if (m.containsKey(name)) {
        m[name] = _ItemRow(name: name, category: cat, qty: m[name]!.qty + qty, total: m[name]!.total + itemTotal);
      } else {
        m[name] = _ItemRow(name: name, category: cat, qty: qty, total: itemTotal);
      }
    }
    final list = m.values.toList();
    list.sort((a, b) => b.total.compareTo(a.total));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _aggregated;
    final grandTotal = rows.fold(0.0, (s, r) => s + r.total);
    final grandQty   = rows.fold(0, (s, r) => s + r.qty);

    return Scaffold(
      backgroundColor: _dBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: _dText, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Item Wise Summary', style: TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: Column(children: [
        _buildFilters(),
        _buildSearch(),
        _buildSummaryBar(grandTotal, grandQty, rows.length),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: _dOrange))
              : RefreshIndicator(
                  color: _dOrange,
                  onRefresh: _load,
                  child: rows.isEmpty ? _empty() : _buildTable(rows, grandTotal),
                ),
        ),
      ]),
      bottomNavigationBar: ReportsBottomMenu(activeRoute: '/reports/itemwise'),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            onTap: _pickRange,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: _dBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                const Icon(Icons.date_range, color: _dOrange, size: 16),
                const SizedBox(width: 6),
                Expanded(child: Text('${_iwDisp(_from)} – ${_iwDisp(_to)}',
                    style: const TextStyle(color: _dText, fontSize: 11),
                    overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: _dBorder),
              borderRadius: BorderRadius.circular(8),
            ),
            child: DropdownButton<String?>(
              value: _selectedCategory,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              hint: const Text('All Categories', style: TextStyle(fontSize: 12, color: _dSub)),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('All', style: TextStyle(fontSize: 12))),
                ..._categories.map((c) => DropdownMenuItem<String?>(
                  value: '${c['name']}',
                  child: Text('${c['name']}', style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (v) => setState(() => _selectedCategory = v),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildSearch() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _searchQuery = v),
        style: const TextStyle(color: _dText, fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search items...',
          hintStyle: const TextStyle(color: _dSub, fontSize: 13),
          prefixIcon: const Icon(Icons.search, color: _dSub, size: 18),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, color: _dSub, size: 16),
                  onPressed: () { _searchCtrl.clear(); setState(() => _searchQuery = ''); },
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dBorder)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dBorder)),
        ),
      ),
    );
  }

  Widget _buildSummaryBar(double total, int qty, int count) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      margin: const EdgeInsets.only(top: 1),
      child: Row(children: [
        _chip('Total Sale', '฿${total.toStringAsFixed(2)}', _dOrange),
        const SizedBox(width: 8),
        _chip('Total Qty', '$qty', _dText),
        const SizedBox(width: 8),
        _chip('Items', '$count', _dSub),
      ]),
    );
  }

  Widget _chip(String label, String val, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: color, fontSize: 10)),
          Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _buildTable(List<_ItemRow> rows, double grandTotal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          decoration: BoxDecoration(
            color: _dCard,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))],
          ),
          child: Column(children: [
            _tableHeader(),
            const Divider(height: 1, color: _dBorder),
            ...rows.asMap().entries.map((e) => _tableRow(e.value, e.key, grandTotal)),
          ]),
        ),
      ],
    );
  }

  Widget _tableHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: const [
        Expanded(flex: 3, child: Text('Item', style: TextStyle(color: _dSub, fontSize: 12, fontWeight: FontWeight.w600))),
        SizedBox(width: 50, child: Text('Qty', style: TextStyle(color: _dSub, fontSize: 12, fontWeight: FontWeight.w600), textAlign: TextAlign.right)),
        SizedBox(width: 90, child: Text('Total', style: TextStyle(color: _dSub, fontSize: 12, fontWeight: FontWeight.w600), textAlign: TextAlign.right)),
      ]),
    );
  }

  Widget _tableRow(_ItemRow row, int idx, double grandTotal) {
    final pct = grandTotal > 0 ? row.total / grandTotal : 0.0;
    return Container(
      color: idx.isOdd ? const Color(0xFFFAFAFC) : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(flex: 3, child: Text(row.name, style: const TextStyle(color: _dText, fontSize: 13, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis)),
          SizedBox(width: 50, child: Text('${row.qty}', style: const TextStyle(color: _dText, fontSize: 13), textAlign: TextAlign.right)),
          SizedBox(width: 90, child: Text('฿${row.total.toStringAsFixed(2)}', style: const TextStyle(color: _dOrange, fontWeight: FontWeight.w600, fontSize: 13), textAlign: TextAlign.right)),
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: pct,
          backgroundColor: _dBorder,
          valueColor: const AlwaysStoppedAnimation<Color>(_dOrange),
          minHeight: 3,
          borderRadius: BorderRadius.circular(2),
        ),
      ]),
    );
  }

  Widget _empty() {
    return ListView(children: const [
      SizedBox(height: 80),
      Center(child: Icon(Icons.inventory_2_outlined, size: 64, color: _dBorder)),
      SizedBox(height: 12),
      Center(child: Text('No items found', style: TextStyle(color: _dSub))),
    ]);
  }
}

class _ItemRow {
  final String name;
  final String category;
  final int qty;
  final double total;
  const _ItemRow({required this.name, required this.category, required this.qty, required this.total});
}
