import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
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
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  int _selectedIndex = 2;

  final List<Widget> _pages = const [
    ItemEditingScreen(),
    InventoryScreen(),
    QRScannerScreen(),
    NotificationsScreen(),
    SettingsScreen(),
  ];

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
        toolbarHeight: 50,
        title: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Image.asset(
                    'assets/Logo.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Center(
              child: Text(
                "Bolt Inventory",
                style: GoogleFonts.oswald(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        centerTitle: true,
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
              label: 'Shipments', // <-- Changed from 'Edit Items' to 'Shipments'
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
  // Remove @override here, as buildViewportChrome is deprecated
  Widget buildViewportChrome(BuildContext context, Widget child, AxisDirection axisDirection) {
    return child;
  }

  // Do NOT use @override here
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

class InventoryScreen extends StatelessWidget {
  const InventoryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final items = [
      {"name": "Wood", "id": "INV-001", "amount": 120},
      {"name": "Brick", "id": "INV-002", "amount": 80},
      {"name": "Metal", "id": "INV-003", "amount": 45},
      {"name": "Grass", "id": "INV-004", "amount": 200},
      {"name": "Sand", "id": "INV-005", "amount": 60},
      {"name": "Concrete", "id": "INV-006", "amount": 30},
    ];

    return CustomScrollView(
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: _SearchBarHeaderDelegate(),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(24),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Text("Inventory", style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              ...items.map((item) {
                if (item["name"] == "Wood") {
                  return GestureDetector(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => _WoodDetailsDialog(item: item),
                      );
                    },
                    child: Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 2,
                      margin: const EdgeInsets.only(bottom: 16),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item["name"] as String, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text("Item #: ${item["id"] as String}", style: const TextStyle(color: Colors.black54)),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(Icons.inventory, color: Color(0xFF4DB6AC)),
                                const SizedBox(width: 8),
                                Text("Available: ${item["amount"]}", style: const TextStyle(fontSize: 16)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                } else {
                  return Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 2,
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item["name"] as String, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text("Item #: ${item["id"] as String}", style: const TextStyle(color: Colors.black54)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Icon(Icons.inventory, color: Color(0xFF4DB6AC)),
                              const SizedBox(width: 8),
                              Text("Available: ${item["amount"]}", style: const TextStyle(fontSize: 16)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }
              }),
            ]),
          ),
        ),
      ],
    );
  }
}

class _WoodDetailsDialog extends StatelessWidget {
  final Map<String, Object> item;
  const _WoodDetailsDialog({required this.item});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item["name"] as String,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text("Item #: ${item["id"] as String}", style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 8),
            Text("Available: ${item["amount"]}", style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 16),
            const Text("Description: High quality wood, suitable for construction and carpentry."),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      // Add shipment logic here
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.add_box),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    label: const Text("Create Shipment"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      // Add dispatch logic here
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.local_shipping),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    label: const Text("Create Dispatch"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class QRScannerScreen extends StatelessWidget {
  const QRScannerScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 220,
        height: 220,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black, width: 3),
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Text(
            "Camera QR Scan Box\n(placeholder)",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.black54),
          ),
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
    final shipments = [
      {
        "type": "Incoming",
        "item": "Wood Plank",
        "date": "2025-08-09",
        "quantity": 50,
        "status": "Arrived",
      },
      {
        "type": "Outgoing",
        "item": "Brick",
        "date": "2025-08-08",
        "quantity": 30,
        "status": "Dispatched",
      },
      {
        "type": "Incoming",
        "item": "Metal Sheet",
        "date": "2025-08-07",
        "quantity": 20,
        "status": "Pending",
      },
      {
        "type": "Outgoing",
        "item": "Grass Roll",
        "date": "2025-08-06",
        "quantity": 10,
        "status": "Dispatched",
      },
      {
        "type": "Incoming",
        "item": "Sand Bag",
        "date": "2025-08-05",
        "quantity": 40,
        "status": "Arrived",
      },
      {
        "type": "Outgoing",
        "item": "Concrete Block",
        "date": "2025-08-04",
        "quantity": 15,
        "status": "Pending",
      },
    ];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Shipments",
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.add_box),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary, // Changed to teal
                    foregroundColor: Colors.white,
                  ),
                  label: const Text("Add Shipment"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.local_shipping),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary, // Changed to teal
                    foregroundColor: Colors.white,
                  ),
                  label: const Text("New Dispatch"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: shipments.map((shipment) => _ShipmentCard(
                type: shipment["type"] as String,
                item: shipment["item"] as String,
                date: shipment["date"] as String,
                quantity: shipment["quantity"] as int,
                status: shipment["status"] as String,
              )).toList(),
            ),
          )
        ],
      ),
    );
  }
}

class _ShipmentCard extends StatelessWidget {
  final String type;
  final String item;
  final String date;
  final int quantity;
  final String status;
  const _ShipmentCard({
    required this.type,
    required this.item,
    required this.date,
    required this.quantity,
    required this.status,
  });
  @override
  Widget build(BuildContext context) {
    final isIncoming = type == "Incoming";
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        leading: Icon(
          isIncoming ? Icons.call_received : Icons.call_made,
          color: isIncoming
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.secondary,
        ),
        title: Text("$type: $item"),
        subtitle: Text("Date: $date\nStatus: $status"),
        trailing: Text("Qty: $quantity"),
        isThreeLine: true,
      ),
    );
  }
}

class _SearchBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 80;
  @override
  double get maxExtent => 80;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      alignment: Alignment.center,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              decoration: InputDecoration(
                hintText: "Search inventory...",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                filled: true,
                fillColor: Colors.grey[100],
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 8),
              ),
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            icon: const Icon(Icons.filter_list, color: Color(0xFF4DB6AC)),
            onPressed: () {
              // Add filter logic here
            },
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) => false;
}
