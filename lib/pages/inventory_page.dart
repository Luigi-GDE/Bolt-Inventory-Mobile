import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/inventory_item.dart';
import '../models/inventory_item_detail.dart';
import '../models/supplier.dart';
import '../models/location.dart';
import '../services/inventory_service.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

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
  bool _isIndividualCardView = true;
  int _individualCurrentPage = 0;
  final int _individualPageSize = 20;
  bool _hasMoreIndividualItems = true;

  // Filter Data
  List<Supplier> _suppliers = [];
  List<Location> _locations = [];
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    _searchController.addListener(_onSearchChanged);
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      _searchController.clear();
      if (_tabController.index == 0) {
        // Clear selection when going back to Stock Overview
        setState(() {
          _selectedInventoryForDetails = null;
          _individualItems.clear();
          _filteredIndividualItems.clear();
        });
        _fetchStockItems(refresh: true);
      } else {
        // If no item is selected, don't load anything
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
    await Future.wait([
      _fetchSuppliers(),
      _fetchLocations(),
      _fetchStockItems(),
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
          _filterStockItems();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stockErrorMessage = e.toString();
          _isStockLoading = false;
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

  Widget _buildStockItemCard(InventoryItem item) {
    final bool isPerItemTracking = item.trackingType == 'per_item';
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF4DB6AC).withValues(alpha: 0.3), 
          width: 1.5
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
          // Only make tappable if it's per-item tracking
          onTap: isPerItemTracking ? () => _switchToIndividualItemsTab(item) : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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

  Widget _buildStockItemRow(InventoryItem item) {
    final bool isPerItemTracking = item.trackingType == 'per_item';
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        // Only make tappable if it's per-item tracking
        onTap: isPerItemTracking ? () => _switchToIndividualItemsTab(item) : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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

  Widget _buildIndividualItemCard(InventoryItemDetail item) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
            const SizedBox(height: 8),
            Text(
              'Inventory #: ${item.inventoryNumber ?? 'N/A'}',
              style: GoogleFonts.roboto(fontSize: 14, color: const Color(0xFF0D47A1)),
            ),
            if (item.serialNumber?.isNotEmpty == true) ...[
              const SizedBox(height: 4),
              Text(
                'Serial: ${item.serialNumber}',
                style: GoogleFonts.roboto(fontSize: 14, color: const Color(0xFF0D47A1)),
              ),
            ],
            if (item.qrCode?.isNotEmpty == true || item.barcode?.isNotEmpty == true) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  if (item.qrCode?.isNotEmpty == true) ...[
                    Icon(Icons.qr_code, size: 16, color: const Color(0xFF4DB6AC)),
                    const SizedBox(width: 4),
                    Text(
                      item.qrCode!,
                      style: GoogleFonts.roboto(fontSize: 12, color: const Color(0xFF0D47A1)),
                    ),
                  ],
                  if (item.barcode?.isNotEmpty == true) ...[
                    if (item.qrCode?.isNotEmpty == true) const SizedBox(width: 12),
                    Icon(Icons.barcode_reader, size: 16, color: const Color(0xFF4DB6AC)),
                    const SizedBox(width: 4),
                    Text(
                      item.barcode!,
                      style: GoogleFonts.roboto(fontSize: 12, color: const Color(0xFF0D47A1)),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildIndividualItemRow(InventoryItemDetail item) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                item.itemName ?? 'Unknown Item',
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
                item.serialNumber ?? 'No Serial',
                style: GoogleFonts.robotoMono(
                  fontSize: 12,
                  color: const Color(0xFF0D47A1).withValues(alpha: 0.7),
                ),
                overflow: TextOverflow.ellipsis,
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
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _getStatusColor(item.status),
                ),
              ),
            ),
          ],
        ),
        subtitle: item.qrCode != null || item.barcode != null
            ? Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    if (item.qrCode?.isNotEmpty == true) ...[
                      Icon(Icons.qr_code, size: 14, color: const Color(0xFF4DB6AC)),
                      const SizedBox(width: 4),
                      Text(
                        item.qrCode!,
                        style: GoogleFonts.roboto(
                          fontSize: 11,
                          color: const Color(0xFF0D47A1).withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                    if (item.barcode?.isNotEmpty == true) ...[
                      if (item.qrCode?.isNotEmpty == true) const SizedBox(width: 12),
                      Icon(Icons.barcode_reader, size: 14, color: const Color(0xFF4DB6AC)),
                      const SizedBox(width: 4),
                      Text(
                        item.barcode!,
                        style: GoogleFonts.roboto(
                          fontSize: 11,
                          color: const Color(0xFF0D47A1).withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ],
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildStockTab() {
    if (_isStockLoading && _stockItems.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_stockErrorMessage != null && _stockItems.isEmpty) {
      return Center(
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
      );
    }

    if (_filteredStockItems.isEmpty) {
      return Center(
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
      );
    }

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
                child: Container(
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
                return _isStockCardView 
                    ? _buildStockItemCard(item)
                    : _buildStockItemRow(item);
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
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_individualErrorMessage != null && _individualItems.isEmpty) {
      return Center(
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
      );
    }

    if (_filteredIndividualItems.isEmpty) {
      return Center(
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
      );
    }

    return Column(
      children: [
        // Selected inventory header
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Individual Items',
                      style: GoogleFonts.roboto(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    Text(
                      _selectedInventoryForDetails!.itemName,
                      style: GoogleFonts.roboto(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              // View toggle button
              IconButton(
                onPressed: () {
                  setState(() {
                    _isIndividualCardView = !_isIndividualCardView;
                  });
                },
                icon: Icon(
                  _isIndividualCardView ? Icons.table_rows : Icons.grid_view,
                  color: Colors.white,
                  size: 24,
                ),
                tooltip: 'Toggle View',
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
                    _fetchIndividualItems();
                  }
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final item = _filteredIndividualItems[index];
                return _isIndividualCardView 
                    ? _buildIndividualItemCard(item)
                    : _buildIndividualItemRow(item);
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
