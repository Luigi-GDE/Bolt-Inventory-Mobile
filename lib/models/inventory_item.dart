class InventoryItem {
  final String id;
  final String itemName;
  final String inventoryNumber;
  final int quantity;
  final int lowStockThreshold;
  final String? locationId;
  final String? supplierId;
  final String trackingType;
  final DateTime createdAt;
  final String? locationName;
  final String? supplierName;

  InventoryItem({
    required this.id,
    required this.itemName,
    required this.inventoryNumber,
    required this.quantity,
    required this.lowStockThreshold,
    this.locationId,
    this.supplierId,
    this.trackingType = 'location',
    required this.createdAt,
    this.locationName,
    this.supplierName,
  });

  factory InventoryItem.fromJson(Map<String, dynamic> json) {
    return InventoryItem(
      id: json['id'] as String,
      itemName: json['item_name'] as String,
      inventoryNumber: json['inventory_number'] as String,
      quantity: json['quantity'] as int,
      lowStockThreshold: json['low_stock_threshold'] as int,
      locationId: json['location_id'] as String?,
      supplierId: json['supplier_id'] as String?,
      trackingType: json['tracking_type'] as String? ?? 'location',
      createdAt: DateTime.parse(json['created_at'] as String),
      locationName: json['location_name'] as String?,
      supplierName: json['supplier_name'] as String?,
    );
  }

  bool get isLowStock => quantity <= lowStockThreshold;
}
