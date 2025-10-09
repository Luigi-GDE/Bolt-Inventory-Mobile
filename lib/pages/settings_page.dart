import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
                Text(
                  "Account Info",
                  style: GoogleFonts.roboto(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF4DB6AC),
                    child: Icon(Icons.person, color: Colors.white),
                  ),
                  title: Text(
                    "John Doe",
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
                  subtitle: Text(
                    "john.doe@email.com",
                    style: GoogleFonts.roboto(
                      color: Colors.grey.shade600,
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit, color: Color(0xFF4DB6AC)),
                    onPressed: () {},
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.lock, color: Color(0xFF4DB6AC)),
                  title: Text(
                    "Change Password",
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
                  onTap: () {},
                ),
                ListTile(
                  leading: const Icon(Icons.logout, color: Color(0xFFFFA726)),
                  title: Text(
                    "Logout",
                    style: GoogleFonts.roboto(
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF0D47A1),
                    ),
                  ),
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
                Text(
                  "General Settings",
                  style: GoogleFonts.roboto(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                const SizedBox(height: 12),
                const _SettingSwitch(title: "Enable Notifications"),
                const _SettingSwitch(title: "Location Access"),
                const _SettingSwitch(title: "Auto Sync Data"),
                const _SettingSwitch(title: "Use Biometrics"),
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
      title: Text(
        widget.title,
        style: GoogleFonts.roboto(
          fontWeight: FontWeight.w500,
          color: const Color(0xFF0D47A1),
        ),
      ),
      value: value,
      onChanged: (val) => setState(() => value = val),
      activeColor: const Color(0xFF4DB6AC),
    );
  }
}