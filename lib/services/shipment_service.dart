import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/shipment.dart';
import 'inventory_service.dart';

class ShipmentService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Get all shipments with joined data
  Future<List<Shipment>> getAllShipments() async {
    try {
      final response = await _supabase
          .from('shipments')
          .select('''
            *,
            inventory!shipments_inventory_id_fkey(item_name),
            suppliers!shipments_supplier_id_fkey(name),
            customers!shipments_customer_id_fkey(name)
          ''')
          .order('created_at', ascending: false);

      return response.map<Shipment>((json) {
        // Add joined data to the JSON before creating the Shipment
        final shipmentJson = Map<String, dynamic>.from(json);
        
        // Add inventory item name
        if (json['inventory'] != null) {
          shipmentJson['item_name'] = json['inventory']['item_name'];
        }
        
        // Add supplier name
        if (json['suppliers'] != null) {
          shipmentJson['supplier_name'] = json['suppliers']['name'];
        }
        
        // Add customer name  
        if (json['customers'] != null) {
          shipmentJson['customer_name'] = json['customers']['name'];
        }
        
        return Shipment.fromJson(shipmentJson);
      }).toList();
    } catch (e) {
      // If there's an error, print it for debugging and return empty list
      debugPrint('Error loading shipments: $e');
      return <Shipment>[];
    }
  }

  /// Get shipments by type (incoming/outgoing)
  Future<List<Shipment>> getShipmentsByType(String type) async {
    try {
      final response = await _supabase
          .from('shipments')
          .select('''
            *,
            inventory!shipments_inventory_id_fkey(item_name),
            suppliers!shipments_supplier_id_fkey(name),
            customers!shipments_customer_id_fkey(name)
          ''')
          .eq('type', type)
          .order('created_at', ascending: false);

      return response.map<Shipment>((json) {
        final shipmentJson = Map<String, dynamic>.from(json);
        
        if (json['inventory'] != null) {
          shipmentJson['item_name'] = json['inventory']['item_name'];
        }
        
        if (json['suppliers'] != null) {
          shipmentJson['supplier_name'] = json['suppliers']['name'];
        }
        
        if (json['customers'] != null) {
          shipmentJson['customer_name'] = json['customers']['name'];
        }
        
        return Shipment.fromJson(shipmentJson);
      }).toList();
    } catch (e) {
      // If shipments table doesn't exist or there's an error, return empty list
      return <Shipment>[];
    }
  }

  /// Get incoming shipments
  Future<List<Shipment>> getIncomingShipments() async {
    return getShipmentsByType('incoming');
  }

  /// Get outgoing shipments
  Future<List<Shipment>> getOutgoingShipments() async {
    return getShipmentsByType('outgoing');
  }

  /// Get shipment by ID
  Future<Shipment?> getShipmentById(String id) async {
    try {
      final response = await _supabase
          .from('shipments')
          .select('''
            *,
            inventory!shipments_inventory_id_fkey(item_name),
            suppliers!shipments_supplier_id_fkey(name),
            customers!shipments_customer_id_fkey(name)
          ''')
          .eq('id', id)
          .single();

      final shipmentJson = Map<String, dynamic>.from(response);
      
      if (response['inventory'] != null) {
        shipmentJson['item_name'] = response['inventory']['item_name'];
      }
      
      if (response['suppliers'] != null) {
        shipmentJson['supplier_name'] = response['suppliers']['name'];
      }
      
      if (response['customers'] != null) {
        shipmentJson['customer_name'] = response['customers']['name'];
      }
      
      return Shipment.fromJson(shipmentJson);
    } catch (e) {
      throw Exception('Failed to load shipment: $e');
    }
  }

  /// Search shipments by various criteria
  Future<List<Shipment>> searchShipments(String searchTerm) async {
    try {
      final response = await _supabase
          .from('shipments')
          .select('''
            *,
            inventory!shipments_inventory_id_fkey(item_name),
            suppliers!shipments_supplier_id_fkey(name),
            customers!shipments_customer_id_fkey(name)
          ''')
          .or('inventory.item_name.ilike.%$searchTerm%,suppliers.name.ilike.%$searchTerm%,customers.name.ilike.%$searchTerm%,type.ilike.%$searchTerm%,status.ilike.%$searchTerm%')
          .order('created_at', ascending: false);

      return response.map<Shipment>((json) {
        final shipmentJson = Map<String, dynamic>.from(json);
        
        if (json['inventory'] != null) {
          shipmentJson['item_name'] = json['inventory']['item_name'];
        }
        
        if (json['suppliers'] != null) {
          shipmentJson['supplier_name'] = json['suppliers']['name'];
        }
        
        if (json['customers'] != null) {
          shipmentJson['customer_name'] = json['customers']['name'];
        }
        
        return Shipment.fromJson(shipmentJson);
      }).toList();
    } catch (e) {
      // Return empty list if search fails
      return <Shipment>[];
    }
  }

  /// Update shipment status
  Future<void> updateShipmentStatus(String shipmentId, String newStatus) async {
    try {
      await _supabase
          .from('shipments')
          .update({'status': newStatus})
          .eq('id', shipmentId);
    } catch (e) {
      throw Exception('Failed to update shipment status: $e');
    }
  }

  /// Update shipment status and sync inventory quantities
  Future<void> updateShipmentStatusWithSync(String shipmentId, String newStatus) async {
    try {
      // First get the shipment to find the inventory ID
      final shipmentResponse = await _supabase
          .from('shipments')
          .select('inventory_id')
          .eq('id', shipmentId)
          .single();
      
      final inventoryId = shipmentResponse['inventory_id'] as String?;
      
      // Update the shipment status
      await _supabase
          .from('shipments')
          .update({'status': newStatus})
          .eq('id', shipmentId);
      
      // If the shipment is completed and involves a per-item tracked inventory, sync quantities
      if (newStatus == 'complete' && inventoryId != null) {
        final inventoryService = InventoryService();
        await inventoryService.syncInventoryQuantity(inventoryId);
      }
    } catch (e) {
      throw Exception('Failed to update shipment status: $e');
    }
  }
}