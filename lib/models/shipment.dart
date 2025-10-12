import 'shipment_item.dart';

class Shipment {
  final String id;
  final String? inventoryId; // Kept for backward compatibility with detail page
  final String? supplierId;
  final String? customerId;
  final int quantity;
  final String type; // 'incoming' or 'outgoing'
  final String status; // 'pending', 'preparing', 'in_transit', 'arrived', 'processing', 'delivered', 'complete', 'cancelled'
  final DateTime shipmentDate;
  final DateTime createdAt;

  // Additional fields for display
  final String? itemName;
  final String? supplierName;
  final String? customerName;
  final DateTime? expectedDeliveryDate;
  
  // Individual item tracking
  final List<ShipmentItem> items;
  final int processedQuantity;

  Shipment({
    required this.id,
    this.inventoryId, // Will be null in new schema but kept for compatibility
    this.supplierId,
    this.customerId,
    required this.quantity,
    required this.type,
    required this.status,
    required this.shipmentDate,
    required this.createdAt,
    this.itemName,
    this.supplierName,
    this.customerName,
    this.expectedDeliveryDate,
    this.items = const [],
    this.processedQuantity = 0,
  });

  // Convert from Supabase JSON to Shipment object
  factory Shipment.fromJson(Map<String, dynamic> json) {
    return Shipment(
      id: json['id'] as String,
      inventoryId: json['inventory_id'] as String?, // Will be null in new schema
      supplierId: json['supplier_id'] as String?,
      customerId: json['customer_id'] as String?,
      quantity: json['quantity'] as int,
      type: json['type'] as String,
      status: json['status'] as String,
      shipmentDate: DateTime.parse(json['shipment_date'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      itemName: json['item_name'] as String?,
      supplierName: json['supplier_name'] as String?,
      customerName: json['customer_name'] as String?,
      expectedDeliveryDate: json['expected_delivery_date'] != null 
          ? DateTime.parse(json['expected_delivery_date'] as String)
          : null,
      items: (json['shipment_items'] as List<dynamic>?)
          ?.map((item) => ShipmentItem.fromJson(item as Map<String, dynamic>))
          .toList() ?? const [],
      processedQuantity: json['processed_quantity'] as int? ?? 0,
    );
  }

  // Convert Shipment object to JSON for Supabase
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'supplier_id': supplierId,
      'customer_id': customerId,
      'quantity': quantity,
      'type': type,
      'status': status,
      'shipment_date': shipmentDate.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      // Note: inventory_id is not included as it doesn't exist in new schema
    };
  }

  // Create a copy with updated fields
  Shipment copyWith({
    String? id,
    String? inventoryId,
    String? supplierId,
    String? customerId,
    int? quantity,
    String? type,
    String? status,
    DateTime? shipmentDate,
    DateTime? createdAt,
    String? itemName,
    String? supplierName,
    String? customerName,
    DateTime? expectedDeliveryDate,
    List<ShipmentItem>? items,
    int? processedQuantity,
  }) {
    return Shipment(
      id: id ?? this.id,
      inventoryId: inventoryId ?? this.inventoryId,
      supplierId: supplierId ?? this.supplierId,
      customerId: customerId ?? this.customerId,
      quantity: quantity ?? this.quantity,
      type: type ?? this.type,
      status: status ?? this.status,
      shipmentDate: shipmentDate ?? this.shipmentDate,
      createdAt: createdAt ?? this.createdAt,
      itemName: itemName ?? this.itemName,
      supplierName: supplierName ?? this.supplierName,
      customerName: customerName ?? this.customerName,
      expectedDeliveryDate: expectedDeliveryDate ?? this.expectedDeliveryDate,
      items: items ?? this.items,
      processedQuantity: processedQuantity ?? this.processedQuantity,
    );
  }

  @override
  String toString() {
    return 'Shipment{id: $id, type: $type, status: $status, quantity: $quantity, itemName: $itemName}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Shipment &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}