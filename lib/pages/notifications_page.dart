import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/notification.dart' as notification_model;
import '../services/notification_service.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final TextEditingController _searchController = TextEditingController();
  final NotificationService _notificationService = NotificationService();
  
  List<notification_model.Notification> _allNotifications = [];
  List<notification_model.Notification> _filteredNotifications = [];
  bool _isLoading = true;
  String? _errorMessage;
  
  // Sort order: true = newest first, false = oldest first
  bool _sortNewestFirst = true;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _loadNotifications();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNotifications() async {
    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
      
      final notifications = await _notificationService.getNotifications();
      
      if (!mounted) return;
      setState(() {
        _allNotifications = notifications;
        _isLoading = false;
      });
      
      _applyFilters();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  void _onSearchChanged() {
    _applyFilters();
  }

  void _applyFilters() {
    final searchTerm = _searchController.text.toLowerCase();
    var filtered = _allNotifications;
    
    // Apply search filter
    if (searchTerm.isNotEmpty) {
      filtered = filtered.where((notification) {
        return notification.displayTitle.toLowerCase().contains(searchTerm) ||
               notification.message.toLowerCase().contains(searchTerm);
      }).toList();
    }
    
    // Apply sorting
    filtered.sort((a, b) {
      if (_sortNewestFirst) {
        // Newest first - if timestamps are equal, use ID as tiebreaker
        int dateComparison = b.createdAt.compareTo(a.createdAt);
        if (dateComparison != 0) return dateComparison;
        return b.id.compareTo(a.id);
      } else {
        // Oldest first - if timestamps are equal, use ID as tiebreaker
        int dateComparison = a.createdAt.compareTo(b.createdAt);
        if (dateComparison != 0) return dateComparison;
        return a.id.compareTo(b.id);
      }
    });
    
    setState(() {
      _filteredNotifications = filtered;
    });
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Sort Notifications',
            style: GoogleFonts.roboto(
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0D47A1),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Radio<bool>(
                  value: true,
                  groupValue: _sortNewestFirst,
                  onChanged: (bool? value) {
                    setState(() {
                      _sortNewestFirst = value ?? true;
                    });
                    _applyFilters();
                    Navigator.of(context).pop();
                  },
                  activeColor: const Color(0xFF4DB6AC),
                ),
                title: Text(
                  'Newest First',
                  style: GoogleFonts.roboto(
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                subtitle: Text(
                  'Show newest notifications first',
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortNewestFirst = true;
                  });
                  _applyFilters();
                  Navigator.of(context).pop();
                },
              ),
              ListTile(
                leading: Radio<bool>(
                  value: false,
                  groupValue: _sortNewestFirst,
                  onChanged: (bool? value) {
                    setState(() {
                      _sortNewestFirst = value ?? false;
                    });
                    _applyFilters();
                    Navigator.of(context).pop();
                  },
                  activeColor: const Color(0xFF4DB6AC),
                ),
                title: Text(
                  'Oldest First',
                  style: GoogleFonts.roboto(
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                subtitle: Text(
                  'Show oldest notifications first',
                  style: GoogleFonts.roboto(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _sortNewestFirst = false;
                  });
                  _applyFilters();
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Search bar with filter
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
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search notifications...',
                      hintStyle: GoogleFonts.roboto(color: Colors.grey.shade500),
                      prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      fillColor: Colors.white,
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Filter button
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                child: IconButton(
                  onPressed: _showFilterDialog,
                  icon: const Icon(
                    Icons.filter_list,
                    color: Colors.white,
                    size: 24,
                  ),
                  tooltip: 'Filter',
                ),
              ),
            ],
          ),
        ),
        // Notifications list
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFF4DB6AC),
                  ),
                )
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Error loading notifications',
                            style: GoogleFonts.roboto(
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage!,
                            style: GoogleFonts.roboto(
                              fontSize: 14,
                              color: Colors.grey.shade500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loadNotifications,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF4DB6AC),
                            ),
                            child: Text(
                              'Retry',
                              style: GoogleFonts.roboto(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : _filteredNotifications.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.notifications_none,
                                size: 48,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _searchController.text.isNotEmpty
                                    ? 'No notifications found'
                                    : 'No notifications yet',
                                style: GoogleFonts.roboto(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _searchController.text.isNotEmpty
                                    ? 'Try adjusting your search terms'
                                    : 'Notifications will appear here when available',
                                style: GoogleFonts.roboto(
                                  fontSize: 14,
                                  color: Colors.grey.shade500,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _loadNotifications,
                          color: const Color(0xFF4DB6AC),
                          child: ListView.builder(
                            padding: const EdgeInsets.all(24),
                            itemCount: _filteredNotifications.length,
                            itemBuilder: (context, index) {
                              final notification = _filteredNotifications[index];
                              return Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 2,
                                margin: const EdgeInsets.only(bottom: 16),
                                child: ListTile(
                                  leading: Icon(
                                    notification.isRead 
                                        ? Icons.notifications 
                                        : Icons.notifications_active,
                                    color: notification.isRead 
                                        ? Colors.grey.shade400 
                                        : const Color(0xFF4DB6AC),
                                  ),
                                  title: Text(
                                    notification.displayTitle,
                                    style: GoogleFonts.roboto(
                                      fontWeight: notification.isRead 
                                          ? FontWeight.w500 
                                          : FontWeight.w600,
                                      color: const Color(0xFF0D47A1),
                                    ),
                                  ),
                                  subtitle: Text(
                                    notification.message,
                                    style: GoogleFonts.roboto(
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  trailing: notification.isRead 
                                      ? null
                                      : Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: Color(0xFF4DB6AC),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                  onTap: () async {
                                    if (!notification.isRead) {
                                      try {
                                        await _notificationService.markAsRead(notification.id);
                                        _loadNotifications(); // Refresh the list
                                      } catch (e) {
                                        // Handle error silently or show a snackbar
                                      }
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}