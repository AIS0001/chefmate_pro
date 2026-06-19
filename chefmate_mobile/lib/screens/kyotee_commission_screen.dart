import 'package:flutter/material.dart';
import '../services/reports_service.dart';
import '../widgets/reports_bottom_menu.dart';

const _dBg     = Color(0xFFF5F6FA);
const _dCard   = Color(0xFFFFFFFF);
const _dOrange = Color(0xFFFF8008);
const _dText   = Color(0xFF1A202C);
const _dSub    = Color(0xFF718096);
const _dBorder = Color(0xFFE2E8F0);

const _kMonths = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

String _kFmt(DateTime d) =>
    '${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

String _kDisp(DateTime d) => '${d.day} ${_kMonths[d.month - 1]} ${d.year}';

class KyoteeCommissionScreen extends StatefulWidget {
  const KyoteeCommissionScreen({super.key});
  @override
  State<KyoteeCommissionScreen> createState() => _KyoteeCommissionScreenState();
}

class _KyoteeCommissionScreenState extends State<KyoteeCommissionScreen> {
  final _svc = ReportsService.instance;

  DateTime _from = DateTime.now().subtract(const Duration(days: 6));
  DateTime _to   = DateTime.now();

  List<Map<String, dynamic>> _kyotees = [];
  int? _selectedKyoteeId;

  List<Map<String, dynamic>> _commissions = [];
  bool _loading = false;
  bool _grouped = true;

  @override
  void initState() {
    super.initState();
    _loadKyotees();
  }

  Future<void> _loadKyotees() async {
    final list = await _svc.fetchKyotees();
    if (!mounted) return;
    setState(() => _kyotees = list);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await _svc.fetchKyoteeCommissions(
      fromDate: _kFmt(_from),
      toDate: _kFmt(_to),
      kyoteeId: _selectedKyoteeId,
    );
    if (!mounted) return;
    setState(() {
      _commissions = list;
      _loading = false;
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

  double get _totalCommission =>
      _commissions.fold(0, (s, c) => s + _n(c['commission_amount']));

  int get _totalQty =>
      _commissions.fold(0, (s, c) => s + (int.tryParse('${c['quantity']}') ?? 0));

  double _n(dynamic v) => double.tryParse('$v') ?? 0;

  Map<String, List<Map<String, dynamic>>> get _groupedData {
    final m = <String, List<Map<String, dynamic>>>{};
    for (final c in _commissions) {
      final name = '${c['kyotee_name'] ?? 'Unknown'}';
      m.putIfAbsent(name, () => []).add(c);
    }
    return m;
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
        title: const Text('Kyotee Commission', style: TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          IconButton(
            icon: Icon(_grouped ? Icons.list : Icons.group, color: _dOrange),
            tooltip: _grouped ? 'Show detail' : 'Group by kyotee',
            onPressed: () => setState(() => _grouped = !_grouped),
          ),
        ],
      ),
      body: Column(children: [
        _buildFilters(),
        _buildSummaryBar(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: _dOrange))
              : RefreshIndicator(
                  color: _dOrange,
                  onRefresh: _load,
                  child: _commissions.isEmpty
                      ? _empty()
                      : _grouped ? _buildGrouped() : _buildDetail(),
                ),
        ),
      ]),
      bottomNavigationBar: ReportsBottomMenu(activeRoute: '/reports/kyotee'),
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
                Text('${_kDisp(_from)} – ${_kDisp(_to)}',
                    style: const TextStyle(color: _dText, fontSize: 12)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<int?>(
            initialValue: _selectedKyoteeId,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dBorder)),
            ),
            hint: const Text('All Kyotees', style: TextStyle(fontSize: 12, color: _dSub)),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('All', style: TextStyle(color: _dText, fontSize: 12))),
              ..._kyotees.map((k) => DropdownMenuItem<int?>(
                value: int.tryParse('${k['id']}'),
                child: Text('${k['name']}', style: const TextStyle(color: _dText, fontSize: 12)),
              )),
            ],
            onChanged: (v) {
              setState(() => _selectedKyoteeId = v);
              _load();
            },
          ),
        ),
      ]),
    );
  }

  Widget _buildSummaryBar() {
    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(top: 1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        _statChip('Total Commission', '฿${_totalCommission.toStringAsFixed(2)}', _dOrange),
        const SizedBox(width: 12),
        _statChip('Total Qty', '$_totalQty', _dText),
        const SizedBox(width: 12),
        _statChip('Records', '${_commissions.length}', _dSub),
      ]),
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: color, fontSize: 10)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
        ]),
      ),
    );
  }

  Widget _buildGrouped() {
    final groups = _groupedData;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: groups.entries.map((e) {
        final rows = e.value;
        final total = rows.fold(0.0, (s, r) => s + _n(r['commission_amount']));
        final qty   = rows.fold(0, (s, r) => s + (int.tryParse('${r['quantity']}') ?? 0));
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: _dCard,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))],
          ),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            title: Text(e.key, style: const TextStyle(color: _dText, fontWeight: FontWeight.bold)),
            subtitle: Text('$qty items • ฿${total.toStringAsFixed(2)}', style: const TextStyle(color: _dSub, fontSize: 12)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: _dOrange.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
              child: Text('฿${total.toStringAsFixed(0)}', style: const TextStyle(color: _dOrange, fontWeight: FontWeight.bold)),
            ),
            children: rows.map((r) => _detailRow(r)).toList(),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDetail() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: _commissions.map((c) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _dCard,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))],
        ),
        child: _detailRow(c),
      )).toList(),
    );
  }

  Widget _detailRow(Map<String, dynamic> r) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r['item_name'] ?? '-'}', style: const TextStyle(color: _dText, fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text('Qty: ${r['quantity']} • Rate: ฿${_n(r['commission_rate']).toStringAsFixed(0)}/unit',
              style: const TextStyle(color: _dSub, fontSize: 11)),
          if (r['order_date'] != null)
            Text('${r['order_date']}', style: const TextStyle(color: _dSub, fontSize: 11)),
        ])),
        Text('฿${_n(r['commission_amount']).toStringAsFixed(2)}',
            style: const TextStyle(color: _dOrange, fontWeight: FontWeight.bold, fontSize: 14)),
      ]),
    );
  }

  Widget _empty() {
    return ListView(children: const [
      SizedBox(height: 80),
      Center(child: Icon(Icons.inbox_outlined, size: 64, color: _dBorder)),
      SizedBox(height: 12),
      Center(child: Text('No commissions found', style: TextStyle(color: _dSub))),
    ]);
  }
}
