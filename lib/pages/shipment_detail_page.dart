import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/shipment.dart';
import '../models/shipment_item.dart';
import '../models/inventory_item_detail.dart';
import '../models/inventory_item.dart';
import '../services/shipment_service.dart';
import '../services/inventory_service.dart';
import '../config/supabase_config.dart';
import 'individual_items_page.dart' as individual_pages;
import '../main.dart';

class ShipmentDetailPage extends StatefulWidget {
  final Shipment shipment;
  final VoidCallback? onShipmentUpdated;

  const ShipmentDetailPage({
    super.key,
    required this.shipment,
    this.onShipmentUpdated,
  });

  @override
  State<ShipmentDetailPage> createState() => _ShipmentDetailPageState();
}

class _ShipmentDetailPageState extends State<ShipmentDetailPage> {
  final ShipmentService _shipmentService = ShipmentService();
  final InventoryService _inventoryService = InventoryService();
  late Shipment _currentShipment;
  bool _isUpdating = false;
  
  // Individual item scanning state
  List<ShipmentItem> _shipmentItems = [];
  final Set<String> _processedOriginalCodes = {}; // Track original scanned codes for duplicate detection
  MobileScannerController? _scannerController;
  
  // Bulk/Location tracking state
  String? _inventoryTrackingType; // 'location' or 'per_item'
  int _bulkProcessedQuantity = 0; // For location-based tracking
  
  // Dynamic processing state for new hybrid system
  List<Map<String, dynamic>> _actualShipmentItems = [];
  final Map<String, Map<String, dynamic>> _processingProgress = {};
  bool _isLoadingShipmentItems = false;

  @override
  void initState() {
    super.initState();
    _currentShipment = widget.shipment;
    
    // Initialize shipment items
    _shipmentItems = List.from(_currentShipment.items);
    
    // Load inventory tracking type
    _loadInventoryTrackingType();
    
    // Load actual shipment items from new schema
    _loadActualShipmentItems();
  }

  // Load the tracking type for the inventory item
  Future<void> _loadInventoryTrackingType() async {
    try {
      if (_currentShipment.inventoryId != null) {
        final response = await SupabaseConfig.client
            .from('inventory')
            .select('tracking_type')
            .eq('id', _currentShipment.inventoryId!)
            .single();
            
        setState(() {
          _inventoryTrackingType = response['tracking_type'] as String;
        });
      } else {
        setState(() {
          _inventoryTrackingType = 'per_item'; // Default fallback
        });
      }
    } catch (e) {
      setState(() {
        _inventoryTrackingType = 'per_item'; // Default fallback
      });
    }
  }

  // Load actual shipment items from the new schema and categorize them
  Future<void> _loadActualShipmentItems() async {
    setState(() {
      _isLoadingShipmentItems = true;
    });
    
    try {
      // Query shipment_items table directly
      final response = await SupabaseConfig.client
          .from('shipment_items')
          .select('*')
          .eq('shipment_id', _currentShipment.id)
          .order('created_at', ascending: true);

      if (response.isEmpty) {
        // Fallback: If no shipment_items exist yet, create default structure from shipment metadata
        await _createDefaultShipmentItemStructure();
        return;
      }

      // Get unique item names for inventory lookup
      final itemNames = response
          .map((item) => item['item_name'] as String)
          .toSet()
          .toList();

      // Fetch inventory items to get tracking types
      final inventoryItems = await _inventoryService.getInventoryItemsByNames(itemNames);
      
      // Create tracking type map
      final trackingTypeMap = <String, String>{};
      for (final inventoryItem in inventoryItems) {
        trackingTypeMap[inventoryItem.itemName] = inventoryItem.trackingType;
      }

      // Group and categorize items by name and tracking type
      final Map<String, Map<String, dynamic>> groupedItems = {};
      
      for (final item in response) {
        final itemName = item['item_name'] as String;
        final quantity = item['quantity'] as int;
        final trackingType = trackingTypeMap[itemName] ?? 'location';
        
        if (groupedItems.containsKey(itemName)) {
          groupedItems[itemName]!['quantity'] += quantity;
        } else {
          groupedItems[itemName] = {
            'itemName': itemName,
            'quantity': quantity,
            'trackingType': trackingType,
            'processedQuantity': 0, // How much has been processed
          };
        }
      }

      setState(() {
        _actualShipmentItems = groupedItems.values.toList();
        
        // Initialize processing progress for each item based on shipment status
        for (final item in _actualShipmentItems) {
          final itemName = item['itemName'] as String;
          final totalQuantity = item['quantity'] as int;
          
          // For completed shipments (in_transit, delivered, complete), set as fully processed
          if (_currentShipment.status == 'in_transit' || 
              _currentShipment.status == 'delivered' || 
              _currentShipment.status == 'complete') {
            _processingProgress[itemName] = {
              'processedQuantity': totalQuantity,
              'isComplete': true,
            };
          } else {
            // For ongoing shipments, start with zero progress
            _processingProgress[itemName] = {
              'processedQuantity': 0,
              'isComplete': false,
            };
          }
        }
        _isLoadingShipmentItems = false;
      });
    } catch (e) {
      setState(() {
        _actualShipmentItems = [];
        _isLoadingShipmentItems = false;
      });
      debugPrint('Error loading shipment items: $e');
    }
  }

  // Create default shipment item structure when no database entries exist
  Future<void> _createDefaultShipmentItemStructure() async {
    try {
      // For new shipments, we need to create a default structure based on the shipment metadata
      
      // First, try using itemName from the shipment (most common for single-item shipments)
      if (_currentShipment.itemName != null && _currentShipment.itemName!.isNotEmpty) {
        // Get inventory item by name to determine tracking type
        final inventoryItems = await _inventoryService.getInventoryItemsByNames([_currentShipment.itemName!]);
        
        if (inventoryItems.isNotEmpty) {
          final inventoryItem = inventoryItems.first;
          setState(() {
            _actualShipmentItems = [
              {
                'itemName': inventoryItem.itemName,
                'quantity': _currentShipment.quantity,
                'trackingType': inventoryItem.trackingType,
                'processedQuantity': 0,
              }
            ];
            
            // Initialize processing progress for the item based on shipment status
            if (_currentShipment.status == 'in_transit' || 
                _currentShipment.status == 'delivered' || 
                _currentShipment.status == 'complete') {
              _processingProgress[inventoryItem.itemName] = {
                'processedQuantity': _currentShipment.quantity,
                'isComplete': true,
              };
            } else {
              _processingProgress[inventoryItem.itemName] = {
                'processedQuantity': 0,
                'isComplete': false,
              };
            }
            
            _isLoadingShipmentItems = false;
          });
          return;
        }
      }
      
      // Fallback: try using inventoryId if itemName isn't available
      if (_currentShipment.inventoryId != null) {
        // Single item shipment - create one item based on the shipment's inventory ID
        final inventoryItem = await _inventoryService.getInventoryItemById(_currentShipment.inventoryId!);
        
        if (inventoryItem != null) {
          setState(() {
            _actualShipmentItems = [
              {
                'itemName': inventoryItem.itemName,
                'quantity': _currentShipment.quantity,
                'trackingType': inventoryItem.trackingType,
                'processedQuantity': 0,
              }
            ];
            
            // Initialize processing progress for the item based on shipment status
            if (_currentShipment.status == 'in_transit' || 
                _currentShipment.status == 'delivered' || 
                _currentShipment.status == 'complete') {
              _processingProgress[inventoryItem.itemName] = {
                'processedQuantity': _currentShipment.quantity,
                'isComplete': true,
              };
            } else {
              _processingProgress[inventoryItem.itemName] = {
                'processedQuantity': 0,
                'isComplete': false,
              };
            }
            
            _isLoadingShipmentItems = false;
          });
          return;
        }
      }
      
      // If we can't create a default structure, show empty state
      setState(() {
        _actualShipmentItems = [];
        _isLoadingShipmentItems = false;
      });
    } catch (e) {
      debugPrint('Error creating default shipment item structure: $e');
      setState(() {
        _actualShipmentItems = [];
        _isLoadingShipmentItems = false;
      });
    }
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    super.dispose();
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Pending';
      case 'preparing':
        return 'Preparing';
      case 'in_transit':
        return 'In Transit';
      case 'arrived':
        return 'Arrived';
      case 'processing':
        return 'Processing';
      case 'delivered':
        return 'Delivered';
      case 'complete':
        return 'Complete';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status.toUpperCase();
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return const Color(0xFFFFA726); // Orange
      case 'preparing':
        return const Color(0xFF42A5F5); // Blue
      case 'in_transit':
        return const Color(0xFF9C27B0); // Purple
      case 'arrived':
        return const Color(0xFF66BB6A); // Green
      case 'processing':
        return const Color(0xFF42A5F5); // Blue
      case 'delivered':
        return const Color(0xFF4CAF50); // Green
      case 'complete':
        return const Color(0xFF2E7D32); // Dark Green
      case 'cancelled':
        return const Color(0xFFE53935); // Red
      default:
        return const Color(0xFF757575); // Gray
    }
  }

  Widget _buildShipmentProgressDots(String currentStatus, String type) {
    List<String> stages;
    List<String> stageLabels;
    
    if (type == 'incoming') {
      stages = ['pending', 'in_transit', 'arrived', 'processing', 'complete'];
      stageLabels = ['Pending', 'In Transit', 'Arrived', 'Processing', 'Complete'];
    } else {
      stages = ['pending', 'preparing', 'in_transit', 'delivered'];
      stageLabels = ['Pending', 'Preparing', 'In Transit', 'Delivered'];
    }
    
    int currentStageIndex = stages.indexOf(currentStatus);
    if (currentStageIndex == -1) {
      // Handle cancelled or unknown status
      currentStageIndex = currentStatus == 'cancelled' ? -1 : 0;
    }
    
    return Stack(
      children: [
        // Connecting lines behind the dots
        Positioned(
          top: 8, // Center vertically with the dots (16px dot height / 2)
          left: 0,
          right: 0,
          child: Row(
            children: List.generate(stages.length, (stageIndex) {
              if (stageIndex == 0) {
                // First stage: half spacer + dot center
                return Expanded(
                  child: Row(
                    children: [
                      Expanded(child: Container()), // Half spacer
                      Container(width: 16), // Dot space
                      if (stages.length > 1)
                        Expanded(
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: currentStatus == 'cancelled'
                                  ? Color(0xFFFFA726)
                                  : (1 <= currentStageIndex)
                                      ? const Color(0xFF4DB6AC)
                                      : Colors.grey.shade300,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              } else if (stageIndex == stages.length - 1) {
                // Last stage: line + dot center + half spacer
                return Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            color: currentStatus == 'cancelled'
                                ? Color(0xFFFFA726)
                                : (stageIndex <= currentStageIndex)
                                    ? const Color(0xFF4DB6AC)
                                    : Colors.grey.shade300,
                          ),
                        ),
                      ),
                      Container(width: 16), // Dot space
                      Expanded(child: Container()), // Half spacer
                    ],
                  ),
                );
              } else {
                // Middle stages: line + dot + line
                return Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            color: currentStatus == 'cancelled'
                                ? Colors.red.shade300
                                : (stageIndex <= currentStageIndex)
                                    ? const Color(0xFF4DB6AC)
                                    : Colors.grey.shade300,
                          ),
                        ),
                      ),
                      Container(width: 16), // Dot space
                      Expanded(
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            color: currentStatus == 'cancelled'
                                ? Color(0xFFFFA726)
                                : ((stageIndex + 1) <= currentStageIndex)
                                    ? const Color(0xFF4DB6AC)
                                    : Colors.grey.shade300,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
            }),
          ),
        ),
        
        // Dots and labels in perfectly aligned columns
        Row(
          children: List.generate(stages.length, (stageIndex) {
            final isCompleted = stageIndex < currentStageIndex;
            final isCurrent = stageIndex == currentStageIndex;
            final isCancelled = currentStatus == 'cancelled';
            
            return Expanded(
              child: Column(
                children: [
                  // Stage dot - centered in the column
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCancelled 
                          ? Color(0xFFFFA726)
                          : (isCompleted || isCurrent)
                              ? const Color(0xFF4DB6AC)
                              : Colors.grey.shade300,
                      border: Border.all(
                        color: isCancelled
                            ? Color(0xFFFFA726)
                            : (isCompleted || isCurrent)
                                ? const Color(0xFF4DB6AC)
                                : Colors.grey.shade400,
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: isCompleted 
                          ? const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 10,
                            )
                          : isCancelled
                              ? const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 10,
                                )
                              : Container(),
                    ),
                  ),
                  
                  const SizedBox(height: 6),
                  
                  // Stage label - centered beneath the dot
                  Container(
                    alignment: Alignment.center,
                    child: Text(
                      stageLabels[stageIndex],
                      textAlign: TextAlign.center,
                      style: GoogleFonts.roboto(
                        fontSize: 9,
                        fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                        color: isCancelled
                            ? Color(0xFFFFA726)
                            : (isCompleted || isCurrent)
                                ? const Color(0xFF4DB6AC)
                                : Colors.grey.shade600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }

  Future<void> _markAsArrived() async {
    // Show confirmation dialog
    final confirmed = await _showConfirmationDialog(
      'Mark as Arrived',
      'Are you sure you want to mark this shipment as arrived?',
      'Mark Arrived',
    );

    if (!confirmed) return;

    setState(() {
      _isUpdating = true;
    });

    try {
      // Update the shipment status to 'arrived'
      await _shipmentService.updateShipmentStatus(_currentShipment.id, 'arrived');
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(status: 'arrived');
        _isUpdating = false;
      });

      // Call the callback to refresh the parent page
      widget.onShipmentUpdated?.call();

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Shipment marked as arrived',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to update shipment: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _beginProcessing() async {
    // Show confirmation dialog
    final confirmed = await _showConfirmationDialog(
      'Begin Processing',
      'Start processing this shipment? This will allow you to scan individual items.',
      'Begin Processing',
    );

    if (!confirmed) return;

    setState(() {
      _isUpdating = true;
    });

    try {
      // Update the shipment status to 'processing'
      await _shipmentService.updateShipmentStatus(_currentShipment.id, 'processing');
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(status: 'processing');
        _isUpdating = false;
      });

      // Call the callback to refresh the parent page
      widget.onShipmentUpdated?.call();

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Processing started - you can now scan items',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to start processing: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _markAsDelivered() async {
    // Show confirmation dialog
    final confirmed = await _showConfirmationDialog(
      'Mark as Delivered',
      'Are you sure you want to mark this outgoing shipment as delivered?',
      'Mark Delivered',
    );

    if (!confirmed) return;

    setState(() {
      _isUpdating = true;
    });

    try {
      // Update the shipment status to 'delivered' (final status for outgoing shipments)
      await _shipmentService.updateShipmentStatus(_currentShipment.id, 'delivered');
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(status: 'delivered');
        _isUpdating = false;
      });

      // Call the callback to refresh the parent page
      widget.onShipmentUpdated?.call();

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Outgoing shipment marked as delivered - shipment complete!',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to mark as delivered: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // ================== INDIVIDUAL ITEM SCANNING METHODS ==================

  Future<void> _beginPreparingShipment() async {
    setState(() {
      _isUpdating = true;
    });

    try {
      await _shipmentService.updateShipmentStatus(_currentShipment.id, 'preparing');
      
      // Update the current shipment state
      setState(() {
        _currentShipment = _currentShipment.copyWith(status: 'preparing');
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Shipment preparation started'),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error starting preparation: $e'),
            backgroundColor: Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      setState(() {
        _isUpdating = false;
      });
    }
  }

  // Navigate to manual selection via individual items page
  // ignore: unused_element
  Future<void> _navigateToManualSelection() async {
    if (_currentShipment.inventoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No inventory item associated with this shipment'),
          backgroundColor: Color(0xFFFFA726),
        ),
      );
      return;
    }

    try {
      // Create an InventoryItem object from shipment data
      final inventoryItem = InventoryItem(
        id: _currentShipment.inventoryId!,
        itemName: _currentShipment.itemName ?? 'Unknown Item',
        inventoryNumber: 'INV-${_currentShipment.inventoryId}',
        quantity: _currentShipment.quantity,
        lowStockThreshold: 0,
        trackingType: 'per_item',
        createdAt: DateTime.now(),
      );

      // Import the individual items page in selection mode
      final result = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (context) => individual_pages.IndividualItemsPage(
            inventoryItem: inventoryItem,
            isSelectionMode: true,
            alreadySelectedItems: _shipmentItems.map((item) => item.inventoryItemId).where((id) => id != null).cast<String>().toList(),
          ),
        ),
      );

      if (result != null) {
        // Add the selected item to the shipment
        await _addItemToShipment(result);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error navigating to item selection: $e'),
            backgroundColor: Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Navigate to the existing QR scanner for incoming items
  // ignore: unused_element
  Future<void> _startIncomingItemScanning() async {
    if (_currentShipment.inventoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No inventory item associated with this shipment'),
          backgroundColor: Color(0xFFFFA726),
        ),
      );
      return;
    }

    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => QRScannerScreen(
            isShipmentMode: true,
            isIncomingShipment: true, // Mark this as incoming shipment
            onItemScanned: (scannedCode) async {
              // Navigate back and show the scanned code dialog
              Navigator.of(context).pop();
              _showScannedCodeDialog(scannedCode);
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error starting scanner: $e'),
            backgroundColor: Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Show dialog for scanned QR code from incoming shipment
  void _showScannedCodeDialog(String scannedCode) async {
    // Check if this exact external code was already processed
    if (_processedOriginalCodes.contains(scannedCode)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'This item has already been scanned for this shipment',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    // Check if this item already exists in the inventory database
    try {
      final existingItems = await SupabaseConfig.client
          .from('inventory_items')
          .select('id, qr_code, serial_number')
          .or('qr_code.eq.$scannedCode,serial_number.eq.$scannedCode');
      
      if (existingItems.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'This item already exists in the inventory',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return;
      }
    } catch (e) {
      // If there's an error checking the database, show a warning but allow the operation
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Warning: Could not verify if item exists in inventory: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
    
    if (_shipmentItems.length >= _currentShipment.quantity) {
      _showShipmentFullDialog();
      return;
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(
                Icons.qr_code_scanner,
                color: const Color(0xFF4DB6AC),
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                'QR Code Scanned',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'External QR code detected. Would you like to add this item to the shipment with a new system-generated QR code?',
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scanned Code:',
                      style: GoogleFonts.roboto(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scannedCode,
                      style: GoogleFonts.robotoMono(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF0D47A1),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: const Color(0xFF4DB6AC),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'A new QR code will be generated to match your system format',
                              style: GoogleFonts.roboto(
                                fontSize: 11,
                                color: const Color(0xFF0D47A1),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _addScannedItemWithNewCode(scannedCode);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'Add to Shipment',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Add scanned item with new system-generated QR code
  void _addScannedItemWithNewCode(String originalCode) async {
    // Generate completely unique QR code with varied prefix
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final randomComponent = DateTime.now().microsecondsSinceEpoch % 1000000; // Use full microseconds
    final itemCount = _shipmentItems.length;
    final shipmentPrefix = _currentShipment.id.substring(0, 8); // Use part of shipment ID for variation
    final newQrCode = '$shipmentPrefix-$timestamp-$randomComponent-$itemCount';
    
    // Track the original scanned code to prevent duplicates
    _processedOriginalCodes.add(originalCode);
    
    final shipmentItem = ShipmentItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: '$timestamp-$randomComponent', // Use timestamp-random as inventory item ID
      qrCode: newQrCode,
      barcode: null,
      serialNumber: null, // Let database auto-generate serial number - don't store original code here
      status: 'scanned',
      scannedAt: DateTime.now(),
      manuallyAdded: false,
    );
    
    // For incoming shipments, don't save to database immediately
    // Items will be saved when the shipment is completed
    
    setState(() {
      _shipmentItems.add(shipmentItem);
    });
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Item added to shipment with QR code: $newQrCode',
            style: GoogleFonts.roboto(color: Colors.white),
          ),
          backgroundColor: const Color(0xFF4DB6AC),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // Add manual item for incoming shipments
  // ignore: unused_element
  void _addIncomingManualItem() {
    if (_shipmentItems.length >= _currentShipment.quantity) {
      _showShipmentFullDialog();
      return;
    }
    
    // Show confirmation dialog first
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(
                Icons.add_circle_outline,
                color: const Color(0xFF4DB6AC),
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                'Add Item Manually',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
            ],
          ),
          content: Text(
            'Add a new item to this shipment? A unique QR code will be generated automatically.',
            style: GoogleFonts.roboto(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _performManualItemAdd();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'Add Item',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Perform the actual manual item addition
  void _performManualItemAdd() async {
    // Generate unique QR code with varied prefix
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final randomComponent = DateTime.now().microsecondsSinceEpoch % 1000000;
    final itemCount = _shipmentItems.length;
    final shipmentPrefix = _currentShipment.id.substring(0, 8);
    final qrCode = '$shipmentPrefix-$timestamp-$randomComponent-$itemCount';
    
    // Generate proper serial number using the new service
    final inventoryDetailService = InventoryItemDetailService();
    final serialNumber = inventoryDetailService.generateSerialNumber();
    
    final shipmentItem = ShipmentItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: '$timestamp-$randomComponent',
      qrCode: qrCode,
      barcode: null,
      serialNumber: serialNumber, // Now properly generated
      status: 'manual',
      scannedAt: DateTime.now(),
      manuallyAdded: true,
    );
    
    // For incoming shipments, save to database immediately using proper service
    if (_currentShipment.type == 'incoming') {
      try {
        final inventoryId = _currentShipment.inventoryId;
        if (inventoryId == null) {
          throw Exception('Shipment must have an inventory ID for incoming items');
        }
        
        final inventoryDetailService = InventoryItemDetailService();
        final createdItem = await inventoryDetailService.createItem(
          inventoryId: inventoryId,
          serialNumber: shipmentItem.serialNumber,
          qrCode: null, // Let service generate proper QR code
          status: ItemStatus.inStock,
        );
        
        // Update the shipment item with the properly generated QR code
        final itemIndex = _shipmentItems.length - 1; // Last added item
        if (itemIndex >= 0) {
          _shipmentItems[itemIndex] = ShipmentItem(
            id: shipmentItem.id,
            shipmentId: shipmentItem.shipmentId,
            inventoryItemId: createdItem.id,
            qrCode: createdItem.qrCode, // Use properly generated QR code
            barcode: shipmentItem.barcode,
            serialNumber: createdItem.serialNumber,
            status: shipmentItem.status,
            scannedAt: shipmentItem.scannedAt,
            manuallyAdded: shipmentItem.manuallyAdded,
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to save item to database: $e'),
              backgroundColor: const Color(0xFFFFA726),
            ),
          );
        }
        return; // Don't add to local list if database save failed
      }
    }
    
    setState(() {
      _shipmentItems.add(shipmentItem);
    });
  }

  // Navigate to the existing QR scanner for outgoing items
  // ignore: unused_element
  Future<void> _navigateToScanner() async {
    try {
      // Navigate to the main QR scanner screen in shipment mode
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => QRScannerScreen(
            isShipmentMode: true,
            onItemScanned: (String itemId) {
              // This callback will be called when an item is scanned
              Navigator.pop(context, itemId);
            },
            onLocationScanned: (String locationId) {
              // Handle location scanned - show error since we need items
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please scan an individual item, not a location'),
                  backgroundColor: Colors.orange,
                ),
              );
            },
          ),
        ),
      );

      if (result != null && result is String) {
        // Validate the scanned item for this shipment
        await _validateAndAddScannedItem(result);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error navigating to scanner: $e'),
            backgroundColor: Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Validate and add scanned item to shipment
  Future<void> _validateAndAddScannedItem(String itemId) async {
    setState(() {
      _isUpdating = true;
    });

    try {
      // Check if item is already selected
      if (_shipmentItems.any((item) => item.inventoryItemId == itemId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Item has already been added to this shipment'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      // Get item details for validation
      final response = await SupabaseConfig.client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('id', itemId)
          .single();

      final item = InventoryItemDetail.fromJson(response);

      // Check if item belongs to the correct inventory
      if (_currentShipment.inventoryId != null && item.inventoryId != _currentShipment.inventoryId) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This item does not belong to the required inventory for this shipment'),
              backgroundColor: Color(0xFFFFA726),
            ),
          );
        }
        return;
      }

      // Check if item is available
      if (item.status != ItemStatus.inStock) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Item is not available for shipping (Status: ${item.status.displayName})'),
              backgroundColor: Color(0xFFFFA726),
            ),
          );
        }
        return;
      }

      // Add the item to the shipment
      await _addItemToShipment(itemId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error validating scanned item: $e'),
            backgroundColor: Color(0xFFFFA726),
          ),
        );
      }
    } finally {
      setState(() {
        _isUpdating = false;
      });
    }
  }

  // Add an item to the shipment
  Future<void> _addItemToShipment(String inventoryItemId) async {
    setState(() {
      _isUpdating = true;
    });

    try {
      final newShipmentItem = ShipmentItem(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        shipmentId: _currentShipment.id,
        inventoryItemId: inventoryItemId,
        status: 'selected',
        scannedAt: DateTime.now(),
        manuallyAdded: true,
      );

      // Add to local list
      setState(() {
        _shipmentItems.add(newShipmentItem);
      });

      // Update the current shipment
      final updatedShipment = _currentShipment.copyWith(
        items: _shipmentItems,
        processedQuantity: _shipmentItems.length,
      );

      setState(() {
        _currentShipment = updatedShipment;
      });

      // Show confirmation
      _showItemAddedConfirmation();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Item added to shipment (${_shipmentItems.length}/${_currentShipment.quantity})'),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error adding item to shipment: $e'),
            backgroundColor: Color(0xFFFFA726),
          ),
        );
      }
    } finally {
      setState(() {
        _isUpdating = false;
      });
    }
  }

  // Show confirmation popup at bottom of screen
  void _showItemAddedConfirmation() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle,
                color: Color(0xFF4DB6AC),
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                'Item Added Successfully!',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Progress: ${_shipmentItems.length}/${_currentShipment.quantity} items',
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4DB6AC),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Continue',
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ignore: unused_element
  Future<void> _addScannedItem(InventoryItemDetail item, String code) async {
    // Check if item already scanned
    final alreadyScanned = _shipmentItems.any((si) => 
        si.qrCode == code);
    
    if (alreadyScanned) {
      _showAlreadyScannedDialog();
      return;
    }
    
    if (_shipmentItems.length >= _currentShipment.quantity) {
      _showShipmentFullDialog();
      return;
    }
    
    // Add to shipment items
    final shipmentItem = ShipmentItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: item.id,
      qrCode: item.qrCode,
      barcode: null, // No barcode field in new schema
      serialNumber: item.serialNumber,
      status: 'scanned',
      scannedAt: DateTime.now(),
    );
    
    setState(() {
      _shipmentItems.add(shipmentItem);
    });
  }

  // Show confirmation dialog to remove an item from the shipment
  // ignore: unused_element
  void _showRemoveItemDialog(int itemIndex) {
    final item = _shipmentItems[itemIndex];
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(
                Icons.delete_outline,
                color: Color(0xFFFFA726),
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                'Remove Item',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to remove this item from the shipment?',
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.qrCode ?? 'No QR Code',
                      style: GoogleFonts.roboto(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF0D47A1),
                      ),
                    ),
                    if (item.serialNumber != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Serial: ${item.serialNumber}',
                        style: GoogleFonts.roboto(
                          fontSize: 11,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: item.status == 'manual' 
                                ? const Color(0xFFFFA726).withValues(alpha: 0.1)
                                : const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.status == 'manual' ? 'Manual' : 'Scanned',
                            style: GoogleFonts.roboto(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: item.status == 'manual' 
                                  ? const Color(0xFFFFA726)
                                  : const Color(0xFF4DB6AC),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _removeItemFromShipment(itemIndex);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'Remove',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Remove an item from the shipment items list
  void _removeItemFromShipment(int itemIndex) {
    if (itemIndex >= 0 && itemIndex < _shipmentItems.length) {
      setState(() {
        _shipmentItems.removeAt(itemIndex);
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Item removed from shipment',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Colors.red.shade600,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // Remove a specific shipment item
  void _removeShipmentItem(ShipmentItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Remove Item',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Remove this item from the shipment?',
            style: GoogleFonts.roboto(
              fontSize: 14,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Remove',
                style: GoogleFonts.roboto(),
              ),
            ),
          ],
        );
      },
    );
    
    if (confirmed == true) {
      setState(() {
        _shipmentItems.remove(item);
        
        // Update progress tracking for individual items
        // Since we don't have itemName in ShipmentItem, we'll update all individual item progress
        for (final itemData in _actualShipmentItems) {
          final itemName = itemData['itemName'] as String;
          final trackingType = itemData['trackingType'] as String;
          
          if (trackingType == 'per_item') {
            final totalQuantity = itemData['quantity'] as int;
            final newProcessedQuantity = _shipmentItems.where((shipmentItem) => 
              shipmentItem.qrCode != null || shipmentItem.serialNumber != null
            ).length;
            
            _processingProgress[itemName] = {
              'processedQuantity': newProcessedQuantity.clamp(0, totalQuantity),
              'isComplete': newProcessedQuantity >= totalQuantity,
            };
          }
        }
      });
    }
  }

  // ignore: unused_element
  void _showInventorySelectionDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            height: 500,
            child: Column(
              children: [
                Text(
                  'Select Items to Ship',
                  style: GoogleFonts.roboto(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Progress
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Selected: ${_shipmentItems.length}/${_currentShipment.quantity}',
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Available items list
                Expanded(
                  child: FutureBuilder<List<InventoryItemDetail>>(
                    future: _getAvailableInventoryItems(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      
                      if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return const Center(
                          child: Text('No available items for this inventory'),
                        );
                      }
                      
                      return ListView.builder(
                        itemCount: snapshot.data!.length,
                        itemBuilder: (context, index) {
                          final item = snapshot.data![index];
                          final isSelected = _shipmentItems.any((si) => 
                              si.inventoryItemId == item.id);
                          
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                color: isSelected ? const Color(0xFF4DB6AC) : Colors.grey,
                              ),
                              title: Text(item.serialNumber ?? 'No Serial'),
                              subtitle: Text('Status: ${item.status.displayName}'),
                              onTap: isSelected ? null : () => _selectInventoryItem(item),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                
                const SizedBox(height: 16),
                
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _shipmentItems.length == _currentShipment.quantity
                            ? () => _completeItemProcessing(_currentShipment.type == 'incoming')
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4DB6AC),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Complete'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<List<InventoryItemDetail>> _getAvailableInventoryItems() async {
    final response = await SupabaseConfig.client
        .from('inventory_items')
        .select('*, inventory(item_name)')
        .eq('inventory_id', _currentShipment.inventoryId!)
        .eq('status', 'in_stock');
    
    return response.map<InventoryItemDetail>((item) => 
        InventoryItemDetail.fromJson(item)).toList();
  }

  void _selectInventoryItem(InventoryItemDetail item) {
    if (_shipmentItems.length >= _currentShipment.quantity) {
      _showShipmentFullDialog();
      return;
    }
    
    final shipmentItem = ShipmentItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: item.id,
      qrCode: item.qrCode,
      barcode: null, // No barcode field in new schema
      serialNumber: item.serialNumber,
      status: 'selected',
      scannedAt: DateTime.now(),
    );
    
    setState(() {
      _shipmentItems.add(shipmentItem);
    });
  }

  Future<void> _completeItemProcessing(bool isIncoming) async {
    // Save scanned items to database before closing dialog
    await _saveScannedItemsToDatabase();
    
    if (mounted) {
      Navigator.of(context).pop(); // Close dialog and return to actions menu
    }
    
    // Don't automatically complete the shipment - let user choose from actions menu
  }

  Future<void> _saveScannedItemsToDatabase() async {
    try {
      if (_currentShipment.type == 'incoming') {
        // For incoming shipments, create new inventory_items records
        for (final item in _shipmentItems) {
          await SupabaseConfig.client
              .from('inventory_items')
              .insert({
                'inventory_id': _currentShipment.inventoryId,
                'serial_number': item.serialNumber,
                'qr_code': item.qrCode,
                'status': 'in_stock',
                'created_at': DateTime.now().toIso8601String(),
              });
        }
      } else {
        // For outgoing shipments, update existing inventory_items status to 'shipped'
        for (final item in _shipmentItems) {
          if (item.inventoryItemId != null) {
            await SupabaseConfig.client
                .from('inventory_items')
                .update({
                  'status': 'shipped',
                })
                .eq('id', item.inventoryItemId!);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save items: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      rethrow;
    }
  }

  Future<void> _completeIncomingShipment() async {
    setState(() {
      _isUpdating = true;
    });

    try {
      // Process items by their tracking type
      await _processShipmentCompletion();
      
      // Update shipment status to complete
      await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'complete');
      
      // Calculate total processed items
      int totalProcessedItems = 0;
      if (_inventoryTrackingType == 'location') {
        totalProcessedItems = _bulkProcessedQuantity;
      } else {
        totalProcessedItems = _shipmentItems.length;
      }
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(
          status: 'complete',
          items: _shipmentItems,
          processedQuantity: totalProcessedItems,
        );
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Shipment completed successfully! $totalProcessedItems items processed and added to inventory.',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 3),
          ),
        );
      }

      widget.onShipmentUpdated?.call();
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to complete shipment: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // Process shipment completion - handle both bulk and individual items
  Future<void> _processShipmentCompletion() async {
    // First, ensure all shipment items are saved to database (similar to outgoing shipments)
    await _saveIncomingShipmentItemsToDatabase();
    
    // Process each item type based on tracking method
    for (final itemData in _actualShipmentItems) {
      final itemName = itemData['itemName'] as String;
      final trackingType = itemData['trackingType'] as String;
      final totalQuantity = itemData['quantity'] as int;
      
      if (trackingType == 'location') {
        // Handle bulk/location items
        await _processBulkItemCompletion(itemName, totalQuantity);
      } else {
        // Handle individual items
        await _processIndividualItemCompletion(itemName, totalQuantity);
      }
    }
  }

  // Save all incoming shipment items to database before completing shipment
  Future<void> _saveIncomingShipmentItemsToDatabase() async {
    // Process each item type to ensure database entries exist and remove placeholders
    for (final itemData in _actualShipmentItems) {
      final itemName = itemData['itemName'] as String;
      final trackingType = itemData['trackingType'] as String;
      final totalQuantity = itemData['quantity'] as int;
      
      if (trackingType == 'location') {
        // Handle bulk items - save based on processed quantity
        await _saveIncomingBulkItemsToDatabase(itemName, totalQuantity);
      } else {
        // Handle individual items - remove placeholders and save selected items
        await _saveIncomingIndividualItemsToDatabase(itemName);
      }
    }
  }

  // Save incoming bulk items to shipment_items table
  Future<void> _saveIncomingBulkItemsToDatabase(String itemName, int totalQuantity) async {
    final progress = _processingProgress[itemName];
    if (progress == null) return;
    
    final processedQuantity = progress['processedQuantity'] as int;
    if (processedQuantity <= 0) return;

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // First, remove any existing placeholder records for this shipment and item
    await SupabaseConfig.client
        .from('shipment_items')
        .delete()
        .eq('shipment_id', _currentShipment.id)
        .eq('item_name', itemName)
        .isFilter('serial_number', null)
        .isFilter('qr_code', null);

    // Create shipment_items entry for bulk quantity
    final shipmentItemData = {
      'shipment_id': _currentShipment.id,
      'quantity': processedQuantity,
      'item_name': itemName,
      'inventory_number': inventoryItem.inventoryNumber,
      'original_inventory_id': inventoryItem.id,
      'created_at': DateTime.now().toIso8601String(),
    };

    await SupabaseConfig.client
        .from('shipment_items')
        .insert(shipmentItemData);
  }

  // Save incoming individual items to shipment_items table and remove placeholders
  Future<void> _saveIncomingIndividualItemsToDatabase(String itemName) async {
    // Get all shipment items for this item name (locally stored items with QR codes)
    final itemsForThisType = _shipmentItems.where((item) => 
      item.qrCode != null || item.serialNumber != null
    ).toList();

    if (itemsForThisType.isEmpty) return;

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // First, remove any existing placeholder records for this shipment and item
    await SupabaseConfig.client
        .from('shipment_items')
        .delete()
        .eq('shipment_id', _currentShipment.id)
        .eq('item_name', itemName)
        .isFilter('serial_number', null)
        .isFilter('qr_code', null);

    // Now create new records with the actual data for each individual item
    for (final shipmentItem in itemsForThisType) {
      // Create shipment_items entry with QR code/serial number
      final shipmentItemData = {
        'shipment_id': _currentShipment.id,
        'quantity': 1,
        'item_name': itemName,
        'inventory_number': inventoryItem.inventoryNumber,
        'serial_number': shipmentItem.serialNumber,
        'qr_code': shipmentItem.qrCode,
        'original_inventory_id': inventoryItem.id,
        'created_at': DateTime.now().toIso8601String(),
      };

      await SupabaseConfig.client
          .from('shipment_items')
          .insert(shipmentItemData);
    }
  }

  // Process bulk item completion
  Future<void> _processBulkItemCompletion(String itemName, int totalQuantity) async {
    final progress = _processingProgress[itemName];
    if (progress == null) return;
    
    final processedQuantity = progress['processedQuantity'] as int;
    if (processedQuantity <= 0) return;

    // Check if this shipment is already complete to prevent double processing
    if (_currentShipment.status == 'complete') {
      // If the shipment is already marked as complete, don't update inventory again
      // This prevents double-adding inventory when re-completing an already complete shipment
      return;
    }

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // Update the inventory stock for bulk items
    await _inventoryService.updateInventoryStock(
      inventoryId: inventoryItem.id,
      quantityChange: processedQuantity,
      operation: 'add',
    );
  }

  // Process individual item completion
  Future<void> _processIndividualItemCompletion(String itemName, int totalQuantity) async {
    // Get all shipment items for this item name (locally stored items)
    final itemsForThisType = _shipmentItems.where((item) => 
      item.qrCode != null || item.serialNumber != null
    ).toList();

    if (itemsForThisType.isEmpty) return;

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // Process each individual item - create inventory_items entries only
    // (shipment_items entries were already created in _saveIncomingShipmentItemsToDatabase)
    for (final shipmentItem in itemsForThisType) {
      await _createInventoryItemFromShipment(shipmentItem, inventoryItem, itemName);
    }
  }

  // Create inventory item from shipment item (for incoming shipments)
  Future<void> _createInventoryItemFromShipment(ShipmentItem shipmentItem, InventoryItem inventoryItem, String itemName) async {
    try {
      // Create corresponding inventory_items entry using the service
      final inventoryDetailService = InventoryItemDetailService();
      final createdItem = await inventoryDetailService.createItem(
        inventoryId: inventoryItem.id,
        serialNumber: shipmentItem.serialNumber,
        qrCode: null, // Let the service generate proper QR code format
        status: ItemStatus.inStock,
      );

      // Update the local shipment item with the proper QR code
      final index = _shipmentItems.indexOf(shipmentItem);
      if (index != -1) {
        _shipmentItems[index] = ShipmentItem(
          id: shipmentItem.id,
          shipmentId: shipmentItem.shipmentId,
          inventoryItemId: createdItem.id,
          qrCode: createdItem.qrCode, // Use the properly generated QR code
          serialNumber: createdItem.serialNumber,
          status: 'processed',
          scannedAt: shipmentItem.scannedAt,
          manuallyAdded: shipmentItem.manuallyAdded,
        );
      }

    } catch (e) {
      throw Exception('Failed to create inventory item for ${shipmentItem.qrCode}: $e');
    }
  }

  Future<void> _completeOutgoingShipment() async {
    setState(() {
      _isUpdating = true;
    });

    try {
      // Process items by their tracking type (similar to incoming but for outgoing)
      await _processOutgoingShipmentCompletion();
      
      // Update shipment status to in_transit (items are leaving)
      await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'in_transit');
      
      // Calculate total processed items
      int totalProcessedItems = 0;
      for (final item in _actualShipmentItems) {
        final itemName = item['itemName'] as String;
        final trackingType = item['trackingType'] as String;
        
        if (trackingType == 'location') {
          final progress = _processingProgress[itemName] ?? {'processedQuantity': 0};
          totalProcessedItems += progress['processedQuantity'] as int;
        } else {
          // For individual items, count selected items
          totalProcessedItems += _shipmentItems.length;
        }
      }
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(
          status: 'in_transit',
          items: _shipmentItems,
          processedQuantity: totalProcessedItems,
        );
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Outgoing shipment completed! $totalProcessedItems items removed from inventory and marked as shipped.',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 3),
          ),
        );
      }

      widget.onShipmentUpdated?.call();
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to complete outgoing shipment: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // Process outgoing shipment completion - handle both bulk and individual items
  Future<void> _processOutgoingShipmentCompletion() async {
    // First, ensure all shipment items are saved to database with QR codes
    await _saveShipmentItemsToDatabase();
    
    // Process each item type based on tracking method
    for (final itemData in _actualShipmentItems) {
      final itemName = itemData['itemName'] as String;
      final trackingType = itemData['trackingType'] as String;
      final totalQuantity = itemData['quantity'] as int;
      
      if (trackingType == 'location') {
        // Handle bulk/location items
        await _processOutgoingBulkItemCompletion(itemName, totalQuantity);
      } else {
        // Handle individual items - update individual inventory items
        await _processOutgoingIndividualItemCompletion(itemName, totalQuantity);
      }
    }
  }

  // Save all shipment items to database before completing shipment
  Future<void> _saveShipmentItemsToDatabase() async {
    // Process each item type to ensure database entries exist
    for (final itemData in _actualShipmentItems) {
      final itemName = itemData['itemName'] as String;
      final trackingType = itemData['trackingType'] as String;
      final totalQuantity = itemData['quantity'] as int;
      
      if (trackingType == 'location') {
        // Handle bulk items - save based on processed quantity
        await _saveBulkItemsToDatabase(itemName, totalQuantity);
      } else {
        // Handle individual items - save selected items
        await _saveIndividualItemsToDatabase(itemName);
      }
    }
  }

  // Save bulk items to shipment_items table
  Future<void> _saveBulkItemsToDatabase(String itemName, int totalQuantity) async {
    final progress = _processingProgress[itemName];
    if (progress == null) return;
    
    final processedQuantity = progress['processedQuantity'] as int;
    if (processedQuantity <= 0) return;

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // Create shipment_items entry for bulk quantity
    final shipmentItemData = {
      'shipment_id': _currentShipment.id,
      'quantity': processedQuantity,
      'item_name': itemName,
      'inventory_number': inventoryItem.inventoryNumber,
      'original_inventory_id': inventoryItem.id,
      'created_at': DateTime.now().toIso8601String(),
    };

    await SupabaseConfig.client
        .from('shipment_items')
        .insert(shipmentItemData);
  }

  // Save individual items to shipment_items table with QR codes
  Future<void> _saveIndividualItemsToDatabase(String itemName) async {
    // Get all selected shipment items for this item type
    final itemsForThisType = _shipmentItems.where((item) => 
      (item.qrCode != null || item.serialNumber != null) && 
      (item.status == 'selected')
    ).toList();

    if (itemsForThisType.isEmpty) return;

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // First, remove any existing placeholder records for this shipment and item
    await SupabaseConfig.client
        .from('shipment_items')
        .delete()
        .eq('shipment_id', _currentShipment.id)
        .eq('item_name', itemName)
        .isFilter('serial_number', null)
        .isFilter('qr_code', null);

    // Now create new records with the actual data
    for (final shipmentItem in itemsForThisType) {
      // Create shipment_items entry with QR code
      final shipmentItemData = {
        'shipment_id': _currentShipment.id,
        'quantity': 1,
        'item_name': itemName,
        'inventory_number': inventoryItem.inventoryNumber,
        'serial_number': shipmentItem.serialNumber,
        'qr_code': shipmentItem.qrCode,
        'original_inventory_id': inventoryItem.id,
        'created_at': DateTime.now().toIso8601String(),
      };

      final shipmentItemResponse = await SupabaseConfig.client
          .from('shipment_items')
          .insert(shipmentItemData)
          .select()
          .single();

      // Update the local shipment item with the database ID
      final index = _shipmentItems.indexOf(shipmentItem);
      if (index != -1) {
        _shipmentItems[index] = ShipmentItem(
          id: shipmentItemResponse['id'] as String,
          shipmentId: shipmentItem.shipmentId,
          qrCode: shipmentItem.qrCode,
          serialNumber: shipmentItem.serialNumber,
          status: 'selected',
          manuallyAdded: shipmentItem.manuallyAdded,
        );
      }
    }
  }

  // Process bulk item completion for outgoing shipments
  Future<void> _processOutgoingBulkItemCompletion(String itemName, int totalQuantity) async {
    final progress = _processingProgress[itemName];
    if (progress == null) return;
    
    final processedQuantity = progress['processedQuantity'] as int;
    if (processedQuantity <= 0) return;

    // Check if this shipment is already complete to prevent double processing
    if (_currentShipment.status == 'complete') {
      // If the shipment is already marked as complete, don't update inventory again
      // This prevents double-subtracting inventory when re-completing an already complete shipment
      return;
    }

    // Find the inventory item for this item name
    final inventoryItems = await _inventoryService.getInventoryItems();
    final inventoryItem = inventoryItems.firstWhere(
      (item) => item.itemName == itemName,
      orElse: () => throw Exception('Inventory item not found for $itemName'),
    );

    // Subtract the inventory stock for outgoing bulk items
    await _inventoryService.updateInventoryStock(
      inventoryId: inventoryItem.id,
      quantityChange: processedQuantity,
      operation: 'subtract', // Remove items from inventory for outgoing shipment
    );
  }

  // Process individual item completion for outgoing shipments - delete from inventory
  Future<void> _processOutgoingIndividualItemCompletion(String itemName, int totalQuantity) async {
    // Get all selected shipment items for this item type
    final itemsForThisType = _shipmentItems.where((item) => 
      (item.qrCode != null || item.serialNumber != null) && 
      (item.status == 'selected')
    ).toList();

    if (itemsForThisType.isEmpty) return;

    // For outgoing individual items, delete them from inventory_items table
    // since they are physically leaving the inventory
    for (final shipmentItem in itemsForThisType) {
      if (shipmentItem.qrCode != null) {
        // Delete the individual item from inventory_items table
        await SupabaseConfig.client
            .from('inventory_items')
            .delete()
            .eq('qr_code', shipmentItem.qrCode!);
      }
      
      // Update local shipment item status
      final index = _shipmentItems.indexOf(shipmentItem);
      if (index != -1) {
        _shipmentItems[index] = ShipmentItem(
          id: shipmentItem.id,
          shipmentId: shipmentItem.shipmentId,
          qrCode: shipmentItem.qrCode,
          serialNumber: shipmentItem.serialNumber,
          status: 'shipped',
          manuallyAdded: shipmentItem.manuallyAdded,
        );
      }
    }

    // Note: For individual items (per_item tracking), we don't need to manually
    // update the main inventory quantity because the system automatically
    // calculates the quantity based on the number of inventory_items records.
    // Since we've already deleted the individual records above, the main
    // inventory count will be automatically updated when queried.
  }

  // Create outgoing shipment item and update inventory item status to shipped
  // ignore: unused_element
  Future<void> _createOutgoingShipmentItemInDatabase(ShipmentItem shipmentItem, InventoryItem inventoryItem, String itemName) async {
    try {
      // 1. First create the shipment_items entry
      final shipmentItemData = {
        'shipment_id': _currentShipment.id,
        'quantity': 1,
        'item_name': itemName,
        'inventory_number': inventoryItem.inventoryNumber,
        'serial_number': shipmentItem.serialNumber,
        'qr_code': shipmentItem.qrCode,
        'original_inventory_id': inventoryItem.id,
        'created_at': DateTime.now().toIso8601String(),
      };

      final shipmentItemResponse = await SupabaseConfig.client
          .from('shipment_items')
          .insert(shipmentItemData)
          .select()
          .single();

      // 2. Delete corresponding inventory_items (they're leaving the inventory)
      if (shipmentItem.qrCode != null) {
        await SupabaseConfig.client
            .from('inventory_items')
            .delete()
            .eq('qr_code', shipmentItem.qrCode!);
      }

      // 3. Update the local shipment item with the database ID
      final index = _shipmentItems.indexOf(shipmentItem);
      if (index != -1) {
        _shipmentItems[index] = ShipmentItem(
          id: shipmentItemResponse['id'] as String,
          shipmentId: shipmentItem.shipmentId,
          qrCode: shipmentItem.qrCode,
          serialNumber: shipmentItem.serialNumber,
          status: 'shipped',
          manuallyAdded: shipmentItem.manuallyAdded,
        );
      }

    } catch (e) {
      throw Exception('Failed to create outgoing database entries for item ${shipmentItem.qrCode}: $e');
    }
  }

  // ignore: unused_element
  void _showInvalidItemDialog(String code) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Invalid Item'),
          content: Text('The scanned item ($code) is not for this shipment type.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _showAlreadyScannedDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Already Scanned'),
          content: const Text('This item has already been scanned.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _showShipmentFullDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Shipment Full'),
          content: const Text('All items for this shipment have been processed.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _showConfirmationDialog(String title, String message, String confirmText) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            title,
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0D47A1),
            ),
          ),
          content: Text(
            message,
            style: GoogleFonts.roboto(
              fontSize: 14,
              color: Colors.grey.shade600,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                confirmText,
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  // Simple bulk add method with confirmation
  // ignore: unused_element
  void _addBulkItem() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Add Item',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Add one item to the shipment?',
            style: GoogleFonts.roboto(
              fontSize: 14,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Add',
                style: GoogleFonts.roboto(),
              ),
            ),
          ],
        );
      },
    );
    
    if (confirmed == true) {
      setState(() {
        _bulkProcessedQuantity++;
      });
    }
  }

  // Bulk remove method with confirmation
  // ignore: unused_element
  void _removeBulkItem() async {
    if (_bulkProcessedQuantity <= 0) return;
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Remove Item',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Remove one item from the shipment?',
            style: GoogleFonts.roboto(
              fontSize: 14,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFA726),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Remove',
                style: GoogleFonts.roboto(),
              ),
            ),
          ],
        );
      },
    );
    
    if (confirmed == true) {
      setState(() {
        _bulkProcessedQuantity--;
      });
    }
  }

  // Bulk add multiple items method
  // ignore: unused_element
  void _showBulkAddDialog() async {
    final TextEditingController quantityController = TextEditingController();
    final int remainingItems = _currentShipment.quantity - _bulkProcessedQuantity;
    
    if (remainingItems <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Shipment is already complete!'),
          backgroundColor: Color(0xFFFFA726),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final result = await showDialog<int>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Bulk Add Items',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How many items would you like to add?',
                style: GoogleFonts.roboto(fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                'Remaining: $remainingItems items',
                style: GoogleFonts.roboto(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  hintText: 'Enter quantity (1-$remainingItems)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF4DB6AC)),
                  ),
                ),
                onSubmitted: (value) {
                  final quantity = int.tryParse(value);
                  if (quantity != null && quantity > 0 && quantity <= remainingItems) {
                    Navigator.of(context).pop(quantity);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final quantity = int.tryParse(quantityController.text);
                if (quantity == null || quantity <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid quantity'),
                      backgroundColor: Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                if (quantity > remainingItems) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Cannot add more than $remainingItems items'),
                      backgroundColor: const Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                Navigator.of(context).pop(quantity);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Add Items',
                style: GoogleFonts.roboto(),
              ),
            ),
          ],
        );
      },
    );

    if (result != null && result > 0) {
      setState(() {
        _bulkProcessedQuantity += result;
        // Ensure we don't exceed the shipment quantity
        if (_bulkProcessedQuantity > _currentShipment.quantity) {
          _bulkProcessedQuantity = _currentShipment.quantity;
        }
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added $result items to shipment'),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // ignore: unused_element
  void _showBulkRemoveDialog() async {
    final TextEditingController quantityController = TextEditingController();
    final int currentItems = _bulkProcessedQuantity;
    
    if (currentItems <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No items to remove!'),
          backgroundColor: Color(0xFFFFA726),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final result = await showDialog<int>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Bulk Remove Items',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How many items would you like to remove?',
                style: GoogleFonts.roboto(fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                'Current: $currentItems items',
                style: GoogleFonts.roboto(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  hintText: 'Enter quantity (1-$currentItems)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFFFA726)),
                  ),
                ),
                onSubmitted: (value) {
                  final quantity = int.tryParse(value);
                  if (quantity != null && quantity > 0 && quantity <= currentItems) {
                    Navigator.of(context).pop(quantity);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final quantity = int.tryParse(quantityController.text);
                if (quantity == null || quantity <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid quantity'),
                      backgroundColor: Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                if (quantity > currentItems) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Cannot remove more than $currentItems items'),
                      backgroundColor: const Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                Navigator.of(context).pop(quantity);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFA726),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Remove',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (result != null && result > 0) {
      setState(() {
        _isUpdating = true;
      });

      try {
        setState(() {
          _bulkProcessedQuantity = (_bulkProcessedQuantity - result).clamp(0, _currentShipment.quantity);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Removed $result item${result > 1 ? 's' : ''} from shipment'),
              backgroundColor: const Color(0xFF4DB6AC),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } catch (e) {
        debugPrint('Error removing bulk items: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to remove items. Please try again.'),
              backgroundColor: Color(0xFFFFA726),
            ),
          );
        }
      } finally {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  // ================== ITEM-SPECIFIC PROCESSING METHODS ==================
  
  // Add bulk item for a specific item (tracks progress per item)
  void _addBulkItemForSpecificItem(String itemName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Add $itemName',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Add one $itemName to the shipment?',
            style: GoogleFonts.roboto(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('Cancel', style: GoogleFonts.roboto(color: Colors.grey[600])),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text('Add', style: GoogleFonts.roboto()),
            ),
          ],
        );
      },
    );
    
    if (confirmed == true) {
      setState(() {
        _isUpdating = true;
        // Update progress for this specific item
        final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
        final newProcessedQuantity = (currentProgress['processedQuantity'] as int) + 1;
        
        // Find total quantity for this item
        final itemData = _actualShipmentItems.firstWhere(
          (item) => item['itemName'] == itemName,
          orElse: () => {'quantity': 1},
        );
        final totalQuantity = itemData['quantity'] as int;
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity,
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        // Also update the global bulk counter for compatibility
        _bulkProcessedQuantity = _processingProgress.values
            .fold(0, (sum, progress) => sum + (progress['processedQuantity'] as int));
        
        _isUpdating = false;
      });
    }
  }

  // Show bulk add dialog for a specific item
  void _showBulkAddDialogForSpecificItem(String itemName) async {
    final TextEditingController quantityController = TextEditingController();
    
    // Find total quantity and current progress for this item
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final processedQuantity = currentProgress['processedQuantity'] as int;
    final remainingItems = totalQuantity - processedQuantity;
    
    if (remainingItems <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$itemName is already complete!'),
          backgroundColor: const Color(0xFFFFA726),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    
    final result = await showDialog<int>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Bulk Add $itemName',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How many $itemName items would you like to add?',
                style: GoogleFonts.roboto(fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                'Remaining: $remainingItems items',
                style: GoogleFonts.roboto(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  hintText: 'Enter quantity (1-$remainingItems)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(
                      color: Color(0xFF4DB6AC),
                      width: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text('Cancel', style: GoogleFonts.roboto(color: Colors.grey[600])),
            ),
            ElevatedButton(
              onPressed: () {
                final quantityText = quantityController.text.trim();
                if (quantityText.isEmpty) {
                  Navigator.of(context).pop(1); // Default to 1
                  return;
                }
                
                final quantity = int.tryParse(quantityText);
                if (quantity == null || quantity <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid quantity'),
                      backgroundColor: Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                
                if (quantity > remainingItems) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Cannot add more than $remainingItems items'),
                      backgroundColor: const Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                
                Navigator.of(context).pop(quantity);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text('Add Items', style: GoogleFonts.roboto()),
            ),
          ],
        );
      },
    );
    
    if (result != null && result > 0) {
      setState(() {
        _isUpdating = true;
        // Update progress for this specific item
        final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
        final newProcessedQuantity = (currentProgress['processedQuantity'] as int) + result;
        
        // Find total quantity for this item
        final itemData = _actualShipmentItems.firstWhere(
          (item) => item['itemName'] == itemName,
          orElse: () => {'quantity': 1},
        );
        final totalQuantity = itemData['quantity'] as int;
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity.clamp(0, totalQuantity),
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        // Also update the global bulk counter for compatibility
        _bulkProcessedQuantity = _processingProgress.values
            .fold(0, (sum, progress) => sum + (progress['processedQuantity'] as int));
        
        _isUpdating = false;
      });
    }
  }

  // Remove single bulk item for a specific item
  void _removeBulkItemForSpecificItem(String itemName) async {
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final processedQuantity = currentProgress['processedQuantity'] as int;
    
    if (processedQuantity <= 0) return;
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Remove Item',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Remove one item from $itemName?',
            style: GoogleFonts.roboto(
              fontSize: 14,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFA726),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Remove',
                style: GoogleFonts.roboto(),
              ),
            ),
          ],
        );
      },
    );
    
    if (confirmed == true) {
      setState(() {
        // Find total quantity for this item
        final itemData = _actualShipmentItems.firstWhere(
          (item) => item['itemName'] == itemName,
          orElse: () => {'quantity': 1},
        );
        final totalQuantity = itemData['quantity'] as int;
        
        final newProcessedQuantity = (processedQuantity - 1).clamp(0, totalQuantity);
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity,
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        // Also update the global bulk counter for compatibility
        _bulkProcessedQuantity = _processingProgress.values
            .fold(0, (sum, progress) => sum + (progress['processedQuantity'] as int));
      });
    }
  }

  // Show bulk remove dialog for a specific item
  void _showBulkRemoveDialogForSpecificItem(String itemName) async {
    final TextEditingController quantityController = TextEditingController();
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final currentItems = currentProgress['processedQuantity'] as int;
    
    if (currentItems <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No items to remove from $itemName!'),
          backgroundColor: const Color(0xFFFFA726),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final result = await showDialog<int>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Bulk Remove Items',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How many items would you like to remove from $itemName?',
                style: GoogleFonts.roboto(fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                'Current: $currentItems items',
                style: GoogleFonts.roboto(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  hintText: 'Enter quantity (1-$currentItems)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFFFA726)),
                  ),
                ),
                onSubmitted: (value) {
                  final quantity = int.tryParse(value);
                  if (quantity != null && quantity > 0 && quantity <= currentItems) {
                    Navigator.of(context).pop(quantity);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final quantity = int.tryParse(quantityController.text);
                if (quantity == null || quantity <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid quantity'),
                      backgroundColor: Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                if (quantity > currentItems) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Cannot remove more than $currentItems items'),
                      backgroundColor: const Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                Navigator.of(context).pop(quantity);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFA726),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Remove',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (result != null && result > 0) {
      setState(() {
        _isUpdating = true;
      });

      try {
        setState(() {
          // Find total quantity for this item
          final itemData = _actualShipmentItems.firstWhere(
            (item) => item['itemName'] == itemName,
            orElse: () => {'quantity': 1},
          );
          final totalQuantity = itemData['quantity'] as int;
          
          final newProcessedQuantity = (currentItems - result).clamp(0, totalQuantity);
          
          _processingProgress[itemName] = {
            'processedQuantity': newProcessedQuantity,
            'isComplete': newProcessedQuantity >= totalQuantity,
          };
          
          // Also update the global bulk counter for compatibility
          _bulkProcessedQuantity = _processingProgress.values
              .fold(0, (sum, progress) => sum + (progress['processedQuantity'] as int));
          
          _isUpdating = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Removed $result item${result > 1 ? 's' : ''} from $itemName'),
              backgroundColor: const Color(0xFF4DB6AC),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } catch (e) {
        setState(() {
          _isUpdating = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error removing items: $e'),
              backgroundColor: const Color(0xFFFFA726),
            ),
          );
        }
      }
    }
  }

  // Start item scanning for a specific item
  Future<void> _startItemScanning(String itemName) async {
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => QRScannerScreen(
            isShipmentMode: true,
            isIncomingShipment: true,
            onItemScanned: (scannedCode) async {
              Navigator.of(context).pop();
              _showScannedCodeDialogForItem(scannedCode, itemName);
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error starting scanner: $e'),
            backgroundColor: const Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Start item scanning for outgoing shipments (specific item)
  Future<void> _startOutgoingItemScanning(String itemName) async {
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => QRScannerScreen(
            isShipmentMode: true,
            isIncomingShipment: false, // This is for outgoing shipments
            onItemScanned: (scannedCode) async {
              Navigator.of(context).pop();
              _processOutgoingScannedItem(scannedCode, itemName);
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error starting scanner: $e'),
            backgroundColor: const Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Process scanned QR item for outgoing shipments
  void _processOutgoingScannedItem(String scannedCode, String itemName) async {
    // Check if this specific item is already complete
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    final processedQuantity = currentProgress['processedQuantity'] as int;
    
    if (processedQuantity >= totalQuantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$itemName is already complete'),
          backgroundColor: const Color(0xFFFFA726),
        ),
      );
      return;
    }

    try {
      // For outgoing shipments, we're selecting an existing item by QR code
      // First, find which inventory item this QR code belongs to
      final qrCodeResponse = await SupabaseConfig.client
          .from('inventory_items')
          .select('*, inventory:inventory_id(*)')
          .eq('qr_code', scannedCode)
          .eq('status', 'in_stock') // Only available items
          .maybeSingle();

      if (qrCodeResponse == null) {
        // More detailed error checking
        final anyQrMatch = await SupabaseConfig.client
            .from('inventory_items')
            .select('qr_code, inventory_id, status')
            .eq('qr_code', scannedCode)
            .maybeSingle();
            
        if (anyQrMatch == null) {
          // Debug: Let's see what QR codes actually exist in the database
          final allQrCodes = await SupabaseConfig.client
              .from('inventory_items')
              .select('qr_code, status, inventory_id')
              .limit(10);
              
          debugPrint('Available QR codes in database:');
          for (final item in allQrCodes) {
            debugPrint('  QR: ${item['qr_code']}, Status: ${item['status']}, InventoryID: ${item['inventory_id']}');
          }
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('QR code "$scannedCode" not found in any inventory items. Check debug console for available QR codes.'),
                backgroundColor: const Color(0xFFFFA726),
              ),
            );
          }
        } else {
          final status = anyQrMatch['status'] ?? 'unknown';
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('QR code found but status is "$status" (need "in_stock")'),
                backgroundColor: const Color(0xFFFFA726),
              ),
            );
          }
        }
        return;
      }

      // Get the inventory item this QR code belongs to
      final inventoryData = qrCodeResponse['inventory'];
      if (inventoryData == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('QR code found but no inventory item associated'),
              backgroundColor: const Color(0xFFFFA726),
            ),
          );
        }
        return;
      }

      final scannedItemName = inventoryData['item_name'] as String;
      
      // Check if this item name matches what the shipment expects
      if (scannedItemName != itemName) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Scanned item "$scannedItemName" does not match expected item "$itemName"'),
              backgroundColor: const Color(0xFFFFA726),
            ),
          );
        }
        return;
      }

      // Check for duplicates - item already added to this shipment
      final isDuplicate = _shipmentItems.any((item) => 
        item.qrCode != null && item.qrCode == scannedCode
      );

      if (isDuplicate) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'This item has already been scanned for this shipment',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      // Create local ShipmentItem for the selected inventory item
      final newShipmentItem = ShipmentItem(
        id: 'temp-${DateTime.now().millisecondsSinceEpoch}',
        shipmentId: _currentShipment.id,
        qrCode: scannedCode,
        status: 'selected',
        manuallyAdded: false,
      );
      
      setState(() {
        _shipmentItems.add(newShipmentItem);
        
        // Update progress tracking for this item
        final newProcessedQuantity = processedQuantity + 1;
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity.clamp(0, totalQuantity),
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
      });
      
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error processing scanned item: $e'),
            backgroundColor: const Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Add manual item for a specific item
  void _addManualItemForSpecificItem(String itemName) async {
    // Check if this specific item is already complete
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    final processedQuantity = currentProgress['processedQuantity'] as int;
    
    if (processedQuantity >= totalQuantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$itemName is already complete'),
          backgroundColor: const Color(0xFFFFA726),
        ),
      );
      return;
    }
    
    // For incoming shipments, create new items rather than selecting existing ones
    if (_currentShipment.type == 'incoming') {
      _addIncomingManualItemForSpecificItem(itemName);
    } else {
      // For outgoing shipments, select from existing inventory
      _addOutgoingManualItemForSpecificItem(itemName);
    }
  }

  // Add manual item for incoming shipment - creates new item
  void _addIncomingManualItemForSpecificItem(String itemName) async {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(
                Icons.add_circle_outline,
                color: const Color(0xFF4DB6AC),
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                'Add $itemName Manually',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add a new $itemName to this incoming shipment? A unique QR code will be generated automatically.',
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: const Color(0xFF4DB6AC),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This will create a new $itemName with a system-generated QR code',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _performManualItemAddForSpecificItem(itemName);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'Create Item',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Add manual item for outgoing shipment - selects from existing inventory
  void _addOutgoingManualItemForSpecificItem(String itemName) async {
    try {
      // Get the inventory item for this item name
      final inventoryItems = await _inventoryService.getInventoryItems();
      final inventoryItem = inventoryItems.firstWhere(
        (item) => item.itemName == itemName,
        orElse: () => throw Exception('Inventory item not found for $itemName'),
      );
      
      // Navigate to individual items selection page
      if (mounted) {
        final selectedItemId = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (context) => individual_pages.IndividualItemsPage(
              inventoryItem: inventoryItem,
              isSelectionMode: true,
              alreadySelectedItems: _shipmentItems
                  .where((item) => item.qrCode != null || item.serialNumber != null)
                  .map((item) => item.serialNumber ?? item.qrCode ?? '')
                .where((code) => code.isNotEmpty)
                .toList(),
          ),
        ),
      );
      
        if (selectedItemId != null) {
          _addSelectedIndividualItem(selectedItemId, itemName);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error opening item selection: $e'),
            backgroundColor: const Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Perform manual item creation for specific item (incoming shipments)
  void _performManualItemAddForSpecificItem(String itemName) async {
    setState(() {
      _isUpdating = true;
    });

    try {
      // Find the inventory item for this item name to validate it exists
      final inventoryItems = await _inventoryService.getInventoryItems();
      final _ = inventoryItems.firstWhere(
        (item) => item.itemName == itemName,
        orElse: () => throw Exception('Inventory item not found for $itemName'),
      );

      // Generate unique QR code with varied prefix  
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final randomComponent = DateTime.now().microsecondsSinceEpoch % 1000000;
      final sequence = _shipmentItems.length + 1;
      final shipmentPrefix = _currentShipment.id.substring(0, 8);
      final newQRCode = '$shipmentPrefix-$timestamp-$randomComponent-$sequence';
      
      // Generate proper serial number using the new service
      final inventoryDetailService = InventoryItemDetailService();
      final serialNumber = inventoryDetailService.generateSerialNumber();
      
      // Create local ShipmentItem (will be saved to database when shipment is completed)
      final newShipmentItem = ShipmentItem(
        id: 'temp-${DateTime.now().millisecondsSinceEpoch}', // Temporary ID for local state
        shipmentId: _currentShipment.id,
        qrCode: newQRCode,
        serialNumber: serialNumber, // Add the generated serial number
        status: 'manual',
        manuallyAdded: true,
      );
      
      setState(() {
        _shipmentItems.add(newShipmentItem);
        
        // Update progress tracking for this item
        final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
        final itemData = _actualShipmentItems.firstWhere(
          (item) => item['itemName'] == itemName,
          orElse: () => {'quantity': 1},
        );
        final totalQuantity = itemData['quantity'] as int;
        final newProcessedQuantity = (currentProgress['processedQuantity'] as int) + 1;
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity.clamp(0, totalQuantity),
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        _isUpdating = false;
      });
      
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Error adding item: $e'),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
  
  // Add selected individual item to shipment
  void _addSelectedIndividualItem(String selectedItemId, String itemName) async {
    setState(() {
      _isUpdating = true;
    });
    
    try {
      // Get the selected individual item details
      final detailService = InventoryItemDetailService();
      final inventoryItems = await _inventoryService.getInventoryItems();
      final inventoryItem = inventoryItems.firstWhere(
        (item) => item.itemName == itemName,
        orElse: () => throw Exception('Inventory item not found for $itemName'),
      );
      
      final individualItems = await detailService.getItemsForInventory(inventoryItem.id);
      final selectedItem = individualItems.firstWhere(
        (item) => item.id == selectedItemId,
        orElse: () => throw Exception('Selected item not found'),
      );

      // Check for duplicates by QR code or serial number
      final isDuplicate = _shipmentItems.any((item) => 
        (item.qrCode != null && item.qrCode == selectedItem.qrCode) ||
        (item.serialNumber != null && item.serialNumber == selectedItem.serialNumber)
      );

      if (isDuplicate) {
        setState(() {
          _isUpdating = false;
        });
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'This item has already been added to the shipment',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      // Create local ShipmentItem (will be saved to database when shipment is completed)
      final newShipmentItem = ShipmentItem(
        id: 'temp-${DateTime.now().millisecondsSinceEpoch}', // Temporary ID for local state
        shipmentId: _currentShipment.id,
        serialNumber: selectedItem.serialNumber,
        qrCode: selectedItem.qrCode,
        status: 'selected',
        manuallyAdded: true,
      );
      
      // Add to local list
      _shipmentItems.add(newShipmentItem);
      
      // Update progress tracking for this item
      final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final itemData = _actualShipmentItems.firstWhere(
        (item) => item['itemName'] == itemName,
        orElse: () => {'quantity': 1},
      );
      final totalQuantity = itemData['quantity'] as int;
      final newProcessedQuantity = (currentProgress['processedQuantity'] as int) + 1;
      
      _processingProgress[itemName] = {
        'processedQuantity': newProcessedQuantity.clamp(0, totalQuantity),
        'isComplete': newProcessedQuantity >= totalQuantity,
      };
      
      setState(() {
        _isUpdating = false;
      });
      
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error adding item: $e'),
            backgroundColor: const Color(0xFFFFA726),
          ),
        );
      }
    }
  }

  // Helper method to handle scanned code for specific item
  void _showScannedCodeDialogForItem(String scannedCode, String itemName) async {
    // Check if this specific item is already complete
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    final processedQuantity = currentProgress['processedQuantity'] as int;
    
    if (processedQuantity >= totalQuantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$itemName is already complete (${processedQuantity}/${totalQuantity})'),
          backgroundColor: const Color(0xFFFFA726),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    
    // Check for duplicates in already scanned codes (check original codes, not generated ones)
    if (_processedOriginalCodes.contains(scannedCode)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('This code has already been scanned for this shipment'),
              ),
            ],
          ),
          backgroundColor: const Color(0xFFFFA726),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    
    if (!mounted) return;

    // Show the scanned code dialog with confirmation
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(
                Icons.qr_code_scanner,
                color: const Color(0xFF4DB6AC),
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                'QR Code Scanned',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'External QR code detected for $itemName. Would you like to add this item to the shipment with a new system-generated QR code?',
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scanned Code:',
                      style: GoogleFonts.roboto(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scannedCode,
                      style: GoogleFonts.robotoMono(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF0D47A1),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: const Color(0xFF4DB6AC),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'A new QR code will be generated to match your system format',
                              style: GoogleFonts.roboto(
                                fontSize: 11,
                                color: const Color(0xFF0D47A1),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _addScannedItemWithNewCodeForSpecificItem(scannedCode, itemName);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'Add to Shipment',
                style: GoogleFonts.roboto(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Add scanned item with new system-generated QR code for specific item
  void _addScannedItemWithNewCodeForSpecificItem(String originalCode, String itemName) async {
    setState(() {
      _isUpdating = true;
    });

    try {
      // Find the inventory item for this item name to validate it exists
      final inventoryItems = await _inventoryService.getInventoryItems();
      final _ = inventoryItems.firstWhere(
        (item) => item.itemName == itemName,
        orElse: () => throw Exception('Inventory item not found for $itemName'),
      );

      // Generate unique QR code with varied prefix
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final randomComponent = DateTime.now().microsecondsSinceEpoch % 1000000;
      final sequence = _shipmentItems.length + 1;
      final shipmentPrefix = _currentShipment.id.substring(0, 8);
      final newQRCode = '$shipmentPrefix-$timestamp-$randomComponent-$sequence';
      
      // Create local ShipmentItem (will be saved to database when shipment is completed)
      final newShipmentItem = ShipmentItem(
        id: 'temp-${DateTime.now().millisecondsSinceEpoch}', // Temporary ID for local state
        shipmentId: _currentShipment.id,
        qrCode: newQRCode,
        serialNumber: originalCode, // Store original scanned code as serial number for traceability
        status: 'scanned',
        scannedAt: DateTime.now(),
        manuallyAdded: false,
      );
      
      setState(() {
        _shipmentItems.add(newShipmentItem);
        _processedOriginalCodes.add(originalCode); // Track original code to prevent duplicates
        
        // Update progress tracking for this item
        final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
        final itemData = _actualShipmentItems.firstWhere(
          (item) => item['itemName'] == itemName,
          orElse: () => {'quantity': 1},
        );
        final totalQuantity = itemData['quantity'] as int;
        final newProcessedQuantity = (currentProgress['processedQuantity'] as int) + 1;
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity.clamp(0, totalQuantity),
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        _isUpdating = false;
      });
      
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Error adding item: $e'),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFFFA726),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // Helper method to check if all items are complete
  bool _areAllItemsComplete() {
    if (_actualShipmentItems.isEmpty) {
      return false;
    }
    
    // Check each item in the actual shipment items
    for (final item in _actualShipmentItems) {
      final itemName = item['itemName'] as String;
      final totalQuantity = item['quantity'] as int;
      final trackingType = item['trackingType'] as String;
      
      if (trackingType == 'location') {
        // For bulk items, check the progress tracking
        final progress = _processingProgress[itemName];
        if (progress == null || !(progress['isComplete'] as bool)) {
          return false;
        }
      } else {
        // For individual items, count all processed items for this shipment
        // (since ShipmentItem doesn't have itemName, we count all scanned items)
        if (_shipmentItems.length < totalQuantity) {
          return false;
        }
      }
    }
    
    return true;
  }

  // Build dynamic action cards based on actual shipment items
  List<Widget> _buildDynamicActionCards() {
    if (_isLoadingShipmentItems) {
      return [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF4DB6AC).withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4DB6AC)),
              ),
            ),
          ),
        ),
      ];
    }

    if (_actualShipmentItems.isEmpty) {
      return [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF4DB6AC).withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'No items found for this shipment',
              style: GoogleFonts.roboto(
                fontSize: 16,
                color: Colors.grey.shade600,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ];
    }

    // Sort items: bulk items (location) first, then individual items (per_item)
    final sortedItems = List<Map<String, dynamic>>.from(_actualShipmentItems);
    sortedItems.sort((a, b) {
      // Bulk items ('location') should come before individual items ('per_item')
      if (a['trackingType'] == 'location' && b['trackingType'] == 'per_item') {
        return -1;
      } else if (a['trackingType'] == 'per_item' && b['trackingType'] == 'location') {
        return 1;
      }
      // If same type, sort by name
      return (a['itemName'] as String).compareTo(b['itemName'] as String);
    });

    List<Widget> cards = [];
    
    // Create a card for each item
    for (final item in sortedItems) {
      final itemName = item['itemName'] as String;
      final totalQuantity = item['quantity'] as int;
      final trackingType = item['trackingType'] as String;
      final progress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final processedQuantity = progress['processedQuantity'] as int;
      final isComplete = progress['isComplete'] as bool;

      // Create appropriate card based on tracking type
      if (trackingType == 'location') {
        // Bulk Item Card
        cards.add(_buildBulkItemCard(itemName, totalQuantity, processedQuantity, isComplete));
      } else {
        // Individual Item Card
        cards.add(_buildIndividualItemCard(itemName, totalQuantity, processedQuantity, isComplete));
      }
    }

    return cards;
  }

  // Build bulk item card (item-specific bulk functionality)
  Widget _buildBulkItemCard(String itemName, int totalQuantity, int processedQuantity, bool isComplete) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isComplete 
              ? const Color(0xFF4DB6AC).withValues(alpha: 0.5)
              : const Color(0xFF4DB6AC).withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with item info
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.inventory_2,
                    color: Color(0xFFFFA726),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemName,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Bulk Item',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isComplete
                        ? const Color(0xFF4DB6AC).withValues(alpha: 0.1)
                        : const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$processedQuantity/$totalQuantity',
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isComplete
                          ? const Color(0xFF4DB6AC)
                          : const Color(0xFFFFA726),
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons Row (item-specific bulk functionality)
            Row(
              children: [
                // Add Items Button
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _addBulkItemForSpecificItem(itemName),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: isComplete
                        ? const Icon(Icons.check_circle, size: 18)
                        : const Icon(Icons.add, size: 18),
                    label: Text(
                      isComplete ? 'Complete' : 'Add Items',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(width: 12),
                
                // Bulk Add Button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _showBulkAddDialogForSpecificItem(itemName),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isComplete 
                            ? Colors.grey[400]!
                            : const Color(0xFF4DB6AC)
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: Icon(
                      Icons.add_box,
                      size: 18, 
                      color: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC)
                    ),
                    label: Text(
                      'Bulk Add',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isComplete 
                            ? Colors.grey[400]
                            : const Color(0xFF4DB6AC),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            // Progress Bar
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Progress',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '$processedQuantity/$totalQuantity items',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: totalQuantity > 0 
                          ? processedQuantity / totalQuantity 
                          : 0.0,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isComplete ? const Color(0xFF4DB6AC) : const Color(0xFFFFA726)
                      ),
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
            
            // Remove Buttons (show only if there are items to remove)
            if (processedQuantity > 0) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  // Single Remove Button
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isUpdating ? null : () => _removeBulkItemForSpecificItem(itemName),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFFFA726)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(
                        Icons.remove, 
                        size: 18, 
                        color: Color(0xFFFFA726)
                      ),
                      label: Text(
                        'Remove Item',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFFFA726),
                        ),
                      ),
                    ),
                  ),
                  
                  const SizedBox(width: 12),
                  
                  // Bulk Remove Button
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isUpdating ? null : () => _showBulkRemoveDialogForSpecificItem(itemName),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFE53935)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(
                        Icons.remove_circle_outline, 
                        size: 18, 
                        color: Color(0xFFE53935)
                      ),
                      label: Text(
                        'Bulk Remove',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFE53935),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Build individual item card (enhanced with progress tracking and better design)
  Widget _buildIndividualItemCard(String itemName, int totalQuantity, int processedQuantity, bool isComplete) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isComplete 
              ? const Color(0xFF4DB6AC).withValues(alpha: 0.5)
              : const Color(0xFF4DB6AC).withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with item info
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.qr_code_scanner,
                    color: Color(0xFF4DB6AC),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemName,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Individual Tracking',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isComplete
                        ? const Color(0xFF4DB6AC).withValues(alpha: 0.1)
                        : const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$processedQuantity/$totalQuantity',
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isComplete
                          ? const Color(0xFF4DB6AC)
                          : const Color(0xFFFFA726),
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons Row
            Row(
              children: [
                // Scan QR Button
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _startItemScanning(itemName),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: Icon(
                      isComplete 
                          ? Icons.check_circle 
                          : Icons.qr_code_scanner,
                      size: 18,
                    ),
                    label: Text(
                      isComplete ? 'Complete' : 'Scan QR',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(width: 12),
                
                // Add Manually Button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _addManualItemForSpecificItem(itemName),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isComplete 
                            ? Colors.grey[400]!
                            : const Color(0xFF4DB6AC)
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: Icon(
                      Icons.add,
                      size: 18, 
                      color: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC)
                    ),
                    label: Text(
                      'Add Manually',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isComplete 
                            ? Colors.grey[400]
                            : const Color(0xFF4DB6AC),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            // Progress Bar
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Scanning Progress',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '$processedQuantity/$totalQuantity scanned',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: totalQuantity > 0 
                          ? processedQuantity / totalQuantity 
                          : 0.0,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isComplete ? const Color(0xFF4DB6AC) : const Color(0xFFFFA726)
                      ),
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
            
            // Individual Item Status List (show if there are processed items)
            if (processedQuantity > 0) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.list_alt,
                          size: 16,
                          color: Colors.grey[600],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Scanned Items',
                          style: GoogleFonts.roboto(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$processedQuantity items',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Display each scanned item
                    ..._getScannedItemsForItem(itemName).map((shipmentItem) => 
                      _buildIndividualItemTile(shipmentItem)
                    ).toList(),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Get scanned items for a specific item name
  List<ShipmentItem> _getScannedItemsForItem(String itemName) {
    // For now, return all individual items since ShipmentItem doesn't have itemName
    // In a more complete implementation, you could filter by inventory ID or add itemName field
    return _shipmentItems.where((item) => 
      (item.qrCode != null || item.serialNumber != null) && 
      (item.status == 'scanned' || item.status == 'selected' || item.status == 'manual')
    ).toList();
  }

  // Build individual item tile (similar to old repo structure)
  Widget _buildIndividualItemTile(ShipmentItem item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE0E0E0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Remove Button (trash icon) - moved to left side, made orange
          GestureDetector(
            onTap: () => _removeShipmentItem(item),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFA726).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFFFFA726).withValues(alpha: 0.3),
                ),
              ),
              child: const Icon(
                Icons.delete_outline,
                color: Color(0xFFFFA726),
                size: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          
          // Item Information (expandable middle section)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Show QR code info for individual items (serial numbers not displayed)
                if (item.qrCode != null) ...[
                  Row(
                    children: [
                      Icon(Icons.qr_code, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'QR: ${item.qrCode}',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    'Item added manually',
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontStyle: FontStyle.italic,
                    ),
                    softWrap: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        backgroundColor: const Color(0xFF4DB6AC),
        foregroundColor: Colors.white,
        title: Text(
          'Shipment Details',
          style: GoogleFonts.roboto(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Shipment Details Card
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF4DB6AC).withValues(alpha: 0.3),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row with type badge
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _currentShipment.type == 'incoming' 
                                ? const Color(0xFF42A5F5).withValues(alpha: 0.1)
                                : const Color(0xFFFFA726).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _currentShipment.type == 'incoming' 
                                    ? Icons.arrow_downward 
                                    : Icons.arrow_upward,
                                size: 16,
                                color: _currentShipment.type == 'incoming' 
                                    ? const Color(0xFF42A5F5)
                                    : const Color(0xFFFFA726),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _currentShipment.type == 'incoming' ? 'Incoming' : 'Outgoing',
                                style: GoogleFonts.roboto(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _currentShipment.type == 'incoming' 
                                      ? const Color(0xFF42A5F5)
                                      : const Color(0xFFFFA726),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _getStatusColor(_currentShipment.status).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _getStatusLabel(_currentShipment.status),
                            style: GoogleFonts.roboto(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _getStatusColor(_currentShipment.status),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Items section (like in shipments page)
                    _buildShipmentItemsSection(),
                    const SizedBox(height: 16),

                    // Details row
                    Row(
                      children: [
                        // Supplier/Customer
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _currentShipment.type == 'incoming' ? 'Supplier' : 'Customer',
                                style: GoogleFonts.roboto(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currentShipment.type == 'incoming' 
                                    ? (_currentShipment.supplierName ?? 'Unknown Supplier')
                                    : (_currentShipment.customerName ?? 'Unknown Customer'),
                                style: GoogleFonts.roboto(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0D47A1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        
                        // Quantity
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Quantity',
                                style: GoogleFonts.roboto(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currentShipment.quantity.toString(),
                                style: GoogleFonts.roboto(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF4DB6AC),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // Shipment date
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          size: 16,
                          color: Colors.grey.shade500,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Shipment Date: ${_formatDate(_currentShipment.shipmentDate)}',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Progress dots
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Progress',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildShipmentProgressDots(_currentShipment.status, _currentShipment.type),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Actions section for incoming shipments
            if (_currentShipment.type == 'incoming') ...[
              Text(
                'Actions',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 12),
              
              // Show different buttons based on status
              if (_currentShipment.status == 'pending') ...[
                // Delivery Arrived Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _markAsArrived,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    icon: _isUpdating 
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.local_shipping, size: 20),
                    label: Text(
                      _isUpdating ? 'Updating...' : 'Delivery has arrived',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ] else if (_currentShipment.status == 'arrived') ...[
                // Begin Processing Button (for per-item tracked items)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _beginProcessing,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    icon: _isUpdating 
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.play_arrow, size: 20),
                    label: Text(
                      _isUpdating ? 'Starting...' : 'Begin Processing',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ] else if (_currentShipment.status == 'processing') ...[
                // Show Complete Shipment button if all items are processed
                if (_areAllItemsComplete()) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isUpdating ? null : _completeIncomingShipment,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4DB6AC),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
                      icon: _isUpdating 
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : const Icon(Icons.check_circle, size: 20),
                      label: Text(
                        _isUpdating ? 'Completing...' : 'Complete Shipment',
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ],
              
              // Dynamic Item Processing Cards for incoming shipments in processing status
              // This supports multiple cards: bulk items (location tracking) first, then individual items (per_item tracking)
              if (_currentShipment.type == 'incoming' && _currentShipment.status == 'processing') ...[
                ..._buildDynamicActionCards(),
              ],
            ],

            // Actions section for outgoing shipments
            if (_currentShipment.type == 'outgoing') ...[
              Text(
                'Actions',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 12),
              
              // Show different buttons based on status
              if (_currentShipment.status == 'pending') ...[
                // Begin Preparing Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _beginPreparingShipment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    icon: _isUpdating 
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.play_arrow, size: 20),
                    label: Text(
                      _isUpdating ? 'Starting...' : 'Begin Preparing Shipment',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],

            // Dynamic Item Processing Cards for outgoing shipments in preparing status
            // This matches the incoming shipment structure: supports multiple cards for different item types
            if (_currentShipment.type == 'outgoing' && _currentShipment.status == 'preparing') ...[
              // Complete Shipment Button for outgoing shipments (moved to top)
              if (_areAllItemsComplete()) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _completeOutgoingShipment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    icon: _isUpdating 
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.check_circle, size: 20),
                    label: Text(
                      _isUpdating ? 'Completing...' : 'Complete',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
              
              ..._buildOutgoingActionCards(),
            ],

            // Actions for outgoing shipments in in_transit status
            if (_currentShipment.type == 'outgoing' && _currentShipment.status == 'in_transit') ...[
              Text(
                'Actions',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 12),
              
              // Delivered Button for outgoing shipments in transit
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isUpdating ? null : _markAsDelivered,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4DB6AC),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 2,
                  ),
                  icon: _isUpdating 
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Icon(Icons.check_circle, size: 20),
                  label: Text(
                    _isUpdating ? 'Updating...' : 'Delivered',
                    style: GoogleFonts.roboto(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Build outgoing action cards for selecting items from inventory
  List<Widget> _buildOutgoingActionCards() {
    if (_isLoadingShipmentItems) {
      return [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF4DB6AC).withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4DB6AC)),
              ),
            ),
          ),
        ),
      ];
    }

    if (_actualShipmentItems.isEmpty) {
      return [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 48,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 12),
              Text(
                'No Items to Process',
                style: GoogleFonts.roboto(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'This shipment has no items that need to be prepared.',
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  color: Colors.grey.shade500,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ];
    }

    // Sort items: bulk items (location) first, then individual items (per_item) - same as incoming
    final sortedItems = List<Map<String, dynamic>>.from(_actualShipmentItems);
    sortedItems.sort((a, b) {
      // Bulk items ('location') should come before individual items ('per_item')
      if (a['trackingType'] == 'location' && b['trackingType'] == 'per_item') {
        return -1;
      } else if (a['trackingType'] == 'per_item' && b['trackingType'] == 'location') {
        return 1;
      }
      // If same type, sort by name
      return (a['itemName'] as String).compareTo(b['itemName'] as String);
    });

    List<Widget> cards = [];
    
    // Create a card for each item
    for (final item in sortedItems) {
      final itemName = item['itemName'] as String;
      final trackingType = item['trackingType'] as String;
      final totalQuantity = item['quantity'] as int;
      
      final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final processedQuantity = currentProgress['processedQuantity'] as int;
      final isComplete = currentProgress['isComplete'] as bool;
      
      // Create appropriate card based on tracking type
      if (trackingType == 'location') {
        cards.add(_buildOutgoingBulkItemCard(itemName, totalQuantity, processedQuantity, isComplete));
      } else {
        cards.add(_buildOutgoingIndividualItemCard(itemName, totalQuantity, processedQuantity, isComplete));
      }
    }
    
    return cards;
  }

  // Build bulk item card for outgoing shipments (EXACT copy of incoming design)
  Widget _buildOutgoingBulkItemCard(String itemName, int totalQuantity, int processedQuantity, bool isComplete) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isComplete 
              ? const Color(0xFF4DB6AC).withValues(alpha: 0.5)
              : const Color(0xFF4DB6AC).withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with item info
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.inventory_2,
                    color: Color(0xFFFFA726),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemName,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Bulk Item',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isComplete
                        ? const Color(0xFF4DB6AC).withValues(alpha: 0.1)
                        : const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$processedQuantity/$totalQuantity',
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isComplete
                          ? const Color(0xFF4DB6AC)
                          : const Color(0xFFFFA726),
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons Row
            Row(
              children: [
                // Select Items Button (single add like incoming)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _addBulkItemForSpecificItemOutgoing(itemName),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: isComplete
                        ? const Icon(Icons.check_circle, size: 18)
                        : const Icon(Icons.add, size: 18),
                    label: Text(
                      isComplete ? 'Complete' : 'Add Item',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(width: 12),
                
                // Bulk Select Button (multiple add like incoming)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _showBulkAddDialogForSpecificItemOutgoing(itemName),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isComplete 
                            ? Colors.grey[400]!
                            : const Color(0xFF4DB6AC)
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: Icon(
                      Icons.add_box,
                      size: 18, 
                      color: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC)
                    ),
                    label: Text(
                      'Bulk Select',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isComplete 
                            ? Colors.grey[400]
                            : const Color(0xFF4DB6AC),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            // Progress Bar
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Progress',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '$processedQuantity/$totalQuantity items',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: totalQuantity > 0 
                          ? processedQuantity / totalQuantity 
                          : 0.0,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isComplete ? const Color(0xFF4DB6AC) : const Color(0xFFFFA726)
                      ),
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
            
            // Remove Buttons (show only if there are items to remove)
            if (processedQuantity > 0) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  // Single Remove Button
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isUpdating ? null : () => _removeBulkItemForOutgoing(itemName),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFFFA726)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(
                        Icons.remove, 
                        size: 18, 
                        color: Color(0xFFFFA726)
                      ),
                      label: Text(
                        'Remove Item',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFFFA726),
                        ),
                      ),
                    ),
                  ),
                  
                  const SizedBox(width: 12),
                  
                  // Bulk Remove Button
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isUpdating ? null : () => _showBulkRemoveDialogForOutgoing(itemName),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFE53935)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(
                        Icons.remove_circle_outline, 
                        size: 18, 
                        color: Color(0xFFE53935)
                      ),
                      label: Text(
                        'Bulk Remove',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFE53935),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Build individual item card for outgoing shipments (EXACT copy of incoming design)
  Widget _buildOutgoingIndividualItemCard(String itemName, int totalQuantity, int processedQuantity, bool isComplete) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isComplete 
              ? const Color(0xFF4DB6AC).withValues(alpha: 0.5)
              : const Color(0xFF4DB6AC).withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with item info
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.qr_code_scanner,
                    color: Color(0xFF4DB6AC),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemName,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Individual Tracking',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isComplete
                        ? const Color(0xFF4DB6AC).withValues(alpha: 0.1)
                        : const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$processedQuantity/$totalQuantity',
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isComplete
                          ? const Color(0xFF4DB6AC)
                          : const Color(0xFFFFA726),
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons Row
            Row(
              children: [
                // Scan QR Item Button
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _startOutgoingItemScanning(itemName),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: Icon(
                      isComplete 
                          ? Icons.check_circle 
                          : Icons.qr_code_scanner,
                      size: 18,
                    ),
                    label: Text(
                      isComplete ? 'Complete' : 'Scan QR Item',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(width: 12),
                
                // Add Manually Button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isUpdating || isComplete 
                        ? null 
                        : () => _addOutgoingManualItemForSpecificItem(itemName),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isComplete 
                            ? Colors.grey[400]!
                            : const Color(0xFF4DB6AC)
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: Icon(
                      Icons.add,
                      size: 18, 
                      color: isComplete 
                          ? Colors.grey[400]
                          : const Color(0xFF4DB6AC)
                    ),
                    label: Text(
                      'Add Manually',
                      style: GoogleFonts.roboto(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isComplete 
                            ? Colors.grey[400]
                            : const Color(0xFF4DB6AC),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            // Progress Bar
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Selection Progress',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '$processedQuantity/$totalQuantity selected',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: totalQuantity > 0 
                          ? processedQuantity / totalQuantity 
                          : 0.0,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isComplete ? const Color(0xFF4DB6AC) : const Color(0xFFFFA726)
                      ),
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
            
            // Individual Item Status List (show if there are processed items)
            if (processedQuantity > 0) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.list_alt,
                          size: 16,
                          color: Colors.grey[600],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Selected Items',
                          style: GoogleFonts.roboto(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$processedQuantity items',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Display each selected item
                    ..._getSelectedItemsForOutgoing(itemName).map((shipmentItem) => 
                      _buildOutgoingIndividualItemTile(shipmentItem)
                    ).toList(),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Get selected items for outgoing shipment for a specific item name
  List<ShipmentItem> _getSelectedItemsForOutgoing(String itemName) {
    // For outgoing shipments, return items that have been selected from inventory
    return _shipmentItems.where((item) => 
      (item.qrCode != null || item.serialNumber != null) && 
      (item.status == 'selected')
    ).toList();
  }

  // Build individual item tile for outgoing shipments
  Widget _buildOutgoingIndividualItemTile(ShipmentItem item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE0E0E0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Remove Button (trash icon)
          GestureDetector(
            onTap: () => _removeShipmentItem(item),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFA726).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFFFFA726).withValues(alpha: 0.3),
                ),
              ),
              child: const Icon(
                Icons.delete_outline,
                color: Color(0xFFFFA726),
                size: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          
          // Item Information
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Show QR code info for individual items
                if (item.qrCode != null) ...[
                  Row(
                    children: [
                      Icon(Icons.qr_code, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'QR: ${item.qrCode}',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    'Selected item',
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Show bulk select dialog for outgoing shipments
  // ignore: unused_element
  void _showBulkSelectDialogForOutgoing(String itemName) {
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final currentQuantity = currentProgress['processedQuantity'] as int;
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    final remainingQuantity = totalQuantity - currentQuantity;
    
    if (remainingQuantity <= 0) return;
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        int selectQuantity = remainingQuantity.clamp(1, remainingQuantity);
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(
                    Icons.add_box,
                    color: const Color(0xFF4DB6AC),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Bulk Select $itemName',
                    style: GoogleFonts.roboto(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'How many items would you like to select from inventory?',
                    style: GoogleFonts.roboto(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        'Quantity:',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Slider(
                          value: selectQuantity.toDouble(),
                          min: 1,
                          max: remainingQuantity.toDouble(),
                          divisions: remainingQuantity - 1,
                          label: selectQuantity.toString(),
                          onChanged: (value) {
                            setState(() {
                              selectQuantity = value.round();
                            });
                          },
                        ),
                      ),
                      Text(
                        '$selectQuantity',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF4DB6AC),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.roboto(
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _performBulkSelectForOutgoing(itemName, selectQuantity);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4DB6AC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Select',
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Perform bulk select for outgoing shipments
  void _performBulkSelectForOutgoing(String itemName, int selectQuantity) {
    setState(() {
      final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final currentQuantity = currentProgress['processedQuantity'] as int;
      final itemData = _actualShipmentItems.firstWhere(
        (item) => item['itemName'] == itemName,
        orElse: () => {'quantity': 1},
      );
      final totalQuantity = itemData['quantity'] as int;
      final newQuantity = (currentQuantity + selectQuantity).clamp(0, totalQuantity);
      
      _processingProgress[itemName] = {
        'processedQuantity': newQuantity,
        'isComplete': newQuantity >= totalQuantity,
      };
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Selected $selectQuantity $itemName from inventory'),
        backgroundColor: const Color(0xFF4DB6AC),
      ),
    );
  }

  // Remove single bulk item for outgoing shipments
  void _removeBulkItemForOutgoing(String itemName) {
    setState(() {
      final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final currentQuantity = currentProgress['processedQuantity'] as int;
      final itemData = _actualShipmentItems.firstWhere(
        (item) => item['itemName'] == itemName,
        orElse: () => {'quantity': 1},
      );
      final totalQuantity = itemData['quantity'] as int;
      final newQuantity = (currentQuantity - 1).clamp(0, totalQuantity);
      
      _processingProgress[itemName] = {
        'processedQuantity': newQuantity,
        'isComplete': newQuantity >= totalQuantity,
      };
    });
  }

  // Show bulk remove dialog for outgoing shipments
  void _showBulkRemoveDialogForOutgoing(String itemName) {
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final currentQuantity = currentProgress['processedQuantity'] as int;
    
    if (currentQuantity <= 0) return;
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        int removeQuantity = 1;
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(
                    Icons.remove_circle_outline,
                    color: const Color(0xFFE53935),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Remove $itemName',
                    style: GoogleFonts.roboto(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'How many items would you like to remove from the selection?',
                    style: GoogleFonts.roboto(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        'Quantity:',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Slider(
                          value: removeQuantity.toDouble(),
                          min: 1,
                          max: currentQuantity.toDouble(),
                          divisions: currentQuantity - 1,
                          label: removeQuantity.toString(),
                          onChanged: (value) {
                            setState(() {
                              removeQuantity = value.round();
                            });
                          },
                        ),
                      ),
                      Text(
                        '$removeQuantity',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF4DB6AC),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.roboto(
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _performBulkRemoveForOutgoing(itemName, removeQuantity);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53935),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Remove',
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Perform bulk remove for outgoing shipments
  void _performBulkRemoveForOutgoing(String itemName, int removeQuantity) {
    setState(() {
      final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final currentQuantity = currentProgress['processedQuantity'] as int;
      final itemData = _actualShipmentItems.firstWhere(
        (item) => item['itemName'] == itemName,
        orElse: () => {'quantity': 1},
      );
      final totalQuantity = itemData['quantity'] as int;
      final newQuantity = (currentQuantity - removeQuantity).clamp(0, totalQuantity);
      
      _processingProgress[itemName] = {
        'processedQuantity': newQuantity,
        'isComplete': newQuantity >= totalQuantity,
      };
    });
  }

  // Select bulk items from inventory for outgoing shipments
  // ignore: unused_element
  void _selectBulkItemsFromInventory(String itemName, int quantityNeeded) async {
    // TODO: Implement proper bulk item selection logic
    // This would typically open a dialog to let user specify how many items to select
    
    setState(() {
      final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
      final currentQuantity = currentProgress['processedQuantity'] as int;
      final itemData = _actualShipmentItems.firstWhere(
        (item) => item['itemName'] == itemName,
        orElse: () => {'quantity': 1},
      );
      final totalQuantity = itemData['quantity'] as int;
      final newQuantity = (currentQuantity + quantityNeeded).clamp(0, totalQuantity);
      
      _processingProgress[itemName] = {
        'processedQuantity': newQuantity,
        'isComplete': newQuantity >= totalQuantity,
      };
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Selected $quantityNeeded $itemName from inventory'),
        backgroundColor: const Color(0xFF4DB6AC),
      ),
    );
  }

  // Add single bulk item for a specific item (outgoing version)
  void _addBulkItemForSpecificItemOutgoing(String itemName) async {
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final processedQuantity = currentProgress['processedQuantity'] as int;
    
    // Find total quantity for this item
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    
    if (processedQuantity >= totalQuantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('All $itemName items have been processed!'),
          backgroundColor: const Color(0xFF4DB6AC),
        ),
      );
      return;
    }
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Add Item',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Add one item for $itemName?',
            style: GoogleFonts.roboto(
              fontSize: 14,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Add',
                style: GoogleFonts.roboto(),
              ),
            ),
          ],
        );
      },
    );
    
    if (confirmed == true) {
      setState(() {
        _isUpdating = true;
        final newProcessedQuantity = (processedQuantity + 1).clamp(0, totalQuantity);
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity,
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        // Also update the global bulk counter for compatibility
        _bulkProcessedQuantity = _processingProgress.values
            .fold(0, (sum, progress) => sum + (progress['processedQuantity'] as int));
        
        _isUpdating = false;
      });
    }
  }

  // Show bulk add dialog for a specific item (outgoing version)
  void _showBulkAddDialogForSpecificItemOutgoing(String itemName) async {
    final TextEditingController quantityController = TextEditingController();
    final currentProgress = _processingProgress[itemName] ?? {'processedQuantity': 0, 'isComplete': false};
    final processedQuantity = currentProgress['processedQuantity'] as int;
    
    // Find total quantity for this item
    final itemData = _actualShipmentItems.firstWhere(
      (item) => item['itemName'] == itemName,
      orElse: () => {'quantity': 1},
    );
    final totalQuantity = itemData['quantity'] as int;
    final remainingItems = totalQuantity - processedQuantity;
    
    if (remainingItems <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('All $itemName items have been processed!'),
          backgroundColor: const Color(0xFF4DB6AC),
        ),
      );
      return;
    }
    
    final result = await showDialog<int>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Add Multiple Items',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How many $itemName items would you like to add?',
                style: GoogleFonts.roboto(fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                'Remaining: $remainingItems items',
                style: GoogleFonts.roboto(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  hintText: 'Enter quantity (1-$remainingItems)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(
                      color: Color(0xFF4DB6AC),
                      width: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text('Cancel', style: GoogleFonts.roboto(color: Colors.grey[600])),
            ),
            ElevatedButton(
              onPressed: () {
                final quantityText = quantityController.text.trim();
                if (quantityText.isEmpty) {
                  Navigator.of(context).pop(1); // Default to 1
                  return;
                }
                
                final quantity = int.tryParse(quantityText);
                if (quantity == null || quantity <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid quantity'),
                      backgroundColor: Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                
                if (quantity > remainingItems) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Cannot add more than $remainingItems items'),
                      backgroundColor: const Color(0xFFFFA726),
                    ),
                  );
                  return;
                }
                
                Navigator.of(context).pop(quantity);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: Text('Add Items', style: GoogleFonts.roboto()),
            ),
          ],
        );
      },
    );
    
    if (result != null && result > 0) {
      setState(() {
        _isUpdating = true;
        // Update progress for this specific item
        final newProcessedQuantity = (processedQuantity + result).clamp(0, totalQuantity);
        
        _processingProgress[itemName] = {
          'processedQuantity': newProcessedQuantity,
          'isComplete': newProcessedQuantity >= totalQuantity,
        };
        
        // Also update the global bulk counter for compatibility
        _bulkProcessedQuantity = _processingProgress.values
            .fold(0, (sum, progress) => sum + (progress['processedQuantity'] as int));
        
        _isUpdating = false;
      });
    }
  }

  // Build shipment items section like in shipments page
  Widget _buildShipmentItemsSection() {
    if (_isLoadingShipmentItems) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Items',
            style: GoogleFonts.roboto(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text('Loading items...'),
              ],
            ),
          ),
        ],
      );
    }

    if (_actualShipmentItems.isEmpty) {
      // Fallback to legacy display if items can't be loaded
      if (_currentShipment.itemName != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Item',
              style: GoogleFonts.roboto(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _currentShipment.itemName!,
              style: GoogleFonts.roboto(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0D47A1),
              ),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    }

    // Create a map similar to the shipments page for consistency
    final Map<String, int> groupedItems = {};
    for (final item in _actualShipmentItems) {
      final itemName = item['itemName'] as String;
      final quantity = item['quantity'] as int;
      groupedItems[itemName] = quantity;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Items',
          style: GoogleFonts.roboto(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.grey.shade600,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              // Table header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(8),
                    topRight: Radius.circular(8),
                  ),
                  border: Border(
                    bottom: BorderSide(color: Colors.grey.shade200),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Item Name',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                    Text(
                      'Quantity',
                      style: GoogleFonts.roboto(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              // Table rows
              ...groupedItems.entries.map((entry) {
                final isLast = entry == groupedItems.entries.last;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    border: isLast 
                        ? null 
                        : Border(bottom: BorderSide(color: Colors.grey.shade100)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          style: GoogleFonts.roboto(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0D47A1),
                          ),
                        ),
                      ),
                      Text(
                        '${entry.value}',
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF4DB6AC),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ],
          ),
        ),
      ],
    );
  }
}
