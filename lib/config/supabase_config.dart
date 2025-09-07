import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  // Your Supabase project URL
  static const String supabaseUrl = 'https://wqdvebofuhdhsikrelbi.supabase.co';
  // Your anon/publishable key from Supabase dashboard
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6IndxZHZlYm9mdWhkaHNpa3JlbGJpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTUxMTY4OTIsImV4cCI6MjA3MDY5Mjg5Mn0.zqI4Ib9aYVanxbPXnjdQb4Q3RAhuBqdm7DxzdZlqDnQ';

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
    );
  }
}
