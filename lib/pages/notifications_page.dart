import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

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
        Text(
          "Notifications",
          style: GoogleFonts.roboto(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF0D47A1),
          ),
        ),
        const SizedBox(height: 12),
        ...notifications.map((notif) => Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 16),
          child: ListTile(
            leading: const Icon(Icons.notifications_active, color: Color(0xFF4DB6AC)),
            title: Text(
              notif["title"]!,
              style: GoogleFonts.roboto(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0D47A1),
              ),
            ),
            subtitle: Text(
              notif["subtitle"]!,
              style: GoogleFonts.roboto(
                color: Colors.grey.shade600,
              ),
            ),
          ),
        )),
      ],
    );
  }
}