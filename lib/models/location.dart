class Location {
  final String id;
  final String name;
  final String qrCode;
  final DateTime createdAt;

  Location({
    required this.id,
    required this.name,
    required this.qrCode,
    required this.createdAt,
  });

  factory Location.fromJson(Map<String, dynamic> json) {
    return Location(
      id: json['id'] as String,
      name: json['name'] as String,
      qrCode: json['qr_code'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
