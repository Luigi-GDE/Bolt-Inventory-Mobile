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
import 'individual_items_page.dart';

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

class _InventoryPageState extends State<InventoryPage> {
  final InventoryService _service = InventoryService();
  final TextEditingController _searchController = TextEditingController();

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

  // Filter Data
  List<Supplier> _suppliers = [];
  List<Location> _locations = [];
  
  // Highlighted location for QR scanner navigation
  Location? _highlightedLocation;
  
  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    
    // Handle highlighted location from QR scanner
    _highlightedLocation = widget.highlightedLocation;
    
    if (_highlightedLocation != null) {
      // If we have a highlighted location, apply filter
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleHighlightedLocation();
      });
    }
    
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  void _onSearchChanged() {
    _filterStockItems();
  }

  // Method to select an inventory item and switch to Individual Items tab
  void _navigateToIndividualItems(InventoryItem item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => IndividualItemsPage(inventoryItem: item),
      ),
    );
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
          onTap: isPerItemTracking ? () => _navigateToIndividualItems(item) : null,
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
        onTap: isPerItemTracking ? () => _navigateToIndividualItems(item) : null,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildStockTab(),
    );
  }
}
