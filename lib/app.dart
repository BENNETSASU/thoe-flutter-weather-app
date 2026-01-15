import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:gmet_weather_app/controllers/notification_controller.dart';
import 'package:gmet_weather_app/routes/route.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Ghana Weather App',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        fontFamily: 'SF Pro Display',
      ),
      // Use splash screen with embedded logic
      initialRoute: '/splash',
      getPages: [
        ...AppRoutes.getPages(), // Add your existing routes
      ],
      debugShowCheckedModeBanner: false,
      initialBinding: BindingsBuilder(() {
        Get.put(NotificationController());
      }),
    );
  }
}
