import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/inventory_item.dart';
import '../models/inventory_item_detail.dart';
import '../widgets/inventory_skeleton.dart';
import '../config/supabase_config.dart';

// Inventory Item Detail Service for individual items management
class InventoryItemDetailService {
  final SupabaseClient _client = SupabaseConfig.client;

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
        query = query.or('serial_number.ilike.%$searchTerm%,qr_code.ilike.%$searchTerm%');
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
}

class IndividualItemsPage extends StatefulWidget {
  final InventoryItem inventoryItem;
  final bool isSelectionMode;
  final List<String>? alreadySelectedItems;

  const IndividualItemsPage({
    super.key,
    required this.inventoryItem,
    this.isSelectionMode = false,
    this.alreadySelectedItems,
  });

  @override
  State<IndividualItemsPage> createState() => _IndividualItemsPageState();
}

class _IndividualItemsPageState extends State<IndividualItemsPage> {
  final InventoryItemDetailService _detailService = InventoryItemDetailService();
  final List<InventoryItemDetail> _individualItems = [];
  List<InventoryItemDetail> _filteredIndividualItems = [];

  bool _isLoading = false;
  bool _hasMoreItems = true;
  int _currentPage = 0;
  final int _itemsPerPage = 20;
  String? _errorMessage;
  
  // Search and filter variables
  final TextEditingController _searchController = TextEditingController();
  String _sortOrder = 'time_newest'; // 'serial_asc', 'serial_desc', 'time_newest', 'time_oldest'

  @override
  void initState() {
    super.initState();
    _fetchIndividualItems(refresh: true);
    _searchController.addListener(_onSearchChanged);
    _searchController.addListener(() => setState(() {})); // Update UI when search text changes
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }



  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _sortOrder = 'time_newest';
    });
    _fetchIndividualItems(refresh: true);
  }

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Sort Items',
            style: GoogleFonts.roboto(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0D47A1),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  Icons.confirmation_number,
                  color: _sortOrder == 'serial_asc' ? const Color(0xFF4DB6AC) : Colors.grey,
                ),
                title: Text(
                  'Serial Number (A-Z)',
                  style: GoogleFonts.roboto(
                    color: _sortOrder == 'serial_asc' ? const Color(0xFF4DB6AC) : Colors.black,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortOrder = 'serial_asc';
                  });
                  _sortItems(_filteredIndividualItems);
                  Navigator.of(context).pop();
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.confirmation_number,
                  color: _sortOrder == 'serial_desc' ? const Color(0xFF4DB6AC) : Colors.grey,
                ),
                title: Text(
                  'Serial Number (Z-A)',
                  style: GoogleFonts.roboto(
                    color: _sortOrder == 'serial_desc' ? const Color(0xFF4DB6AC) : Colors.black,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortOrder = 'serial_desc';
                  });
                  _sortItems(_filteredIndividualItems);
                  Navigator.of(context).pop();
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.access_time,
                  color: _sortOrder == 'time_newest' ? const Color(0xFF4DB6AC) : Colors.grey,
                ),
                title: Text(
                  'Time (Newest First)',
                  style: GoogleFonts.roboto(
                    color: _sortOrder == 'time_newest' ? const Color(0xFF4DB6AC) : Colors.black,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortOrder = 'time_newest';
                  });
                  _sortItems(_filteredIndividualItems);
                  Navigator.of(context).pop();
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.access_time,
                  color: _sortOrder == 'time_oldest' ? const Color(0xFF4DB6AC) : Colors.grey,
                ),
                title: Text(
                  'Time (Oldest First)',
                  style: GoogleFonts.roboto(
                    color: _sortOrder == 'time_oldest' ? const Color(0xFF4DB6AC) : Colors.black,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortOrder = 'time_oldest';
                  });
                  _sortItems(_filteredIndividualItems);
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
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _sortItems(List<InventoryItemDetail> items) {
    items.sort((a, b) {
      switch (_sortOrder) {
        case 'serial_asc':
          return (a.serialNumber ?? '').compareTo(b.serialNumber ?? '');
        case 'serial_desc':
          return (b.serialNumber ?? '').compareTo(a.serialNumber ?? '');
        case 'time_oldest':
          return a.createdAt.compareTo(b.createdAt); // Oldest first
        case 'time_newest':
        default:
          return b.createdAt.compareTo(a.createdAt); // Newest first
      }
    });
  }

  Future<void> _fetchIndividualItems({bool refresh = false}) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      if (refresh) {
        _individualItems.clear();
        _filteredIndividualItems.clear();
        _currentPage = 0;
        _hasMoreItems = true;
      }
    });

    try {
      final items = await _detailService.getItemsForInventoryPaginated(
        inventoryId: widget.inventoryItem.id,
        page: _currentPage,
        limit: _itemsPerPage,
        searchTerm: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
        statusFilter: widget.isSelectionMode ? ItemStatus.inStock : null,
      );

      // Filter out already selected items in selection mode
      var filteredItems = widget.isSelectionMode 
          ? items.where((item) => !(widget.alreadySelectedItems?.contains(item.id) ?? false)).toList()
          : items;

      // Sort items based on selected sort order
      _sortItems(filteredItems);

      setState(() {
        if (refresh) {
          _individualItems.clear();
        }
        _individualItems.addAll(filteredItems);
        _filteredIndividualItems.addAll(filteredItems);
        _hasMoreItems = filteredItems.length == _itemsPerPage;
        _currentPage++;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading individual items: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  String _getStatusDisplayName(ItemStatus status) {
    switch (status) {
      case ItemStatus.inStock:
        return 'In Stock';
      case ItemStatus.reserved:
        return 'Reserved';
      case ItemStatus.shipped:
        return 'Shipped';
      case ItemStatus.damaged:
        return 'Damaged';
      case ItemStatus.lost:
        return 'Lost';
    }
  }

  Color _getStatusColor(ItemStatus status) {
    // All statuses use the same teal blue color
    return const Color(0xFF4DB6AC);
  }

  Widget _buildIndividualItemCard(InventoryItemDetail item, {bool isHighlighted = false}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isHighlighted 
          ? const Color(0xFF4DB6AC).withValues(alpha: 0.05)
          : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isHighlighted 
            ? const Color(0xFF4DB6AC)
            : const Color(0xFF4DB6AC).withValues(alpha: 0.3), 
          width: isHighlighted ? 2 : 1.5
        ),
        boxShadow: [
          BoxShadow(
            color: isHighlighted 
              ? const Color(0xFF4DB6AC).withValues(alpha: 0.2)
              : Colors.black.withValues(alpha: 0.05),
            blurRadius: isHighlighted ? 8 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => widget.isSelectionMode ? _selectItem(item) : _showItemDetailsDialog(item),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isHighlighted) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4DB6AC),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.search, color: Colors.white, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          'SCANNED ITEM',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.itemName ?? 'Unknown Item',
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: isHighlighted 
                            ? const Color(0xFF4DB6AC)
                            : const Color(0xFF0D47A1),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getStatusColor(item.status).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _getStatusDisplayName(item.status),
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _getStatusColor(item.status),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                
                // Additional item details
                if (item.serialNumber?.isNotEmpty == true) ...[
                  Row(
                    children: [
                      Icon(Icons.tag, size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 6),
                      Text(
                        'S/N: ${item.serialNumber}',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],

                Row(
                  children: [
                    Icon(Icons.schedule, size: 14, color: Colors.grey.shade500),
                    const SizedBox(width: 6),
                    Text(
                      'Created: ${_formatDate(item.createdAt)}',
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

  void _showItemDetailsDialog(InventoryItemDetail item) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                        'Item Details',
                        style: GoogleFonts.roboto(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                
                const SizedBox(height: 20),
                
                // Item name and status
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.itemName ?? 'Unknown Item',
                              style: GoogleFonts.roboto(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0D47A1),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _getStatusColor(item.status).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _getStatusDisplayName(item.status),
                              style: GoogleFonts.roboto(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _getStatusColor(item.status),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildDetailRow('Inventory #', item.inventoryNumber ?? 'N/A'),
                      if (item.serialNumber?.isNotEmpty == true)
                        _buildDetailRow('Serial Number', item.serialNumber!),
                      if (item.qrCode?.isNotEmpty == true)
                        _buildDetailRow('QR Code', item.qrCode!),
                      _buildDetailRow('Created', _formatDate(item.createdAt)),
                    ],
                  ),
                ),
                
                // QR Code Section
                if (item.qrCode?.isNotEmpty == true) ...[
                  const SizedBox(height: 20),
                  Text(
                    'QR Code',
                    style: GoogleFonts.roboto(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: QrImageView(
                        data: item.qrCode!,
                        version: QrVersions.auto,
                        size: 200,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
                
                const SizedBox(height: 20),
                
                // Close button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4DB6AC),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'Close',
                      style: GoogleFonts.roboto(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: GoogleFonts.roboto(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.roboto(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF0D47A1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  void _onSearchChanged() {
    _fetchIndividualItems(refresh: true);
  }

  void _selectItem(InventoryItemDetail item) {
    if (!widget.isSelectionMode) return;
    
    _showConfirmationDialog(item);
  }

  void _showConfirmationDialog(InventoryItemDetail item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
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
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              
              Text(
                'Add Item to Shipment?',
                style: GoogleFonts.roboto(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 16),
              
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.itemName ?? 'Unknown Item',
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0D47A1),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (item.serialNumber != null) ...[
                      _buildDetailRow('Serial Number', item.serialNumber!),
                    ],
                    if (item.qrCode != null) ...[
                      _buildDetailRow('QR Code', item.qrCode!),
                    ],
                    _buildDetailRow('Status', item.status.displayName),
                  ],
                ),
              ),
              
              const SizedBox(height: 24),
              
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.grey[400]!),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.roboto(
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pop(item.id);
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
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Loading state
    if (_isLoading && _individualItems.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.grey.shade50,
        body: Column(
          children: [
            // Header section
            Container(
              color: const Color(0xFF4DB6AC),
              padding: const EdgeInsets.all(16),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.inventoryItem.itemName,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Skeleton loading
            Expanded(
              child: buildIndividualItemSkeletonList(itemCount: 10),
            ),
          ],
        ),
      );
    }

    // Error state
    if (_errorMessage != null && _individualItems.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.grey.shade50,
        body: Column(
          children: [
            // Header section
            Container(
              color: const Color(0xFF4DB6AC),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.inventoryItem.itemName,
                            style: GoogleFonts.roboto(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Search bar with filter button
                    Row(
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
                                hintText: 'Search by serial number or QR code...',
                                hintStyle: GoogleFonts.roboto(color: Colors.grey.shade500),
                                prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(Icons.clear, color: Colors.grey.shade400),
                                        onPressed: _clearFilters,
                                      )
                                    : null,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                                fillColor: Colors.white,
                                filled: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              ),
                              style: GoogleFonts.roboto(fontSize: 14),
                            ),
                          ),
                        ),
                        
                        const SizedBox(width: 12),
                        
                        // Sort button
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
                            icon: const Icon(
                              Icons.sort,
                              color: Colors.white,
                              size: 24,
                            ),
                            onPressed: _showSortDialog,
                            tooltip: 'Sort items',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Error content
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 64, color: const Color(0xFFFFA726)),
                    const SizedBox(height: 16),
                    Text(
                      'Error loading individual items',
                      style: GoogleFonts.roboto(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      style: GoogleFonts.roboto(color: const Color(0xFF0D47A1)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => _fetchIndividualItems(refresh: true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4DB6AC),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Empty state
    if (_filteredIndividualItems.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.grey.shade50,
        body: Column(
          children: [
            // Header section
            Container(
              color: const Color(0xFF4DB6AC),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.inventoryItem.itemName,
                            style: GoogleFonts.roboto(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Search bar with filter button
                    Row(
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
                                hintText: 'Search by serial number or QR code...',
                                hintStyle: GoogleFonts.roboto(color: Colors.grey.shade500),
                                prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(Icons.clear, color: Colors.grey.shade400),
                                        onPressed: _clearFilters,
                                      )
                                    : null,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                                fillColor: Colors.white,
                                filled: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              ),
                              style: GoogleFonts.roboto(fontSize: 14),
                            ),
                          ),
                        ),
                        
                        const SizedBox(width: 12),
                        
                        // Sort button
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
                            icon: const Icon(
                              Icons.sort,
                              color: Colors.white,
                              size: 24,
                            ),
                            onPressed: _showSortDialog,
                            tooltip: 'Sort items',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Empty state content
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.qr_code_scanner_outlined, size: 64, color: const Color(0xFF4DB6AC)),
                    const SizedBox(height: 16),
                    Text(
                      'No individual items found',
                      style: GoogleFonts.roboto(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _searchController.text.isNotEmpty
                          ? 'No items match your search criteria'
                          : 'No individual items for "${widget.inventoryItem.itemName}"',
                      style: GoogleFonts.roboto(color: const Color(0xFF0D47A1)),
                      textAlign: TextAlign.center,
                    ),
                    if (_searchController.text.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _clearFilters,
                        icon: const Icon(Icons.clear_all),
                        label: const Text('Clear Filters'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4DB6AC),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Main content
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: Column(
        children: [
          // Header section (matches Stock Overview styling)
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.isSelectionMode 
                              ? 'Select Item for Shipment'
                              : widget.inventoryItem.itemName,
                          style: GoogleFonts.roboto(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Search bar with filter button
                  Row(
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
                              hintText: 'Search by serial number or QR code...',
                              hintStyle: GoogleFonts.roboto(color: Colors.grey.shade500),
                              prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.clear, color: Colors.grey.shade400),
                                      onPressed: _clearFilters,
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              fillColor: Colors.white,
                              filled: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            ),
                            style: GoogleFonts.roboto(fontSize: 14),
                          ),
                        ),
                      ),
                      
                      const SizedBox(width: 12),
                      
                      // Sort button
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
                          icon: const Icon(
                            Icons.sort,
                            color: Colors.white,
                            size: 24,
                          ),
                          onPressed: _showSortDialog,
                          tooltip: 'Sort items',
                        ),
                      ),
                    ],
                  ),

                ],
              ),
            ),
          ),
          // Individual items list
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _fetchIndividualItems(refresh: true),
              child: ListView.builder(
                itemCount: _filteredIndividualItems.length + (_hasMoreItems ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= _filteredIndividualItems.length) {
                    // Load more indicator
                    if (!_isLoading) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _fetchIndividualItems();
                      });
                    }
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }

                  final item = _filteredIndividualItems[index];
                  return _buildIndividualItemCard(item);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}