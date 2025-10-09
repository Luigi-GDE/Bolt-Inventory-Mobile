import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/shipment.dart';
import '../models/shipment_item.dart';
import '../models/inventory_item_detail.dart';
import '../services/shipment_service.dart';
import '../config/supabase_config.dart';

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
  late Shipment _currentShipment;
  bool _isUpdating = false;
  
  // Individual item scanning state
  List<ShipmentItem> _shipmentItems = [];
  bool _isScanning = false;
  MobileScannerController? _scannerController;

  @override
  void initState() {
    super.initState();
    _currentShipment = widget.shipment;
    
    // Initialize shipment items
    _shipmentItems = List.from(_currentShipment.items);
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
                                  ? Colors.red.shade300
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
                                ? Colors.red.shade300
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
                                ? Colors.red.shade300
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
                          ? Colors.red.shade400
                          : (isCompleted || isCurrent)
                              ? const Color(0xFF4DB6AC)
                              : Colors.grey.shade300,
                      border: Border.all(
                        color: isCancelled
                            ? Colors.red.shade600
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
                            ? Colors.red.shade600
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
            backgroundColor: Colors.red,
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
            backgroundColor: Colors.red,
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
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // ================== INDIVIDUAL ITEM SCANNING METHODS ==================

  Future<void> _startItemScanning() async {
    if (_currentShipment.type == 'incoming') {
      _showScanningDialog();
    } else {
      _showInventorySelectionDialog();
    }
  }

  void _showScanningDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                padding: const EdgeInsets.all(20),
                height: 500,
                child: Column(
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Scan Items',
                          style: GoogleFonts.roboto(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF0D47A1),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            _stopScanner();
                            Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // Progress indicator
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Progress: ${_shipmentItems.length}/${_currentShipment.quantity}',
                            style: GoogleFonts.roboto(
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0D47A1),
                            ),
                          ),
                          if (_shipmentItems.length == _currentShipment.quantity)
                            const Icon(Icons.check_circle, color: Color(0xFF4DB6AC)),
                        ],
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // Scanner view
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFF4DB6AC)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: _isScanning ? 
                            MobileScanner(
                              controller: _scannerController!,
                              onDetect: _onItemScanned,
                            ) : 
                            Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.qr_code_scanner,
                                    size: 64,
                                    color: Colors.grey[400],
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton(
                                    onPressed: () async {
                                      await _startScanner();
                                      setDialogState(() {});
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF4DB6AC),
                                      foregroundColor: Colors.white,
                                    ),
                                    child: const Text('Start Scanning'),
                                  ),
                                ],
                              ),
                            ),
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // Action buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _showManualAddDialog(setDialogState),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF4DB6AC)),
                            ),
                            child: const Text('Add Manually'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _shipmentItems.length == _currentShipment.quantity
                                ? () => _completeItemProcessing(true)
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
      },
    );
  }

  Future<void> _startScanner() async {
    try {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
      );
      
      setState(() {
        _isScanning = true;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start scanner: $e')),
        );
      }
    }
  }

  void _stopScanner() {
    _scannerController?.dispose();
    _scannerController = null;
    setState(() {
      _isScanning = false;
    });
  }

  void _onItemScanned(BarcodeCapture capture) async {
    final List<Barcode> barcodes = capture.barcodes;
    
    if (barcodes.isNotEmpty) {
      final barcode = barcodes.first;
      final code = barcode.rawValue ?? barcode.displayValue;
      
      if (code != null && code.isNotEmpty) {
        // Check if this item is for the correct inventory type
        try {
          final response = await SupabaseConfig.client
              .from('inventory_items')
              .select('*, inventory(item_name)')
              .eq('inventory_id', _currentShipment.inventoryId!)
              .or('qr_code.eq.$code,barcode.eq.$code')
              .single();
          
          final inventoryItem = InventoryItemDetail.fromJson(response);
          await _addScannedItem(inventoryItem, code);
          
        } catch (e) {
          // Item not found or wrong type
          _showInvalidItemDialog(code);
        }
      }
    }
  }

  Future<void> _addScannedItem(InventoryItemDetail item, String code) async {
    // Check if item already scanned
    final alreadyScanned = _shipmentItems.any((si) => 
        si.qrCode == code || si.barcode == code);
    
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
      barcode: item.barcode,
      serialNumber: item.serialNumber,
      status: 'scanned',
      scannedAt: DateTime.now(),
    );
    
    setState(() {
      _shipmentItems.add(shipmentItem);
    });
    
    // Show success feedback
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Item scanned: ${item.serialNumber ?? 'Unknown'}'),
          backgroundColor: const Color(0xFF4DB6AC),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  void _showManualAddDialog(StateSetter setDialogState) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Add Item Manually',
                  style: GoogleFonts.roboto(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                const SizedBox(height: 20),
                
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.qr_code,
                        color: const Color(0xFF4DB6AC),
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Add item for:\n${_currentShipment.itemName}',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'A unique QR code and serial number will be automatically generated',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 20),
                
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
                        onPressed: () {
                          Navigator.of(context).pop();
                          _addManualItem();
                          setDialogState(() {});
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4DB6AC),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Add Item'),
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

  void _addManualItem() {
    if (_shipmentItems.length >= _currentShipment.quantity) {
      _showShipmentFullDialog();
      return;
    }
    
    // Generate QR code and serial number like desktop version
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final serialNumber = 'MANUAL-${timestamp.toString().substring(8)}'; // Use last part of timestamp
    final qrCode = 'BOLT_INV:${_currentShipment.inventoryId}:$serialNumber';
    
    final shipmentItem = ShipmentItem(
      id: timestamp.toString(),
      shipmentId: _currentShipment.id,
      inventoryItemId: null, // Will be set when saved to database
      qrCode: qrCode,
      barcode: null,
      serialNumber: serialNumber,
      status: 'manual',
      scannedAt: DateTime.now(),
      manuallyAdded: true,
    );
    
    setState(() {
      _shipmentItems.add(shipmentItem);
    });
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Item added manually with QR: $qrCode'),
          backgroundColor: const Color(0xFF4DB6AC),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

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
                            ? () => _completeItemProcessing(false)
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
      barcode: item.barcode,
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
    
    Navigator.of(context).pop(); // Close dialog and return to actions menu
    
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
                'barcode': item.barcode,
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
      // Update shipment status to complete with auto-sync
      await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'complete');
      
      // Items are already added to inventory_items table in _saveScannedItemsToDatabase()
      // Auto-sync will handle quantity updates for per-item tracked inventories
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(
          status: 'complete',
          items: _shipmentItems,
          processedQuantity: _shipmentItems.length,
        );
        _isUpdating = false;
      });

      widget.onShipmentUpdated?.call();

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
            backgroundColor: Colors.red,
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
      // Update shipment status to in_transit with auto-sync
      await _shipmentService.updateShipmentStatusWithSync(_currentShipment.id, 'in_transit');
      
      // Items are already updated to 'shipped' status in _saveScannedItemsToDatabase()
      // Auto-sync will handle quantity updates for per-item tracked inventories
      
      setState(() {
        _currentShipment = _currentShipment.copyWith(
          status: 'in_transit',
          items: _shipmentItems,
          processedQuantity: _shipmentItems.length,
        );
        _isUpdating = false;
      });

      widget.onShipmentUpdated?.call();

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
                // Scan Items Button (now shows during processing phase)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _startItemScanning,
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
                        : const Icon(Icons.qr_code_scanner, size: 20),
                    label: Text(
                      _isUpdating ? 'Processing...' : 'Scan Items (${_shipmentItems.length}/${_currentShipment.quantity})',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                
                // Show Complete Shipment button if all items are scanned
                if (_shipmentItems.length == _currentShipment.quantity) ...[
                  const SizedBox(height: 12),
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
                ],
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
                // Select Items to Ship Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _startItemScanning,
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
                        : const Icon(Icons.inventory_2, size: 20),
                    label: Text(
                      _isUpdating ? 'Processing...' : 'Select Items to Ship (${_shipmentItems.length}/${_currentShipment.quantity})',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                
                // Show Ship Items button if all items are selected
                if (_shipmentItems.length == _currentShipment.quantity) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isUpdating ? null : _completeOutgoingShipment,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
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
                        _isUpdating ? 'Shipping...' : 'Ship Items',
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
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