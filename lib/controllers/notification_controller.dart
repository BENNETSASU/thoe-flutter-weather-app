import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:gmet_weather_app/model/notification.dart' as app;

class NotificationController extends GetxController {
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final GetStorage _storage = GetStorage();

  List<app.NotificationModel> notifications = [];
  String permissionStatus = "Checking...";
  bool isLoading = true;
  int unreadCount = 0;

  @override
  void onInit() {
    super.onInit();
    _initializeNotifications();
  }

  Future<void> _initializeNotifications() async {
    await _checkPermissionStatus();
    _loadNotificationsFromStorage();
    _setupForegroundListener();
    _setupNotificationTapHandler();
    _updateUnreadCount();
    isLoading = false;
    update();
  }

  // Check and update permission status
  Future<void> _checkPermissionStatus() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
          permissionStatus = "Granted ✓";
          break;
        case AuthorizationStatus.denied:
          permissionStatus = "Denied ✗";
          break;
        case AuthorizationStatus.notDetermined:
          permissionStatus = "Not Asked";
          break;
        case AuthorizationStatus.provisional:
          permissionStatus = "Provisional";
          break;
        default:
          permissionStatus = "Unknown";
      }
    } catch (e) {
      permissionStatus = "Error: $e";
      print("❌ Permission check error: $e");
    }
  }

  // Setup foreground message listener - ONLY ONCE
  void _setupForegroundListener() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('📩 Foreground message received: ${message.messageId}');

      // Create notification from message
      final notification = app.NotificationModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: message.notification?.title ?? 'No Title',
        body: message.notification?.body ?? 'No Body',
        type: message.data['type'] ?? 'general',
        imageUrl: message.data['imageUrl'],
        timestamp: DateTime.now(),
        isRead: false,
      );

      // Add to list and storage
      notifications.insert(0, notification);
      _saveNotificationsToStorage();
      _updateUnreadCount();
      update();

      // Show snackbar
      Get.snackbar(
        notification.title,
        notification.body,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 3),
      );
    });
  }

  // Setup notification tap handler - NO NAVIGATION
  void _setupNotificationTapHandler() {
    // When app is opened from terminated state
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) {
        print('🚀 App opened from terminated state via notification');
        _handleNotificationTap(message);
      }
    });

    // When app is in background and notification is tapped
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      print('🚀 App opened from background via notification');
      _handleNotificationTap(message);
    });
  }

  // Handle notification tap - NO NAVIGATION, just mark as read
  void _handleNotificationTap(RemoteMessage message) {
    print('👆 Notification tapped: ${message.notification?.title}');

    // Find and mark the notification as read
    final notificationId = message.data['notificationId'];
    if (notificationId != null) {
      markAsRead(notificationId);
    }

    // Optionally navigate to notification page
    // Get.toNamed('/notifications'); // Uncomment if you want this
  }

  // Load notifications from local storage
  void _loadNotificationsFromStorage() {
    try {
      final List? stored = _storage.read('notifications');
      if (stored != null) {
        notifications = stored.map((item) {
          return app.NotificationModel(
            id: item['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
            title: item['title'] ?? 'No Title',
            body: item['body'] ?? 'No Body',
            type: item['type'] ?? 'general',
            imageUrl: item['imageUrl'],
            timestamp: DateTime.parse(
              item['timestamp'] ?? DateTime.now().toIso8601String(),
            ),
            isRead: item['isRead'] ?? false,
          );
        }).toList();
      }
    } catch (e) {
      print('❌ Error loading notifications: $e');
      notifications = [];
    }
  }

  // Save notifications to local storage
  void _saveNotificationsToStorage() {
    try {
      final List<Map<String, dynamic>> notificationsData = notifications.map((
        n,
      ) {
        return {
          'id': n.id,
          'title': n.title,
          'body': n.body,
          'type': n.type,
          'imageUrl': n.imageUrl,
          'timestamp': n.timestamp.toIso8601String(),
          'isRead': n.isRead,
        };
      }).toList();
      _storage.write('notifications', notificationsData);
    } catch (e) {
      print('❌ Error saving notifications: $e');
    }
  }

  // Update unread count
  void _updateUnreadCount() {
    unreadCount = notifications.where((n) => !n.isRead).length;
  }

  // Mark notification as read
  void markAsRead(String id) {
    final index = notifications.indexWhere((n) => n.id == id);
    if (index != -1 && !notifications[index].isRead) {
      notifications[index] = app.NotificationModel(
        id: notifications[index].id,
        title: notifications[index].title,
        body: notifications[index].body,
        type: notifications[index].type,
        imageUrl: notifications[index].imageUrl,
        timestamp: notifications[index].timestamp,
        isRead: true,
      );
      _saveNotificationsToStorage();
      _updateUnreadCount();
      update();
    }
  }

  // Mark all as read
  void markAllAsRead() {
    for (int i = 0; i < notifications.length; i++) {
      if (!notifications[i].isRead) {
        notifications[i] = app.NotificationModel(
          id: notifications[i].id,
          title: notifications[i].title,
          body: notifications[i].body,
          type: notifications[i].type,
          imageUrl: notifications[i].imageUrl,
          timestamp: notifications[i].timestamp,
          isRead: true,
        );
      }
    }
    _saveNotificationsToStorage();
    _updateUnreadCount();
    update();
  }

  // Delete notification
  void deleteNotification(String id) {
    notifications.removeWhere((n) => n.id == id);
    _saveNotificationsToStorage();
    _updateUnreadCount();
    update();
  }

  // Clear all notifications
  void clearAllNotifications() {
    notifications.clear();
    _storage.remove('notifications');
    unreadCount = 0;
    update();
  }

  // Retry permission request
  Future<void> retryPermissionRequest() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      await _checkPermissionStatus();
      update();

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        Get.snackbar(
          'Success',
          'Notification permission granted!',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } catch (e) {
      permissionStatus = "Error: $e";
      update();
    }
  }

  // Send test notification - ONLY ONE
  Future<void> sendTestNotification() async {
    print('🧪 Sending TEST notification...');

    final testNotification = app.NotificationModel(
      id: 'test_${DateTime.now().millisecondsSinceEpoch}',
      title: 'Test Notification',
      body:
          'This is a test notification sent at ${DateTime.now().hour}:${DateTime.now().minute}',
      type: 'test',
      imageUrl: null,
      timestamp: DateTime.now(),
      isRead: false,
    );

    notifications.insert(0, testNotification);
    _saveNotificationsToStorage();
    _updateUnreadCount();
    update();

    Get.snackbar(
      testNotification.title,
      testNotification.body,
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 2),
    );
  }
}
