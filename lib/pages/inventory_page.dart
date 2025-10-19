import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/inventory_item.dart';
import '../models/inventory_item_detail.dart';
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
  String _stockSortBy = 'name';
  bool _stockSortAscending = true;
  String? _selectedLocation;
  bool _lowStockOnly = false;
  final int _stockPageSize = 20;
  bool _hasMoreStockItems = true;

  // Filter Data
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
      _fetchLocations(),
      _fetchStockItems(),
      _syncQuantitiesInBackground(), // Sync quantities in background on app load
    ]);
    // Don't load individual items initially - they'll be loaded when an item is selected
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
        lowStockOnly: _lowStockOnly,
        locationId: _selectedLocation,
        sortBy: _stockSortBy,
        sortAscending: _stockSortAscending,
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
    
    _filteredStockItems = _stockItems.where((item) {
      // Search filter (real-time search)
      bool matchesSearch = query.isEmpty || 
          item.itemName.toLowerCase().contains(query) ||
          item.inventoryNumber.toLowerCase().contains(query) ||
          (item.locationName?.toLowerCase().contains(query) ?? false);
      
      // Highlighted location filter (for QR scanner navigation)
      // This overrides the regular location filter when a location is highlighted from QR scanning
      bool matchesHighlightedLocation = _highlightedLocation == null || item.locationId == _highlightedLocation!.id;
      
      return matchesSearch && matchesHighlightedLocation;
    }).toList();
    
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

  void _showStockFilters() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StockFilterDialog(
        initialLowStockOnly: _lowStockOnly,
        initialSelectedLocation: _selectedLocation,
        initialSortBy: _stockSortBy,
        initialSortAscending: _stockSortAscending,
        locations: _locations,
      ),
    );
    
    if (result != null) {
      setState(() {
        _lowStockOnly = result['lowStockOnly'] ?? false;
        _selectedLocation = result['selectedLocation'];
        _stockSortBy = result['sortBy'] ?? 'name';
        _stockSortAscending = result['sortAscending'] ?? true;
      });
      _fetchStockItems(refresh: true);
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



  Widget _buildStockTab() {
    // Error state (only if no items and there's an error)
    if (_stockErrorMessage != null && _stockItems.isEmpty && !_isStockLoading) {
      return Column(
        children: [
          // Search and view toggle buttons section (always shown)
          Container(
            color: const Color(0xFF4DB6AC),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Search bar with styled filter button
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
                      style: const TextStyle(color: Color(0xFF0D47A1)),
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        hintStyle: TextStyle(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                // Location filter chip (shown when location is highlighted from QR scan)
                if (_highlightedLocation != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.orange.shade300,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 16,
                          color: Colors.orange.shade700,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _highlightedLocation!.name,
                          style: TextStyle(
                            color: Colors.orange.shade700,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _highlightedLocation = null;
                            });
                            _filterStockItems();
                          },
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: Colors.orange.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                // Styled filter button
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
                    onPressed: _showStockFilters,
                    icon: const Icon(
                      Icons.sort,
                      color: Colors.white,
                      size: 24,
                    ),
                    tooltip: 'Sort & Filter',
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
                      style: const TextStyle(color: Color(0xFF0D47A1)),
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        hintStyle: TextStyle(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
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
                    onPressed: _showStockFilters,
                    icon: const Icon(
                      Icons.sort,
                      color: Colors.white,
                      size: 24,
                    ),
                    tooltip: 'Sort & Filter',
                  ),
                ),
              ],
            ),
          ),
          // Skeleton loading
          Expanded(
            child: buildInventorySkeletonList(
              isCardView: true,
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
                      style: const TextStyle(color: Color(0xFF0D47A1)),
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        hintStyle: TextStyle(color: Colors.grey.shade500),
                        prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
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
                    onPressed: _showStockFilters,
                    icon: const Icon(
                      Icons.sort,
                      color: Colors.white,
                      size: 24,
                    ),
                    tooltip: 'Sort & Filter',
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
                    style: const TextStyle(color: Color(0xFF0D47A1)),
                    decoration: InputDecoration(
                      hintText: 'Search items...',
                      hintStyle: TextStyle(color: Colors.grey.shade500),
                      prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey.shade600),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.white, width: 2),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      isDense: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
                  onPressed: _showStockFilters,
                  icon: const Icon(
                    Icons.sort,
                    color: Colors.white,
                    size: 24,
                  ),
                  tooltip: 'Sort & Filter',
                ),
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
                return _buildStockItemCard(item, isHighlighted: isHighlighted);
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

class StockFilterDialog extends StatefulWidget {
  final bool initialLowStockOnly;
  final String? initialSelectedLocation;
  final String initialSortBy;
  final bool initialSortAscending;
  final List<Location> locations;

  const StockFilterDialog({
    super.key,
    required this.initialLowStockOnly,
    required this.initialSelectedLocation,
    required this.initialSortBy,
    required this.initialSortAscending,
    required this.locations,
  });

  @override
  State<StockFilterDialog> createState() => _StockFilterDialogState();
}

class _StockFilterDialogState extends State<StockFilterDialog> {
  late bool _lowStockOnly;
  late String? _selectedLocation;
  late String _sortBy;
  late bool _sortAscending;

  @override
  void initState() {
    super.initState();
    _lowStockOnly = widget.initialLowStockOnly;
    _selectedLocation = widget.initialSelectedLocation;
    _sortBy = widget.initialSortBy;
    _sortAscending = widget.initialSortAscending;
  }

  void _clearAllFilters() {
    setState(() {
      _selectedLocation = null;
      _lowStockOnly = false;
      _sortBy = 'name';
      _sortAscending = true;
    });
  }

  void _applyFilters() {
    Navigator.pop(context, {
      'lowStockOnly': _lowStockOnly,
      'selectedLocation': _selectedLocation,
      'sortBy': _sortBy,
      'sortAscending': _sortAscending,
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    
    // Responsive width: use smaller width on mobile, larger on tablets/desktop
    final dialogWidth = screenWidth < 600 ? screenWidth * 0.9 : 
                       screenWidth < 1000 ? 500.0 : 600.0;
    
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        width: dialogWidth,
        constraints: BoxConstraints(
          maxHeight: screenHeight * 0.8,
          minHeight: 300,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Custom title bar
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF4DB6AC).withValues(alpha: 0.05),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
                border: Border(
                  bottom: BorderSide(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.filter_list,
                    color: const Color(0xFF4DB6AC),
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Filter Stock Overview',
                      style: GoogleFonts.roboto(
                        fontSize: screenWidth < 600 ? 16 : 18,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0D47A1),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _clearAllFilters,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Clear All',
                      style: TextStyle(
                        color: const Color(0xFF4DB6AC),
                        fontSize: screenWidth < 600 ? 12 : 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Content area
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Low Stock Filter
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF4DB6AC).withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.2),
                  ),
                ),
                child: SwitchListTile(
                  title: Text(
                    'Show only low stock items',
                    style: GoogleFonts.roboto(
                      color: const Color(0xFF0D47A1),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  value: _lowStockOnly,
                  activeColor: const Color(0xFF4DB6AC),
                  onChanged: (value) {
                    setState(() {
                      _lowStockOnly = value;
                    });
                  },
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                ),
              ),
              const SizedBox(height: 16),
              // Location Filter
              Text(
                'Location Filter',
                style: GoogleFonts.roboto(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _selectedLocation,
                decoration: InputDecoration(
                  labelText: 'Filter by Location',
                  labelStyle: TextStyle(color: const Color(0xFF4DB6AC)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: const Color(0xFF4DB6AC).withValues(alpha: 0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF4DB6AC), width: 2),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: const Color(0xFF4DB6AC).withValues(alpha: 0.3)),
                  ),
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Text('All Locations'),
                  ),
                  ...widget.locations.map((location) => DropdownMenuItem(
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
                'Sort Options',
                style: GoogleFonts.roboto(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _sortBy,
                decoration: InputDecoration(
                  labelText: 'Sort By',
                  labelStyle: TextStyle(color: const Color(0xFF4DB6AC)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: const Color(0xFF4DB6AC).withValues(alpha: 0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF4DB6AC), width: 2),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: const Color(0xFF4DB6AC).withValues(alpha: 0.3)),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'name', child: Text('Item Name')),
                  DropdownMenuItem(value: 'stock_level', child: Text('Stock Level')),
                  DropdownMenuItem(value: 'created_at', child: Text('Date Created')),
                ],
                onChanged: (value) {
                  setState(() {
                    _sortBy = value!;
                  });
                },
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF4DB6AC).withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF4DB6AC).withValues(alpha: 0.2),
                  ),
                ),
                child: SwitchListTile(
                  title: Text(
                    'Ascending Order',
                    style: GoogleFonts.roboto(
                      color: const Color(0xFF0D47A1),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    _sortAscending ? 'A to Z, Low to High' : 'Z to A, High to Low',
                    style: GoogleFonts.roboto(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                  value: _sortAscending,
                  activeColor: const Color(0xFF4DB6AC),
                  onChanged: (value) {
                    setState(() {
                      _sortAscending = value;
                    });
                  },
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                ),
              ),
            ],
                ),
              ),
            ),
            // Action buttons at the bottom
            Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: const Color(0xFF4DB6AC).withValues(alpha: 0.2),
              width: 1,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              child: Text(
                'Cancel',
                style: GoogleFonts.roboto(
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                  fontSize: screenWidth < 600 ? 13 : 14,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: _applyFilters,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4DB6AC),
                foregroundColor: Colors.white,
                elevation: 2,
                padding: EdgeInsets.symmetric(
                  horizontal: screenWidth < 600 ? 16 : 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    'Apply Filters',
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w600,
                      fontSize: screenWidth < 600 ? 13 : 14,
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
      ),
    );
  }
}
