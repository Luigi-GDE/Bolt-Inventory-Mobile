class Supplier {
  final String id;
  final String name;
  final String? contactInfo;
  final DateTime createdAt;

  Supplier({
    required this.id,
    required this.name,
    this.contactInfo,
    required this.createdAt,
  });

  factory Supplier.fromJson(Map<String, dynamic> json) {
    return Supplier(
      id: json['id'] as String,
      name: json['name'] as String,
      contactInfo: json['contact_info'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
