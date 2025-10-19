import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/notification.dart';

class NotificationService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Get all notifications with optional inventory information
  Future<List<Notification>> getNotifications() async {
    try {
      final response = await _supabase
          .from('notifications')
          .select('''
            id,
            inventory_id,
            message,
            is_read,
            created_at,
            inventory:inventory_id (
              item_name,
              inventory_number
            )
          ''')
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => Notification.fromJson(json))
          .toList();
    } catch (e) {
      throw Exception('Failed to load notifications: $e');
    }
  }

  /// Get unread notifications count
  Future<int> getUnreadNotificationsCount() async {
    try {
      final response = await _supabase
          .from('notifications')
          .select('id')
          .eq('is_read', false);

      return (response as List).length;
    } catch (e) {
      throw Exception('Failed to get unread notifications count: $e');
    }
  }

  /// Mark a notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('id', notificationId);
    } catch (e) {
      throw Exception('Failed to mark notification as read: $e');
    }
  }

  /// Mark all notifications as read
  Future<void> markAllAsRead() async {
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('is_read', false);
    } catch (e) {
      throw Exception('Failed to mark all notifications as read: $e');
    }
  }

  /// Create a new notification
  Future<void> createNotification({
    String? inventoryId,
    required String message,
  }) async {
    try {
      await _supabase.from('notifications').insert({
        'inventory_id': inventoryId,
        'message': message,
        'is_read': false,
      });
    } catch (e) {
      throw Exception('Failed to create notification: $e');
    }
  }

  /// Delete a notification
  Future<void> deleteNotification(String notificationId) async {
    try {
      await _supabase
          .from('notifications')
          .delete()
          .eq('id', notificationId);
    } catch (e) {
      throw Exception('Failed to delete notification: $e');
    }
  }
}