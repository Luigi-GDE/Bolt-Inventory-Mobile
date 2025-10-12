class ShipmentItem {
  final String id;
  final String shipmentId;
  final String? inventoryItemId; // Links to inventory_items table
  final String? qrCode;
  final String? barcode;
  final String? serialNumber;
  final String status; // 'pending', 'scanned', 'processed', 'manual', 'selected'
  final DateTime? scannedAt;
  final bool manuallyAdded;

  ShipmentItem({
    required this.id,
    required this.shipmentId,
    this.inventoryItemId,
    this.qrCode,
    this.barcode,
    this.serialNumber,
    required this.status,
    this.scannedAt,
    this.manuallyAdded = false,
  });

  factory ShipmentItem.fromJson(Map<String, dynamic> json) {
    return ShipmentItem(
      id: json['id'] as String,
      shipmentId: json['shipment_id'] as String,
      inventoryItemId: json['inventory_item_id'] as String?,
      qrCode: json['qr_code'] as String?,
      barcode: json['barcode'] as String?,
      serialNumber: json['serial_number'] as String?,
      status: json['status'] as String,
      scannedAt: json['scanned_at'] != null 
          ? DateTime.parse(json['scanned_at'] as String) 
          : null,
      manuallyAdded: json['manually_added'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shipment_id': shipmentId,
      'inventory_item_id': inventoryItemId,
      'qr_code': qrCode,
      'barcode': barcode,
      'serial_number': serialNumber,
      'status': status,
      'scanned_at': scannedAt?.toIso8601String(),
      'manually_added': manuallyAdded,
    };
  }

  ShipmentItem copyWith({
    String? id,
    String? shipmentId,
    String? inventoryItemId,
    String? qrCode,
    String? barcode,
    String? serialNumber,
    String? status,
    DateTime? scannedAt,
    bool? manuallyAdded,
  }) {
    return ShipmentItem(
      id: id ?? this.id,
      shipmentId: shipmentId ?? this.shipmentId,
      inventoryItemId: inventoryItemId ?? this.inventoryItemId,
      qrCode: qrCode ?? this.qrCode,
      barcode: barcode ?? this.barcode,
      serialNumber: serialNumber ?? this.serialNumber,
      status: status ?? this.status,
      scannedAt: scannedAt ?? this.scannedAt,
      manuallyAdded: manuallyAdded ?? this.manuallyAdded,
    );
  }
}