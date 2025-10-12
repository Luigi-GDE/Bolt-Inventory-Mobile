import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/shipment.dart';
import '../services/shipment_service.dart';
import '../services/inventory_service.dart';
import 'shipment_detail_page.dart';

class ShipmentsPage extends StatefulWidget {
  const ShipmentsPage({super.key});

  @override
  State<ShipmentsPage> createState() => _ShipmentsPageState();
}

class _ShipmentsPageState extends State<ShipmentsPage> with TickerProviderStateMixin {
  final ShipmentService _shipmentService = ShipmentService();
  final InventoryService _inventoryService = InventoryService();
  final TextEditingController _searchController = TextEditingController();
  
  late TabController _tabController;
  
  List<Shipment> _incomingShipments = [];
  List<Shipment> _outgoingShipments = [];
  List<Shipment> _filteredIncomingShipments = [];
  List<Shipment> _filteredOutgoingShipments = [];
  
  bool _isIncomingLoading = true;
  bool _isOutgoingLoading = true;
  String? _incomingErrorMessage;
  String? _outgoingErrorMessage;
  
  // Sort order: true = most recent first, false = oldest first
  bool _sortByMostRecent = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _searchController.addListener(_onSearchChanged);
    _loadShipments();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadShipments() async {
    await Future.wait([
      _loadIncomingShipments(),
      _loadOutgoingShipments(),
    ]);
  }

  Future<void> _loadIncomingShipments() async {
    try {
      setState(() {
        _isIncomingLoading = true;
        _incomingErrorMessage = null;
      });
      
      final shipments = await _shipmentService.getIncomingShipments();
      debugPrint('Loaded ${shipments.length} incoming shipments');
      
      setState(() {
        _incomingShipments = shipments;
        _isIncomingLoading = false;
      });
      
      _applySearchFilter();
    } catch (e) {
      debugPrint('Error loading incoming shipments: $e');
      setState(() {
        _isIncomingLoading = false;
        _incomingErrorMessage = e.toString();
      });
    }
  }

  Future<void> _loadOutgoingShipments() async {
    try {
      setState(() {
        _isOutgoingLoading = true;
        _outgoingErrorMessage = null;
      });
      
      final shipments = await _shipmentService.getOutgoingShipments();
      debugPrint('Loaded ${shipments.length} outgoing shipments');
      
      setState(() {
        _outgoingShipments = shipments;
        _isOutgoingLoading = false;
      });
      
      _applySearchFilter();
    } catch (e) {
      debugPrint('Error loading outgoing shipments: $e');
      setState(() {
        _isOutgoingLoading = false;
        _outgoingErrorMessage = e.toString();
      });
    }
  }

  void _onSearchChanged() {
    _applySearchFilter();
  }

  void _applySearchFilter() {
    final searchTerm = _searchController.text.trim().toLowerCase();
    
    setState(() {
      // First filter out completed and cancelled shipments
      final activeIncomingShipments = _incomingShipments.where((shipment) {
        return shipment.status != 'complete' && shipment.status != 'cancelled';
      }).toList();
      
      final activeOutgoingShipments = _outgoingShipments.where((shipment) {
        return shipment.status != 'delivered' && shipment.status != 'cancelled';
      }).toList();
      
      // Then apply search filter
      if (searchTerm.isEmpty) {
        _filteredIncomingShipments = List.from(activeIncomingShipments);
        _filteredOutgoingShipments = List.from(activeOutgoingShipments);
      } else {
        _filteredIncomingShipments = activeIncomingShipments.where((shipment) {
          return _matchesSearchTerm(shipment, searchTerm);
        }).toList();
        
        _filteredOutgoingShipments = activeOutgoingShipments.where((shipment) {
          return _matchesSearchTerm(shipment, searchTerm);
        }).toList();
      }
      
      // Apply sorting
      _filteredIncomingShipments.sort((a, b) {
        if (_sortByMostRecent) {
          return b.createdAt.compareTo(a.createdAt);
        } else {
          return a.createdAt.compareTo(b.createdAt);
        }
      });
      
      _filteredOutgoingShipments.sort((a, b) {
        if (_sortByMostRecent) {
          return b.createdAt.compareTo(a.createdAt);
        } else {
          return a.createdAt.compareTo(b.createdAt);
        }
      });
    });
  }

  bool _matchesSearchTerm(Shipment shipment, String searchTerm) {
    return (shipment.itemName?.toLowerCase().contains(searchTerm) ?? false) ||
           (shipment.supplierName?.toLowerCase().contains(searchTerm) ?? false) ||
           (shipment.customerName?.toLowerCase().contains(searchTerm) ?? false) ||
           _getStatusLabel(shipment.status).toLowerCase().contains(searchTerm) ||
           shipment.quantity.toString().contains(searchTerm);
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

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.sort, color: const Color(0xFF4DB6AC), size: 24),
              const SizedBox(width: 12),
              Text(
                'Sort Shipments',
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
            children: [
              ListTile(
                leading: Radio<bool>(
                  value: true,
                  groupValue: _sortByMostRecent,
                  onChanged: (bool? value) {
                    setState(() {
                      _sortByMostRecent = value ?? true;
                    });
                    _applySearchFilter();
                    Navigator.of(context).pop();
                  },
                  activeColor: const Color(0xFF4DB6AC),
                ),
                title: Text(
                  'Most Recent First',
                  style: GoogleFonts.roboto(
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                subtitle: Text(
                  'Newest shipments at the top',
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortByMostRecent = true;
                  });
                  _applySearchFilter();
                  Navigator.of(context).pop();
                },
              ),
              ListTile(
                leading: Radio<bool>(
                  value: false,
                  groupValue: _sortByMostRecent,
                  onChanged: (bool? value) {
                    setState(() {
                      _sortByMostRecent = value ?? false;
                    });
                    _applySearchFilter();
                    Navigator.of(context).pop();
                  },
                  activeColor: const Color(0xFF4DB6AC),
                ),
                title: Text(
                  'Oldest First',
                  style: GoogleFonts.roboto(
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                subtitle: Text(
                  'Oldest shipments at the top',
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortByMostRecent = false;
                  });
                  _applySearchFilter();
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: Column(
        children: [
          // Search bar with filter
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Search bar
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search shipments...',
                        hintStyle: GoogleFonts.roboto(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        fillColor: Colors.white,
                        filled: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(width: 12),
                
                // Filter/Sort button
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: IconButton(
                    onPressed: _showSortDialog,
                    icon: Icon(
                      _sortByMostRecent ? Icons.arrow_downward : Icons.arrow_upward,
                      color: Colors.white,
                      size: 24,
                    ),
                    tooltip: _sortByMostRecent ? 'Sorted: Most Recent First' : 'Sorted: Oldest First',
                  ),
                ),
              ],
            ),
          ),

          // Tab bar
          Container(
            color: const Color(0xFF4DB6AC),
            child: TabBar(
              controller: _tabController,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.transparent,
              dividerColor: Colors.transparent,
              labelStyle: GoogleFonts.roboto(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: GoogleFonts.roboto(
                fontSize: 16,
                fontWeight: FontWeight.normal,
              ),
              tabs: const [
                Tab(text: 'Incoming'),
                Tab(text: 'Outgoing'),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildIncomingTab(),
                _buildOutgoingTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomingTab() {
    if (_isIncomingLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: Color(0xFF4DB6AC),
        ),
      );
    }

    if (_incomingErrorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: const Color(0xFFFFA726)),
            const SizedBox(height: 16),
            Text(
              'Error loading incoming shipments',
              style: GoogleFonts.roboto(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0D47A1),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _incomingErrorMessage!,
              style: GoogleFonts.roboto(
                fontSize: 14,
                color: Colors.grey.shade600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadIncomingShipments,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_filteredIncomingShipments.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.arrow_downward,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              _searchController.text.trim().isEmpty 
                  ? 'No incoming shipments found'
                  : 'No matching incoming shipments',
              style: GoogleFonts.roboto(
                fontSize: 18,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _searchController.text.trim().isEmpty
                  ? 'Incoming shipments will appear here'
                  : 'Try adjusting your search criteria',
              style: GoogleFonts.roboto(
                fontSize: 14,
                color: Colors.grey.shade500,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadIncomingShipments,
      color: const Color(0xFF4DB6AC),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredIncomingShipments.length,
        itemBuilder: (context, index) {
          final shipment = _filteredIncomingShipments[index];
          return _buildShipmentCard(shipment);
        },
      ),
    );
  }

  Widget _buildOutgoingTab() {
    if (_isOutgoingLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: Color(0xFF4DB6AC),
        ),
      );
    }

    if (_outgoingErrorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: const Color(0xFFFFA726)),
            const SizedBox(height: 16),
            Text(
              'Error loading outgoing shipments',
              style: GoogleFonts.roboto(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0D47A1),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _outgoingErrorMessage!,
              style: GoogleFonts.roboto(
                fontSize: 14,
                color: Colors.grey.shade600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadOutgoingShipments,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_filteredOutgoingShipments.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.arrow_upward,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              _searchController.text.trim().isEmpty 
                  ? 'No outgoing shipments found'
                  : 'No matching outgoing shipments',
              style: GoogleFonts.roboto(
                fontSize: 18,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _searchController.text.trim().isEmpty
                  ? 'Outgoing shipments will appear here'
                  : 'Try adjusting your search criteria',
              style: GoogleFonts.roboto(
                fontSize: 14,
                color: Colors.grey.shade500,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOutgoingShipments,
      color: const Color(0xFF4DB6AC),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredOutgoingShipments.length,
        itemBuilder: (context, index) {
          final shipment = _filteredOutgoingShipments[index];
          return _buildShipmentCard(shipment);
        },
      ),
    );
  }

  Widget _buildShipmentCard(Shipment shipment) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _navigateToShipmentDetail(shipment),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row with type badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: shipment.type == 'incoming' 
                        ? const Color(0xFF42A5F5).withValues(alpha: 0.1)
                        : const Color(0xFFFFA726).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        shipment.type == 'incoming' 
                            ? Icons.arrow_downward 
                            : Icons.arrow_upward,
                        size: 16,
                        color: shipment.type == 'incoming' 
                            ? const Color(0xFF42A5F5)
                            : const Color(0xFFFFA726),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        shipment.type == 'incoming' ? 'Incoming' : 'Outgoing',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: shipment.type == 'incoming' 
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
                    color: _getStatusColor(shipment.status).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _getStatusLabel(shipment.status),
                    style: GoogleFonts.roboto(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _getStatusColor(shipment.status),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Items list with categorization
            _buildShipmentItemsSection(shipment),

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
                        shipment.type == 'incoming' ? 'Supplier' : 'Customer',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        shipment.type == 'incoming' 
                            ? (shipment.supplierName ?? 'Unknown Supplier')
                            : (shipment.customerName ?? 'Unknown Customer'),
                        style: GoogleFonts.roboto(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                        overflow: TextOverflow.ellipsis,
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
                        shipment.quantity.toString(),
                        style: GoogleFonts.roboto(
                          fontSize: 16,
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
                _buildShipmentProgressDots(shipment.status, shipment.type),
              ],
            ),
            
            const SizedBox(height: 12),
            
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
                  'Shipment Date: ${_formatDate(shipment.shipmentDate)}',
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ],
        ),
          ),
        ),
      ),
    );
  }

  void _navigateToShipmentDetail(Shipment shipment) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ShipmentDetailPage(
          shipment: shipment,
          onShipmentUpdated: () {
            // Refresh the shipments when returning from detail page
            _loadShipments();
          },
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  // Build dot-based progress indicator for shipment cards
  Widget _buildShipmentProgressDots(String status, String type) {
    List<String> stages;
    List<String> stageLabels;
    
    if (type == 'incoming') {
      stages = ['pending', 'in_transit', 'arrived', 'processing', 'complete'];
      stageLabels = ['Pending', 'In Transit', 'Arrived', 'Processing', 'Complete'];
    } else {
      stages = ['pending', 'preparing', 'in_transit', 'delivered'];
      stageLabels = ['Pending', 'Preparing', 'In Transit', 'Delivered'];
    }
    
    int currentStageIndex = stages.indexOf(status);
    if (currentStageIndex == -1) {
      // Handle cancelled or unknown status
      currentStageIndex = status == 'cancelled' ? -1 : 0;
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
                              color: status == 'cancelled'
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
                            color: status == 'cancelled'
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
                            color: status == 'cancelled'
                                ? Color(0xFFFFA726)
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
                            color: status == 'cancelled'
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
            final isCancelled = status == 'cancelled';
            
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

  /// Build the items section that categorizes and displays shipment items
  Widget _buildShipmentItemsSection(Shipment shipment) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _loadAndCategorizeShipmentItems(shipment.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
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

        if (snapshot.hasError || !snapshot.hasData) {
          // Fallback to legacy display if items can't be loaded
          if (shipment.itemName != null) {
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
                  shipment.itemName!,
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

        final data = snapshot.data!;
        final groupedItems = data['items'] as Map<String, int>;
        
        if (groupedItems.isEmpty) {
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
                child: Text(
                  'No items found',
                  style: GoogleFonts.roboto(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          );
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
      },
    );
  }

  /// Load shipment items and categorize them by name with total quantities
  Future<Map<String, dynamic>> _loadAndCategorizeShipmentItems(String shipmentId) async {
    try {
      debugPrint('Loading shipment items for shipment ID: $shipmentId');
      
      // Query the shipment_items table directly to avoid model conflicts
      final response = await Supabase.instance.client
          .from('shipment_items')
          .select('*')
          .eq('shipment_id', shipmentId)
          .order('created_at', ascending: true);
      
      debugPrint('Loaded ${response.length} shipment items');
      
      if (response.isEmpty) {
        return {'items': <String, int>{}};
      }
      
      // Get unique item names from shipment items
      final itemNames = response
          .map((item) => item['item_name'] as String)
          .toSet()
          .toList();
      debugPrint('Unique item names: $itemNames');
      
      // Fetch inventory items to get their tracking types
      final inventoryItems = await _inventoryService.getInventoryItemsByNames(itemNames);
      debugPrint('Found ${inventoryItems.length} matching inventory items');
      
      // Create a map of item name to tracking type
      final trackingTypeMap = <String, String>{};
      for (final inventoryItem in inventoryItems) {
        trackingTypeMap[inventoryItem.itemName] = inventoryItem.trackingType;
        debugPrint('${inventoryItem.itemName} -> tracking type: ${inventoryItem.trackingType}');
      }
      
      // Group items by name and sum quantities
      final groupedItems = <String, int>{};
      
      for (final item in response) {
        final itemName = item['item_name'] as String;
        final quantity = item['quantity'] as int;
        final trackingType = trackingTypeMap[itemName] ?? 'location'; // Default to location/bulk
        
        if (groupedItems.containsKey(itemName)) {
          groupedItems[itemName] = groupedItems[itemName]! + quantity;
        } else {
          groupedItems[itemName] = quantity;
        }
        
        debugPrint('Item "$itemName" ($trackingType): qty $quantity -> total: ${groupedItems[itemName]}');
      }
      
      debugPrint('Final grouped items: $groupedItems');
      
      return {'items': groupedItems};
    } catch (e) {
      debugPrint('Error loading shipment items: $e');
      return {'items': <String, int>{}};
    }
  }
}