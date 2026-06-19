import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/items_service.dart';
import '../utils/toast.dart';

const Color _dBg     = Color(0xFFF5F6FA);
const Color _dCard   = Color(0xFFFFFFFF);
const Color _dOrange = Color(0xFFFF8008);
const Color _dText   = Color(0xFF1A202C);
const Color _dSub    = Color(0xFF718096);
const Color _dBorder = Color(0xFFE2E8F0);
const Color _dRed    = Color(0xFFE53E3E);

const List<Map<String, Object>> _kCommonLiquorUnits = [
  {'unit': '30ML Peg', 'factor': 30},
  {'unit': '60ML Peg', 'factor': 60},
  {'unit': '90ML Large Peg', 'factor': 90},
  {'unit': 'Bottle', 'factor': 750},
];

const List<int> _kCommonBottleSizes = [180, 375, 750, 1000, 1750];

double _num(dynamic v) => double.tryParse('$v') ?? 0.0;

String _numStr(dynamic v) {
  final n = _num(v);
  return n == n.truncateToDouble() ? n.toInt().toString() : n.toString();
}

class _ProductUnit {
  final int localId;
  dynamic dbId;
  String unitName;
  String unitType; // BASE / DERIVED
  double conversionFactor;
  double? mlCapacity;
  double purchasePrice;
  double sellingPrice;
  bool isBaseUnit;

  _ProductUnit({
    int? localId,
    this.dbId,
    this.unitName = '',
    this.unitType = 'DERIVED',
    this.conversionFactor = 1,
    this.mlCapacity,
    this.purchasePrice = 0,
    this.sellingPrice = 0,
    this.isBaseUnit = false,
  }) : localId = localId ?? DateTime.now().microsecondsSinceEpoch + (1000 * (10 + (mlCapacity ?? 0)).toInt());
}

/// Add / Edit Item screen — full parity with `NewItemModalAnt.jsx` /
/// `EditItemModalAnt.jsx`.
class ItemFormScreen extends StatefulWidget {
  final Map<String, dynamic>? item;
  const ItemFormScreen({this.item, super.key});

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

class _ItemFormScreenState extends State<ItemFormScreen> {
  final _svc = ItemsService.instance;
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  final _inameCtrl = TextEditingController();
  final _itemCodeCtrl = TextEditingController();
  final _mrpCtrl = TextEditingController();
  final _offerCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _kayoteeCtrl = TextEditingController();

  bool get _isEdit => widget.item != null;

  String _itemType = 'Food';
  String? _selectedUnit;
  num? _selectedTax;
  dynamic _selectedCategoryId;
  dynamic _selectedSubcatId;
  bool _isStockable = false;
  String _unitType = 'simple';
  int? _bottleCapacityMl;
  List<_ProductUnit> _productUnits = [];

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _subcategories = [];
  List<Map<String, dynamic>> _taxes = [];
  List<Map<String, dynamic>> _units = [];

  final List<File> _newImages = [];
  List<Map<String, dynamic>> _existingImages = [];

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _inameCtrl.dispose();
    _itemCodeCtrl.dispose();
    _mrpCtrl.dispose();
    _offerCtrl.dispose();
    _descCtrl.dispose();
    _kayoteeCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final results = await Future.wait([
      _svc.fetchCategories(),
      _svc.fetchTaxes(),
      _svc.fetchUnits(),
    ]);
    _categories = results[0];
    _taxes = results[1];
    _units = results[2];

    if (_isEdit) {
      await _populateForEdit();
    } else {
      final code = await _svc.fetchNextItemCode();
      if (code != null) _itemCodeCtrl.text = code;
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Returns the entry from [validValues] that equals [raw] (falling back to
  /// a string comparison for int/string mismatches), or null if there is no
  /// match. DropdownButtonFormField throws an assertion error if its
  /// `initialValue` doesn't exactly match exactly one item, so any selected
  /// value that no longer exists among the loaded options must become null.
  T? _matchValue<T>(dynamic raw, Iterable<T> validValues) {
    if (raw == null) return null;
    for (final v in validValues) {
      if (v == raw) return v;
    }
    for (final v in validValues) {
      if (v.toString() == raw.toString()) return v;
    }
    return null;
  }

  Future<void> _populateForEdit() async {
    final item = widget.item!;
    _inameCtrl.text = '${item['iname'] ?? ''}';
    _itemCodeCtrl.text = '${item['item_code'] ?? ''}';
    _mrpCtrl.text = _numStr(item['mrp']);
    _offerCtrl.text = _numStr(item['offerprice']);
    _descCtrl.text = '${item['description'] ?? item['desc'] ?? ''}';
    _kayoteeCtrl.text = _numStr(item['kayotee_commission']);
    final itype = '${item['item_type'] ?? ''}';
    _itemType = _matchValue<String>(itype.isEmpty ? 'Food' : itype, const ['Food', 'Bar', 'Shisha']) ?? 'Food';
    _selectedUnit = _matchValue<String>(item['unit']?.toString(), _units.map((u) => '${u['name']}'));
    final taxVal = item['tax'];
    final taxRaw = taxVal == null ? null : num.tryParse('$taxVal');
    _selectedTax = _matchValue<num>(taxRaw, _taxes.map((t) => num.tryParse('${t['taxvalue']}') ?? 0));
    _selectedCategoryId = _matchValue(item['catid'] ?? item['cat_id'] ?? item['category_id'], _categories.map((c) => c['id']));
    final rawSubcatId = item['subcatid'] ?? item['subcat_id'] ?? item['subcategory_id'];
    _isStockable = item['isstockable'] == 1 || item['isstockable'] == true || '${item['isstockable']}' == '1';

    if (_selectedCategoryId != null) {
      _subcategories = await _svc.fetchSubcategories(catId: '$_selectedCategoryId');
    }
    _selectedSubcatId = _matchValue(rawSubcatId, _subcategories.map((s) => s['id']));

    final itemId = item['id'];
    if (itemId != null) {
      _existingImages = await _svc.fetchItemImages(itemId);

      if (_isStockable) {
        final units = await _svc.fetchUnitsForItem(itemId);
        if (units.isNotEmpty) {
          final hasMl = units.any((u) => _num(u['ml_capacity']) > 0);
          _unitType = hasMl ? 'convertible' : (units.length > 1 ? 'multiple' : 'simple');
          _productUnits = units.map((u) {
            final cf = _num(u['conversion_factor']);
            return _ProductUnit(
              dbId: u['id'],
              unitName: '${u['unit_name'] ?? u['unitName'] ?? ''}',
              mlCapacity: _num(u['ml_capacity']),
              sellingPrice: _num(u['selling_price']),
              purchasePrice: _num(u['purchase_price']),
              unitType: '${u['unit_type'] ?? 'DERIVED'}',
              isBaseUnit: u['is_base_unit'] == 1 || u['is_base_unit'] == true,
              conversionFactor: cf == 0 ? 1 : cf,
            );
          }).toList();

          if (_unitType == 'convertible') {
            final base = _productUnits.firstWhere(
              (u) => u.isBaseUnit,
              orElse: () => _productUnits.first,
            );
            _bottleCapacityMl = _matchValue<int>((base.mlCapacity ?? 750).round(), _kCommonBottleSizes);
          }
        }
      }
    }
  }

  // ── Category / unit-type handlers ──────────────────────────────────

  Future<void> _onCategoryChange(dynamic value) async {
    setState(() {
      _selectedCategoryId = value;
      _selectedSubcatId = null;
      _subcategories = [];
    });
    if (value == null) return;
    final subs = await _svc.fetchSubcategories(catId: '$value');
    if (mounted) setState(() => _subcategories = subs);
  }

  void _onUnitTypeChange(String? value) {
    if (value == null) return;
    setState(() {
      _unitType = value;
      if (value == 'convertible') {
        _bottleCapacityMl ??= 750;
        _productUnits = _kCommonLiquorUnits
            .map((u) => _ProductUnit(
                  unitName: u['unit'] as String,
                  mlCapacity: (u['factor'] as int).toDouble(),
                  sellingPrice: 0,
                ))
            .toList();
      } else if (value == 'multiple') {
        _productUnits = [
          _ProductUnit(unitName: '', unitType: 'BASE', conversionFactor: 1, isBaseUnit: true),
        ];
      } else {
        _productUnits = [];
      }
    });
  }

  void _addProductUnit() {
    setState(() {
      if (_unitType == 'multiple') {
        _productUnits.add(_ProductUnit(unitName: '', unitType: 'DERIVED', conversionFactor: 1, isBaseUnit: false));
      } else {
        _productUnits.add(_ProductUnit(unitName: '', mlCapacity: 0, sellingPrice: 0));
      }
    });
  }

  void _removeProductUnit(int localId) {
    setState(() => _productUnits.removeWhere((u) => u.localId == localId));
  }

  // ── Images ───────────────────────────────────────────────────────────

  Future<void> _pickImages() async {
    final picked = await _picker.pickMultiImage();
    if (picked.isEmpty) return;
    setState(() => _newImages.addAll(picked.map((x) => File(x.path))));
  }

  // ── Submit ───────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      final mrp = _num(_mrpCtrl.text);
      final offer = _num(_offerCtrl.text);
      final kayotee = _num(_kayoteeCtrl.text);

      if (_isEdit) {
        final itemId = widget.item!['id'];
        final ok = await _svc.updateItem(itemId, {
          'iname': _inameCtrl.text.trim(),
          'item_code': _itemCodeCtrl.text.trim().isEmpty ? null : _itemCodeCtrl.text.trim(),
          'unit': _selectedUnit,
          'tax': _selectedTax,
          'catid': _selectedCategoryId,
          'subcatid': _selectedSubcatId,
          'description': _descCtrl.text.trim(),
          'kayotee_commission': kayotee,
          'isstockable': _isStockable ? 1 : 0,
          'mrp': mrp,
          'offerprice': offer,
          'item_type': _itemType,
        });
        if (!ok) throw Exception('Failed to update item');

        for (final u in _productUnits) {
          if (u.dbId == null) continue;
          await _svc.updateProductUnit(u.dbId, {
            'unit_name': u.unitName,
            'selling_price': u.sellingPrice,
            'purchase_price': u.purchasePrice,
            'ml_capacity': u.mlCapacity,
            'conversion_factor': u.conversionFactor,
          });
        }

        bool imagesOk = true;
        if (_newImages.isNotEmpty) {
          imagesOk = await _svc.uploadItemImages(itemId, _newImages);
        }

        if (mounted) {
          if (!imagesOk) {
            showTopToast(context, 'Item updated, but image upload failed', error: true);
          } else {
            showTopToast(context, 'Item updated successfully', error: false);
          }
          Navigator.pop(context, true);
        }
      } else {
        final productId = await _svc.insertItem({
          'iname': _inameCtrl.text.trim(),
          'item_code': _itemCodeCtrl.text.trim().isEmpty ? null : _itemCodeCtrl.text.trim(),
          'item_type': _itemType,
          'unit': _selectedUnit,
          'tax': _selectedTax,
          'catid': _selectedCategoryId,
          'subcatid': _selectedSubcatId,
          'description': _descCtrl.text.trim(),
          'kayotee_commission': kayotee,
          'isstockable': _isStockable ? 1 : 0,
          'mrp': mrp,
          'offerprice': offer,
        });

        if (productId == null) throw Exception('Failed to create item');

        if (_isStockable && _unitType == 'convertible' && _productUnits.isNotEmpty) {
          final bottleMl = _bottleCapacityMl ?? 750;
          final baseUnit = await _svc.createUnit({
            'productId': productId,
            'unitName': 'Bottle',
            'unitType': 'BASE',
            'isBaseUnit': true,
            'mlCapacity': bottleMl,
            'sellingPrice': 0,
            'purchasePrice': 0,
          });
          final baseUnitId = baseUnit?['id'];

          for (final u in _productUnits) {
            final ml = u.mlCapacity ?? 0;
            if (u.unitName.isEmpty || ml <= 0) continue;
            await _svc.createUnit({
              'productId': productId,
              'unitName': u.unitName,
              'unitType': 'DERIVED',
              'isBaseUnit': false,
              'mlCapacity': ml,
              'sellingPrice': u.sellingPrice,
              'purchasePrice': 0,
              'conversionFactor': ml / bottleMl,
            });
            await _svc.createVariant({
              'productId': productId,
              'variantName': u.unitName,
              'baseUnitId': baseUnitId,
              'quantityInBaseUnit': ml / bottleMl,
              'mlQuantity': ml,
              'sellingPrice': u.sellingPrice,
              'costPrice': 0,
            });
          }
        } else if (_isStockable && _unitType == 'multiple' && _productUnits.isNotEmpty) {
          for (final u in _productUnits) {
            if (u.unitName.isEmpty) continue;
            final payload = <String, dynamic>{
              'productId': productId,
              'unitName': u.unitName,
              'unitType': u.unitType,
              'isBaseUnit': u.isBaseUnit,
              'conversionFactor': u.conversionFactor,
              'sellingPrice': u.sellingPrice,
              'purchasePrice': u.purchasePrice,
            };
            if ((u.mlCapacity ?? 0) > 0) payload['mlCapacity'] = u.mlCapacity;
            await _svc.createUnit(payload);
          }
        } else if (_isStockable && _unitType == 'simple') {
          await _svc.createUnit({
            'productId': productId,
            'unitName': _selectedUnit,
            'unitType': 'BASE',
            'isBaseUnit': true,
            'sellingPrice': offer,
            'purchasePrice': mrp,
          });
        } else {
          await _svc.createUnit({
            'productId': productId,
            'unitName': _selectedUnit,
            'unitType': 'BASE',
            'isBaseUnit': true,
            'sellingPrice': offer,
            'purchasePrice': mrp,
          });
        }

        if (_isStockable) {
          await _svc.populateStockConversions(productId);
        }

        bool imagesOk = true;
        if (_newImages.isNotEmpty) {
          imagesOk = await _svc.uploadItemImages(productId, _newImages);
        }

        if (mounted) {
          if (!imagesOk) {
            showTopToast(context, 'Item added, but image upload failed', error: true);
          } else {
            showTopToast(context, 'Item added successfully', error: false);
          }
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) showTopToast(context, 'Save failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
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
        title: Text(_isEdit ? 'Edit Item' : 'Add New Item',
            style: const TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _dOrange))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _card('Basic Info', [
                    _textField(_inameCtrl, 'Item Name *', validator: _required),
                    _textField(_itemCodeCtrl, 'Item Code / Barcode'),
                    _dropdown<String>('Item Type *', _itemType, const [
                      DropdownMenuItem(value: 'Food', child: Text('Food')),
                      DropdownMenuItem(value: 'Bar', child: Text('Bar')),
                      DropdownMenuItem(value: 'Shisha', child: Text('Shisha')),
                    ], (v) => setState(() => _itemType = v ?? 'Food')),
                    _dropdown<String>(
                      'Unit *',
                      _selectedUnit,
                      _units
                          .map((u) => DropdownMenuItem(value: '${u['name']}', child: Text('${u['name']}')))
                          .toList(),
                      (v) => setState(() => _selectedUnit = v),
                      validator: (v) => v == null ? 'Required' : null,
                    ),
                    _dropdown<num>(
                      'Tax *',
                      _selectedTax,
                      _taxes
                          .map((t) => DropdownMenuItem(
                                value: num.tryParse('${t['taxvalue']}') ?? 0,
                                child: Text('${t['taxname']} (${t['taxvalue']}%)'),
                              ))
                          .toList(),
                      (v) => setState(() => _selectedTax = v),
                      validator: (v) => v == null ? 'Required' : null,
                    ),
                    Row(children: [
                      Expanded(child: _textField(_mrpCtrl, 'MRP *', keyboardType: TextInputType.number, validator: _requiredNum)),
                      const SizedBox(width: 10),
                      Expanded(child: _textField(_offerCtrl, 'Selling Price *', keyboardType: TextInputType.number, validator: _requiredNum)),
                    ]),
                  ]),
                  _card('Category', [
                    _dropdown<dynamic>(
                      'Category *',
                      _selectedCategoryId,
                      _categories.map((c) => DropdownMenuItem(value: c['id'], child: Text('${c['name']}'))).toList(),
                      _onCategoryChange,
                      validator: (v) => v == null ? 'Required' : null,
                    ),
                    _dropdown<dynamic>(
                      'Sub Category',
                      _selectedSubcatId,
                      _subcategories
                          .map((s) => DropdownMenuItem(value: s['id'], child: Text('${s['subcat'] ?? s['name'] ?? ''}')))
                          .toList(),
                      (v) => setState(() => _selectedSubcatId = v),
                    ),
                  ]),
                  _card('Details', [
                    _textField(_descCtrl, 'Description', maxLines: 2),
                    _textField(_kayoteeCtrl, 'Kayotee Commission', keyboardType: TextInputType.number),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Is Stockable?', style: TextStyle(color: _dText, fontSize: 13, fontWeight: FontWeight.w600)),
                      value: _isStockable,
                      activeThumbColor: _dOrange,
                      onChanged: (v) => setState(() {
                        _isStockable = v;
                        if (!v) {
                          _unitType = 'simple';
                          _productUnits = [];
                        }
                      }),
                    ),
                  ]),
                  if (_isStockable) _buildUnitConfig(),
                  _buildImagesSection(),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.save_rounded),
                      label: Text(_isEdit ? 'Update Item' : 'Add Item'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _dOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pushNamed(context, '/inventory/items'),
                      icon: const Icon(Icons.list_rounded),
                      label: const Text('View All Items'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _dOrange,
                        side: const BorderSide(color: _dOrange, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildUnitConfig() {
    return _card('Unit Configuration', [
      _dropdown<String>('Unit Type', _unitType, const [
        DropdownMenuItem(value: 'simple', child: Text('Simple (Single Unit)')),
        DropdownMenuItem(value: 'multiple', child: Text('Multiple Units (Cases/Cans/Bottles)')),
        DropdownMenuItem(value: 'convertible', child: Text('Convertible (Liquor with ML)')),
      ], _onUnitTypeChange),
      if (_unitType == 'convertible')
        _dropdown<int>(
          'Bottle Capacity (ML) *',
          _bottleCapacityMl,
          _kCommonBottleSizes.map((s) => DropdownMenuItem(value: s, child: Text('${s}ML'))).toList(),
          (v) => setState(() => _bottleCapacityMl = v),
          validator: (v) => v == null ? 'Required' : null,
        ),
      if (_unitType == 'convertible' && _productUnits.isNotEmpty) ...[
        const SizedBox(height: 6),
        const Text('Sale Units Configuration', style: TextStyle(color: _dText, fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        ..._productUnits.map((u) => _convertibleUnitRow(u)),
        _addUnitButton('Add Sale Unit'),
      ],
      if (_unitType == 'multiple') ...[
        const SizedBox(height: 6),
        const Text('Multiple Units Configuration', style: TextStyle(color: _dText, fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        ..._productUnits.asMap().entries.map((e) => _multipleUnitCard(e.value, e.key)),
        _addUnitButton('Add Another Unit'),
      ],
    ]);
  }

  Widget _addUnitButton(String label) {
    return OutlinedButton.icon(
      onPressed: _addProductUnit,
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: _dOrange,
        side: const BorderSide(color: _dOrange),
        minimumSize: const Size(double.infinity, 40),
      ),
    );
  }

  Widget _convertibleUnitRow(_ProductUnit u) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 4,
          child: TextFormField(
            initialValue: u.unitName,
            decoration: _inputDecoration('Unit name'),
            style: const TextStyle(color: _dText, fontSize: 13),
            onChanged: (v) => u.unitName = v,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 3,
          child: TextFormField(
            initialValue: _numStr(u.mlCapacity ?? 0),
            decoration: _inputDecoration('ML'),
            style: const TextStyle(color: _dText, fontSize: 13),
            keyboardType: TextInputType.number,
            onChanged: (v) => u.mlCapacity = _num(v),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 3,
          child: TextFormField(
            initialValue: _numStr(u.sellingPrice),
            decoration: _inputDecoration('Price'),
            style: const TextStyle(color: _dText, fontSize: 13),
            keyboardType: TextInputType.number,
            onChanged: (v) => u.sellingPrice = _num(v),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, color: _dRed, size: 20),
          onPressed: () => _removeProductUnit(u.localId),
        ),
      ]),
    );
  }

  Widget _multipleUnitCard(_ProductUnit u, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: _dBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('Unit ${index + 1}',
                  style: const TextStyle(color: _dText, fontWeight: FontWeight.w700, fontSize: 13))),
          if (_productUnits.length > 1)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: _dRed, size: 20),
              onPressed: () => _removeProductUnit(u.localId),
            ),
        ]),
        TextFormField(
          initialValue: u.unitName,
          decoration: _inputDecoration('Unit Name (e.g., Crate, Can, Bottle)'),
          style: const TextStyle(color: _dText, fontSize: 13),
          onChanged: (v) => u.unitName = v,
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: u.unitType,
              decoration: _inputDecoration('Unit Type'),
              items: const [
                DropdownMenuItem(value: 'BASE', child: Text('BASE')),
                DropdownMenuItem(value: 'DERIVED', child: Text('DERIVED')),
              ],
              onChanged: (v) => setState(() => u.unitType = v ?? 'DERIVED'),
              style: const TextStyle(color: _dText, fontSize: 13),
              dropdownColor: Colors.white,
              iconEnabledColor: _dSub,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextFormField(
              initialValue: _numStr(u.conversionFactor),
              decoration: _inputDecoration('Conversion'),
              style: const TextStyle(color: _dText, fontSize: 13),
              keyboardType: TextInputType.number,
              enabled: u.unitType != 'BASE',
              onChanged: (v) => u.conversionFactor = _num(v),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextFormField(
              initialValue: u.mlCapacity == null ? '' : _numStr(u.mlCapacity),
              decoration: _inputDecoration('ML Capacity'),
              style: const TextStyle(color: _dText, fontSize: 13),
              keyboardType: TextInputType.number,
              onChanged: (v) => u.mlCapacity = v.isEmpty ? null : _num(v),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextFormField(
              initialValue: _numStr(u.purchasePrice),
              decoration: _inputDecoration('Purchase Price'),
              style: const TextStyle(color: _dText, fontSize: 13),
              keyboardType: TextInputType.number,
              onChanged: (v) => u.purchasePrice = _num(v),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextFormField(
              initialValue: _numStr(u.sellingPrice),
              decoration: _inputDecoration('Selling Price'),
              style: const TextStyle(color: _dText, fontSize: 13),
              keyboardType: TextInputType.number,
              onChanged: (v) => u.sellingPrice = _num(v),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: DropdownButtonFormField<bool>(
              initialValue: u.isBaseUnit,
              decoration: _inputDecoration('Base Unit?'),
              items: const [
                DropdownMenuItem(value: true, child: Text('Yes')),
                DropdownMenuItem(value: false, child: Text('No')),
              ],
              onChanged: (v) => setState(() => u.isBaseUnit = v ?? false),
              style: const TextStyle(color: _dText, fontSize: 13),
              dropdownColor: Colors.white,
              iconEnabledColor: _dSub,
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _buildImagesSection() {
    return _card('Images', [
      if (_isEdit) ...[
        const Text('Current Images', style: TextStyle(color: _dText, fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        _existingImages.isEmpty
            ? const Text('No images saved yet.', style: TextStyle(color: _dSub, fontSize: 12))
            : Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _existingImages.map((img) {
                  final url = _svc.resolveImageUrl(img);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: url.isEmpty
                        ? Container(width: 72, height: 72, color: _dBorder)
                        : Image.network(url, width: 72, height: 72, fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(width: 72, height: 72, color: _dBorder)),
                  );
                }).toList(),
              ),
        const SizedBox(height: 12),
      ],
      const Text('Add New Images', style: TextStyle(color: _dText, fontWeight: FontWeight.w700, fontSize: 13)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ..._newImages.map((f) => Stack(children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(f, width: 72, height: 72, fit: BoxFit.cover)),
                Positioned(
                  top: -6,
                  right: -6,
                  child: IconButton(
                    icon: const Icon(Icons.cancel, color: _dRed, size: 18),
                    onPressed: () => setState(() => _newImages.remove(f)),
                  ),
                ),
              ])),
          GestureDetector(
            onTap: _pickImages,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                border: Border.all(color: _dBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.add_photo_alternate_outlined, color: _dSub),
            ),
          ),
        ],
      ),
    ]);
  }

  // ── Shared widgets ───────────────────────────────────────────────────

  Widget _card(String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _dCard,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: _dText, fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 10),
        ...children.map((c) => Padding(padding: const EdgeInsets.only(bottom: 10), child: c)),
      ]),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _dSub, fontSize: 12),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _dOrange)),
    );
  }

  Widget _textField(TextEditingController ctrl, String label,
      {TextInputType? keyboardType, String? Function(String?)? validator, int maxLines = 1}) {
    return TextFormField(
      controller: ctrl,
      decoration: _inputDecoration(label),
      style: const TextStyle(color: _dText, fontSize: 13),
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
    );
  }

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items, ValueChanged<T?> onChanged,
      {String? Function(T?)? validator}) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: _inputDecoration(label),
      isExpanded: true,
      items: items,
      onChanged: onChanged,
      validator: validator,
      style: const TextStyle(color: _dText, fontSize: 13),
      dropdownColor: Colors.white,
      iconEnabledColor: _dSub,
    );
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _requiredNum(String? v) {
    if (v == null || v.trim().isEmpty) return 'Required';
    if (double.tryParse(v) == null) return 'Invalid number';
    return null;
  }
}
