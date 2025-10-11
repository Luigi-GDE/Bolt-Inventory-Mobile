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
import 'individual_items_page.dart';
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
  bool _isLoadingTrackingType = true;

  @override
  void initState() {
    super.initState();
    _currentShipment = widget.shipment;
    
    // Initialize shipment items
    _shipmentItems = List.from(_currentShipment.items);
    
    // Load inventory tracking type
    _loadInventoryTrackingType();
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
          _isLoadingTrackingType = false;
        });
      } else {
        setState(() {
          _inventoryTrackingType = 'per_item'; // Default fallback
          _isLoadingTrackingType = false;
        });
      }
    } catch (e) {
      setState(() {
        _inventoryTrackingType = 'per_item'; // Default fallback
        _isLoadingTrackingType = false;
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

  // ================== OUTGOING SHIPMENT METHODS ==================

  Future<void> _completeDelivery() async {
    // Show confirmation dialog
    final confirmed = await _showConfirmationDialog(
      'Complete Delivery',
      'Are you sure you want to mark this delivery as complete?',
      'Complete Delivery',
    );

    if (!confirmed) return;

    setState(() {
      _isUpdating = true;
    });

    try {
      // Update the shipment status to 'delivered' for outgoing shipments
      await _shipmentService.updateShipmentStatus(_currentShipment.id, 'delivered');
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(status: 'delivered');
        _isUpdating = false;
      });

      // Call the callback to refresh the parent page
      widget.onShipmentUpdated?.call();

      // Show success message and go back
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Delivery completed successfully',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
        
        // Go back to the previous page after a short delay
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) {
            Navigator.of(context).pop();
          }
        });
      }
    } catch (e) {
      setState(() {
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to complete delivery: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Color(0xFFFFA726),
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
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => IndividualItemsPage(
            inventoryItem: inventoryItem,
            isSelectionMode: true,
            alreadySelectedItems: _shipmentItems.map((item) => item.inventoryItemId).where((id) => id != null).cast<String>().toList(),
          ),
        ),
      );

      if (result != null && result is String) {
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
    // Generate new system QR code and item ID
    final itemId = '${DateTime.now().millisecondsSinceEpoch}-${1000 + DateTime.now().microsecond}';
    final newQrCode = '${_currentShipment.inventoryId}:$itemId';
    
    // Track the original scanned code to prevent duplicates
    _processedOriginalCodes.add(originalCode);
    
    final shipmentItem = ShipmentItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: itemId,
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
    // Generate item ID and simple QR code format
    final itemId = '${DateTime.now().millisecondsSinceEpoch}-${1000 + DateTime.now().microsecond}';
    final qrCode = '${_currentShipment.inventoryId}:$itemId'; // Simple format: inventory_id:item_id
    
    final shipmentItem = ShipmentItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: itemId, // Use the generated item ID
      qrCode: qrCode,
      barcode: null, // Remove barcode since it's not in the new schema
      serialNumber: null, // Let database auto-generate if needed
      status: 'manual',
      scannedAt: DateTime.now(),
      manuallyAdded: true,
    );
    
    // For incoming shipments, save to database immediately
    if (_currentShipment.type == 'incoming') {
      try {
        await SupabaseConfig.client
            .from('inventory_items')
            .insert({
              'inventory_id': _currentShipment.inventoryId,
              'serial_number': shipmentItem.serialNumber,
              'qr_code': shipmentItem.qrCode,
              'status': 'in_stock',
              'created_at': DateTime.now().toIso8601String(),
            });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to save item to database: $e'),
              backgroundColor: Color(0xFFFFA726),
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
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Item removed from shipment',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
      }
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
      // Handle different tracking types
      if (_inventoryTrackingType == 'location') {
        // For location-based tracking, update the inventory quantity directly
        if (_bulkProcessedQuantity > 0 && _currentShipment.inventoryId != null) {
          await _inventoryService.updateInventoryStock(
            inventoryId: _currentShipment.inventoryId!,
            quantityChange: _bulkProcessedQuantity,
            operation: 'add',
          );
        }
        
        // Update shipment status to complete with auto-sync
        await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'complete');
        
        setState(() {
          _currentShipment = _currentShipment.copyWith(
            status: 'complete',
            processedQuantity: _bulkProcessedQuantity,
          );
          _isUpdating = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Shipment completed and $_bulkProcessedQuantity items added to inventory',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: const Color(0xFF4DB6AC),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      } else {
        // For per-item tracking, items are already added to inventory_items table
        // Update shipment status to complete with auto-sync
        await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'complete');
        
        setState(() {
          _currentShipment = _currentShipment.copyWith(
            status: 'complete',
            items: _shipmentItems,
            processedQuantity: _shipmentItems.length,
          );
          _isUpdating = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Shipment completed and ${_shipmentItems.length} items added to inventory',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: const Color(0xFF4DB6AC),
              duration: const Duration(seconds: 3),
            ),
          );
        }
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

  Future<void> _completeOutgoingShipment() async {
    setState(() {
      _isUpdating = true;
    });

    try {
      // Handle different tracking types for outgoing shipments
      if (_inventoryTrackingType == 'location') {
        // For location-based tracking, update the inventory quantity directly
        if (_bulkProcessedQuantity > 0 && _currentShipment.inventoryId != null) {
          await _inventoryService.updateInventoryStock(
            inventoryId: _currentShipment.inventoryId!,
            quantityChange: _bulkProcessedQuantity,
            operation: 'subtract', // Remove items from inventory for outgoing shipment
          );
        }
        
        // Update shipment status to in_transit with auto-sync
        await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'in_transit');
        
        setState(() {
          _currentShipment = _currentShipment.copyWith(
            status: 'in_transit',
            processedQuantity: _bulkProcessedQuantity,
          );
          _isUpdating = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Shipment sent out and $_bulkProcessedQuantity items removed from inventory',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: const Color(0xFF4DB6AC),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      } else {
        // For per-item tracking, items are already updated to 'shipped' status in _saveScannedItemsToDatabase()
        // Auto-sync will handle quantity updates for per-item tracked inventories
        await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'in_transit');
        
        setState(() {
          _currentShipment = _currentShipment.copyWith(
            status: 'in_transit',
            items: _shipmentItems,
            processedQuantity: _shipmentItems.length,
          );
          _isUpdating = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Shipment sent out and ${_shipmentItems.length} items removed from inventory',
                style: GoogleFonts.roboto(color: Colors.white),
              ),
              backgroundColor: const Color(0xFF4DB6AC),
              duration: const Duration(seconds: 3),
            ),
          );
        }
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
              'Failed to send shipment: $e',
              style: GoogleFonts.roboto(color: Colors.white),
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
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

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Removed $result item${result > 1 ? 's' : ''} from shipment'),
            backgroundColor: const Color(0xFF4DB6AC),
            duration: const Duration(seconds: 2),
          ),
        );
      } catch (e) {
        print('Error removing bulk items: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to remove items. Please try again.'),
            backgroundColor: Color(0xFFFFA726),
          ),
        );
      } finally {
        setState(() {
          _isUpdating = false;
        });
      }
    }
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

                    // Item name
                    if (_currentShipment.itemName != null) ...[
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
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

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
                if ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity == _currentShipment.quantity) ||
                    (_inventoryTrackingType == 'per_item' && _shipmentItems.length == _currentShipment.quantity)) ...[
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
              
              // Item Processing Card for incoming shipments in processing status
              if (_currentShipment.type == 'incoming' && _currentShipment.status == 'processing') ...[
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
                        // Header
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.inventory_2,
                                color: const Color(0xFF4DB6AC),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _isLoadingTrackingType 
                                    ? 'Loading...'
                                    : _inventoryTrackingType == 'location'
                                        ? 'Process Bulk Items'
                                        : 'Process Individual Items',
                                style: GoogleFonts.roboto(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0D47A1),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: (_inventoryTrackingType == 'location' 
                                    ? _bulkProcessedQuantity == _currentShipment.quantity
                                    : _shipmentItems.length == _currentShipment.quantity)
                                    ? Color(0xFF4DB6AC).withValues(alpha: 0.1)
                                    : const Color(0xFFFFA726).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _inventoryTrackingType == 'location' 
                                    ? '$_bulkProcessedQuantity/${_currentShipment.quantity}'
                                    : '${_shipmentItems.length}/${_currentShipment.quantity}',
                                style: GoogleFonts.roboto(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: (_inventoryTrackingType == 'location' 
                                      ? _bulkProcessedQuantity == _currentShipment.quantity
                                      : _shipmentItems.length == _currentShipment.quantity)
                                      ? Color(0xFF4DB6AC)
                                      : const Color(0xFFFFA726),
                                ),
                              ),
                            ),
                          ],
                        ),
                        
                        const SizedBox(height: 16),
                        
                        // Action Buttons
                        Row(
                          children: [
                            // Scan Items Button
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isUpdating 
                                    ? null 
                                    : ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                       (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? null
                                        : _inventoryTrackingType == 'location'
                                            ? _addBulkItem
                                            : _startIncomingItemScanning,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                                   (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                      ? Colors.grey[400]
                                      : const Color(0xFF4DB6AC),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                icon: Icon(
                                  _inventoryTrackingType == 'location' 
                                      ? Icons.add 
                                      : Icons.qr_code_scanner, 
                                  size: 18
                                ),
                                label: Text(
                                  _inventoryTrackingType == 'location'
                                      ? 'Add Item'
                                      : 'Scan Items',
                                  style: GoogleFonts.roboto(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            
                            const SizedBox(width: 12),
                            
                            // Add Manually Button (for individual items) / Bulk Add Button (for location-based)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isUpdating 
                                    ? null 
                                    : ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                       (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? null
                                        : _inventoryTrackingType == 'location'
                                            ? _showBulkAddDialog
                                            : _addIncomingManualItem,
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                           (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? Colors.grey[400]!
                                        : const Color(0xFF4DB6AC)
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                icon: Icon(
                                  _inventoryTrackingType == 'location'
                                      ? Icons.add_box
                                      : Icons.add, 
                                  size: 18, 
                                  color: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                         (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                      ? Colors.grey[400]
                                      : const Color(0xFF4DB6AC)
                                ),
                                label: Text(
                                  _inventoryTrackingType == 'location'
                                      ? 'Bulk Add'
                                      : 'Add Manually',
                                  style: GoogleFonts.roboto(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                           (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? Colors.grey[400]
                                        : const Color(0xFF4DB6AC),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        
                        // Progress Bar (for bulk mode)
                        if (_inventoryTrackingType == 'location') ...[
                          const SizedBox(height: 12),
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
                                      '$_bulkProcessedQuantity/${_currentShipment.quantity} items',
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
                                    value: _currentShipment.quantity > 0 
                                        ? _bulkProcessedQuantity / _currentShipment.quantity 
                                        : 0.0,
                                    backgroundColor: Colors.grey[200],
                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF4DB6AC)),
                                    minHeight: 6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          
                          // Remove Buttons (below progress bar)
                          if (_bulkProcessedQuantity > 0) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                // Single Remove Button
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _isUpdating ? null : _removeBulkItem,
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
                                    onPressed: _isUpdating ? null : _showBulkRemoveDialog,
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
                        
                        // Items List
                        if (_shipmentItems.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[50],
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.grey[200]!),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(8),
                                      topRight: Radius.circular(8),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.list_alt,
                                        color: const Color(0xFF4DB6AC),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Added Items',
                                        style: GoogleFonts.roboto(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0D47A1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _shipmentItems.length,
                                  separatorBuilder: (context, index) => Divider(
                                    height: 1,
                                    color: Colors.grey[200],
                                  ),
                                  itemBuilder: (context, index) {
                                    final item = _shipmentItems[index];
                                    return Container(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFA726).withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(16),
                                            ),
                                            child: InkWell(
                                              onTap: () => _showRemoveItemDialog(index),
                                              borderRadius: BorderRadius.circular(16),
                                              child: Icon(
                                                Icons.delete_outline,
                                                size: 16,
                                                color: const Color(0xFFFFA726),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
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
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'Serial: ${item.serialNumber}',
                                                    style: GoogleFonts.roboto(
                                                      fontSize: 11,
                                                      color: Colors.grey[600],
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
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
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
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
                      _isUpdating ? 'Starting...' : 'Begin Preparing',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ] else if (_currentShipment.status == 'preparing') ...[
                // Show Complete Shipment button if all items are processed
                if ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity == _currentShipment.quantity) ||
                    (_inventoryTrackingType == 'per_item' && _shipmentItems.length == _currentShipment.quantity)) ...[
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
              
              // Item Processing Card for outgoing shipments in preparing status
              if (_currentShipment.type == 'outgoing' && _currentShipment.status == 'preparing') ...[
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
                        // Header
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.local_shipping,
                                color: const Color(0xFF4DB6AC),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _isLoadingTrackingType 
                                    ? 'Loading...'
                                    : _inventoryTrackingType == 'location'
                                        ? 'Prepare Bulk Items'
                                        : 'Prepare Individual Items',
                                style: GoogleFonts.roboto(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0D47A1),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: (_inventoryTrackingType == 'location' 
                                    ? _bulkProcessedQuantity == _currentShipment.quantity
                                    : _shipmentItems.length == _currentShipment.quantity)
                                    ? Color(0xFF4DB6AC).withValues(alpha: 0.1)
                                    : const Color(0xFFFFA726).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _inventoryTrackingType == 'location' 
                                    ? '$_bulkProcessedQuantity/${_currentShipment.quantity}'
                                    : '${_shipmentItems.length}/${_currentShipment.quantity}',
                                style: GoogleFonts.roboto(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: (_inventoryTrackingType == 'location' 
                                      ? _bulkProcessedQuantity == _currentShipment.quantity
                                      : _shipmentItems.length == _currentShipment.quantity)
                                      ? Color(0xFF4DB6AC)
                                      : const Color(0xFFFFA726),
                                ),
                              ),
                            ),
                          ],
                        ),
                        
                        const SizedBox(height: 16),
                        
                        // Action Buttons
                        Row(
                          children: [
                            // Prepare Items Button
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isUpdating 
                                    ? null 
                                    : ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                       (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? null
                                        : _inventoryTrackingType == 'location'
                                            ? _addBulkItem
                                            : _navigateToScanner,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                                   (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                      ? Colors.grey[400]
                                      : const Color(0xFF4DB6AC),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                icon: Icon(
                                  _inventoryTrackingType == 'location' 
                                      ? Icons.add 
                                      : Icons.qr_code_scanner, 
                                  size: 18
                                ),
                                label: Text(
                                  _inventoryTrackingType == 'location'
                                      ? 'Add Item'
                                      : 'Scan Items',
                                  style: GoogleFonts.roboto(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            
                            const SizedBox(width: 12),
                            
                            // Add Manually Button (for individual items) / Bulk Add Button (for location-based)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isUpdating 
                                    ? null 
                                    : ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                       (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? null
                                        : _inventoryTrackingType == 'location'
                                            ? _showBulkAddDialog
                                            : _navigateToManualSelection,
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                           (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? Colors.grey[400]!
                                        : const Color(0xFF4DB6AC)
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                icon: Icon(
                                  _inventoryTrackingType == 'location'
                                      ? Icons.add_box
                                      : Icons.add, 
                                  size: 18, 
                                  color: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                         (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                      ? Colors.grey[400]
                                      : const Color(0xFF4DB6AC)
                                ),
                                label: Text(
                                  _inventoryTrackingType == 'location'
                                      ? 'Bulk Add'
                                      : 'Add Manually',
                                  style: GoogleFonts.roboto(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: ((_inventoryTrackingType == 'location' && _bulkProcessedQuantity >= _currentShipment.quantity) ||
                                           (_inventoryTrackingType == 'per_item' && _shipmentItems.length >= _currentShipment.quantity))
                                        ? Colors.grey[400]
                                        : const Color(0xFF4DB6AC),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        
                        // Progress Bar (for bulk mode)
                        if (_inventoryTrackingType == 'location') ...[
                          const SizedBox(height: 12),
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
                                      '$_bulkProcessedQuantity/${_currentShipment.quantity} items',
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
                                    value: _currentShipment.quantity > 0 
                                        ? _bulkProcessedQuantity / _currentShipment.quantity 
                                        : 0.0,
                                    backgroundColor: Colors.grey[200],
                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF4DB6AC)),
                                    minHeight: 6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          
                          // Remove Buttons (below progress bar)
                          if (_bulkProcessedQuantity > 0) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                // Single Remove Button
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _isUpdating ? null : _removeBulkItem,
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
                                    onPressed: _isUpdating ? null : _showBulkRemoveDialog,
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
                        
                        // Items List / Bulk Progress Display (Outgoing)
                        if ((_inventoryTrackingType == 'per_item' && _shipmentItems.isNotEmpty) ||
                            (_inventoryTrackingType == 'location' && _bulkProcessedQuantity > 0)) ...[
                          const SizedBox(height: 16),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[50],
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.grey[200]!),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(8),
                                      topRight: Radius.circular(8),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.list_alt,
                                        color: const Color(0xFF4DB6AC),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _inventoryTrackingType == 'location' 
                                            ? 'Bulk Items Processed'
                                            : 'Selected Items',
                                        style: GoogleFonts.roboto(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0D47A1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _shipmentItems.length,
                                  separatorBuilder: (context, index) => Divider(
                                    height: 1,
                                    color: Colors.grey[200],
                                  ),
                                  itemBuilder: (context, index) {
                                    final item = _shipmentItems[index];
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(
                                              color: Color(0xFF4DB6AC),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.serialNumber ?? 'Item ${item.inventoryItemId?.substring(0, 8) ?? 'Unknown'}...',
                                                  style: GoogleFonts.roboto(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w500,
                                                    color: const Color(0xFF0D47A1),
                                                  ),
                                                ),
                                                if (item.inventoryItemId != null) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'ID: ${item.inventoryItemId!.substring(0, 8)}...',
                                                    style: GoogleFonts.roboto(
                                                      fontSize: 11,
                                                      color: Colors.grey[600],
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            onPressed: () => _removeShipmentItem(item),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              color: Color(0xFFFFA726),
                                              size: 18,
                                            ),
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 32,
                                              minHeight: 32,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ] else if (_currentShipment.status == 'in_transit') ...[
                // Complete Delivery Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _completeDelivery,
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
                      _isUpdating ? 'Completing...' : 'Complete delivery',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}