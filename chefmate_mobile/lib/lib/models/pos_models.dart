class PosCategory {
  final int id;
  final String name;
  PosCategory({required this.id, required this.name});
  factory PosCategory.fromJson(Map<String, dynamic> j) =>
      PosCategory(id: j['id'] as int, name: j['name'] as String? ?? '');
}

class PosSubCategory {
  final int id;
  final String name;
  final int catId;
  PosSubCategory({required this.id, required this.name, required this.catId});
  factory PosSubCategory.fromJson(Map<String, dynamic> j) => PosSubCategory(
        id: j['id'] as int,
        name: (j['name'] ?? j['subcat'] ?? j['subcategory'] ?? j['sname'] ?? 'Sub ${j['id']}').toString(),
        catId: int.tryParse(j['cat_id']?.toString() ?? j['catid']?.toString() ?? '0') ?? 0,
      );
}

class PosItem {
  final int id;
  final String name;
  final double price;
  final double tax;
  final int? catId;
  final int? subCatId;
  final bool isStockable;
  final String? imageRef;
  final String? itemType;
  final String? itemGroup;
  final double kayoteeCommission;

  PosItem({
    required this.id,
    required this.name,
    required this.price,
    required this.tax,
    this.catId,
    this.subCatId,
    this.isStockable = false,
    this.imageRef,
    this.itemType,
    this.itemGroup,
    this.kayoteeCommission = 0,
  });

  factory PosItem.fromJson(Map<String, dynamic> j) {
    final rawId = j['product_id'] ?? j['id'];
    return PosItem(
      id: int.tryParse(rawId?.toString() ?? '0') ?? 0,
      name: j['iname'] as String? ?? '',
      price: double.tryParse(j['offerprice']?.toString() ?? '0') ?? 0,
      tax: double.tryParse(j['tax']?.toString() ?? '0') ?? 0,
      catId: int.tryParse(j['catid']?.toString() ?? ''),
      subCatId: int.tryParse(j['subcatid']?.toString() ?? ''),
      isStockable: j['isstockable'] == 1 || j['isstockable'] == '1',
      imageRef: j['filename'] ?? j['file_name'] ?? j['image_url'] ?? j['image'] ?? j['path'],
      itemType: j['item_type']?.toString() ?? j['itemtype']?.toString(),
      itemGroup: j['item_group']?.toString() ?? j['item_type']?.toString(),
      kayoteeCommission: double.tryParse(j['kayotee_commission']?.toString() ?? '0') ?? 0,
    );
  }
}

class PosUnit {
  final int id;
  final String name;
  final double sellingPrice;
  final int? mlCapacity;
  final double conversionFactor;

  PosUnit({
    required this.id,
    required this.name,
    required this.sellingPrice,
    this.mlCapacity,
    this.conversionFactor = 1,
  });

  factory PosUnit.fromJson(Map<String, dynamic> j) => PosUnit(
        id: int.tryParse(j['unit_id']?.toString() ?? j['id']?.toString() ?? '0') ?? 0,
        name: j['unit_name']?.toString() ?? j['name']?.toString() ?? 'Unit',
        sellingPrice: double.tryParse(j['selling_price']?.toString() ?? '0') ?? 0,
        mlCapacity: int.tryParse(j['ml_capacity']?.toString() ?? ''),
        conversionFactor: double.tryParse(j['conversion_factor']?.toString() ?? '1') ?? 1,
      );
}

class PosTable {
  final int id;
  final String name;
  final int status; // 0=free, 1=running
  final int? catId;

  PosTable({required this.id, required this.name, required this.status, this.catId});

  factory PosTable.fromJson(Map<String, dynamic> j) => PosTable(
        id: j['id'] as int,
        name: j['name']?.toString() ?? j['table_name']?.toString() ?? 'T${j['id']}',
        status: int.tryParse(j['status']?.toString() ?? '0') ?? 0,
        catId: int.tryParse(j['cat_id']?.toString() ?? ''),
      );

  bool get isFree => status == 0;
}

class CartItem {
  final int id;
  final String name;
  int quantity;
  final double price;
  final double taxRate;
  final int? unitId;
  final String unitName;
  final int? mlCapacity;
  final String? variantName;
  final String? itemType;
  final String? itemGroup;
  final int? categoryId;
  final String? categoryName;
  final int? subcategoryId;

  CartItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.price,
    required this.taxRate,
    this.unitId,
    required this.unitName,
    this.mlCapacity,
    this.variantName,
    this.itemType,
    this.itemGroup,
    this.categoryId,
    this.categoryName,
    this.subcategoryId,
  });

  double get taxAmount => price * (taxRate / (100 + taxRate));
  double get lineTotal => price * quantity;

  String get displayName {
    if (variantName != null && mlCapacity != null) return '$name (${mlCapacity}ML - $variantName)';
    if (variantName != null) return '$name ($variantName)';
    if (mlCapacity != null) return '$name (${mlCapacity}ML)';
    return name;
  }

  CartItem copyWith({
    int? quantity,
    int? categoryId,
    String? categoryName,
    int? subcategoryId,
  }) {
    return CartItem(
      id: id,
      name: name,
      quantity: quantity ?? this.quantity,
      price: price,
      taxRate: taxRate,
      unitId: unitId,
      unitName: unitName,
      mlCapacity: mlCapacity,
      variantName: variantName,
      itemType: itemType,
      itemGroup: itemGroup,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      subcategoryId: subcategoryId ?? this.subcategoryId,
    );
  }

}

class PosTotals {
  final double subtotal;
  final double totalTax;
  final double discount;
  final double roundOff;
  final double grandTotal;

  const PosTotals({
    required this.subtotal,
    required this.totalTax,
    required this.discount,
    required this.roundOff,
    required this.grandTotal,
  });
}
