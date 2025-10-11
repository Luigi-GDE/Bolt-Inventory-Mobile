import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'config/supabase_config.dart';
import 'pages/inventory_page.dart';
import 'pages/shipments_page.dart';
import 'pages/home_page.dart';
import 'pages/notifications_page.dart';
import 'pages/settings_page.dart';
import 'pages/splash_page.dart';
import 'models/inventory_item_detail.dart';
import 'models/location.dart';
import 'widgets/no_overscroll_behavior.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SupabaseConfig.initialize();
  } catch (e) {
    // Initialization error handling
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Bolt Inventory',
      theme: ThemeData(
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.light(
          primary: const Color(0xFF4DB6AC),
          secondary: const Color(0xFFFFA726),
          surface: Colors.white,
          onPrimary: Colors.white,
          onSurface: const Color(0xFF0D47A1),
        ),
        textTheme: GoogleFonts.robotoTextTheme(
          Theme.of(context).textTheme,
        ).copyWith(
          titleLarge: GoogleFonts.roboto(
            color: const Color(0xFF0D47A1),
            fontWeight: FontWeight.bold,
          ),
          bodyMedium: GoogleFonts.roboto(
            color: Colors.black87,
          ),
        ),
      ),
      home: const SplashPage(),
    );
  }
}

class MyHomePage extends StatefulWidget {
  final int? initialTab;
  final InventoryItemDetail? highlightedItem;
  final Location? highlightedLocation;
  
  const MyHomePage({
    super.key,
    this.initialTab,
    this.highlightedItem,
    this.highlightedLocation,
  });

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  late int _selectedIndex;
  late List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialTab ?? 2;
    _pages = [
      const ShipmentsPage(),
      InventoryPage(
        highlightedItem: widget.highlightedItem,
        highlightedLocation: widget.highlightedLocation,
      ),
      const HomePage(),
      const NotificationsPage(),
      const SettingsPage(),
    ];
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        toolbarHeight: 8,
      ),
      body: ScrollConfiguration(
        behavior: NoOverscrollBehavior(),
        child: _pages[_selectedIndex],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              spreadRadius: 0,
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          backgroundColor: Colors.white,
          type: BottomNavigationBarType.fixed,
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          selectedItemColor: Theme.of(context).colorScheme.primary,
          unselectedItemColor: Colors.grey.shade400,
          selectedLabelStyle: GoogleFonts.roboto(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: GoogleFonts.roboto(
            fontSize: 12,
            fontWeight: FontWeight.w400,
          ),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.local_shipping),
              label: 'Shipments',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.inventory_2),
              label: 'Inventory',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.home),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.notifications),
              label: 'Notifications',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

// QR Scanner Screen for shipments
class QRScannerScreen extends StatefulWidget {
  final Function(String itemId)? onItemScanned;
  final Function(String locationId)? onLocationScanned;
  final bool isShipmentMode;
  final bool isIncomingShipment;
  
  const QRScannerScreen({
    super.key,
    this.onItemScanned,
    this.onLocationScanned,
    this.isShipmentMode = false,
    this.isIncomingShipment = false,
  });
  
  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen> with SingleTickerProviderStateMixin {
  MobileScannerController? _scannerController;
  bool _isScannerActive = false;
  bool _isProcessing = false;
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _startScanner() async {
    try {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
        torchEnabled: false,
        returnImage: false,
      );
      
      if (mounted) {
        setState(() {
          _isScannerActive = true;
          _isProcessing = false;
        });
        
        _animationController.reset();
      }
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
    _animationController.stop();
    _animationController.reset();
    
    if (mounted) {
      setState(() {
        _isScannerActive = false;
        _isProcessing = false;
      });
    }
  }

  void _onBarcodeDetected(BarcodeCapture capture) async {
    final List<Barcode> barcodes = capture.barcodes;
    
    if (barcodes.isNotEmpty && !_isProcessing) {
      final barcode = barcodes.first;
      final code = barcode.rawValue ?? barcode.displayValue;
      
      if (code != null && code.isNotEmpty) {
        if (mounted) {
          setState(() {
            _isProcessing = true;
          });
        }
        
        _animationController.reset();
        _animationController.repeat();
        
        try {
          // First check if the QR code belongs to a location
          final locationResponse = await SupabaseConfig.client
              .from('locations')
              .select('*')
              .eq('qr_code', code)
              .maybeSingle();
          
          if (locationResponse != null) {
            // Location QR code found
            if (mounted) {
              setState(() {
                _isProcessing = false;
                _isScannerActive = false;
              });
            }
            
            _animationController.stop();
            _scannerController?.stop();
            
            if (widget.isShipmentMode && widget.onLocationScanned != null) {
              // In shipment mode, call the callback for location
              final location = Location.fromJson(locationResponse);
              widget.onLocationScanned!(location.id);
            } else {
              // Normal mode - show location details dialog
              final location = Location.fromJson(locationResponse);
              _showLocationDetailsDialog(location);
            }
            return;
          }
          
          // For incoming shipments, accept any code without validation
          if (widget.isIncomingShipment && widget.onItemScanned != null) {
            if (mounted) {
              setState(() {
                _isProcessing = false;
                _isScannerActive = false;
              });
            }
            
            _animationController.stop();
            _scannerController?.stop();
            
            // Pass the raw scanned code directly to the callback
            widget.onItemScanned!(code);
            return;
          }
          
          // If not a location QR code, check for individual items
          final response = await _findItemByCode(code);
          
          if (response != null) {
            final item = InventoryItemDetail.fromJson(response);
            
            if (mounted) {
              setState(() {
                _isProcessing = false;
                _isScannerActive = false;
              });
            }
            
            _animationController.stop();
            _scannerController?.stop();
            
            if (widget.isShipmentMode && widget.onItemScanned != null) {
              // In shipment mode, call the callback for item
              widget.onItemScanned!(item.id);
            } else {
              // Normal mode - show item details dialog
              _showItemDetailsDialog(item);
            }
          } else {
            // Item not found
            if (mounted) {
              setState(() {
                _isProcessing = false;
                _isScannerActive = false;
              });
            }
            _animationController.stop();
            _scannerController?.stop();
            _showNotRecognizedDialog(code);
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _isProcessing = false;
              _isScannerActive = false;
            });
          }
          _animationController.stop();
          _scannerController?.stop();
          _showNotRecognizedDialog(code);
        }
      }
    }
  }

  void _restartScan() {
    if (mounted) {
      setState(() {
        _isProcessing = false;
        _isScannerActive = true;
      });
    }
    _animationController.reset();
    _animationController.repeat();
    _scannerController?.start();
  }

  void _showNotRecognizedDialog(String code) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.search_off, color: Colors.grey[600], size: 24),
              const SizedBox(width: 12),
              Text(
                'Not Recognised',
                style: GoogleFonts.roboto(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          content: Text(
            'The scanned code was not found in the inventory database.',
            style: GoogleFonts.roboto(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _restartScan();
              },
              child: Text(
                'Scan Again',
                style: GoogleFonts.roboto(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Close',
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

  // Method to find item by code with comprehensive search
  Future<Map<String, dynamic>?> _findItemByCode(String code) async {
    try {
      var response = await SupabaseConfig.client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('qr_code', code)
          .maybeSingle();
      
      return response;
    } catch (e) {
      return null;
    }
  }

  void _showItemDetailsDialog(InventoryItemDetail item) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                        'Item Found',
                        style: GoogleFonts.roboto(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                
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
                      if (item.inventoryNumber != null) ...[
                        _buildDetailRow('Inventory #', item.inventoryNumber!),
                      ],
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
                
                const SizedBox(height: 20),
                
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          _restartScan();
                        },
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: const Color(0xFF4DB6AC)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'Scan Again',
                          style: GoogleFonts.roboto(
                            color: const Color(0xFF4DB6AC),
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
                          _navigateToIndividualItems(item);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4DB6AC),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'View Details',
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
          ),
        );
      },
    );
  }

  void _showLocationDetailsDialog(Location location) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.location_on,
                        color: const Color(0xFF4DB6AC),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Location Found',
                        style: GoogleFonts.roboto(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                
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
                        location.name,
                        style: GoogleFonts.roboto(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0D47A1),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildDetailRow('QR Code', location.qrCode),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4DB6AC).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'This QR code represents a location with inventory items tracked by location.',
                          style: GoogleFonts.roboto(
                            fontSize: 12,
                            color: const Color(0xFF0D47A1),
                            fontStyle: FontStyle.italic,
                          ),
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
                        onPressed: () {
                          Navigator.of(context).pop();
                          _restartScan();
                        },
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: const Color(0xFF4DB6AC)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'Scan Again',
                          style: GoogleFonts.roboto(
                            color: const Color(0xFF4DB6AC),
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
                          _navigateToStockOverview(location);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4DB6AC),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'View Items',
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
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: GoogleFonts.roboto(
                fontSize: 12,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.roboto(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF0D47A1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToIndividualItems(InventoryItemDetail item) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => MyHomePage(
          initialTab: 1,
          highlightedItem: item,
        ),
      ),
    );
  }

  void _navigateToStockOverview(Location location) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => MyHomePage(
          initialTab: 1,
          highlightedLocation: location,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Main scanner content
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
            Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).colorScheme.primary, width: 3),
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(17),
                child: _isScannerActive && _scannerController != null
                    ? Stack(
                        children: [
                          MobileScanner(
                            controller: _scannerController!,
                            onDetect: _onBarcodeDetected,
                          ),
                          if (_isProcessing)
                            AnimatedBuilder(
                              animation: _animationController,
                              builder: (context, child) {
                                return CustomPaint(
                                  painter: _ScanLinePainter(_animationController.value),
                                  child: const SizedBox.expand(),
                                );
                              },
                            ),
                          if (_isProcessing)
                            Positioned(
                              bottom: 10,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                margin: const EdgeInsets.symmetric(horizontal: 20),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  "Processing QR code...",
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.roboto(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          if (_isScannerActive && !_isProcessing)
                            Positioned(
                              bottom: 10,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                margin: const EdgeInsets.symmetric(horizontal: 20),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  "Point at QR code or barcode",
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.roboto(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      )
                    : Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.qr_code_scanner,
                              size: 80,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              "QR & Barcode Scanner",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.roboto(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              "Tap the camera button to start scanning",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.roboto(
                                fontSize: 14,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 32),
            
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _isScannerActive ? _stopScanner : _startScanner,
                  borderRadius: BorderRadius.circular(35),
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isScannerActive ? Icons.stop : Icons.qr_code_scanner,
                      size: 32,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            Text(
              _isScannerActive ? "Tap to stop scanner" : "Tap to start scanner",
              style: GoogleFonts.roboto(
                fontSize: 14,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
              ],
            ),
          ),
          
          // Back button overlay for shipment mode
          if (widget.isShipmentMode)
            Positioned(
              top: 50,
              left: 20,
              child: SafeArea(
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.arrow_back,
                    color: Colors.blue,
                    size: 28,
                  ),
                  padding: const EdgeInsets.all(12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScanLinePainter extends CustomPainter {
  final double progress;
  
  _ScanLinePainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF4DB6AC).withValues(alpha: 0.9)
      ..strokeWidth = 4;
    
    final y = progress * size.height;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}