import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:gmet_weather_app/app.dart';
import 'package:gmet_weather_app/controllers/notification_controller.dart';
import 'firebase_options.dart';

// Background message handler - MUST be a top-level function with @pragma annotation
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  print("Handling a background message: ${message.messageId}");
  print("Message data: ${message.data}");

  // Store notification in local storage instead of navigating
  final storage = GetStorage();
  List notifications = storage.read('notifications') ?? [];
  notifications.insert(0, {
    'id': DateTime.now().millisecondsSinceEpoch.toString(),
    'title': message.notification?.title ?? 'No Title',
    'body': message.notification?.body ?? 'No Body',
    'type': message.data['type'] ?? 'general',
    'imageUrl': message.data['imageUrl'],
    'timestamp': DateTime.now().toIso8601String(),
    'isRead': false,
  });
  storage.write('notifications', notifications);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GetStorage.init();

  // Initialize Firebase with options
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Register background message handler ONCE
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Initialize notification controller ONCE and permanently
  Get.put(NotificationController(), permanent: true);

  // Request notification permission
  await _requestNotificationPermission();

  runApp(const MyApp());
}

// Simplified permission request
Future<void> _requestNotificationPermission() async {
  final messaging = FirebaseMessaging.instance;

  final settings = await messaging.requestPermission(
    alert: true,
    badge: true,
    sound: true,
    provisional: false,
  );

  if (settings.authorizationStatus == AuthorizationStatus.authorized) {
    print('✅ User granted permission for notifications');

    // Get and print FCM token
    try {
      final token = await messaging.getToken();
      if (token != null) {
        print('📱 FCM Token: $token');
      }
    } catch (e) {
      print('❌ Error getting FCM token: $e');
    }
  } else {
    print('⚠️ User declined notification permission');
  }
}
