class Notification {
  final String id;
  final String? inventoryId;
  final String message;
  final bool isRead;
  final DateTime createdAt;
  final String? itemName; // From joined inventory table
  final String? inventoryNumber; // From joined inventory table

  Notification({
    required this.id,
    this.inventoryId,
    required this.message,
    required this.isRead,
    required this.createdAt,
    this.itemName,
    this.inventoryNumber,
  });

  factory Notification.fromJson(Map<String, dynamic> json) {
    return Notification(
      id: json['id'] as String,
      inventoryId: json['inventory_id'] as String?,
      message: json['message'] as String,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      itemName: json['inventory']?['item_name'] as String?,
      inventoryNumber: json['inventory']?['inventory_number'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'inventory_id': inventoryId,
      'message': message,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Notification copyWith({
    String? id,
    String? inventoryId,
    String? message,
    bool? isRead,
    DateTime? createdAt,
    String? itemName,
    String? inventoryNumber,
  }) {
    return Notification(
      id: id ?? this.id,
      inventoryId: inventoryId ?? this.inventoryId,
      message: message ?? this.message,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      itemName: itemName ?? this.itemName,
      inventoryNumber: inventoryNumber ?? this.inventoryNumber,
    );
  }

  String get displayTitle {
    if (itemName != null) {
      return itemName!;
    } else if (inventoryNumber != null) {
      return 'Item $inventoryNumber';
    }
    return 'System Notification';
  }
}