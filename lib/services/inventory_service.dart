import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/inventory_item.dart';
import '../models/supplier.dart';
import '../models/location.dart';
import '../models/inventory_item_detail.dart';
import '../config/supabase_config.dart';

class InventoryService {
  final SupabaseClient _client = SupabaseConfig.client;

  // Get all inventory items with suppliers and locations (for overview)
  Future<List<InventoryItem>> getAllInventoryItems() async {
    try {
      final response = await _client
          .from('inventory')
          .select('''
            *,
            suppliers(name),
            locations(name),
            inventory_items(id, status)
          ''')
          .order('created_at', ascending: false);
      
      return (response as List).map((item) {
        final supplierName = item['suppliers']?['name'] as String?;
        final locationName = item['locations']?['name'] as String?;
        final trackingType = item['tracking_type'] as String? ?? 'location';
        
        int displayQuantity;
        if (trackingType == 'per_item') {
          // For per-item tracking, calculate actual quantity from inventory_items
          final inventoryItems = item['inventory_items'] as List<dynamic>? ?? [];
          displayQuantity = inventoryItems.where((invItem) => 
            invItem['status'] == 'in_stock'
          ).length;
        } else {
          // For location tracking, use the manual quantity from inventory table
          displayQuantity = item['quantity'] as int;
        }
        
        return InventoryItem.fromJson({
          ...item,
          'quantity': displayQuantity,
          'supplier_name': supplierName,
          'location_name': locationName,
        });
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch inventory items: $e');
    }
  }

  // Get inventory items with pagination and search
  Future<List<InventoryItem>> getInventoryItemsPaginated({
    required int page,
    required int limit,
    String? searchTerm,
  }) async {
    try {
      var query = _client
          .from('inventory')
          .select('''
            *,
            suppliers(name),
            locations(name),
            inventory_items(id, status)
          ''');

      if (searchTerm != null && searchTerm.isNotEmpty) {
        query = query.or('item_name.ilike.%$searchTerm%,inventory_number.ilike.%$searchTerm%');
      }

      final response = await query
          .order('created_at', ascending: false)
          .range(page * limit, (page + 1) * limit - 1);
      
      return (response as List).map((item) {
        final supplierName = item['suppliers']?['name'] as String?;
        final locationName = item['locations']?['name'] as String?;
        final trackingType = item['tracking_type'] as String? ?? 'location';
        
        int displayQuantity;
        if (trackingType == 'per_item') {
          // For per-item tracking, calculate actual quantity from inventory_items
          final inventoryItems = item['inventory_items'] as List<dynamic>? ?? [];
          displayQuantity = inventoryItems.where((invItem) => 
            invItem['status'] == 'in_stock'
          ).length;
        } else {
          // For location tracking, use the manual quantity from inventory table
          displayQuantity = item['quantity'] as int;
        }
        
        return InventoryItem.fromJson({
          ...item,
          'quantity': displayQuantity,
          'supplier_name': supplierName,
          'location_name': locationName,
        });
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch inventory items: $e');
    }
  }

  // Get count of inventory items (for pagination)
  Future<int> getInventoryItemsCount({String? searchTerm}) async {
    try {
      var query = _client
          .from('inventory')
          .select('*');

      if (searchTerm != null && searchTerm.isNotEmpty) {
        query = query.or('item_name.ilike.%$searchTerm%,inventory_number.ilike.%$searchTerm%');
      }

      final response = await query;
      return (response as List).length;
    } catch (e) {
      throw Exception('Failed to get inventory count: $e');
    }
  }

  // Get low stock items
  Future<List<InventoryItem>> getLowStockItems() async {
    try {
      final allItems = await getAllInventoryItems();
      
      return allItems.where((item) => 
          item.quantity <= item.lowStockThreshold
      ).toList()..sort((a, b) => a.quantity.compareTo(b.quantity));
      
    } catch (e) {
      throw Exception('Failed to fetch low stock items: $e');
    }
  }

  // Get filtered inventory items
  Future<List<InventoryItem>> getFilteredInventoryItems({
    String? searchTerm,
    bool? lowStockOnly,
    String? supplierId,
    String? locationId,
    int? page,
    int? limit,
  }) async {
    try {
      var query = _client
          .from('inventory')
          .select('''
            *,
            suppliers(name),
            locations(name),
            inventory_items(id, status)
          ''');

      // Apply search filter
      if (searchTerm != null && searchTerm.isNotEmpty) {
        query = query.or('item_name.ilike.%$searchTerm%,inventory_number.ilike.%$searchTerm%');
      }

      // Apply supplier filter
      if (supplierId != null) {
        query = query.eq('supplier_id', supplierId);
      }

      // Apply location filter
      if (locationId != null) {
        query = query.eq('location_id', locationId);
      }

      // Apply pagination if provided
      if (page != null && limit != null) {
        final result = await query
            .order('created_at', ascending: false)
            .range(page * limit, (page + 1) * limit - 1);
        
        List<InventoryItem> items = (result as List).map((item) {
          final supplierName = item['suppliers']?['name'] as String?;
          final locationName = item['locations']?['name'] as String?;
          final trackingType = item['tracking_type'] as String? ?? 'location';
          
          int displayQuantity;
          if (trackingType == 'per_item') {
            // For per-item tracking, calculate actual quantity from inventory_items
            final inventoryItems = item['inventory_items'] as List<dynamic>? ?? [];
            displayQuantity = inventoryItems.where((invItem) => 
              invItem['status'] == 'in_stock'
            ).length;
          } else {
            // For location tracking, use the manual quantity from inventory table
            displayQuantity = item['quantity'] as int;
          }
          
          return InventoryItem.fromJson({
            ...item,
            'quantity': displayQuantity,
            'supplier_name': supplierName,
            'location_name': locationName,
          });
        }).toList();

        // Apply low stock filter in memory (since we need the threshold comparison)
        if (lowStockOnly == true) {
          items = items.where((item) => item.isLowStock).toList();
        }

        return items;
      }

      final response = await query.order('created_at', ascending: false);
      
      List<InventoryItem> items = (response as List).map((item) {
        final supplierName = item['suppliers']?['name'] as String?;
        final locationName = item['locations']?['name'] as String?;
        final trackingType = item['tracking_type'] as String? ?? 'location';
        
        int displayQuantity;
        if (trackingType == 'per_item') {
          // For per-item tracking, calculate actual quantity from inventory_items
          final inventoryItems = item['inventory_items'] as List<dynamic>? ?? [];
          displayQuantity = inventoryItems.where((invItem) => 
            invItem['status'] == 'in_stock'
          ).length;
        } else {
          // For location tracking, use the manual quantity from inventory table
          displayQuantity = item['quantity'] as int;
        }
        
        return InventoryItem.fromJson({
          ...item,
          'quantity': displayQuantity,
          'supplier_name': supplierName,
          'location_name': locationName,
        });
      }).toList();

      // Apply low stock filter in memory (since we need the threshold comparison)
      if (lowStockOnly == true) {
        items = items.where((item) => item.isLowStock).toList();
      }

      return items;
    } catch (e) {
      throw Exception('Failed to fetch filtered inventory items: $e');
    }
  }

  // Get all suppliers
  Future<List<Supplier>> getAllSuppliers() async {
    try {
      final response = await _client
          .from('suppliers')
          .select('*')
          .order('name', ascending: true);
      
      return (response as List).map((supplier) => Supplier.fromJson(supplier)).toList();
    } catch (e) {
      throw Exception('Failed to fetch suppliers: $e');
    }
  }

  // Get all locations
  Future<List<Location>> getAllLocations() async {
    try {
      final response = await _client
          .from('locations')
          .select('*')
          .order('name', ascending: true);
      
      return (response as List).map((location) => Location.fromJson(location)).toList();
    } catch (e) {
      throw Exception('Failed to fetch locations: $e');
    }
  }

  // Get single inventory item by ID
  Future<InventoryItem?> getInventoryItemById(String id) async {
    try {
      final response = await _client
          .from('inventory')
          .select('''
            *,
            suppliers(name),
            locations(name),
            inventory_items(id, status)
          ''')
          .eq('id', id)
          .single();
      
      final supplierName = response['suppliers']?['name'] as String?;
      final locationName = response['locations']?['name'] as String?;
      final trackingType = response['tracking_type'] as String? ?? 'location';
      
      int displayQuantity;
      if (trackingType == 'per_item') {
        // For per-item tracking, calculate actual quantity from inventory_items
        final inventoryItems = response['inventory_items'] as List<dynamic>? ?? [];
        displayQuantity = inventoryItems.where((invItem) => 
          invItem['status'] == 'in_stock'
        ).length;
      } else {
        // For location tracking, use the manual quantity from inventory table
        displayQuantity = response['quantity'] as int;
      }
      
      return InventoryItem.fromJson({
        ...response,
        'quantity': displayQuantity,
        'supplier_name': supplierName,
        'location_name': locationName,
      });
    } catch (e) {
      return null;
    }
  }

  /// Get inventory items by their names to check tracking types
  Future<List<InventoryItem>> getInventoryItemsByNames(List<String> itemNames) async {
    try {
      if (itemNames.isEmpty) return [];
      
      final response = await _client
          .from('inventory')
          .select('''
            *,
            suppliers(name),
            locations(name)
          ''')
          .inFilter('item_name', itemNames);
      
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
      throw Exception('Failed to fetch inventory items by names: $e');
    }
  }

  // Legacy method for backward compatibility
  Future<List<InventoryItem>> getInventoryItems() async {
    return getAllInventoryItems();
  }

  /// Update inventory stock quantity (for shipments)
  Future<InventoryItem> updateInventoryStock({
    required String inventoryId,
    required int quantityChange,
    required String operation, // 'add' for incoming, 'subtract' for outgoing
  }) async {
    try {
      // First get current stock
      final currentItem = await getInventoryItemById(inventoryId);
      if (currentItem == null) {
        throw Exception('Inventory item not found');
      }

      int newQuantity;
      if (operation == 'add') {
        newQuantity = currentItem.quantity + quantityChange;
      } else if (operation == 'subtract') {
        newQuantity = currentItem.quantity - quantityChange;
        if (newQuantity < 0) {
          throw Exception('Insufficient stock. Available: ${currentItem.quantity}, Requested: $quantityChange');
        }
      } else {
        throw Exception('Invalid operation. Use "add" or "subtract"');
      }

      // Update the stock
      final response = await _client
          .from('inventory')
          .update({'quantity': newQuantity})
          .eq('id', inventoryId)
          .select('''
            *,
            suppliers(name),
            locations(name)
          ''')
          .single();

      final supplierName = response['suppliers']?['name'] as String?;
      final locationName = response['locations']?['name'] as String?;
      
      return InventoryItem.fromJson({
        ...response,
        'supplier_name': supplierName,
        'location_name': locationName,
      });
    } catch (e) {
      throw Exception('Failed to update inventory stock: $e');
    }
  }

  // Sync inventory quantities for per-item tracked items
  Future<void> syncInventoryQuantities({String? specificInventoryId}) async {
    try {
      List<Map<String, dynamic>> inventoriesToSync;
      
      if (specificInventoryId != null) {
        // Sync specific inventory item
        final response = await _client
            .from('inventory')
            .select('id, tracking_type')
            .eq('id', specificInventoryId)
            .eq('tracking_type', 'per_item');
        inventoriesToSync = List<Map<String, dynamic>>.from(response);
      } else {
        // Sync all per-item tracked inventories
        final response = await _client
            .from('inventory')
            .select('id, tracking_type')
            .eq('tracking_type', 'per_item');
        inventoriesToSync = List<Map<String, dynamic>>.from(response);
      }

      for (final inventory in inventoriesToSync) {
        final inventoryId = inventory['id'] as String;
        
        // Count actual in-stock items
        final itemsResponse = await _client
            .from('inventory_items')
            .select('id')
            .eq('inventory_id', inventoryId)
            .eq('status', 'in_stock');
        
        final actualCount = itemsResponse.length;
        
        // Update the inventory quantity
        await _client
            .from('inventory')
            .update({'quantity': actualCount})
            .eq('id', inventoryId);
      }
    } catch (e) {
      throw Exception('Failed to sync inventory quantities: $e');
    }
  }

  // Sync quantity for a specific inventory item after item changes
  Future<void> syncInventoryQuantity(String inventoryId) async {
    try {
      // Check if this inventory uses per-item tracking
      final inventoryResponse = await _client
          .from('inventory')
          .select('tracking_type')
          .eq('id', inventoryId)
          .single();
      
      final trackingType = inventoryResponse['tracking_type'] as String?;
      
      if (trackingType == 'per_item') {
        // Count actual in-stock items
        final itemsResponse = await _client
            .from('inventory_items')
            .select('id')
            .eq('inventory_id', inventoryId)
            .eq('status', 'in_stock');
        
        final actualCount = itemsResponse.length;
        
        // Update the inventory quantity
        await _client
            .from('inventory')
            .update({'quantity': actualCount})
            .eq('id', inventoryId);
      }
    } catch (e) {
      throw Exception('Failed to sync inventory quantity: $e');
    }
  }
}

// Inventory Item Detail Service for individual items management
class InventoryItemDetailService {
  final SupabaseClient _client = SupabaseConfig.client;

  // Get all items for a specific inventory
  Future<List<InventoryItemDetail>> getItemsForInventory(String inventoryId) async {
    try {
      final response = await _client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('inventory_id', inventoryId)
          .order('created_at', ascending: false);
      
      return (response as List).map((item) => InventoryItemDetail.fromJson(item)).toList();
    } catch (e) {
      throw Exception('Failed to fetch inventory item details: $e');
    }
  }

  // Get items for a specific inventory with pagination
  Future<List<InventoryItemDetail>> getItemsForInventoryPaginated({
    required String inventoryId,
    required int page,
    required int limit,
    String? searchTerm,
    ItemStatus? statusFilter,
  }) async {
    try {
      var query = _client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('inventory_id', inventoryId);

      if (searchTerm != null && searchTerm.isNotEmpty) {
        query = query.or('serial_number.ilike.%$searchTerm%,barcode.ilike.%$searchTerm%,qr_code.ilike.%$searchTerm%');
      }

      if (statusFilter != null) {
        query = query.eq('status', statusFilter.value);
      }

      final response = await query
          .order('created_at', ascending: false)
          .range(page * limit, (page + 1) * limit - 1);
      
      return (response as List).map((item) => InventoryItemDetail.fromJson(item)).toList();
    } catch (e) {
      throw Exception('Failed to fetch inventory item details: $e');
    }
  }

  // Get all individual items with pagination
  Future<List<InventoryItemDetail>> getAllItemsPaginated({
    required int page,
    required int limit,
    String? searchTerm,
    ItemStatus? statusFilter,
  }) async {
    try {
      var query = _client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''');

      if (searchTerm != null && searchTerm.isNotEmpty) {
        query = query.or('serial_number.ilike.%$searchTerm%,barcode.ilike.%$searchTerm%,qr_code.ilike.%$searchTerm%');
      }

      if (statusFilter != null) {
        query = query.eq('status', statusFilter.value);
      }

      final response = await query
          .order('created_at', ascending: false)
          .range(page * limit, (page + 1) * limit - 1);
      
      return (response as List).map((item) => InventoryItemDetail.fromJson(item)).toList();
    } catch (e) {
      throw Exception('Failed to fetch individual items: $e');
    }
  }

  // Search items by barcode or QR code
  Future<InventoryItemDetail?> findItemByCode(String code) async {
    try {
      final response = await _client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .or('barcode.eq.$code,qr_code.eq.$code')
          .single();
      
      return InventoryItemDetail.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  // Get items by status
  Future<List<InventoryItemDetail>> getItemsByStatus(ItemStatus status) async {
    try {
      final response = await _client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('status', status.value)
          .order('created_at', ascending: false);
      
      return (response as List).map((item) => InventoryItemDetail.fromJson(item)).toList();
    } catch (e) {
      throw Exception('Failed to fetch items by status: $e');
    }
  }

  // Get count of items for inventory (for stats)
  Future<int> getItemsCountForInventory(String inventoryId) async {
    try {
      final response = await _client
          .from('inventory_items')
          .select('id')
          .eq('inventory_id', inventoryId);
      
      return response.length;
    } catch (e) {
      throw Exception('Failed to get items count: $e');
    }
  }
}
