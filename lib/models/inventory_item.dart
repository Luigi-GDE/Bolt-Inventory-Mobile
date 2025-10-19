class InventoryItem {
  final String id;
  final String itemName;
  final String inventoryNumber;
  final int quantity;
  final int lowStockThreshold;
  final String? locationId;
  final String trackingType;
  final DateTime createdAt;
  final String? locationName;

  InventoryItem({
    required this.id,
    required this.itemName,
    required this.inventoryNumber,
    required this.quantity,
    required this.lowStockThreshold,
    this.locationId,
    this.trackingType = 'location',
    required this.createdAt,
    this.locationName,
  });

  factory InventoryItem.fromJson(Map<String, dynamic> json) {
    return InventoryItem(
      id: json['id'] as String,
      itemName: json['item_name'] as String,
      inventoryNumber: json['inventory_number'] as String,
      quantity: json['quantity'] as int,
      lowStockThreshold: json['low_stock_threshold'] as int,
      locationId: json['location_id'] as String?,
      trackingType: json['tracking_type'] as String? ?? 'location',
      createdAt: DateTime.parse(json['created_at'] as String),
      locationName: json['location_name'] as String?,
    );
  }

  bool get isLowStock => quantity <= lowStockThreshold;
}
