class InventoryItemDetail {
  final String id;
  final String inventoryId;
  final String? serialNumber;
  final String? qrCode;
  final ItemStatus status;
  final DateTime createdAt;

  final String? itemName;
  final String? inventoryNumber;

  InventoryItemDetail({
    required this.id,
    required this.inventoryId,
    this.serialNumber,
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
      'qr_code': qrCode,
      'status': status.value,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'inventory_id': inventoryId,
      'serial_number': serialNumber,
      'qr_code': qrCode,
      'status': status.value,
    };
  }

  InventoryItemDetail copyWith({
    String? id,
    String? inventoryId,
    String? serialNumber,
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
      qrCode: qrCode ?? this.qrCode,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      itemName: itemName ?? this.itemName,
      inventoryNumber: inventoryNumber ?? this.inventoryNumber,
    );
  }

  bool get isScannable => qrCode != null;

  String? get primaryIdentifier => qrCode ?? serialNumber;

  String get displayName => itemName ?? 'Item $inventoryNumber';
}

enum ItemStatus {
  inStock,
  reserved,
  shipped,
  damaged,
  lost;

  String get value {
    switch (this) {
      case ItemStatus.inStock:
        return 'in_stock';
      case ItemStatus.reserved:
        return 'reserved';
      case ItemStatus.shipped:
        return 'shipped';
      case ItemStatus.damaged:
        return 'damaged';
      case ItemStatus.lost:
        return 'lost';
    }
  }

  static ItemStatus fromString(String value) {
    switch (value) {
      case 'in_stock':
        return ItemStatus.inStock;
      case 'reserved':
        return ItemStatus.reserved;
      case 'shipped':
        return ItemStatus.shipped;
      case 'damaged':
        return ItemStatus.damaged;
      case 'lost':
        return ItemStatus.lost;
      default:
        return ItemStatus.inStock;
    }
  }

  String get displayName {
    switch (this) {
      case ItemStatus.inStock:
        return 'In Stock';
      case ItemStatus.reserved:
        return 'Reserved';
      case ItemStatus.shipped:
        return 'Shipped';
      case ItemStatus.damaged:
        return 'Damaged';
      case ItemStatus.lost:
        return 'Lost';
    }
  }

  bool get isAvailable {
    return this == ItemStatus.inStock;
  }
}