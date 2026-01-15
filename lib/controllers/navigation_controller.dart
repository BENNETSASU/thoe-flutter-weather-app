// notification_controller.dart
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart' as perm;
import 'package:gmet_weather_app/model/notification.dart';
import 'dart:io' show Platform;

/// GetX Controller for managing notifications
class NotificationController extends GetxController {
  static NotificationController get instance => Get.find();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // Observable variables
  final RxList<NotificationModel> _notifications = <NotificationModel>[].obs;
  final RxString _permissionStatus = 'Checking...'.obs;
  final RxBool _isLoading = true.obs;
  final RxBool _isInitialized = false.obs;
  final RxString _fcmToken = ''.obs;

  // Getters
  List<NotificationModel> get notifications => _notifications;
  String get permissionStatus => _permissionStatus.value;
  bool get isLoading => _isLoading.value;
  bool get isInitialized => _isInitialized.value;
  String get fcmToken => _fcmToken.value;
  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  @override
  void onInit() {
    super.onInit();
    _initializeNotifications();
  }

  /// Initialize the notification system
  Future<void> _initializeNotifications() async {
    try {
      _isLoading.value = true;

      await _setupLocalNotifications();
      await _requestPermission();
      await _initializeFirebase();
      await _setupMessageHandlers();

      _isInitialized.value = true;
    } catch (e) {
      if (kDebugMode) {
        print('Notification initialization error: $e');
      }
      _permissionStatus.value = 'Error: ${e.toString()}';
    } finally {
      _isLoading.value = false;
    }
  }

  /// Setup local notifications
  Future<void> _setupLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestSoundPermission: true,
      requestBadgePermission: true,
      requestAlertPermission: true,
    );

    const initializationSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    // Setup Android notification channel
    if (Platform.isAndroid) {
      const channel = AndroidNotificationChannel(
        'default_notification_channel',
        'Default Notifications',
        description: 'Default notification channel for the app',
        importance: Importance.high,
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(channel);
    }
  }

  /// Handle notification tap
  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null) {
      // Handle notification tap - navigate to specific screen
      // You can decode the payload and navigate accordingly
      if (kDebugMode) {
        print('Notification tapped with payload: $payload');
      }
    }
  }

  /// Request notification permissions
  Future<void> _requestPermission() async {
    try {
      if (Platform.isIOS) {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          announcement: false,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
        );

        switch (settings.authorizationStatus) {
          case AuthorizationStatus.authorized:
          case AuthorizationStatus.provisional:
            _permissionStatus.value = 'Granted ✅';
            break;
          case AuthorizationStatus.denied:
            _permissionStatus.value = 'Denied ❌';
            break;
          case AuthorizationStatus.notDetermined:
            _permissionStatus.value = 'Not Determined ⚠️';
            break;
        }
      } else if (Platform.isAndroid) {
        final status = await perm.Permission.notification.status;

        if (status.isDenied) {
          final result = await perm.Permission.notification.request();
          _permissionStatus.value = result.isGranted ? 'Granted ✅' : 'Denied ❌';
        } else if (status.isPermanentlyDenied) {
          _permissionStatus.value = 'Permanently Denied ❌';
        } else if (status.isGranted) {
          _permissionStatus.value = 'Granted ✅';
        }
      }
    } catch (e) {
      _permissionStatus.value = 'Error: ${e.toString()}';
    }
  }

  /// Initialize Firebase Messaging
  Future<void> _initializeFirebase() async {
    try {
      // Get FCM token
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        _fcmToken.value = token;
        if (kDebugMode) {
          print('FCM Token: $token');
        }

        // Send token to your Laravel backend
        await _sendTokenToServer(token);
      }

      // Subscribe to "all_users" topic for broadcast notifications
      await FirebaseMessaging.instance.subscribeToTopic('all_users');

      // Listen for token refresh
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        _fcmToken.value = token;
        _sendTokenToServer(token);
      });
    } catch (e) {
      if (kDebugMode) {
        print('Firebase initialization error: $e');
      }
    }
  }

  /// Send token to Laravel backend
  Future<void> _sendTokenToServer(String token) async {
    try {
      // Replace with your actual API endpoint
      final response = await http.post(
        Uri.parse('http://0.0.0.0:8000/api/fcm/register-token'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'token': token,
          'user_id': null, // Add user ID if available
          'platform': Platform.isAndroid ? 'android' : 'ios',
          'app_version': '1.0.0', // Replace with actual version
        }),
      );

      if (response.statusCode == 200) {
        if (kDebugMode) {
          print('Token registered successfully with server');
        }
      } else {
        if (kDebugMode) {
          print('Failed to register token with server: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error sending token to server: $e');
      }
    }
  }

  /// Setup message handlers
  Future<void> _setupMessageHandlers() async {
    // Foreground messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Background/Terminated app messages
    FirebaseMessaging.onMessageOpenedApp.listen(_handleBackgroundMessage);

    // Check for initial message when app is launched from terminated state
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _handleBackgroundMessage(initialMessage);
    }
  }

  /// Handle foreground messages
  void _handleForegroundMessage(RemoteMessage message) {
    if (kDebugMode) {
      print('Received foreground message: ${message.notification?.title}');
    }

    final notification = _createNotificationModel(message);
    _addNotification(notification);
    _showLocalNotification(message);
  }

  /// Handle background messages
  void _handleBackgroundMessage(RemoteMessage message) {
    if (kDebugMode) {
      print('Received background message: ${message.notification?.title}');
    }

    final notification = _createNotificationModel(message);
    _addNotification(notification);

    // Navigate to specific screen if needed
    _handleNotificationNavigation(message.data);
  }

  /// Create notification model from RemoteMessage
  NotificationModel _createNotificationModel(RemoteMessage message) {
    // Extract image URL from different possible locations in the message
    String? imageUrl;

    // Try to get image from notification object (FCM v1)
    if (message.notification?.android?.imageUrl != null) {
      imageUrl = message.notification!.android!.imageUrl;
    }
    // Try to get image from data payload
    else if (message.data['image'] != null) {
      imageUrl = message.data['image'];
    }
    // Try to get image from custom data
    else if (message.data['imageUrl'] != null) {
      imageUrl = message.data['imageUrl'];
    }
    // Try to get image from fcm_options
    else if (message.data['fcm_options'] != null) {
      try {
        final fcmOptions = jsonDecode(message.data['fcm_options']);
        if (fcmOptions['image'] != null) {
          imageUrl = fcmOptions['image'];
        }
      } catch (e) {
        // Ignore JSON parsing errors
      }
    }

    return NotificationModel(
      id: message.messageId ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: message.notification?.title ?? 'New Notification',
      body: message.notification?.body ?? 'You have a new notification',
      timestamp: DateTime.now(),
      type: message.data['type'] ?? 'general',
      data: message.data,
      imageUrl: imageUrl, // Add image URL
    );
  }

  /// Add notification to list
  void _addNotification(NotificationModel notification) {
    _notifications.insert(0, notification);
    update(); // Update GetX listeners
  }

  /// Show local notification
  Future<void> _showLocalNotification(RemoteMessage message) async {
    try {
      // Extract image URL for local notification
      String? imageUrl;
      if (message.data['image'] != null) {
        imageUrl = message.data['image'];
      } else if (message.data['imageUrl'] != null) {
        imageUrl = message.data['imageUrl'];
      }

      const androidDetails = AndroidNotificationDetails(
        'default_notification_channel',
        'Default Notifications',
        channelDescription: 'Default notification channel for the app',
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
        icon: '@mipmap/ic_launcher',
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _localNotifications.show(
        DateTime.now().millisecondsSinceEpoch.remainder(100000),
        message.notification?.title ?? 'New Notification',
        message.notification?.body ?? 'You have a new notification',
        notificationDetails,
        payload: message.data.toString(),
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error showing local notification: $e');
      }
    }
  }

  /// Handle notification navigation
  void _handleNotificationNavigation(Map<String, dynamic> data) {
    final type = data['type'];
    final route = data['route'];

    if (route != null) {
      Get.toNamed(route);
    } else {
      switch (type) {
        case 'weather':
          // Navigate to weather screen
          break;
        case 'alert':
          // Navigate to alerts screen
          break;
        default:
          // Default navigation
          break;
      }
    }
  }

  /// Mark notification as read
  void markAsRead(String notificationId) {
    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index != -1) {
      _notifications[index] = _notifications[index].copyWith(isRead: true);
      update();
    }
  }

  /// Mark all notifications as read
  void markAllAsRead() {
    for (int i = 0; i < _notifications.length; i++) {
      _notifications[i] = _notifications[i].copyWith(isRead: true);
    }
    update();
  }

  /// Delete notification
  void deleteNotification(String notificationId) {
    _notifications.removeWhere((n) => n.id == notificationId);
    update();
  }

  /// Clear all notifications
  void clearAllNotifications() {
    _notifications.clear();
    update();
  }

  /// Retry permission request
  Future<void> retryPermissionRequest() async {
    await _requestPermission();
  }

  /// Send test notification (for development) with image
  Future<void> sendTestNotification() async {
    final testNotification = NotificationModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: 'Test Notification with Image',
      body: 'This is a test notification with an image from the app',
      timestamp: DateTime.now(),
      type: 'test',
      imageUrl:
          'https://images.unsplash.com/photo-1506744038136-46273834b3fb?ixlib=rb-4.0.3&ixid=M3wxMjA3fDB8MHxwaG90by1wYWdlfHx8fGVufDB8fHx8fA%3D%3D&auto=format&fit=crop&w=800&q=80', // Test image URL
    );

    _addNotification(testNotification);

    // Show local notification
    const androidDetails = AndroidNotificationDetails(
      'default_notification_channel',
      'Default Notifications',
      channelDescription: 'Default notification channel for the app',
      importance: Importance.high,
      priority: Priority.high,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      testNotification.title,
      testNotification.body,
      notificationDetails,
    );
  }
}

/// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kDebugMode) {
    print('Handling background message: ${message.messageId}');
  }

  // You can add the notification to local storage or perform other operations
  // Note: You can't directly update the controller from here as it's in a separate isolate
}
