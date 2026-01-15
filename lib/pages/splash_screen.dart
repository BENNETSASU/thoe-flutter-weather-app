import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:lottie/lottie.dart';
import 'package:gmet_weather_app/controllers/onboarding_controller.dart';
import 'package:gmet_weather_app/routes/route.dart';

class LottieSplashScreen extends StatefulWidget {
  const LottieSplashScreen({super.key});

  @override
  State<LottieSplashScreen> createState() => _LottieSplashScreenState();
}

class _LottieSplashScreenState extends State<LottieSplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late AnimationController _fadeController;

  SplashController splashController = Get.find<SplashController>();

  @override
  void initState() {
    super.initState();

    // Set status bar to transparent
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

    _animationController = AnimationController(vsync: this);
    _fadeController = AnimationController(
      duration: Duration(milliseconds: 1000),
      vsync: this,
    );

    // Start fade animation
    _fadeController.forward();

    // Listen for animation completion
    _animationController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _navigateToHome();
      }
    });
  }

  void _navigateToHome() {
    // FIXED: Remove the ! operator and use proper route string
    splashController.shouldShowOnboarding()
        ? Get.offAllNamed(AppRoutes.onboarding) // Navigate to onboarding screen
        : Get.offAllNamed(AppRoutes.home); // Navigate to home screen
  }

  @override
  void dispose() {
    _animationController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // Pure white background
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeController,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Lottie animation with white container
                Container(
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white, // Pure white container
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Lottie.asset(
                    'assets/animations/splash_animation.json',
                    controller: _animationController,
                    onLoaded: (composition) {
                      // Configure animation duration and start
                      _animationController.duration = composition.duration;
                      _animationController.forward();
                    },
                    width: 300,
                    height: 300,
                    fit: BoxFit.contain,
                  ),
                ),

                SizedBox(height: 40),

                // App title
                Text(
                  'gmet_weather_app',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.black, // Pure black text
                    letterSpacing: 1.5,
                  ),
                ),

                SizedBox(height: 8),

                // Subtitle
                Text(
                  'Beautiful Weather, Beautiful Day',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.black, // Pure black text
                    fontWeight: FontWeight.w300,
                  ),
                ),

                SizedBox(height: 40),

                // Loading indicator
                SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Colors.black,
                    ), // Black indicator
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
