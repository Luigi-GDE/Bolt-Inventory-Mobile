import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/inventory_item.dart';
import '../config/supabase_config.dart';

class InventoryService {
  final SupabaseClient _client = SupabaseConfig.client;

  Future<List<InventoryItem>> getInventoryItems() async {
    try {
      final response = await _client
          .from('inventory')
          .select('*,suppliers(name),locations(name)')
          .order('created_at', ascending: false);
      return (response as List).map((item) {
        final supplierName = item['suppliers']?['name'] as String?;
        final locationName = item['locations']?['name'] as String?;
        return InventoryItem.fromJson({
          ...item,
          'supplier_name': supplierName,
          'location_name': locationName,
        });
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch inventory items: $e');
    }
  }
}
