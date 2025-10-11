import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SettingSwitchWidget extends StatefulWidget {
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  
  const SettingSwitchWidget({
    super.key,
    required this.title,
    required this.value,
    this.onChanged,
  });
  
  @override
  State<SettingSwitchWidget> createState() => _SettingSwitchWidgetState();
}

class _SettingSwitchWidgetState extends State<SettingSwitchWidget> {
  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(
        widget.title,
        style: GoogleFonts.roboto(fontWeight: FontWeight.w500),
      ),
      trailing: Switch(
        value: widget.value,
        onChanged: widget.onChanged,
        activeColor: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}