// routes/route.dart
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:gmet_weather_app/controllers/onboarding_controller.dart';
import 'package:gmet_weather_app/pages/onboarding.dart';
import 'package:gmet_weather_app/pages/home.dart';
import 'package:gmet_weather_app/pages/splash_screen.dart';
import 'package:gmet_weather_app/pages/climo/climo_page.dart';
import 'package:gmet_weather_app/pages/agro/agro_page.dart';
import 'package:gmet_weather_app/pages/marin/marin_page.dart';
import 'package:gmet_weather_app/pages/services.dart'; // <-- ADD THIS LINE

class AppRoutes {
  static const String home = '/';
  // static const String map = '/map';
  // static const String notification = '/notification';
  // static const String settings = '/settings';
  static const String onboarding = '/onboarding';
  static const String splash = '/splash';
  // static const String forecast = '/forecast';
  static const String climo = '/climo';
  static const String agro = '/agro';
  static const String marin = '/marin';
  static const String services = '/services'; // NEW
  static List<GetPage> getPages() {
    return [
      GetPage(
        name: onboarding,
        page: () => OnboardingScreen(),
        transition: Transition.fadeIn,
        transitionDuration: const Duration(milliseconds: 300),
      ),
      GetPage(
        name: splash,
        page: () => const LottieSplashScreen(),
        binding: SplashBinding(), // Optional: if you want to use binding
      ),
      GetPage(
        name: home,
        page: () => MainScaffold(),
        transition: Transition.fadeIn,
        //transitionDuration: const Duration(milliseconds: 300),
      ),
      GetPage(name: services, page: () => const ServicesPage()), // NEW

      GetPage(name: climo, page: () => const ClimoPage()),

      GetPage(name: agro, page: () => const AgroPage()),

      GetPage(name: marin, page: () => const MarinPage()),

      /* GetPage(
        name: map,
        page: () => WeatherMapScreen(), // MapPage(),
        transition: Transition.fadeIn,
        transitionDuration: const Duration(milliseconds: 300),
      ),
      GetPage(
        name: notification,
        page: () => NotificationPage(),
        transition: Transition.fadeIn,
        transitionDuration: const Duration(milliseconds: 300),
      ),
      GetPage(
        name: forecast,
        page: () => const ForecastScreen(),
        transition: Transition.fadeIn,
        transitionDuration: const Duration(milliseconds: 300),
      ),
      GetPage(
        name: settings,
        page: () => const Settings(),
        transition: Transition.fadeIn,
        transitionDuration: const Duration(milliseconds: 300),
      ),*/
    ];
  }
}
// Optional: Create a binding for splash screen

// Provide a minimal ServicesPage widget in case the imported services.dart
// doesn't export a ServicesPage class with a const constructor.
class ServicesPage extends StatelessWidget {
  const ServicesPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Services')),
      body: const Center(child: Text('Services')),
    );
  }
}

class SplashBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<SplashController>(() => SplashController());
  }
}
