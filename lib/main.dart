import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'config/supabase_config.dart';
import 'pages/inventory_page.dart';
import 'pages/shipments_page.dart';
import 'pages/home_page.dart';
import 'pages/notifications_page.dart';
import 'pages/settings_page.dart';
import 'models/inventory_item_detail.dart';
import 'models/location.dart';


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
      home: const SplashScreen(),
    );
  }
}

// Splash Screen
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Container(
          width: 160, // Increased size
          height: 160,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Image.asset(
              'assets/Logo.png',
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}

// Login Screen
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passController = TextEditingController();

  void _login() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MyHomePage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120, // Increased size
                height: 120,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Image.asset(
                    'assets/Logo.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Text(
                "Bolt Inventory",
                style: GoogleFonts.oswald(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _userController,
                decoration: InputDecoration(
                  labelText: "Username",
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: "Password",
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.lock),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _login,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text("Login"),
                ),
              ),
            ],
          ),
        ),
      ),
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
        behavior: _NoOverscrollGlowBehavior(),
        child: _pages[_selectedIndex],
      ),
      bottomNavigationBar: Theme(
        data: Theme.of(context).copyWith(
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          selectedItemColor: Theme.of(context).colorScheme.secondary,
          unselectedItemColor: Colors.grey,
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.local_shipping),
              label: 'Shipments',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.inventory),
              label: 'Inventory',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.qr_code_scanner),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.notifications),
              label: 'Alerts',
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

// Add this class to remove overscroll glow and bounce/stretch
class _NoOverscrollGlowBehavior extends ScrollBehavior {
  Widget buildViewportChrome(BuildContext context, Widget child, AxisDirection axisDirection) {
    return child;
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics(); // Prevents stretch/bounce
  }
}

// ----- SCREENS -----
class InvoicingScreen extends StatelessWidget {
  const InvoicingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Invoice Page",
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                  ),
                  child: const Text("Add Item"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                  ),
                  child: const Text("Remove Item"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: const [
                _InvoiceItem(name: "Wood Plank", qty: 10, price: 50.0),
                _InvoiceItem(name: "Brick", qty: 20, price: 100.0),
                _InvoiceItem(name: "Metal Sheet", qty: 5, price: 75.0),
                _InvoiceItem(name: "Grass Roll", qty: 2, price: 30.0),
              ],
            ),
          )
        ],
      ),
    );
  }
}

class _InvoiceItem extends StatelessWidget {
  final String name;
  final int qty;
  final double price;
  const _InvoiceItem({required this.name, required this.qty, required this.price});
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        title: Text(name),
        subtitle: Text("Quantity: $qty"),
        trailing: Text("R${price.toStringAsFixed(2)}"),
      ),
    );
  }
}

class QRScannerScreen extends StatefulWidget {
  final Function(String itemId)? onItemScanned;
  final Function(String locationId)? onLocationScanned;
  final bool isShipmentMode;
  final bool isIncomingShipment; // New parameter to identify incoming shipments
  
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
        
        // Don't start animation immediately - only when code detected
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
        // Start processing state and show scanning line
        if (mounted) {
          setState(() {
            _isProcessing = true;
          });
        }
        
        // Start the scanning line animation when code is detected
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
                _isScannerActive = false; // Reset scanner state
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
                _isScannerActive = false; // Reset scanner state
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
                _isScannerActive = false; // Reset scanner state
              });
            }
            _animationController.stop();
            _scannerController?.stop(); // Stop scanner to prevent multiple popups
            _showNotRecognizedDialog(code);
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _isProcessing = false;
              _isScannerActive = false; // Reset scanner state
            });
          }
          _animationController.stop();
          _scannerController?.stop(); // Stop scanner to prevent multiple popups
          _showNotRecognizedDialog(code);
        }
      }
    }
  }

  void _restartScan() {
    if (mounted) {
      setState(() {
        _isProcessing = false;
        _isScannerActive = true; // Set scanner as active when restarting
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
      // First try exact match with qr_code (no barcode field in new schema)
      var response = await SupabaseConfig.client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('qr_code', code)
          .maybeSingle();
      
      if (response != null) {
        return response;
      }
      
      // Try to parse new format: inventory_id:item_id or item_id:inventory_id
      if (code.contains(':')) {
        final parts = code.split(':');
        if (parts.length == 2) {
          final firstPart = parts[0];
          final secondPart = parts[1];
          
          // Try first part as item ID, second part as inventory ID
          response = await SupabaseConfig.client
              .from('inventory_items')
              .select('''
                *,
                inventory(item_name, inventory_number)
              ''')
              .eq('id', firstPart)
              .eq('inventory_id', secondPart)
              .maybeSingle();
          
          if (response != null) {
            return response;
          }
          
          // Try second part as item ID, first part as inventory ID
          response = await SupabaseConfig.client
              .from('inventory_items')
              .select('''
                *,
                inventory(item_name, inventory_number)
              ''')
              .eq('id', secondPart)
              .eq('inventory_id', firstPart)
              .maybeSingle();
          
          if (response != null) {
            return response;
          }
          
          // Try just the first part as item ID
          response = await SupabaseConfig.client
              .from('inventory_items')
              .select('''
                *,
                inventory(item_name, inventory_number)
              ''')
              .eq('id', firstPart)
              .maybeSingle();
          
          if (response != null) {
            return response;
          }
          
          // Try just the second part as item ID
          response = await SupabaseConfig.client
              .from('inventory_items')
              .select('''
                *,
                inventory(item_name, inventory_number)
              ''')
              .eq('id', secondPart)
              .maybeSingle();
          
          if (response != null) {
            return response;
          }
        }
      }
      
      // Try serial number match directly
      response = await SupabaseConfig.client
          .from('inventory_items')
          .select('''
            *,
            inventory(item_name, inventory_number)
          ''')
          .eq('serial_number', code)
          .maybeSingle();
      
      if (response != null) {
        return response;
      }
      
      // Try as inventory item ID directly (for UUID format codes)
      if (code.contains('-') && code.length >= 20) {
        response = await SupabaseConfig.client
            .from('inventory_items')
            .select('''
              *,
              inventory(item_name, inventory_number)
            ''')
            .eq('id', code)
            .maybeSingle();
      }
      
      // Legacy support: Try to parse old BOLT_INV format for backward compatibility
      if (code.startsWith('BOLT_INV:')) {
        final parts = code.split(':');
        if (parts.length >= 2) {
          // Try each part as a potential identifier
          for (int i = 1; i < parts.length; i++) {
            final identifier = parts[i];
            
            // Try as inventory item ID (UUID)
            if (identifier.contains('-') && identifier.length >= 20) {
              response = await SupabaseConfig.client
                  .from('inventory_items')
                  .select('''
                    *,
                    inventory(item_name, inventory_number)
                  ''')
                  .eq('id', identifier)
                  .maybeSingle();
              
              if (response != null) {
                return response;
              }
              
              // Try as inventory ID (parent inventory)
              response = await SupabaseConfig.client
                  .from('inventory_items')
                  .select('''
                    *,
                    inventory(item_name, inventory_number)
                  ''')
                  .eq('inventory_id', identifier)
                  .maybeSingle();
              
              if (response != null) {
                return response;
              }
            }
            
            // Try as serial number
            response = await SupabaseConfig.client
                .from('inventory_items')
                .select('''
                  *,
                  inventory(item_name, inventory_number)
                ''')
                .eq('serial_number', identifier)
                .maybeSingle();
            
            if (response != null) {
              return response;
            }
          }
        }
      }
      
      return response;
    } catch (e) {
      // Log error finding item by code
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
                
                // Item details card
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
                
                // Action buttons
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

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: GoogleFonts.roboto(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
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
    // Navigate to the inventory page and switch to Individual Items tab
    // with this item highlighted
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => MyHomePage(
          initialTab: 1, // Start on Inventory tab
          highlightedItem: item,
        ),
      ),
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
                
                // Location details card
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
                
                // Action buttons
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

  void _navigateToStockOverview(Location location) {
    // Navigate to the inventory page and stay on Stock Overview tab
    // with location filter applied
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => MyHomePage(
          initialTab: 1, // Start on Inventory tab (Stock Overview)
          highlightedLocation: location,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Scanner preview box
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
                          // Only show scanning line when processing a detected code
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
                          // Show processing status overlay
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
                          // Show ready status when not processing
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
            
            // Camera control button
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
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final notifications = [
      {
        "title": "Low Stock",
        "subtitle": "Wood inventory is running low. Please reorder soon.",
      },
      {
        "title": "New Stock",
        "subtitle": "Brick inventory has been updated with new arrivals.",
      },
      {
        "title": "Order Shipped",
        "subtitle": "Your metal sheets order has been shipped.",
      },
      {
        "title": "Restock Reminder",
        "subtitle": "Grass rolls need to be restocked this week.",
      },
    ];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text("Notifications", style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        ...notifications.map((notif) => Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 16),
          child: ListTile(
            leading: const Icon(Icons.notifications_active, color: Color(0xFF4DB6AC)),
            title: Text(notif["title"]!),
            subtitle: Text(notif["subtitle"]!),
          ),
        )),
      ],
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Account Info Box
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Account Info", style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: const Text("John Doe"),
                  subtitle: const Text("john.doe@email.com"),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () {},
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.lock),
                  title: const Text("Change Password"),
                  onTap: () {},
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text("Logout"),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        // General Settings Box
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("General Settings", style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                _SettingSwitch(title: "Enable Notifications"),
                _SettingSwitch(title: "Location Access"),
                _SettingSwitch(title: "Auto Sync Data"),
                _SettingSwitch(title: "Use Biometrics"),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingSwitch extends StatefulWidget {
  final String title;
  const _SettingSwitch({required this.title});
  @override
  State<_SettingSwitch> createState() => _SettingSwitchState();
}

class _SettingSwitchState extends State<_SettingSwitch> {
  bool value = false;
  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(widget.title),
      value: value,
      onChanged: (val) => setState(() => value = val),
    );
  }
}

class ItemMgmtScreen extends StatelessWidget {
  const ItemMgmtScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Manage Items",
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                  ),
                  child: const Text("Check In"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                  ),
                  child: const Text("Check Out"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.secondary,
                  ),
                  child: const Text("Invoice"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: const [
                _ItemCard(
                  name: "Wood Plank",
                  status: "Checked In",
                  lastAction: "2025-08-08",
                  quantity: 10,
                ),
                _ItemCard(
                  name: "Brick",
                  status: "Checked Out",
                  lastAction: "2025-08-07",
                  quantity: 20,
                ),
                _ItemCard(
                  name: "Metal Sheet",
                  status: "Checked In",
                  lastAction: "2025-08-06",
                  quantity: 5,
                ),
                _ItemCard(
                  name: "Grass Roll",
                  status: "Checked Out",
                  lastAction: "2025-08-05",
                  quantity: 2,
                ),
                _ItemCard(
                  name: "Sand Bag",
                  status: "Checked In",
                  lastAction: "2025-08-04",
                  quantity: 15,
                ),
                _ItemCard(
                  name: "Concrete Block",
                  status: "Checked Out",
                  lastAction: "2025-08-03",
                  quantity: 8,
                ),
              ],
            ),
          )
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  final String name;
  final String status;
  final String lastAction;
  final int quantity;
  const _ItemCard({
    required this.name,
    required this.status,
    required this.lastAction,
    required this.quantity,
  });
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        leading: Icon(
          status == "Checked In" ? Icons.login : Icons.logout,
          color: status == "Checked In"
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.secondary,
        ),
        title: Text(name),
        subtitle: Text("Status: $status\nLast Action: $lastAction"),
        trailing: Text("Qty: $quantity"),
        isThreeLine: true,
      ),
    );
  }
}

class ItemEditingScreen extends StatelessWidget {
  const ItemEditingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        "No shipments. Connect to backend or add shipments.",
        style: TextStyle(color: Colors.black54),
      ),
    );
  }
}

// Custom painter for the animated scanning line
class _ScanLinePainter extends CustomPainter {
  final double progress;
  
  _ScanLinePainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final themeBlue = const Color(0xFF4DB6AC); // Teal blue color matching your theme
    
    // Main scanning line
    final paint = Paint()
      ..color = themeBlue.withValues(alpha: 0.9)
      ..strokeWidth = 4;
    
    final y = progress * size.height;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    
    // Glowing effect
    final glowPaint = Paint()
      ..color = themeBlue.withValues(alpha: 0.3)
      ..strokeWidth = 16
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    
    canvas.drawLine(Offset(0, y), Offset(size.width, y), glowPaint);
  }

  @override
  bool shouldRepaint(covariant _ScanLinePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}