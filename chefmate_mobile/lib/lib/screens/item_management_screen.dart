import 'package:flutter/material.dart';

import '../services/items_service.dart';
import '../utils/item_export_utils.dart';
import '../utils/toast.dart';
import 'barcode_screen.dart';
import 'item_form_screen.dart';

const Color _dBg     = Color(0xFFF5F6FA);
const Color _dCard   = Color(0xFFFFFFFF);
const Color _dOrange = Color(0xFFFF8008);
const Color _dText   = Color(0xFF1A202C);
const Color _dSub    = Color(0xFF718096);
const Color _dBorder = Color(0xFFE2E8F0);
const Color _dGreen  = Color(0xFF38A169);
const Color _dRed    = Color(0xFFE53E3E);
const Color _dBlue   = Color(0xFF1890FF);

const List<int> _kPageSizes = [10, 25, 50, 100];

double _num(dynamic v) => double.tryParse('$v') ?? 0;

/// Item Management — full parity with `newItem.jsx`: search, category /
/// sub-category filter, pagination, multi-select bulk delete, add/edit,
/// barcode generation, print & thermal print.
class ItemManagementScreen extends StatefulWidget {
  const ItemManagementScreen({super.key});

  @override
  State<ItemManagementScreen> createState() => _ItemManagementScreenState();
}

class _ItemManagementScreenState extends State<ItemManagementScreen> {
  final _svc = ItemsService.instance;
  final _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _subcategories = [];

  String _search = '';
  dynamic _categoryFilter;
  dynamic _subcatFilter;

  String _sortField = 'id';
  bool _sortAsc = false;

  int _page = 1;
  int _pageSize = 25;

  final Set<dynamic> _selectedIds = {};

  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _search = _searchCtrl.text.trim();
        _page = 1;
      });
    });
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      _svc.fetchItems(),
      _svc.fetchCategories(),
      _svc.fetchSubcategories(),
    ]);
    if (!mounted) return;
    setState(() {
      _items = results[0];
      _categories = results[1];
      _subcategories = results[2];
      _loading = false;
    });
  }

  // ── Derived data ─────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _filtered {
    var list = _items.where((it) {
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final name = '${it['iname'] ?? ''}'.toLowerCase();
        final desc = '${it['description'] ?? it['desc'] ?? ''}'.toLowerCase();
        final id = '${it['id'] ?? ''}';
        final code = '${it['item_code'] ?? ''}'.toLowerCase();
        if (!name.contains(q) && !desc.contains(q) && id != q && !code.contains(q)) return false;
      }
      if (_categoryFilter != null && '${it['catid'] ?? it['cat_id'] ?? it['category_id']}' != '$_categoryFilter') {
        return false;
      }
      if (_subcatFilter != null && '${it['subcatid'] ?? it['subcat_id'] ?? it['subcategory_id']}' != '$_subcatFilter') {
        return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      int cmp;
      switch (_sortField) {
        case 'name':
          cmp = '${a['iname'] ?? ''}'.toLowerCase().compareTo('${b['iname'] ?? ''}'.toLowerCase());
          break;
        case 'price':
          cmp = _num(a['offerprice']).compareTo(_num(b['offerprice']));
          break;
        case 'mrp':
          cmp = _num(a['mrp']).compareTo(_num(b['mrp']));
          break;
        case 'code':
          cmp = '${a['item_code'] ?? ''}'.compareTo('${b['item_code'] ?? ''}');
          break;
        default:
          cmp = _num(a['id']).compareTo(_num(b['id']));
      }
      return _sortAsc ? cmp : -cmp;
    });

    return list;
  }

  List<Map<String, dynamic>> get _subcategoryOptions {
    if (_categoryFilter == null) return _subcategories;
    return _subcategories
        .where((s) => '${s['catid'] ?? s['cat_id'] ?? s['category_id']}' == '$_categoryFilter')
        .toList();
  }

  int get _totalPages {
    final total = (_filtered.length / _pageSize).ceil();
    return total < 1 ? 1 : total;
  }

  List<Map<String, dynamic>> get _paged {
    final f = _filtered;
    final start = (_page - 1) * _pageSize;
    if (start >= f.length) return [];
    final end = (start + _pageSize) > f.length ? f.length : (start + _pageSize);
    return f.sublist(start, end);
  }

  String _catName(dynamic catid) {
    final cat = _categories.firstWhere((c) => '${c['id']}' == '$catid', orElse: () => const {});
    return '${cat['name'] ?? '-'}';
  }

  // ── Actions ──────────────────────────────────────────────────────────

  Future<void> _addItem() async {
    final result = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const ItemFormScreen()));
    if (result == true) _load();
  }

  Future<void> _editItem(Map<String, dynamic> item) async {
    final result = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ItemFormScreen(item: item)));
    if (result == true) _load();
  }

  Future<void> _deleteItem(Map<String, dynamic> item) async {
    final confirmed = await _confirm('Delete Item', 'Delete "${item['iname']}"? This cannot be undone.');
    if (confirmed != true) return;

    setState(() => _busy = true);
    final res = await _svc.deleteItem(item['id']);
    if (!mounted) return;
    setState(() => _busy = false);

    if (res['success'] == true) {
      showTopToast(context, 'Item deleted', error: false);
      setState(() {
        _items.removeWhere((it) => it['id'] == item['id']);
        _selectedIds.remove(item['id']);
      });
    } else {
      showTopToast(context, '${res['message'] ?? 'Delete failed'}', error: true);
    }
  }

  Future<void> _bulkDelete() async {
    if (_selectedIds.isEmpty) return;
    final confirmed = await _confirm('Delete Items', 'Delete ${_selectedIds.length} selected item(s)? This cannot be undone.');
    if (confirmed != true) return;

    setState(() => _busy = true);
    final res = await _svc.deleteBulkItems(_selectedIds.toList());
    if (!mounted) return;
    setState(() => _busy = false);

    if (res['success'] == true) {
      showTopToast(context, '${res['affectedRows'] ?? _selectedIds.length} item(s) deleted', error: false);
      setState(() {
        _items.removeWhere((it) => _selectedIds.contains(it['id']));
        _selectedIds.clear();
      });
    } else {
      showTopToast(context, '${res['message'] ?? 'Bulk delete failed'}', error: true);
    }
  }

  Future<bool?> _confirm(String title, String msg) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: _dRed)),
          ),
        ],
      ),
    );
  }

  void _generateBarcodes() {
    if (_selectedIds.isEmpty) {
      showTopToast(context, 'Select items first', error: true);
      return;
    }
    final selected = _items.where((it) => _selectedIds.contains(it['id'])).toList();
    Navigator.push(context, MaterialPageRoute(builder: (_) => BarcodeScreen(items: selected)));
  }

  Future<void> _printTable() async {
    setState(() => _busy = true);
    try {
      await ItemExportUtils.printTable(_filtered);
    } catch (e) {
      if (mounted) showTopToast(context, 'Print failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printThermal() async {
    setState(() => _busy = true);
    try {
      final unitsMap = <dynamic, List<Map<String, dynamic>>>{};
      final stockable = _filtered.where((it) =>
          it['isstockable'] == 1 || it['isstockable'] == true || '${it['isstockable']}' == '1');
      await Future.wait(stockable.map((it) async {
        unitsMap[it['id']] = await _svc.fetchUnitsForItem(it['id']);
      }));
      await ItemExportUtils.printThermal(_filtered, unitsMap);
    } catch (e) {
      if (mounted) showTopToast(context, 'Print failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── UI ───────────────────────────────────────────────────────────────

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
        title: const Text('Item Management', style: TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_2_rounded, color: _dText),
            tooltip: 'Generate Barcodes',
            onPressed: _generateBarcodes,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.print_rounded, color: _dText),
            onSelected: (v) => v == 'table' ? _printTable() : _printThermal(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'table', child: Text('Print Table')),
              PopupMenuItem(value: 'thermal', child: Text('Thermal Price List')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _dOrange))
          : RefreshIndicator(
              onRefresh: _load,
              color: _dOrange,
              child: Column(children: [
                _buildSearchAndFilters(),
                if (_selectedIds.isNotEmpty) _buildSelectionBar(),
                Expanded(
                  child: _paged.isEmpty
                      ? ListView(children: const [
                          SizedBox(height: 80),
                          Center(child: Text('No items found', style: TextStyle(color: _dSub))),
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                          itemCount: _paged.length,
                          itemBuilder: (_, i) => _itemCard(_paged[i]),
                        ),
                ),
                _buildPagination(),
              ]),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addItem,
        backgroundColor: _dOrange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Item'),
      ),
    );
  }

  Widget _buildSearchAndFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(children: [
        TextField(
          controller: _searchCtrl,
          decoration: InputDecoration(
            hintText: 'Search by name, code, id, description...',
            hintStyle: const TextStyle(color: _dSub, fontSize: 13),
            prefixIcon: const Icon(Icons.search, color: _dSub, size: 20),
            suffixIcon: _search.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear, color: _dSub, size: 18),
                    onPressed: () => _searchCtrl.clear(),
                  ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            filled: true,
            fillColor: _dBg,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<dynamic>(
              initialValue: _categoryFilter,
              isExpanded: true,
              decoration: _filterDecoration('Category'),
              items: [
                const DropdownMenuItem(value: null, child: Text('All Categories', style: TextStyle(color: _dText, fontSize: 13))),
                ..._categories.map((c) => DropdownMenuItem(value: c['id'], child: Text('${c['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: _dText, fontSize: 13)))),
              ],
              onChanged: (v) => setState(() {
                _categoryFilter = v;
                _subcatFilter = null;
                _page = 1;
              }),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<dynamic>(
              initialValue: _subcatFilter,
              isExpanded: true,
              decoration: _filterDecoration('Sub Category'),
              items: [
                const DropdownMenuItem(value: null, child: Text('All Sub Categories', style: TextStyle(color: _dText, fontSize: 13))),
                ..._subcategoryOptions.map((s) => DropdownMenuItem(
                      value: s['id'],
                      child: Text('${s['subcat'] ?? s['name'] ?? ''}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: _dText, fontSize: 13)),
                    )),
              ],
              onChanged: (v) => setState(() {
                _subcatFilter = v;
                _page = 1;
              }),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _sortField,
              isExpanded: true,
              decoration: _filterDecoration('Sort by'),
              items: const [
                DropdownMenuItem(value: 'id', child: Text('ID', style: TextStyle(color: _dText, fontSize: 13))),
                DropdownMenuItem(value: 'name', child: Text('Item Name', style: TextStyle(color: _dText, fontSize: 13))),
                DropdownMenuItem(value: 'code', child: Text('Item Code', style: TextStyle(color: _dText, fontSize: 13))),
                DropdownMenuItem(value: 'mrp', child: Text('MRP', style: TextStyle(color: _dText, fontSize: 13))),
                DropdownMenuItem(value: 'price', child: Text('Selling Price', style: TextStyle(color: _dText, fontSize: 13))),
              ],
              onChanged: (v) => setState(() => _sortField = v ?? 'id'),
            ),
          ),
          IconButton(
            icon: Icon(_sortAsc ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: _dText),
            tooltip: _sortAsc ? 'Ascending' : 'Descending',
            onPressed: () => setState(() => _sortAsc = !_sortAsc),
          ),
        ]),
      ]),
    );
  }

  InputDecoration _filterDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _dText, fontSize: 12, fontWeight: FontWeight.w600),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      filled: true,
      fillColor: _dBg,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
    );
  }

  Widget _buildSelectionBar() {
    return Container(
      width: double.infinity,
      color: _dOrange.withValues(alpha: 0.1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Text('${_selectedIds.length} selected', style: const TextStyle(color: _dOrange, fontWeight: FontWeight.w700, fontSize: 13)),
        const Spacer(),
        TextButton.icon(
          onPressed: _busy ? null : _bulkDelete,
          icon: const Icon(Icons.delete_outline, color: _dRed, size: 18),
          label: const Text('Delete', style: TextStyle(color: _dRed)),
        ),
        TextButton(
          onPressed: () => setState(() => _selectedIds.clear()),
          child: const Text('Clear', style: TextStyle(color: _dSub)),
        ),
      ]),
    );
  }

  Widget _buildPagination() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        Text('${_filtered.length} items', style: const TextStyle(color: _dSub, fontSize: 12)),
        const Spacer(),
        DropdownButton<int>(
          value: _pageSize,
          underline: const SizedBox(),
          items: _kPageSizes.map((s) => DropdownMenuItem(value: s, child: Text('$s / page', style: const TextStyle(fontSize: 12)))).toList(),
          onChanged: (v) => setState(() {
            _pageSize = v ?? 25;
            _page = 1;
          }),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.chevron_left, color: _dText),
          onPressed: _page > 1 ? () => setState(() => _page--) : null,
        ),
        Text('$_page / $_totalPages', style: const TextStyle(color: _dText, fontSize: 12, fontWeight: FontWeight.w600)),
        IconButton(
          icon: const Icon(Icons.chevron_right, color: _dText),
          onPressed: _page < _totalPages ? () => setState(() => _page++) : null,
        ),
      ]),
    );
  }

  Widget _itemCard(Map<String, dynamic> item) {
    final id = item['id'];
    final selected = _selectedIds.contains(id);
    final isStockable = item['isstockable'] == 1 || item['isstockable'] == true || '${item['isstockable']}' == '1';
    final mrp = _num(item['mrp']);
    final price = _num(item['offerprice']);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _dCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: selected ? _dOrange : _dBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(
            value: selected,
            activeColor: _dOrange,
            onChanged: (v) => setState(() {
              if (v == true) {
                _selectedIds.add(id);
              } else {
                _selectedIds.remove(id);
              }
            }),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text('${item['iname'] ?? ''}',
                      style: const TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                if (isStockable)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: _dGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                    child: const Text('Stockable', style: TextStyle(color: _dGreen, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
              ]),
              const SizedBox(height: 2),
              Text('#${item['id']} • ${item['item_code'] ?? '-'} • ${item['unit'] ?? '-'}',
                  style: const TextStyle(color: _dSub, fontSize: 11)),
              Text(_catName(item['catid'] ?? item['cat_id'] ?? item['category_id']),
                  style: const TextStyle(color: _dSub, fontSize: 11)),
              if ('${item['description'] ?? item['desc'] ?? ''}'.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('${item['description'] ?? item['desc']}',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _dSub, fontSize: 11)),
                ),
              const SizedBox(height: 6),
              Row(children: [
                Text('MRP ฿${mrp.toStringAsFixed(2)}', style: const TextStyle(color: _dSub, fontSize: 12, decoration: TextDecoration.lineThrough)),
                const SizedBox(width: 8),
                Text('฿${price.toStringAsFixed(2)}', style: const TextStyle(color: _dOrange, fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(width: 8),
                Text('Tax ${item['tax'] ?? 0}%', style: const TextStyle(color: _dSub, fontSize: 11)),
              ]),
            ]),
          ),
          Column(children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: _dBlue, size: 20),
              onPressed: () => _editItem(item),
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(6),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: _dRed, size: 20),
              onPressed: _busy ? null : () => _deleteItem(item),
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(6),
            ),
          ]),
        ]),
      ),
    );
  }
}
