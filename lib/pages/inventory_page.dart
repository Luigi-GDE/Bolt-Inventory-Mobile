import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/inventory_item.dart';
import '../models/inventory_item_detail.dart';
import '../models/supplier.dart';
import '../models/location.dart';
import '../services/inventory_service.dart';
import '../widgets/inventory_skeleton.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import 'package:qr_flutter/qr_flutter.dart';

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
}

class InventoryPage extends StatefulWidget {
  final InventoryItemDetail? highlightedItem;
  final Location? highlightedLocation;
  
  const InventoryPage({
    super.key,
    this.highlightedItem,
    this.highlightedLocation,
  });

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> with SingleTickerProviderStateMixin {
  final InventoryService _service = InventoryService();
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;

  // Stock Overview Tab Data
  List<InventoryItem> _stockItems = [];
  List<InventoryItem> _filteredStockItems = [];
  bool _isStockLoading = true;
  bool _isInitialStockLoad = true; // Track if this is the first load
  String? _stockErrorMessage;
  bool _isStockCardView = true;
  String _stockSortBy = 'name';
  bool _stockSortAscending = true;
  String? _selectedSupplier;
  String? _selectedLocation;
  bool _lowStockOnly = false;
  final int _stockPageSize = 20;
  bool _hasMoreStockItems = true;

  // Individual Items Tab Data
  InventoryItem? _selectedInventoryForDetails; // Selected inventory item
  List<InventoryItemDetail> _individualItems = [];
  List<InventoryItemDetail> _filteredIndividualItems = [];
  bool _isIndividualLoading = false;
  String? _individualErrorMessage;

  int _individualCurrentPage = 0;
  final int _individualPageSize = 20;
  bool _hasMoreIndividualItems = true;

  // Filter Data
  List<Supplier> _suppliers = [];
  List<Location> _locations = [];
  
  // Highlighted item for QR scanner navigation
  InventoryItemDetail? _highlightedItem;
  Location? _highlightedLocation;
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    _searchController.addListener(_onSearchChanged);
    
    // Handle highlighted item from QR scanner
    _highlightedItem = widget.highlightedItem;
    _highlightedLocation = widget.highlightedLocation;
    
    if (_highlightedItem != null) {
      // If we have a highlighted item, start on the Individual Items tab
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tabController.animateTo(1);
        _handleHighlightedItem();
      });
    } else if (_highlightedLocation != null) {
      // If we have a highlighted location, stay on Stock Overview tab and apply filter
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tabController.animateTo(0); // Stay on Stock Overview
        _handleHighlightedLocation();
      });
    }
    
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _handleHighlightedItem() async {
    if (_highlightedItem != null) {
      // Use post-frame callback to avoid setState during build
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Find the inventory item that contains this individual item
        final inventoryId = _highlightedItem!.inventoryId;
        
        // Find the inventory item in the stock items
        final inventoryItem = _stockItems.firstWhere(
          (item) => item.id == inventoryId,
          orElse: () => InventoryItem(
            id: inventoryId,
            itemName: _highlightedItem!.itemName ?? 'Unknown Item',
            inventoryNumber: _highlightedItem!.inventoryNumber ?? 'Unknown',
            quantity: 1,
            lowStockThreshold: 0,
            createdAt: DateTime.now(),
            trackingType: 'per_item',
          ),
        );
        
        // Set the selected inventory item and load individual items
        _selectedInventoryForDetails = inventoryItem;
        await _fetchIndividualItems(refresh: true);
      });
    }
  }

  void _handleHighlightedLocation() async {
    if (_highlightedLocation != null) {
      // Use post-frame callback to avoid setState during build
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Set the location filter to show items from the scanned location
        setState(() {
          _selectedLocation = _highlightedLocation!.id;
        });
        // Refresh the stock items with the location filter applied
        await _fetchStockItems(refresh: true);
      });
    }
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      _searchController.clear();
      if (_tabController.index == 0) {
        // Clear selection when going back to Stock Overview
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _selectedInventoryForDetails = null;
              _individualItems.clear();
              _filteredIndividualItems.clear();
            });
            
            // Show skeleton loading briefly when switching back to stock tab if we have cached data
            if (!_isInitialStockLoad && _stockItems.isNotEmpty) {
              setState(() {
                _isStockLoading = true;
              });
              
              // Brief delay to show skeleton, then show cached data
              Future.delayed(const Duration(milliseconds: 400), () {
                if (mounted) {
                  setState(() {
                    _isStockLoading = false;
                  });
                }
              });
            } else {
              _fetchStockItems(refresh: true);
            }
          }
        });
      } else {
        // If no item is selected, don't load anything
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            if (_selectedInventoryForDetails == null) {
              setState(() {
                _individualItems.clear();
                _filteredIndividualItems.clear();
                _isIndividualLoading = false;
              });
            } else {
              _fetchIndividualItems(refresh: true);
            }
          }
        });
      }
    }
  }

  void _onSearchChanged() {
    if (_tabController.index == 0) {
      _filterStockItems();
    } else {
      _filterIndividualItems();
    }
  }

  // Method to select an inventory item and switch to Individual Items tab
  void _switchToIndividualItemsTab(InventoryItem item) {
    setState(() {
      _selectedInventoryForDetails = item;
      _individualItems.clear();
      _filteredIndividualItems.clear();
      _individualCurrentPage = 0;
      _hasMoreIndividualItems = true;
    });
    
    // Switch to Individual Items tab
    _tabController.animateTo(1);
    
    // Fetch individual items for the selected inventory
    _fetchIndividualItems(refresh: true);
  }

  Future<void> _loadInitialData() async {
    // Start background sync and data loading in parallel
    await Future.wait([
      _fetchSuppliers(),
      _fetchLocations(),
      _fetchStockItems(),
      _syncQuantitiesInBackground(), // Sync quantities in background on app load
    ]);
    // Don't load individual items initially - they'll be loaded when an item is selected
  }

  Future<void> _fetchSuppliers() async {
    try {
      final suppliers = await _service.getAllSuppliers();
      if (mounted) {
        setState(() {
          _suppliers = suppliers;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stockErrorMessage = 'Failed to load suppliers: ${e.toString()}';
        });
      }
    }
  }

  Future<void> _fetchLocations() async {
    try {
      final locations = await _service.getAllLocations();
      if (mounted) {
        setState(() {
          _locations = locations;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stockErrorMessage = 'Failed to load locations: ${e.toString()}';
        });
      }
    }
  }

  Future<void> _fetchStockItems({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _hasMoreStockItems = true;
        _stockItems.clear();
        _filteredStockItems.clear();
      });
    }

    if (!_hasMoreStockItems) return;

    setState(() {
      _isStockLoading = true;
      _stockErrorMessage = null;
    });

    try {
      final items = await _service.getFilteredInventoryItems(
        searchTerm: _searchController.text.trim(),
      );

      if (mounted) {
        setState(() {
          if (refresh) {
            _stockItems = items;
          } else {
            _stockItems.addAll(items);
          }
          _hasMoreStockItems = items.length == _stockPageSize;
          _isStockLoading = false;
          _isInitialStockLoad = false; // Mark that initial stock load is complete
          _filterStockItems();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stockErrorMessage = e.toString();
          _isStockLoading = false;
          _isInitialStockLoad = false; // Mark that initial stock load is complete even on error
        });
      }
    }
  }

  Future<void> _fetchIndividualItems({bool refresh = false}) async {
    // Don't fetch if no inventory item is selected
    if (_selectedInventoryForDetails == null) {
      setState(() {
        _individualItems.clear();
        _filteredIndividualItems.clear();
        _isIndividualLoading = false;
      });
      return;
    }

    if (refresh) {
      setState(() {
        _individualCurrentPage = 0;
        _hasMoreIndividualItems = true;
        _individualItems.clear();
        _filteredIndividualItems.clear();
      });
    }

    if (!_hasMoreIndividualItems) return;

    setState(() {
      _isIndividualLoading = true;
      _individualErrorMessage = null;
    });

    try {
      final itemDetailService = InventoryItemDetailService();
      final items = await itemDetailService.getItemsForInventoryPaginated(
        inventoryId: _selectedInventoryForDetails!.id,
        page: _individualCurrentPage,
        limit: _individualPageSize,
      );

      if (mounted) {
        setState(() {
          if (refresh) {
            _individualItems = items;
          } else {
            _individualItems.addAll(items);
          }
          _hasMoreIndividualItems = items.length == _individualPageSize;
          _individualCurrentPage++;
          _isIndividualLoading = false;
          _filterIndividualItems();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _individualErrorMessage = e.toString();
          _isIndividualLoading = false;
        });
      }
    }
  }

  void _filterStockItems() {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) {
      _filteredStockItems = List.from(_stockItems);
    } else {
      _filteredStockItems = _stockItems.where((item) {
        return item.itemName.toLowerCase().contains(query) ||
            item.inventoryNumber.toLowerCase().contains(query) ||
            (item.supplierName?.toLowerCase().contains(query) ?? false) ||
            (item.locationName?.toLowerCase().contains(query) ?? false);
      }).toList();
    }
    if (mounted) setState(() {});
  }

  void _filterIndividualItems() {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) {
      _filteredIndividualItems = List.from(_individualItems);
    } else {
      _filteredIndividualItems = _individualItems.where((item) {
        return (item.itemName?.toLowerCase().contains(query) ?? false) ||
            (item.inventoryNumber?.toLowerCase().contains(query) ?? false) ||
            (item.serialNumber?.toLowerCase().contains(query) ?? false) ||
            (item.qrCode?.toLowerCase().contains(query) ?? false) ||
            (item.barcode?.toLowerCase().contains(query) ?? false);
      }).toList();
    }
    if (mounted) setState(() {});
  }

  // Background sync inventory quantities method
  Future<void> _syncQuantitiesInBackground() async {
    try {
      // Perform the sync silently in the background
      await _service.syncInventoryQuantities();
    } catch (e) {
      // Log error but don't show UI errors for background sync
      debugPrint('Background sync failed: $e');
    }
  }

  void _showStockFilters() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildStockFilterSheet(),
    );
  }

  Widget _buildStockFilterSheet() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Text(
                  'Filter Stock Overview',
                  style: GoogleFonts.roboto(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedSupplier = null;
                      _selectedLocation = null;
                      _lowStockOnly = false;
                      _stockSortBy = 'name';
                      _stockSortAscending = true;
                    });
                    _fetchStockItems(refresh: true);
                    Navigator.pop(context);
                  },
                  child: const Text('Clear All'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Low Stock Filter
                SwitchListTile(
                  title: const Text('Show only low stock items'),
                  value: _lowStockOnly,
                  onChanged: (value) {
                    setState(() {
                      _lowStockOnly = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
                // Supplier Filter
                DropdownButtonFormField<String>(
                  value: _selectedSupplier,
                  decoration: InputDecoration(
                    labelText: 'Filter by Supplier',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('All Suppliers'),
                    ),
                    ..._suppliers.map((supplier) => DropdownMenuItem(
                      value: supplier.id,
                      child: Text(supplier.name),
                    )),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedSupplier = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
                // Location Filter
                DropdownButtonFormField<String>(
                  value: _selectedLocation,
                  decoration: InputDecoration(
                    labelText: 'Filter by Location',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('All Locations'),
                    ),
                    ..._locations.map((location) => DropdownMenuItem(
                      value: location.id,
                      child: Text(location.name),
                    )),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedLocation = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
                // Sort Options
                Text(
                  'Sort By',
                  style: GoogleFonts.roboto(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _stockSortBy,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'name', child: Text('Item Name')),
                    DropdownMenuItem(value: 'stock_level', child: Text('Stock Level')),
                    DropdownMenuItem(value: 'created_at', child: Text('Date Created')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _stockSortBy = value!;
                    });
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Ascending Order'),
                  value: _stockSortAscending,
                  onChanged: (value) {
                    setState(() {
                      _stockSortAscending = value;
                    });
                  },
                ),
              ],
            ),
          ),
          // Apply Button
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  _fetchStockItems(refresh: true);
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Apply Filters'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getStatusDisplayName(ItemStatus status) {
    switch (status) {
      case ItemStatus.inStock:
        return 'In Stock';
      case ItemStatus.outOfStock:
        return 'Out of Stock';
      case ItemStatus.reserved:
        return 'Reserved';
      case ItemStatus.damaged:
        return 'Damaged';
      case ItemStatus.maintenance:
        return 'Maintenance';
    }
  }

  Color _getStatusColor(ItemStatus status) {
    switch (status) {
      case ItemStatus.inStock:
        return const Color(0xFF4DB6AC); // Primary teal
      case ItemStatus.outOfStock:
        return const Color(0xFF0D47A1); // Deep blue
      case ItemStatus.reserved:
        return const Color(0xFFFFA726); // Secondary orange
      case ItemStatus.damaged:
        return const Color(0xFF0D47A1); // Deep blue
      case ItemStatus.maintenance:
        return const Color(0xFFFFA726); // Secondary orange
    }
  }

  Widget _buildStockItemCard(InventoryItem item, {bool isHighlighted = false}) {
    final bool isPerItemTracking = item.trackingType == 'per_item';
    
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
          // Only make tappable if it's per-item tracking
          onTap: isPerItemTracking ? () => _switchToIndividualItemsTab(item) : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isHighlighted) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4DB6AC),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on, color: Colors.white, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          'IN SCANNED LOCATION',
                          style: GoogleFonts.roboto(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                // Header with item name and low stock warning
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.itemName,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0D47A1),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Low stock warning
                    if (item.isLowStock) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFA726).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFFFA726).withValues(alpha: 0.4),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.warning_rounded,
                              color: Color(0xFFFFA726),
                              size: 12,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "LOW",
                              style: GoogleFonts.roboto(
                                color: const Color(0xFFFFA726),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                
                // Stock level section (desktop-inspired grey background)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 16,
                        color: item.isLowStock 
                            ? const Color(0xFFFFA726) 
                            : const Color(0xFF4DB6AC),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isPerItemTracking 
                              ? "${item.quantity} individual items"
                              : "${item.quantity} units in stock",
                          style: GoogleFonts.roboto(
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF0D47A1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Location info and QR code indicator
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined, 
                      size: 14, 
                      color: Colors.grey.shade500
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        item.locationName ?? 'N/A',
                        style: GoogleFonts.roboto(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // QR code icon for per-item tracking (bottom right)
                    if (isPerItemTracking) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4DB6AC).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: const Color(0xFF4DB6AC).withValues(alpha: 0.4),
                            width: 1,
                          ),
                        ),
                        child: const Icon(
                          Icons.qr_code,
                          color: Color(0xFF4DB6AC),
                          size: 14,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStockItemRow(InventoryItem item, {bool isHighlighted = false}) {
    final bool isPerItemTracking = item.trackingType == 'per_item';
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isHighlighted 
          ? const Color(0xFF4DB6AC).withValues(alpha: 0.05)
          : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isHighlighted 
            ? const Color(0xFF4DB6AC)
            : Colors.grey.shade200,
          width: isHighlighted ? 2 : 1,
        ),
      ),
      child: ListTile(
        // Only make tappable if it's per-item tracking
        onTap: isPerItemTracking ? () => _switchToIndividualItemsTab(item) : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: isHighlighted 
          ? Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Color(0xFF4DB6AC),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_on, color: Colors.white, size: 16),
            )
          : null,
        title: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                item.itemName,
                style: GoogleFonts.roboto(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                item.inventoryNumber,
                style: GoogleFonts.robotoMono(
                  fontSize: 12,
                  color: const Color(0xFF0D47A1).withValues(alpha: 0.7),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              width: 60,
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: item.isLowStock 
                      ? const Color(0xFFFFA726).withValues(alpha: 0.1) 
                      : const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${item.quantity}',
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: item.isLowStock 
                        ? const Color(0xFFFFA726) 
                        : const Color(0xFF4DB6AC),
                  ),
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  [
                    if (item.supplierName != null) item.supplierName!,
                    item.locationName ?? 'N/A',
                  ].join(' • '),
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    color: const Color(0xFF0D47A1).withValues(alpha: 0.6),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // QR code icon for per-item tracking (bottom right)
              if (isPerItemTracking) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Icon(
                    Icons.qr_code,
                    color: Color(0xFF4DB6AC),
                    size: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        trailing: item.isLowStock 
            ? const Icon(
                Icons.warning_rounded,
                color: Color(0xFFFFA726),
                size: 20,
              )
            : null,
      ),
    );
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
          onTap: () => _showItemDetailsDialog(item),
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
                      if (item.barcode?.isNotEmpty == true)
                        _buildDetailRow('Barcode', item.barcode!),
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



  Widget _buildStockTab() {
    // Error state (only if no items and there's an error)
    if (_stockErrorMessage != null && _stockItems.isEmpty && !_isStockLoading) {
      return Column(
        children: [
          // Search and view toggle buttons section (always shown)
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                // Search bar
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: Color(0xFF0D47A1)),
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        hintStyle: TextStyle(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Colors.white, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // View toggle and filter buttons
                IconButton(
                  onPressed: () {
                    setState(() {
                      _isStockCardView = !_isStockCardView;
                    });
                  },
                  icon: Icon(
                    _isStockCardView ? Icons.table_rows : Icons.grid_view,
                    color: Colors.white,
                    size: 24,
                  ),
                  tooltip: 'Toggle View',
                ),
                IconButton(
                  onPressed: _showStockFilters,
                  icon: const Icon(Icons.filter_list, color: Colors.white, size: 24),
                  tooltip: 'Filter & Sort',
                ),
              ],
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
                    'Error loading stock items',
                    style: GoogleFonts.roboto(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _stockErrorMessage!,
                    style: GoogleFonts.roboto(color: const Color(0xFF0D47A1)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => _fetchStockItems(refresh: true),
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
      );
    }

    // Loading state with skeleton
    if (_isStockLoading && (_stockItems.isEmpty || _isInitialStockLoad)) {
      return Column(
        children: [
          // Search and view toggle buttons section (always shown)
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                // Search bar
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: Color(0xFF0D47A1)),
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        hintStyle: TextStyle(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Colors.white, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // View toggle and filter buttons
                IconButton(
                  onPressed: () {
                    setState(() {
                      _isStockCardView = !_isStockCardView;
                    });
                  },
                  icon: Icon(
                    _isStockCardView ? Icons.table_rows : Icons.grid_view,
                    color: Colors.white,
                    size: 24,
                  ),
                  tooltip: 'Toggle View',
                ),
                IconButton(
                  onPressed: _showStockFilters,
                  icon: const Icon(Icons.filter_list, color: Colors.white, size: 24),
                  tooltip: 'Filter & Sort',
                ),
              ],
            ),
          ),
          // Skeleton loading
          Expanded(
            child: buildInventorySkeletonList(
              isCardView: _isStockCardView,
              itemCount: 8,
            ),
          ),
        ],
      );
    }

    // Empty state
    if (_filteredStockItems.isEmpty && !_isStockLoading) {
      return Column(
        children: [
          // Search and view toggle buttons section (always shown)
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                // Search bar
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: Color(0xFF0D47A1)),
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        hintStyle: TextStyle(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Colors.white, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // View toggle and filter buttons
                IconButton(
                  onPressed: () {
                    setState(() {
                      _isStockCardView = !_isStockCardView;
                    });
                  },
                  icon: Icon(
                    _isStockCardView ? Icons.table_rows : Icons.grid_view,
                    color: Colors.white,
                    size: 24,
                  ),
                  tooltip: 'Toggle View',
                ),
                IconButton(
                  onPressed: _showStockFilters,
                  icon: const Icon(Icons.filter_list, color: Colors.white, size: 24),
                  tooltip: 'Filter & Sort',
                ),
              ],
            ),
          ),
          // Empty state content
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inventory_2_outlined, size: 64, color: const Color(0xFF4DB6AC)),
                  const SizedBox(height: 16),
                  Text(
                    'No stock items found',
                    style: GoogleFonts.roboto(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Try adjusting your search or filters',
                    style: GoogleFonts.roboto(color: const Color(0xFF0D47A1)),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // Data loaded - show actual content
    return Column(
      children: [
        // Search and view toggle buttons section
        Container(
          color: const Color(0xFF4DB6AC),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              // Search bar
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Color(0xFF0D47A1)),
                    decoration: InputDecoration(
                      hintText: 'Search items...',
                      hintStyle: TextStyle(color: Colors.grey.shade500),
                      prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Colors.white, width: 2),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      isDense: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // View toggle and filter buttons
              IconButton(
                onPressed: () {
                  setState(() {
                    _isStockCardView = !_isStockCardView;
                  });
                },
                icon: Icon(
                  _isStockCardView ? Icons.table_rows : Icons.grid_view,
                  color: Colors.white,
                  size: 24,
                ),
                tooltip: 'Toggle View',
              ),
              IconButton(
                onPressed: _showStockFilters,
                icon: const Icon(Icons.filter_list, color: Colors.white, size: 24),
                tooltip: 'Filter & Sort',
              ),
            ],
          ),
        ),
        // Stock items list
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _fetchStockItems(refresh: true),
            child: ListView.builder(
              itemCount: _filteredStockItems.length + (_hasMoreStockItems ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _filteredStockItems.length) {
                  // Load more indicator
                  if (!_isStockLoading) {
                    _fetchStockItems();
                  }
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final item = _filteredStockItems[index];
                final isHighlighted = _highlightedLocation != null && item.locationId == _highlightedLocation!.id;
                return _isStockCardView 
                    ? _buildStockItemCard(item, isHighlighted: isHighlighted)
                    : _buildStockItemRow(item, isHighlighted: isHighlighted);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIndividualTab() {
    // Show message when no inventory item is selected
    if (_selectedInventoryForDetails == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 64, color: const Color(0xFF4DB6AC)),
            const SizedBox(height: 16),
            Text(
              'Select an inventory item',
              style: GoogleFonts.roboto(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Go to Stock Overview and tap on an item to view its individual items',
              style: GoogleFonts.roboto(color: const Color(0xFF0D47A1)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _tabController.animateTo(0),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Go to Stock Overview'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    if (_isIndividualLoading && _individualItems.isEmpty) {
      return Column(
        children: [
          // Header section
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _tabController.animateTo(0),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _selectedInventoryForDetails!.itemName,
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
          // Skeleton loading
          Expanded(
            child: buildIndividualItemSkeletonList(itemCount: 10),
          ),
        ],
      );
    }

    if (_individualErrorMessage != null && _individualItems.isEmpty) {
      return Column(
        children: [
          // Header section
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _tabController.animateTo(0),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _selectedInventoryForDetails!.itemName,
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
                    _individualErrorMessage!,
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
      );
    }

    if (_filteredIndividualItems.isEmpty) {
      return Column(
        children: [
          // Header section
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _tabController.animateTo(0),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _selectedInventoryForDetails!.itemName,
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
                    _selectedInventoryForDetails != null
                        ? 'No individual items for "${_selectedInventoryForDetails!.itemName}"'
                        : 'Try adjusting your search or filters',
                    style: GoogleFonts.roboto(color: const Color(0xFF0D47A1)),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        // Header section (matches Stock Overview styling)
        Container(
          color: const Color(0xFF4DB6AC),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              IconButton(
                onPressed: () => _tabController.animateTo(0),
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _selectedInventoryForDetails!.itemName,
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
        // Individual items list
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _fetchIndividualItems(refresh: true),
            child: ListView.builder(
              itemCount: _filteredIndividualItems.length + (_hasMoreIndividualItems ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _filteredIndividualItems.length) {
                  // Load more indicator
                  if (!_isIndividualLoading) {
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
                final isHighlighted = _highlightedItem != null && item.id == _highlightedItem!.id;
                return _buildIndividualItemCard(item, isHighlighted: isHighlighted);
              },
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Tab bar and controls below the app bar
          Container(
            color: const Color(0xFF4DB6AC),
            child: Column(
              children: [
                // Tab bar
                TabBar(
                  controller: _tabController,
                  indicatorColor: Colors.transparent,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white.withValues(alpha: 0.7),
                  labelStyle: GoogleFonts.roboto(fontSize: 14, fontWeight: FontWeight.w600),
                  unselectedLabelStyle: GoogleFonts.roboto(fontSize: 14, fontWeight: FontWeight.w500),
                  dividerColor: Colors.transparent,
                  dividerHeight: 0,
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStateProperty.all(Colors.transparent),
                  tabs: const [
                    Tab(text: 'Stock Overview'),
                    Tab(text: 'Individual Items'),
                  ],
                ),
              ],
            ),
          ),
          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildStockTab(),
                _buildIndividualTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
