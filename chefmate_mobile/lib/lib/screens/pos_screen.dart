import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/pos_models.dart';
import '../services/pos_service.dart';
import '../services/printer_service.dart';
import '../services/storage_service.dart';
import '../services/auth_service.dart';
import '../utils/toast.dart';
import '../utils/setup_date_utils.dart';

// Content area: light theme
const Color kAccent   = Color(0xFFFF7A00);
const Color kAccent2  = Color(0xFFFF5100);
const Color kBgDeep   = Color(0xFFF5F6FA);
const Color kBgMid    = Color(0xFFFFFFFF);
const Color kBgCard   = Color(0xFFFFFFFF);
const Color kBorder   = Color(0xFFE8EAED);
const Color kGreen    = Color(0xFF38A169);
const Color kBlue     = Color(0xFF1890FF);
const Color kRed      = Color(0xFFE53E3E);
const Color kTextMain  = Color(0xFF1A202C);
const Color kTextSub   = Color(0xFF718096);
const String kCurr    = '฿';

// Header / footer: dark theme
const Color kDarkBg     = Color(0xFF18181C);
const Color kDarkBorder = Color(0xFF2A2A30);

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});
  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> with TickerProviderStateMixin {
  // Data
  List<PosCategory>    _categories    = [];
  List<PosSubCategory> _subCategories = [];
  List<PosItem>        _items         = [];
  List<PosTable>       _tables        = [];
  List<CartItem>       _cart          = [];

  // Caches
  final Map<int, List<PosSubCategory>> _subCache  = {};
  final Map<int, List<PosItem>>        _itemCache = {};
  final Map<int, List<PosUnit>>        _unitCache = {};

  // Prevents concurrent taps on the same item while units are loading
  final Set<int> _loadingItems = {};

  // Selection
  int?    _selectedCatId;
  int?    _selectedSubCatId;
  PosTable? _selectedTable;

  // Order state
  int    _orderNumber  = 1;
  String _discountType = 'fixed';
  double _discountValue = 0;
  String _paymentMode  = 'Cash';

  // Kayotee commissions  itemId → {kyoteeId, kyoteeName, commissionAmount, itemId, itemName, saleAmount}
  Map<int, Map<String, dynamic>> _kayoteeAssignments = {};

  // UI
  bool _loading      = false;
  bool _itemsLoading = false;
  bool _kotSending   = false;
  bool _kotSendingGC = false;

  late TabController _catTabCtrl;

  @override
  void initState() {
    super.initState();
    _catTabCtrl = TabController(length: 0, vsync: this);
    _init();
  }

  Future<void> _init() async {
    setState(() => _loading = true);
    try {
      final uname = await _getUsername();
      final results = await Future.wait([
        PosService.instance.fetchCategories(),
        PosService.instance.fetchTables(),
        PosService.instance.fetchMaxOrderNumber(uname),
      ]);
      final cats   = results[0] as List<PosCategory>;
      final tables = results[1] as List<PosTable>;
      final order  = results[2] as int;
      _catTabCtrl = TabController(length: cats.length, vsync: this)
        ..addListener(_onTabChange);
      setState(() {
        _categories  = cats;
        _tables      = tables;
        _orderNumber = order;
        _loading     = false;
      });
      if (cats.isNotEmpty) _loadCategory(cats[0].id);
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  void _onTabChange() {
    if (_catTabCtrl.indexIsChanging) return;
    final cat = _categories[_catTabCtrl.index];
    if (_selectedCatId != cat.id) {
      setState(() {
        _selectedCatId    = cat.id;
        _selectedSubCatId = null;
      });
      _loadCategory(cat.id);
    }
  }

  Future<void> _loadCategory(int catId) async {
    setState(() {
      _selectedCatId    = catId;
      _selectedSubCatId = null;
      _itemsLoading     = true;
    });
    try {
      if (!_subCache.containsKey(catId)) {
        _subCache[catId] = await PosService.instance.fetchSubCategories(catId);
      }
      if (!_itemCache.containsKey(catId)) {
        _itemCache[catId] = await PosService.instance.fetchItemsByCategory(catId);
      }
      setState(() {
        _subCategories = _subCache[catId]!;
        _items         = _itemCache[catId]!;
        _itemsLoading  = false;
      });
    } catch (_) {
      setState(() => _itemsLoading = false);
    }
  }

  Future<String> _getUsername() async {
    final token = await StorageService.instance.getToken() ?? '';
    if (token.isEmpty) return 'user';
    try {
      // JWT payload decode
      final parts = token.split('.');
      if (parts.length < 2) return 'user';
      final payload = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final map = Map<String, dynamic>.from(jsonDecode(payload) as Map);
      return (map['uname'] ?? map['username'] ?? map['sub'] ?? 'user').toString();
    } catch (_) {
      return 'user';
    }
  }

  List<PosItem> get _filteredItems {
    if (_selectedCatId == null) return [];
    return _items.where((item) {
      if (item.catId != null && item.catId != _selectedCatId) return false;
      if (_selectedSubCatId != null && item.subCatId != _selectedSubCatId) return false;
      return true;
    }).toList();
  }

  // ── Cart logic ────────────────────────────────────────────────────────

  void _addToCart(PosItem item, {PosUnit? unit}) {
    final unitId   = unit?.id;
    final price    = unit?.sellingPrice ?? item.price;
    final unitName = unit?.name ?? 'Pc';
    setState(() {
      final idx = _cart.indexWhere(
          (c) => c.id == item.id && c.unitId == unitId);
      if (idx >= 0) {
        _cart[idx] = _cart[idx].copyWith(quantity: _cart[idx].quantity + 1);
      } else {
        _cart.add(CartItem(
          id: item.id, name: item.name, quantity: 1,
          price: price, taxRate: item.tax,
          unitId: unitId, unitName: unitName,
          mlCapacity: unit?.mlCapacity,
          variantName: unit?.name,
          itemType: item.itemType, itemGroup: item.itemGroup,
          categoryId: item.catId,
          categoryName: null, // Will be populated from category lookup if needed
          subcategoryId: item.subCatId,
        ));
      }
    });
  }

  void _updateQty(int idx, int qty) {
    if (qty <= 0) {
      setState(() => _cart.removeAt(idx));
    } else {
      setState(() => _cart[idx] = _cart[idx].copyWith(quantity: qty));
    }
  }

  PosTotals get _totals {
    double sub = 0, tax = 0;
    for (final c in _cart) {
      sub += c.lineTotal;
      tax += c.quantity * c.taxAmount;
    }
    final disc = _discountType == 'fixed'
        ? _discountValue
        : sub * _discountValue / 100;
    return PosTotals(
      subtotal: sub, totalTax: tax, discount: disc,
      roundOff: 0, grandTotal: sub - disc,
    );
  }

  // ── Item tap → kayotee check → units or direct add ───────────────────

  Future<void> _onItemTap(PosItem item) async {
    if (item.kayoteeCommission > 0) {
      _showKayoteeSelector(item);
      return;
    }
    if (item.isStockable) {
      // Prevent concurrent unit-fetch for same item
      if (_loadingItems.contains(item.id)) return;
      List<PosUnit> units;
      if (_unitCache.containsKey(item.id)) {
        units = _unitCache[item.id]!;
      } else {
        setState(() => _loadingItems.add(item.id));
        try {
          units = await PosService.instance.fetchUnits(item.id);
          _unitCache[item.id] = units;
        } finally {
          if (mounted) setState(() => _loadingItems.remove(item.id));
        }
      }
      if (!mounted) return;
      if (units.length > 1) {
        _showUnitPicker(item, units);
        return;
      }
      if (units.length == 1) {
        _addToCart(item, unit: units.first);
        return;
      }
    }
    _addToCart(item);
  }

  // ── Send KOT ─────────────────────────────────────────────────────────

  Future<void> _refreshTablesAfterKOT() async {
    try {
      print('🔄 [DEBUG] Starting to fetch fresh tables...');
      final tables = await PosService.instance.fetchTables();
      print('📊 [DEBUG] Fetched ${tables.length} tables from API');

      // Debug: Print table statuses
      for (var t in tables) {
        print('   Table: ${t.name}, Status: ${t.status}, isFree: ${t.isFree}');
      }

      if (mounted) {
        print('✅ [DEBUG] Setting state with fresh tables');
        setState(() => _tables = tables);
        print('✅ [DEBUG] State updated successfully');
      } else {
        print('⚠️ [DEBUG] Widget not mounted, skipping setState');
      }
    } catch (e) {
      print('❌ [DEBUG] Error refreshing tables: $e');
      // Silent fail - don't disrupt KOT flow
    }
  }

  Future<void> _sendKOT() async {
    if (_selectedTable == null) {
      _snack('Please select a table first', error: true); return;
    }
    if (_cart.isEmpty) {
      _snack('Cart is empty', error: true); return;
    }

    print('🚀 [DEBUG KOT FLOW] Starting KOT send process');
    print('   Selected Table: ${_selectedTable!.name}');
    print('   Current Table Status before KOT: ${_selectedTable!.status}');
    print('   Cart Items: ${_cart.length}');

    setState(() => _kotSending = true);
    try {
      final uname     = await _getUsername();
      // Get business date from database (last day close + 1), not current system date
      final setupDate = await getNextSetupDate();
      final totals    = _totals;

      print('   Setup Date (Business Date): $setupDate');

      print('📝 [DEBUG KOT FLOW] Saving order to database...');
      print('   Selected Table: ${_selectedTable!.name}');
      print('   Table catId: ${_selectedTable!.catId}');
      print('   Items to save: ${_cart.length}');
      for (var item in _cart) {
        print('      - ${item.displayName}: qty=${item.quantity}, catId=${item.categoryId}');
      }

      final ok = await PosService.instance.saveOrder(
        username: uname,
        orderNumber: _orderNumber,
        tableNumber: _selectedTable!.name,
        totalAmount: totals.grandTotal,
        items: _cart,
        setupDate: setupDate,
        tableCatId: _selectedTable!.catId,
      );

      if (!ok) {
        print('❌ [DEBUG KOT FLOW] Failed to save order - saveOrder returned false');
        _snack('Failed to save order', error: true);
        return;
      }

      print('✅ [DEBUG KOT FLOW] Order saved successfully');
      print('   Order items should now have status=1 in database');

      // Update table status + fetch fresh tables in parallel (React pattern)
      try {
        print('🔄 [DEBUG KOT FLOW] Updating table status & fetching fresh tables (in parallel)...');
        print('   Table before update: ${_selectedTable!.name}, Status: ${_selectedTable!.status}');

        // Execute both operations in parallel like React's Promise.all
        await Future.wait([
          PosService.instance.updateTableStatus(_selectedTable!.name, 1),
          _refreshTablesAfterKOT(), // Fetch fresh tables
        ]);

        print('✅ [DEBUG KOT FLOW] Table status updated & tables refreshed');

        // Double-check: Find the table in the updated list
        PosTable? updatedTable;
        for (var t in _tables) {
          if (t.name == _selectedTable!.name) {
            updatedTable = t;
            break;
          }
        }
        if (updatedTable != null) {
          print('🔍 [DEBUG KOT FLOW] Verification: Table ${updatedTable.name} now has status: ${updatedTable.status}, isFree: ${updatedTable.isFree}');
        } else {
          print('⚠️ [DEBUG KOT FLOW] Table not found in refreshed list!');
        }
      } catch (e) {
        print('❌ [DEBUG KOT FLOW] Error updating table status: $e');
        _snack('Error updating table status: $e', error: true);
      }

      // Save kayotee commissions fire-and-forget
      final assignments = List<Map<String, dynamic>>.from(_kayoteeAssignments.values);
      if (assignments.isNotEmpty) {
        PosService.instance.saveKyoteeCommissions(
          orderNumber: _orderNumber,
          tableName: _selectedTable!.name,
          setupDate: setupDate,
          username: uname,
          assignments: assignments,
        );
      }

      // Fire-and-forget ESC/POS print — printer failure never blocks POS flow
      final cartSnapshot = List<CartItem>.from(_cart);
      final orderSnap    = _orderNumber;
      final tableSnap    = _selectedTable!.name;
      PrinterService.instance.printKOT(
        orderNumber: orderSnap,
        tableName: tableSnap,
        items: cartSnapshot,
      ).then((printed) {
        if (!printed && mounted) {
          _snack('Printer not reachable — KOT saved only', error: true);
        }
      });

      _snack('KOT sent! Order #$_orderNumber saved', error: false);

      setState(() {
        _cart                = [];
        _orderNumber         = _orderNumber + 1;
        _kayoteeAssignments  = {};
      });
    } catch (e) {
      _snack('Error: ${e.toString()}', error: true);
    } finally {
      if (mounted) setState(() => _kotSending = false);
    }
  }

  // Same flow as _sendKOT, but prints via the Goodcom built-in printer (gcprinter)
  // instead of the WiFi/LAN ESC/POS printer.
  Future<void> _sendKOTGC() async {
    if (_selectedTable == null) {
      _snack('Please select a table first', error: true); return;
    }
    if (_cart.isEmpty) {
      _snack('Cart is empty', error: true); return;
    }

    setState(() => _kotSendingGC = true);
    try {
      final uname     = await _getUsername();
      final setupDate = await getNextSetupDate();
      final totals    = _totals;

      final ok = await PosService.instance.saveOrder(
        username: uname,
        orderNumber: _orderNumber,
        tableNumber: _selectedTable!.name,
        totalAmount: totals.grandTotal,
        items: _cart,
        setupDate: setupDate,
        tableCatId: _selectedTable!.catId,
      );

      if (!ok) {
        _snack('Failed to save order', error: true);
        return;
      }

      try {
        await Future.wait([
          PosService.instance.updateTableStatus(_selectedTable!.name, 1),
          _refreshTablesAfterKOT(),
        ]);
      } catch (e) {
        _snack('Error updating table status: $e', error: true);
      }

      final assignments = List<Map<String, dynamic>>.from(_kayoteeAssignments.values);
      if (assignments.isNotEmpty) {
        PosService.instance.saveKyoteeCommissions(
          orderNumber: _orderNumber,
          tableName: _selectedTable!.name,
          setupDate: setupDate,
          username: uname,
          assignments: assignments,
        );
      }

      // Fire-and-forget GC printer print — printer failure never blocks POS flow
      final cartSnapshot = List<CartItem>.from(_cart);
      final orderSnap    = _orderNumber;
      final tableSnap    = _selectedTable!.name;
      PrinterService.instance.printKOTGC(
        orderNumber: orderSnap,
        tableName: tableSnap,
        items: cartSnapshot,
      ).then((printed) {
        if (!printed && mounted) {
          _snack('GC printer not available — KOT saved only', error: true);
        }
      });

      _snack('KOT sent! Order #$_orderNumber saved', error: false);

      setState(() {
        _cart                = [];
        _orderNumber         = _orderNumber + 1;
        _kayoteeAssignments  = {};
      });
    } catch (e) {
      _snack('Error: ${e.toString()}', error: true);
    } finally {
      if (mounted) setState(() => _kotSendingGC = false);
    }
  }

  // ── Kayotee selector ─────────────────────────────────────────────────

  void _showKayoteeSelector(PosItem item) {
    final commissionPerUnit = item.kayoteeCommission;
    int? selectedId;
    List<Map<String, dynamic>> kyotees = [];
    bool loading = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          if (loading && kyotees.isEmpty) {
            PosService.instance.fetchKyotees().then((list) {
              if (ctx.mounted) setSheet(() { kyotees = list; loading = false; });
            });
          }

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.72,
            decoration: const BoxDecoration(
              color: kBgMid,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(children: [
              // Handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                    color: kBorder, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: kAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.percent_rounded, color: kAccent, size: 16),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Assign Kayotee Commission',
                            style: TextStyle(color: kTextMain, fontSize: 15,
                                fontWeight: FontWeight.w800)),
                        Text('${item.name}  —  ฿${commissionPerUnit.toStringAsFixed(2)} commission',
                            style: const TextStyle(color: kTextSub, fontSize: 12)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showAddKayoteeDialog(
                          onAdded: (k) => setSheet(() => kyotees.insert(0, k)),
                        ),
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                        label: const Text('Add New Kayotee'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kAccent,
                          side: BorderSide(color: kAccent.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.pushNamed(context, '/settings/kyotees');
                      },
                      icon: const Icon(Icons.manage_accounts_rounded, size: 15),
                      label: const Text('Manage'),
                      style: TextButton.styleFrom(
                        foregroundColor: kTextSub,
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ]),
                  const Divider(height: 16),
                ]),
              ),
              // Kyotee grid
              Expanded(
                child: loading
                    ? const Center(child: CircularProgressIndicator(color: kAccent))
                    : kyotees.isEmpty
                        ? Center(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.person_off_rounded, color: kBorder, size: 40),
                              const SizedBox(height: 8),
                              const Text('No active kayotees',
                                  style: TextStyle(color: kTextSub, fontSize: 14)),
                              const Text('Add one using the button above',
                                  style: TextStyle(color: kBorder, fontSize: 12)),
                            ]),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 0.88,
                            ),
                            itemCount: kyotees.length,
                            itemBuilder: (_, i) {
                              final k   = kyotees[i];
                              final sel = selectedId == k['id'];
                              return GestureDetector(
                                onTap: () => setSheet(() => selectedId = k['id'] as int),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? kGreen.withValues(alpha: 0.08)
                                        : kBgDeep,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: sel ? kGreen : kBorder,
                                      width: sel ? 1.8 : 1,
                                    ),
                                  ),
                                  child: Stack(children: [
                                    if (sel)
                                      Positioned(
                                        top: 6, right: 6,
                                        child: Icon(Icons.check_circle_rounded,
                                            color: kGreen, size: 16),
                                      ),
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        CircleAvatar(
                                          radius: 22,
                                          backgroundColor: sel
                                              ? kGreen.withValues(alpha: 0.15)
                                              : kBorder,
                                          child: Text(
                                            (k['name'] as String? ?? '?')
                                                .substring(0, 1)
                                                .toUpperCase(),
                                            style: TextStyle(
                                              color: sel ? kGreen : kTextSub,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 18,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4),
                                          child: Text(
                                            k['name']?.toString() ?? '',
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: sel ? kGreen : kTextMain,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text('฿${commissionPerUnit.toStringAsFixed(2)}',
                                            style: TextStyle(
                                              color: sel ? kGreen : kTextSub,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            )),
                                      ],
                                    ),
                                  ]),
                                ),
                              );
                            },
                          ),
              ),
              // Footer
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _addToCart(item);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kTextSub,
                        side: const BorderSide(color: kBorder),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Skip — No Commission',
                          style: TextStyle(fontSize: 13)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: selectedId == null
                          ? null
                          : () {
                              final kyotee = kyotees.firstWhere(
                                  (k) => k['id'] == selectedId);
                              final commAmt =
                                  double.parse(commissionPerUnit.toStringAsFixed(2));
                              setState(() {
                                _kayoteeAssignments[item.id] = {
                                  'kyoteeId': kyotee['id'],
                                  'kyoteeName': kyotee['name'],
                                  'commissionAmount': commAmt,
                                  'itemId': item.id,
                                  'itemName': item.name,
                                  'saleAmount': item.price,
                                };
                              });
                              Navigator.pop(ctx);
                              _addToCart(item);
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kGreen,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: kBorder,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Assign Commission',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _showAddKayoteeDialog({required void Function(Map<String, dynamic>) onAdded}) {
    final nameCtrl  = TextEditingController();
    final phoneCtrl = TextEditingController();
    bool saving = false;

    showDialog(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDlg) => AlertDialog(
          backgroundColor: kBgMid,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('Add Kayotee',
              style: TextStyle(color: kTextMain, fontSize: 16, fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: 'Name *',
                labelStyle: const TextStyle(color: kTextSub, fontSize: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: kAccent),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone (optional)',
                labelStyle: const TextStyle(color: kTextSub, fontSize: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: kAccent),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Cancel', style: TextStyle(color: kTextSub)),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) return;
                      setDlg(() => saving = true);
                      final k = await PosService.instance.addKyotee(
                          name, phone: phoneCtrl.text.trim());
                      if (dCtx.mounted) Navigator.pop(dCtx);
                      if (k != null) {
                        onAdded(k);
                        if (mounted) _snack('Kayotee "$name" added', error: false);
                      } else {
                        if (mounted) _snack('Failed to add kayotee', error: true);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: saving
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  // ── Save Bill ─────────────────────────────────────────────────────────

  Future<void> _saveBill() async {
    if (_selectedTable == null) {
      _snack('Please select a table first', error: true); return;
    }
    if (_cart.isEmpty) {
      _snack('Cart is empty', error: true); return;
    }
    _showBillConfirm();
  }

  Future<void> _confirmBill() async {
    Navigator.pop(context);
    setState(() => _kotSending = true);
    try {
      final setupDate = await getNextSetupDate();
      final totals    = _totals;

      await PosService.instance.saveBill(
        tableNumber: _selectedTable!.name,
        subtotal: totals.subtotal,
        subtotalAfterDiscount: totals.subtotal - totals.discount,
        tax: totals.totalTax,
        discountType: _discountType,
        discountValue: _discountValue,
        roundOff: 0,
        grandTotal: totals.grandTotal,
        paymentMode: _paymentMode,
        setupDate: setupDate,
      );

      await PosService.instance.updateTableStatus(_selectedTable!.name, 0);
      _snack('Bill saved! Table cleared.', error: false);
      setState(() {
        _cart          = [];
        _selectedTable = null;
        _discountValue = 0;
      });
      final tables = await PosService.instance.fetchTables();
      setState(() => _tables = tables);
    } catch (e) {
      _snack('Error: ${e.toString()}', error: true);
    } finally {
      if (mounted) setState(() => _kotSending = false);
    }
  }

  void _snack(String msg, {required bool error}) {
    if (!mounted) return;
    showTopToast(context, msg, error: error);
  }

  @override
  void dispose() {
    _catTabCtrl.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════ BUILD ════════

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark, // dark icons on light bg
    ));
    return Scaffold(
      backgroundColor: kBgDeep,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAccent))
          : RefreshIndicator(
              onRefresh: _refreshPOSPage,
              color: kAccent,
              backgroundColor: kDarkBg,
              child: Column(children: [
                _buildHeader(),
                if (_categories.isNotEmpty) _buildCategoryTabs(),
                if (_subCategories.isNotEmpty) _buildSubCategoryRow(),
                Expanded(child: _buildItemsGrid()),
                _buildCartSummaryBar(),
              ]),
            ),
    );
  }

  // ── Refresh Handler ────────────────────────────────────────────────────
  Future<void> _refreshPOSPage() async {
    await _init();
  }

  // ── Header ─────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      decoration: BoxDecoration(
        color: kDarkBg,
        border: Border(bottom: BorderSide(color: kDarkBorder)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            // Back button
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kDarkBorder),
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: Colors.white, size: 16),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Point of Sale',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                Text('Order #$_orderNumber',
                    style: const TextStyle(color: kAccent, fontSize: 12)),
              ]),
            ),
            // Table selector chip
            GestureDetector(
              onTap: _showTablePicker,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: _selectedTable != null
                      ? kAccent.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: _selectedTable != null ? kAccent : kDarkBorder),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.table_restaurant_rounded,
                      color: _selectedTable != null ? kAccent : Colors.white54,
                      size: 15),
                  const SizedBox(width: 5),
                  Text(
                    _selectedTable != null
                        ? 'T: ${_selectedTable!.name}'
                        : 'Table',
                    style: TextStyle(
                        color: _selectedTable != null ? kAccent : Colors.white54,
                        fontSize: 12,
                        fontWeight: FontWeight.w700),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            // Check Bill button
            GestureDetector(
              onTap: () => Navigator.pushNamed(context, '/sale/checkbill'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: kAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kAccent.withValues(alpha: 0.4)),
                ),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.receipt_outlined, color: kAccent, size: 15),
                  SizedBox(width: 4),
                  Text('Bill',
                      style: TextStyle(
                          color: kAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            // Cart badge
            GestureDetector(
              onTap: _cart.isNotEmpty ? _showCartSheet : null,
              child: Stack(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kDarkBorder),
                  ),
                  child: Icon(Icons.shopping_cart_outlined,
                      color: _cart.isNotEmpty ? kAccent : Colors.white38, size: 20),
                ),
                if (_cart.isNotEmpty)
                  Positioned(
                    top: 0, right: 0,
                    child: Container(
                      width: 16, height: 16,
                      decoration: const BoxDecoration(
                          color: kRed, shape: BoxShape.circle),
                      child: Center(
                        child: Text('${_cart.length}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Category Tabs ──────────────────────────────────────────────────────
  Widget _buildCategoryTabs() {
    return Container(
      color: kBgMid,
      height: 44,
      child: TabBar(
        controller: _catTabCtrl,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        indicatorColor: kAccent,
        indicatorWeight: 2.5,
        labelColor: kAccent,
        unselectedLabelColor: kTextSub,
        labelStyle: const TextStyle(
            fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle:
            const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        tabs: _categories.map((c) => Tab(text: c.name)).toList(),
      ),
    );
  }

  // ── Sub-category chips ─────────────────────────────────────────────────
  Widget _buildSubCategoryRow() {
    return Container(
      color: kBgDeep,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _subCategories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final sub = _subCategories[i];
          final sel = _selectedSubCatId == sub.id;
          return GestureDetector(
            onTap: () => setState(() =>
                _selectedSubCatId = sel ? null : sub.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: sel ? kAccent.withValues(alpha: 0.15) : kBgCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: sel ? kAccent : kBorder),
              ),
              child: Text(sub.name,
                  style: TextStyle(
                      color: sel ? kAccent : kTextSub,
                      fontSize: 12,
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
            ),
          );
        },
      ),
    );
  }

  // ── Items Grid ─────────────────────────────────────────────────────────
  Widget _buildItemsGrid() {
    if (_itemsLoading) {
      return const Center(
          child: CircularProgressIndicator(color: kAccent));
    }
    final filtered = _filteredItems;
    if (filtered.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inventory_2_outlined, color: kBorder, size: 48),
          const SizedBox(height: 8),
          const Text('No items', style: TextStyle(color: kTextSub, fontSize: 14)),
        ]),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemCount: filtered.length,
      itemBuilder: (_, i) => _buildItemCard(filtered[i]),
    );
  }

  Widget _buildItemCard(PosItem item) {
    final cartQty = _cart
        .where((c) => c.id == item.id)
        .fold(0, (sum, c) => sum + c.quantity);
    final isLoading = _loadingItems.contains(item.id);

    return GestureDetector(
      onTap: () => _onItemTap(item),
      child: Container(
        decoration: BoxDecoration(
          color: kBgCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: cartQty > 0 ? kAccent.withValues(alpha: 0.6) : kBorder,
            width: cartQty > 0 ? 1.5 : 1,
          ),
        ),
        child: Column(children: [
          Expanded(
            child: Stack(children: [
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(12)),
                child: Container(
                  color: kBgMid,
                  width: double.infinity,
                  height: double.infinity,
                  child: item.imageRef != null
                      ? Image.network(
                          '${kBaseUrl.replaceAll('/api', '')}/uploads/${item.imageRef}',
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _itemPlaceholder(item),
                        )
                      : _itemPlaceholder(item),
                ),
              ),
              // Loading spinner while fetching units
              if (isLoading)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(12)),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5),
                      ),
                    ),
                  ),
                ),
              // Qty badge — top-right corner
              if (cartQty > 0)
                Positioned(
                  top: 5,
                  right: 5,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 20, minHeight: 20),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: kAccent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      '$cartQty',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: kTextMain,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('$kCurr ${item.price.toStringAsFixed(0)}',
                    style: const TextStyle(
                        color: kAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _itemPlaceholder(PosItem item) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.fastfood_rounded, color: kBorder, size: 28),
        const SizedBox(height: 2),
        Text(item.name[0].toUpperCase(),
            style: TextStyle(
                color: kTextSub.withValues(alpha: 0.5),
                fontSize: 18, fontWeight: FontWeight.w900)),
      ]),
    );
  }

  // ── Cart Summary Bar ───────────────────────────────────────────────────
  Widget _buildCartSummaryBar() {
    final totals = _totals;
    final isEmpty = _cart.isEmpty;
    return Container(
      decoration: BoxDecoration(
        color: kDarkBg,
        border: Border(top: BorderSide(color: kDarkBorder)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            // Item count + total
            GestureDetector(
              onTap: isEmpty ? null : _showCartSheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kDarkBorder),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${_cart.fold(0, (s, c) => s + c.quantity)} items',
                        style: const TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                      Text(
                        '$kCurr ${totals.grandTotal.toStringAsFixed(2)}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800),
                      ),
                    ]),
              ),
            ),
            const SizedBox(width: 10),
            // Clear Cart
            Expanded(
              child: GestureDetector(
                onTap: isEmpty
                    ? null
                    : () {
                        setState(() => _cart.clear());
                        _snack('Cart cleared', error: false);
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isEmpty
                        ? Colors.white.withValues(alpha: 0.04)
                        : kRed.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: isEmpty ? kDarkBorder : kRed),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.delete_sweep_rounded,
                        color: isEmpty ? Colors.white24 : kRed, size: 16),
                    const SizedBox(width: 6),
                    Text('Clear Cart',
                        style: TextStyle(
                            color: isEmpty ? Colors.white24 : kRed,
                            fontSize: 13,
                            fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // KOT button
            Expanded(
              child: GestureDetector(
                onTap: (!isEmpty && !_kotSending) ? _sendKOT : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: (!isEmpty && !_kotSending)
                        ? const LinearGradient(
                            colors: [kAccent, kAccent2],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight)
                        : null,
                    color: (isEmpty || _kotSending) ? Colors.white.withValues(alpha: 0.04) : null,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: (!isEmpty && !_kotSending)
                            ? kAccent
                            : kDarkBorder),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (_kotSending)
                      const SizedBox(
                          width: 14, height: 14,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                    else
                      Icon(Icons.receipt_long_rounded,
                          color: isEmpty ? kBorder : Colors.white, size: 16),
                    const SizedBox(width: 6),
                    Text(_kotSending ? 'Sending...' : 'Send KOT',
                        style: TextStyle(
                            color: isEmpty ? kBorder : Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // GC KOT button (Goodcom built-in POS printer) - Icon only
            Expanded(
              child: GestureDetector(
                onTap: (!isEmpty && !_kotSendingGC) ? _sendKOTGC : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: (!isEmpty && !_kotSendingGC)
                        ? kBlue.withValues(alpha: 0.15)
                        : Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: (!isEmpty && !_kotSendingGC)
                            ? kBlue
                            : kDarkBorder),
                  ),
                  child: Center(
                    child: _kotSendingGC
                        ? const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(
                                color: kBlue, strokeWidth: 2))
                        : Icon(Icons.print_rounded,
                            color: isEmpty ? kBorder : kBlue, size: 20),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ═══════════════════════════════════ SHEETS & DIALOGS ════════════════

  // ── Table Picker Bottom Sheet ─────────────────────────────────────────
  void _showTablePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kBgCard,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, ctrl) => Column(children: [
          _sheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: [
              const Text('Select Table',
                  style: TextStyle(
                      color: kTextMain,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(
                onPressed: () {
                  setState(() => _selectedTable = null);
                  Navigator.pop(context);
                },
                child: const Text('Clear',
                    style: TextStyle(color: kRed, fontSize: 13)),
              ),
            ]),
          ),
          Expanded(
            child: GridView.builder(
              controller: ctrl,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.2,
              ),
              itemCount: _tables.length,
              itemBuilder: (_, i) {
                final t = _tables[i];
                final isSelected = _selectedTable?.id == t.id;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedTable = t);
                    Navigator.pop(context);
                    _snack('Table ${t.name} selected', error: false);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected
                          ? kAccent.withValues(alpha: 0.18)
                          : t.isFree
                              ? kBgMid
                              : kRed.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? kAccent
                            : t.isFree
                                ? kBorder
                                : kRed.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.table_restaurant_rounded,
                              color: isSelected
                                  ? kAccent
                                  : t.isFree ? kTextSub : kRed,
                              size: 22),
                          const SizedBox(height: 4),
                          Text(t.name,
                              style: TextStyle(
                                  color: isSelected ? kAccent : kTextMain,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700)),
                          Text(t.isFree ? 'Free' : 'Busy',
                              style: TextStyle(
                                  color: t.isFree
                                      ? kGreen
                                      : kRed,
                                  fontSize: 10)),
                        ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }

  // ── Cart Bottom Sheet ─────────────────────────────────────────────────
  void _showCartSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kBgCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          builder: (_, ctrl) => Column(children: [
            _sheetHandle(),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(children: [
                const Icon(Icons.shopping_cart_outlined,
                    color: kAccent, size: 20),
                const SizedBox(width: 8),
                const Text('Cart',
                    style: TextStyle(
                        color: kTextMain,
                        fontSize: 17,
                        fontWeight: FontWeight.w800)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _cart.clear());
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_sweep_rounded,
                      color: kRed, size: 16),
                  label: const Text('Clear',
                      style: TextStyle(color: kRed, fontSize: 13)),
                ),
              ]),
            ),
            // Cart Items
            Expanded(
              child: ListView.separated(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                separatorBuilder: (_, _) =>
                    Divider(color: kBorder, height: 1),
                itemCount: _cart.length,
                itemBuilder: (_, i) {
                  final c = _cart[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(c.displayName,
                                  style: const TextStyle(
                                      color: kTextMain,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 3),
                              Text(
                                '$kCurr ${c.price.toStringAsFixed(2)} × ${c.quantity}  =  $kCurr ${c.lineTotal.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    color: kAccent, fontSize: 12),
                              ),
                            ]),
                      ),
                      const SizedBox(width: 8),
                      _qtyCtrl(
                        qty: c.quantity,
                        onMinus: () {
                          setState(() => _updateQty(i, c.quantity - 1));
                          setLocal(() {});
                        },
                        onPlus: () {
                          setState(() => _updateQty(i, c.quantity + 1));
                          setLocal(() {});
                        },
                      ),
                    ]),
                  );
                },
              ),
            ),
            // Discount row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(children: [
                const Text('Discount:',
                    style: TextStyle(color: kTextSub, fontSize: 13)),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _discountType,
                  dropdownColor: kBgCard,
                  style: const TextStyle(
                      color: kAccent, fontSize: 12),
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'fixed', child: Text('Fixed')),
                    DropdownMenuItem(value: 'percentage', child: Text('%')),
                  ],
                  onChanged: (v) {
                    setState(() => _discountType = v!);
                    setLocal(() {});
                  },
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  height: 36,
                  child: TextField(
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                        color: kTextMain, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: '0',
                      hintStyle: const TextStyle(
                          color: kTextSub, fontSize: 13),
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 10),
                      filled: true,
                      fillColor: kBgMid,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide:
                              const BorderSide(color: kBorder)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide:
                              const BorderSide(color: kBorder)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide:
                              const BorderSide(color: kAccent)),
                    ),
                    onChanged: (v) {
                      setState(() =>
                          _discountValue = double.tryParse(v) ?? 0);
                      setLocal(() {});
                    },
                  ),
                ),
              ]),
            ),
            // Totals
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kBgMid,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kBorder),
              ),
              child: Column(children: [
                _totalRow('Subtotal',
                    '$kCurr ${_totals.subtotal.toStringAsFixed(2)}'),
                if (_totals.discount > 0)
                  _totalRow('Discount',
                      '- $kCurr ${_totals.discount.toStringAsFixed(2)}',
                      valueColor: kGreen),
                const Divider(color: kBorder, height: 16),
                _totalRow(
                  'TOTAL',
                  '$kCurr ${_totals.grandTotal.toStringAsFixed(2)}',
                  bold: true,
                  valueColor: kAccent,
                ),
              ]),
            ),
            // Payment mode
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(children: [
                const Text('Payment:',
                    style: TextStyle(color: kTextSub, fontSize: 13)),
                const SizedBox(width: 8),
                ...['Cash', 'Card', 'QR'].map((m) {
                  final sel = _paymentMode == m;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _paymentMode = m);
                      setLocal(() {});
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: sel
                            ? kAccent.withValues(alpha: 0.15)
                            : kBgMid,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: sel ? kAccent : kBorder),
                      ),
                      child: Text(m,
                          style: TextStyle(
                              color: sel ? kAccent : kTextSub,
                              fontSize: 12,
                              fontWeight: sel
                                  ? FontWeight.w700
                                  : FontWeight.w500)),
                    ),
                  );
                }),
              ]),
            ),
            // Action buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(children: [
                Expanded(
                  child: _actionBtn(
                    label: 'Send KOT',
                    icon: Icons.receipt_long_rounded,
                    color: kAccent,
                    loading: _kotSending,
                    onTap: () { Navigator.pop(context); _sendKOT(); },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _actionBtn(
                    label: 'Save Bill',
                    icon: Icons.check_circle_outline_rounded,
                    color: kGreen,
                    onTap: () { Navigator.pop(context); _saveBill(); },
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Unit Picker ───────────────────────────────────────────────────────
  void _showUnitPicker(PosItem item, List<PosUnit> units) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kBgCard,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Column(mainAxisSize: MainAxisSize.min, children: [
        _sheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Text('Select Size — ${item.name}',
              style: const TextStyle(
                  color: kTextMain,
                  fontSize: 15,
                  fontWeight: FontWeight.w700)),
        ),
        ...units.map((u) => ListTile(
              tileColor: kBgCard,
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: kAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: kAccent.withValues(alpha: 0.3)),
                ),
                child: const Icon(Icons.local_drink_outlined,
                    color: kAccent, size: 18),
              ),
              title: Text(
                u.mlCapacity != null
                    ? '${u.name} (${u.mlCapacity}ml)'
                    : u.name,
                style: const TextStyle(
                    color: kTextMain,
                    fontSize: 14,
                    fontWeight: FontWeight.w600),
              ),
              trailing: Text('$kCurr ${u.sellingPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                      color: kAccent,
                      fontSize: 14,
                      fontWeight: FontWeight.w800)),
              onTap: () {
                Navigator.pop(context);
                _addToCart(item, unit: u);
                _snack('${item.name} (${u.name}) added', error: false);
              },
            )),
        const SizedBox(height: 16),
      ]),
    );
  }

  // ── Bill Confirm ──────────────────────────────────────────────────────
  void _showBillConfirm() {
    final t = _totals;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kBgCard,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: kBorder)),
        title: Row(children: const [
          Icon(Icons.receipt_outlined, color: kGreen, size: 20),
          SizedBox(width: 8),
          Text('Confirm Bill',
              style: TextStyle(
                  color: kTextMain, fontWeight: FontWeight.w800)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _totalRow('Table',
              _selectedTable?.name ?? '-', valueColor: kTextMain),
          _totalRow('Items',
              '${_cart.fold(0, (s, c) => s + c.quantity)}',
              valueColor: kTextMain),
          _totalRow('Payment', _paymentMode,
              valueColor: kTextMain),
          const Divider(color: kBorder, height: 20),
          _totalRow('TOTAL',
              '$kCurr ${t.grandTotal.toStringAsFixed(2)}',
              bold: true, valueColor: kGreen),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel',
                  style: TextStyle(color: kTextSub))),
          ElevatedButton(
            onPressed: _confirmBill,
            style: ElevatedButton.styleFrom(
                backgroundColor: kGreen,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: const Text('Confirm & Save',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────
  Widget _sheetHandle() => Container(
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        width: 36, height: 4,
        decoration: BoxDecoration(
            color: kBorder,
            borderRadius: BorderRadius.circular(2)),
      );

  Widget _qtyCtrl(
      {required int qty,
      required VoidCallback onMinus,
      required VoidCallback onPlus}) {
    return Row(children: [
      _circleBtn(icon: Icons.remove, onTap: onMinus),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Text('$qty',
            style: const TextStyle(
                color: kTextMain,
                fontSize: 14,
                fontWeight: FontWeight.w700)),
      ),
      _circleBtn(icon: Icons.add, onTap: onPlus, accent: true),
    ]);
  }

  Widget _circleBtn(
      {required IconData icon,
      required VoidCallback onTap,
      bool accent = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: accent
              ? kAccent.withValues(alpha: 0.15)
              : kBgMid,
          shape: BoxShape.circle,
          border: Border.all(
              color: accent
                  ? kAccent.withValues(alpha: 0.4)
                  : kBorder),
        ),
        child: Icon(icon,
            color: accent ? kAccent : kTextSub, size: 14),
      ),
    );
  }

  Widget _totalRow(String label, String value,
      {bool bold = false, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    color: kTextSub,
                    fontSize: bold ? 14 : 13,
                    fontWeight:
                        bold ? FontWeight.w700 : FontWeight.normal)),
            Text(value,
                style: TextStyle(
                    color: valueColor ?? kTextMain,
                    fontSize: bold ? 15 : 13,
                    fontWeight:
                        bold ? FontWeight.w800 : FontWeight.w600)),
          ]),
    );
  }

  Widget _actionBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool loading = false,
  }) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (loading)
            SizedBox(
                width: 14, height: 14,
                child: CircularProgressIndicator(
                    color: color, strokeWidth: 2))
          else
            Icon(icon, color: color, size: 16),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

