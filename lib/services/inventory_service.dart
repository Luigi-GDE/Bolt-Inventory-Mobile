import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/inventory_item.dart';
import '../models/location.dart';
import '../models/inventory_item_detail.dart';
import '../config/supabase_config.dart';

class InventoryService {
  final SupabaseClient _client = SupabaseConfig.client;

  // Get all inventory items with locations (for overview)
  Future<List<InventoryItem>> getAllInventoryItems() async {
    try {
      final response = await _client
          .from('inventory')
          .select('''
            *,
            locations(name),
            inventory_items(id, status)
          ''')
          .order('created_at', ascending: false);
      
      return (response as List).map((item) {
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
    String? locationId,
    String? sortBy,
    bool? sortAscending,
    int? page,
    int? limit,
  }) async {
    try {
      var query = _client
          .from('inventory')
          .select('''
            *,
            locations(name),
            inventory_items(id, status)
          ''');

      // Apply search filter
      if (searchTerm != null && searchTerm.isNotEmpty) {
        query = query.or('item_name.ilike.%$searchTerm%,inventory_number.ilike.%$searchTerm%');
      }

      // Apply location filter
      if (locationId != null) {
        query = query.eq('location_id', locationId);
      }

      // Apply pagination if provided
      if (page != null && limit != null) {
        // Apply sorting
        String orderBy = 'created_at';
        if (sortBy == 'name') {
          orderBy = 'item_name';
        } else if (sortBy == 'stock_level') {
          orderBy = 'quantity';
        } else if (sortBy == 'created_at') {
          orderBy = 'created_at';
        }
        
        final result = await query
            .order(orderBy, ascending: sortAscending ?? false)
            .range(page * limit, (page + 1) * limit - 1);
        
        List<InventoryItem> items = (result as List).map((item) {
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
            'location_name': locationName,
          });
        }).toList();

        // Apply low stock filter in memory (since we need the threshold comparison)
        if (lowStockOnly == true) {
          items = items.where((item) => item.isLowStock).toList();
        }

        return items;
      }

      // Apply sorting
      String orderBy = 'created_at';
      if (sortBy == 'name') {
        orderBy = 'item_name';
      } else if (sortBy == 'stock_level') {
        orderBy = 'quantity';
      } else if (sortBy == 'created_at') {
        orderBy = 'created_at';
      }
      
      final response = await query.order(orderBy, ascending: sortAscending ?? false);
      
      List<InventoryItem> items = (response as List).map((item) {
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
            locations(name),
            inventory_items(id, status)
          ''')
          .eq('id', id)
          .single();
      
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
            locations(name)
          ''')
          .inFilter('item_name', itemNames);
      
      return (response as List).map((item) {
        final locationName = item['locations']?['name'] as String?;
        
        return InventoryItem.fromJson({
          ...item,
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
            locations(name)
          ''')
          .single();

      final locationName = response['locations']?['name'] as String?;
      
      return InventoryItem.fromJson({
        ...response,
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

  // Create a single inventory item with auto-generated serial number and QR code
  Future<InventoryItemDetail> createItem({
    required String inventoryId,
    String? serialNumber,
    String? qrCode,
    ItemStatus status = ItemStatus.inStock,
  }) async {
    try {
      // If no serial number provided, generate one
      String finalSerialNumber = serialNumber ?? _generateSerialNumber();
      
      final newItem = InventoryItemDetail(
        id: '',
        inventoryId: inventoryId,
        serialNumber: finalSerialNumber,
        qrCode: qrCode,
        status: status,
        createdAt: DateTime.now(),
      );

      final response = await _client
          .from('inventory_items')
          .insert(newItem.toInsertJson())
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .single();
      
      final createdItem = InventoryItemDetail.fromJson(response);
      
      // Generate QR code if not provided, using the actual database ID
      if (qrCode == null) {
        final generatedQrCode = '$inventoryId:${createdItem.id}';
        await _client
            .from('inventory_items')
            .update({'qr_code': generatedQrCode})
            .eq('id', createdItem.id);
        
        // Return item with updated QR code
        return createdItem.copyWith(qrCode: generatedQrCode);
      }
      
      return createdItem;
    } catch (e) {
      throw Exception('Failed to create inventory item: $e');
    }
  }

  // Bulk create items with proper serial number generation (like desktop version)
  Future<List<InventoryItemDetail>> bulkCreateItems({
    required String inventoryId,
    required int quantity,
    String? serialNumberPrefix,
    bool generateQrCodes = true,
    ItemStatus status = ItemStatus.inStock,
  }) async {
    try {
      final items = <Map<String, dynamic>>[];
      
      for (int i = 1; i <= quantity; i++) {
        final serialNumber = serialNumberPrefix != null && serialNumberPrefix.isNotEmpty 
            ? '$serialNumberPrefix-${i.toString().padLeft(4, '0')}' 
            : 'ITEM-${DateTime.now().millisecondsSinceEpoch}-${i.toString().padLeft(4, '0')}';
        
        items.add({
          'inventory_id': inventoryId,
          'serial_number': serialNumber,
          'qr_code': null, // Will be updated after insertion with actual ID
          'status': status.value,
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      // Insert items first to get actual IDs
      final response = await _client
          .from('inventory_items')
          .insert(items)
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''');
      
      final createdItems = (response as List).map((item) => InventoryItemDetail.fromJson(item)).toList();
      
      // Update QR codes with actual IDs if QR generation is enabled
      if (generateQrCodes) {
        final updates = <Future<void>>[];
        for (final item in createdItems) {
          final qrCode = '$inventoryId:${item.id}'; // Format: inventory_id:item_id
          updates.add(
            _client
                .from('inventory_items')
                .update({'qr_code': qrCode})
                .eq('id', item.id)
          );
        }
        await Future.wait(updates);
        
        // Return updated items with QR codes
        return createdItems.map((item) => InventoryItemDetail(
          id: item.id,
          inventoryId: item.inventoryId,
          serialNumber: item.serialNumber,
          qrCode: '$inventoryId:${item.id}',
          status: item.status,
          createdAt: item.createdAt,
          itemName: item.itemName,
          inventoryNumber: item.inventoryNumber,
        )).toList();
      }
      
      return createdItems;
    } catch (e) {
      throw Exception('Failed to bulk create inventory items: $e');
    }
  }

  // Update an inventory item
  Future<InventoryItemDetail> updateItem(InventoryItemDetail item) async {
    try {
      final response = await _client
          .from('inventory_items')
          .update(item.toJson())
          .eq('id', item.id)
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .single();
      
      return InventoryItemDetail.fromJson(response);
    } catch (e) {
      throw Exception('Failed to update inventory item: $e');
    }
  }

  // Update item status
  Future<InventoryItemDetail> updateItemStatus(String id, ItemStatus newStatus) async {
    try {
      final response = await _client
          .from('inventory_items')
          .update({'status': newStatus.value})
          .eq('id', id)
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .single();
      
      return InventoryItemDetail.fromJson(response);
    } catch (e) {
      throw Exception('Failed to update item status: $e');
    }
  }

  // Delete an inventory item
  Future<void> deleteItem(String id) async {
    try {
      await _client
          .from('inventory_items')
          .delete()
          .eq('id', id);
    } catch (e) {
      throw Exception('Failed to delete inventory item: $e');
    }
  }

  // Generate QR code content (same format as desktop)
  String generateQrCodeContent(InventoryItemDetail item) {
    return '${item.inventoryId}:${item.id}';
  }

  // Generate unique serial numbers (public method)
  String generateSerialNumber() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final randomComponent = DateTime.now().microsecondsSinceEpoch % 1000;
    return 'ITEM-$timestamp-${randomComponent.toString().padLeft(3, '0')}';
  }

  // Private method to generate unique serial numbers (for internal use)
  String _generateSerialNumber() {
    return generateSerialNumber();
  }
}
