// pages/notification.dart
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:gmet_weather_app/controllers/notification_controller.dart';
import 'package:gmet_weather_app/model/notification.dart' as app;

class NotificationPage extends StatelessWidget {
  const NotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<NotificationController>(
      builder: (controller) {
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF1A2980), Color(0xFF26D0CE)],
            ),
          ),
          child: SafeArea(
            child: controller.isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeader(controller),
                        const SizedBox(height: 20),
                        _buildActionButtons(controller),
                        const SizedBox(height: 20),
                        Expanded(child: _buildNotificationsList(controller)),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(NotificationController controller) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Notifications',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w300,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                "Permission: ${controller.permissionStatus}",
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
          ),
        ),
        if (controller.unreadCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.red,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${controller.unreadCount}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActionButtons(NotificationController controller) {
    return Row(
      children: [
        if (controller.permissionStatus.contains("Denied") ||
            controller.permissionStatus.contains("Error"))
          ElevatedButton(
            onPressed: controller.retryPermissionRequest,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white.withOpacity(0.2),
              foregroundColor: Colors.white,
            ),
            child: const Text("Retry Permission"),
          ),
        const Spacer(),
        if (controller.notifications.isNotEmpty) ...[
          TextButton(
            onPressed: controller.markAllAsRead,
            child: const Text(
              "Mark All Read",
              style: TextStyle(color: Colors.white),
            ),
          ),
          TextButton(
            onPressed: () => _showClearDialog(controller),
            child: const Text(
              "Clear All",
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ],
        // Test Button – Sends only ONE notification
        IconButton(
          onPressed: controller.sendTestNotification,
          icon: const Icon(Icons.bug_report, color: Colors.white70),
          tooltip: 'Send Test Notification',
        ),
      ],
    );
  }

  Widget _buildNotificationsList(NotificationController controller) {
    if (controller.notifications.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      itemCount: controller.notifications.length,
      itemBuilder: (context, index) {
        final n = controller.notifications[index];
        return _buildNotificationCard(n, controller);
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_none,
            size: 64,
            color: Colors.white.withOpacity(0.3),
          ),
          const SizedBox(height: 16),
          Text(
            "No notifications yet",
            style: TextStyle(
              fontSize: 18,
              color: Colors.white.withOpacity(0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(
    app.NotificationModel n,
    NotificationController controller,
  ) {
    final hasImage =
        n.imageUrl?.isNotEmpty == true &&
        (n.imageUrl!.startsWith('http') || n.imageUrl!.startsWith('https'));

    return Dismissible(
      key: Key(n.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 15),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(15),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) => controller.deleteNotification(n.id),
      child: GestureDetector(
        onTap: () => controller.markAsRead(n.id),
        onLongPress: () => hasImage ? _showImagePopup(n.imageUrl!) : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 15),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: n.isRead
                ? Colors.white.withOpacity(0.1)
                : Colors.white.withOpacity(0.2),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: n.isRead
                  ? Colors.white.withOpacity(0.1)
                  : Colors.white.withOpacity(0.3),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image or Icon
              if (hasImage)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: n.imageUrl!,
                    width: 50,
                    height: 50,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      width: 50,
                      height: 50,
                      color: Colors.grey[800],
                      child: const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    errorWidget: (_, __, ___) => _iconWithColor(n.type),
                  ),
                )
              else
                _iconWithColor(n.type),

              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: n.isRead
                                  ? FontWeight.w400
                                  : FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (!n.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      n.body,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.8),
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatTimestamp(n.timestamp),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withOpacity(0.6),
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconWithColor(String type) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: _getNotificationColor(type).withOpacity(0.2),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Icon(
        _getNotificationIcon(type),
        color: _getNotificationColor(type),
        size: 24,
      ),
    );
  }

  IconData _getNotificationIcon(String type) {
    switch (type.toLowerCase()) {
      case 'weather':
      case 'climo':
        return Icons.wb_cloudy;
      case 'agro':
        return Icons.agriculture;
      case 'marine':
        return Icons.waves;
      case 'alert':
        return Icons.warning_amber;
      case 'info':
        return Icons.info;
      case 'test':
        return Icons.bug_report;
      case 'promotion':
        return Icons.local_offer;
      case 'update':
        return Icons.system_update;
      default:
        return Icons.notifications;
    }
  }

  Color _getNotificationColor(String type) {
    switch (type.toLowerCase()) {
      case 'weather':
      case 'climo':
        return const Color(0xFFEF6C00);
      case 'agro':
        return const Color(0xFF2E7D32);
      case 'marine':
        return const Color(0xFF1565C0);
      case 'alert':
        return Colors.orange;
      case 'error':
        return Colors.red;
      case 'success':
        return Colors.green;
      case 'test':
        return Colors.purple;
      case 'promotion':
        return Colors.pink;
      case 'update':
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
  }

  void _showImagePopup(String imageUrl) {
    Get.dialog(
      Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => Container(
                    height: 300,
                    width: 300,
                    color: Colors.grey[800],
                    child: const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    height: 300,
                    width: 300,
                    color: Colors.grey[800],
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.broken_image,
                            color: Colors.white70,
                            size: 48,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Failed to load image',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Get.back(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.2),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showClearDialog(NotificationController controller) {
    Get.dialog(
      AlertDialog(
        title: const Text('Clear All Notifications'),
        content: const Text(
          'Are you sure you want to clear all notifications?',
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              controller.clearAllNotifications();
              Get.back();
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }
}
