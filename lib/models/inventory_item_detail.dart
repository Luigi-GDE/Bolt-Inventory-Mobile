class InventoryItemDetail {
  final String id;
  final String inventoryId;
  final String? serialNumber;
  final String? barcode;
  final String? qrCode;
  final ItemStatus status;
  final DateTime createdAt;

  final String? itemName;
  final String? inventoryNumber;

  InventoryItemDetail({
    required this.id,
    required this.inventoryId,
    this.serialNumber,
    this.barcode,
    this.qrCode,
    required this.status,
    required this.createdAt,
    this.itemName,
    this.inventoryNumber,
  });

  factory InventoryItemDetail.fromJson(Map<String, dynamic> json) {
    return InventoryItemDetail(
      id: json['id'] as String,
      inventoryId: json['inventory_id'] as String,
      serialNumber: json['serial_number'] as String?,
      barcode: json['barcode'] as String?,
      qrCode: json['qr_code'] as String?,
      status: ItemStatus.fromString(json['status'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      itemName: json['inventory']?['item_name'] as String?,
      inventoryNumber: json['inventory']?['inventory_number'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'inventory_id': inventoryId,
      'serial_number': serialNumber,
      'barcode': barcode,
      'qr_code': qrCode,
      'status': status.value,
      'created_at': createdAt.toIso8601String(),
    };
  }

  InventoryItemDetail copyWith({
    String? id,
    String? inventoryId,
    String? serialNumber,
    String? barcode,
    String? qrCode,
    ItemStatus? status,
    DateTime? createdAt,
    String? itemName,
    String? inventoryNumber,
  }) {
    return InventoryItemDetail(
      id: id ?? this.id,
      inventoryId: inventoryId ?? this.inventoryId,
      serialNumber: serialNumber ?? this.serialNumber,
      barcode: barcode ?? this.barcode,
      qrCode: qrCode ?? this.qrCode,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      itemName: itemName ?? this.itemName,
      inventoryNumber: inventoryNumber ?? this.inventoryNumber,
    );
  }

  bool get isScannable => qrCode != null || barcode != null;

  String? get primaryIdentifier => qrCode ?? barcode ?? serialNumber;

  String get displayName => itemName ?? 'Item $inventoryNumber';
}

enum ItemStatus {
  inStock,
  outOfStock, 
  reserved,
  damaged,
  maintenance;

  String get value {
    switch (this) {
      case ItemStatus.inStock:
        return 'in_stock';
      case ItemStatus.outOfStock:
        return 'out_of_stock';
      case ItemStatus.reserved:
        return 'reserved';
      case ItemStatus.damaged:
        return 'damaged';
      case ItemStatus.maintenance:
        return 'maintenance';
    }
  }

  static ItemStatus fromString(String value) {
    switch (value) {
      case 'in_stock':
        return ItemStatus.inStock;
      case 'out_of_stock':
        return ItemStatus.outOfStock;
      case 'reserved':
        return ItemStatus.reserved;
      case 'damaged':
        return ItemStatus.damaged;
      case 'maintenance':
        return ItemStatus.maintenance;
      default:
        return ItemStatus.inStock;
    }
  }

  String get displayName {
    switch (this) {
      case ItemStatus.inStock:
        return 'In Stock';
      case ItemStatus.outOfStock:
        return 'Out of Stock';
      case ItemStatus.reserved:
        return 'Reserved';
      case ItemStatus.damaged:
        return 'Damaged';
      case ItemStatus.maintenance:
        return 'Maintenance';
    }
  }

  bool get isAvailable {
    return this == ItemStatus.inStock;
  }
}