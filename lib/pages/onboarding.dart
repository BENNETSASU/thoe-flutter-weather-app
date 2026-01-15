import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intro_slider/intro_slider.dart';
import 'package:gmet_weather_app/controllers/onboarding_controller.dart';
import 'package:gmet_weather_app/routes/route.dart';

class OnboardingScreen extends StatelessWidget {
  final SplashController _splashController = Get.put(SplashController());

  OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF667eea), Color(0xFF764ba2), Color(0xFF8B5CF6)],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // Animated background particles effect
            _buildAnimatedBackground(),

            // Main content
            IntroSlider(
              key: UniqueKey(),
              listContentConfig: [
                ContentConfig(
                  title: "Welcome to WeatherApp",
                  description:
                      "Experience weather like never before with our beautiful, intuitive interface and accurate forecasts.",
                  pathImage: "assets/animations/onboarding2.jpeg",
                  backgroundColor: Colors.transparent,
                  widgetTitle: _buildModernTitle(
                    "Welcome to WeatherApp",
                    icon: Icons.wb_sunny_outlined,
                  ),
                  widgetDescription: _buildModernDescription(
                    "Experience weather like never before with our beautiful, intuitive interface and accurate forecasts.",
                  ),
                ),
                ContentConfig(
                  title: "Real-time Updates",
                  description:
                      "Get instant weather updates, severe weather alerts, and hourly forecasts to plan your day perfectly.",
                  pathImage: "assets/animations/onboarding1.jpeg",
                  backgroundColor: Colors.transparent,
                  widgetTitle: _buildModernTitle(
                    "Real-time Updates",
                    icon: Icons.flash_on_outlined,
                  ),
                  widgetDescription: _buildModernDescription(
                    "Get instant weather updates, severe weather alerts, and hourly forecasts to plan your day perfectly.",
                  ),
                ),
                ContentConfig(
                  title: "Stay Prepared",
                  description:
                      "Never be caught off guard again. Our smart notifications keep you informed about weather changes.",
                  pathImage: "assets/animations/onboarding3.jpeg",
                  backgroundColor: Colors.transparent,
                  widgetTitle: _buildModernTitle(
                    "Stay Prepared",
                    icon: Icons.shield_outlined,
                  ),
                  widgetDescription: _buildModernDescription(
                    "Never be caught off guard again. Our smart notifications keep you informed about weather changes.",
                  ),
                ),
              ],
              onDonePress: () {
                _splashController.completeOnboarding();
                Get.offAllNamed(AppRoutes.home);
              },
              onSkipPress: () {
                _splashController.completeOnboarding();
                Get.offAllNamed(AppRoutes.home);
              },
              renderSkipBtn: _buildModernSkipButton(),
              renderNextBtn: _buildModernNextButton(),
              renderDoneBtn: _buildModernDoneButton(),
              indicatorConfig: IndicatorConfig(
                sizeIndicator: 10,
                indicatorWidget: Container(
                  width: 30,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                activeIndicatorWidget: Container(
                  width: 40,
                  height: 10,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.white, Colors.white.withOpacity(0.8)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withOpacity(0.5),
                        blurRadius: 12,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                spaceBetweenIndicator: 10,
                typeIndicatorAnimation: TypeIndicatorAnimation.sliding,
              ),
              isShowSkipBtn: true,
              isShowPrevBtn: false,
              isShowDoneBtn: true,
              isShowNextBtn: true,
              scrollPhysics: BouncingScrollPhysics(),
            ),
          ],
        ),
      ),
    );
  }

  // Animated background with floating elements
  Widget _buildAnimatedBackground() {
    return Positioned.fill(child: CustomPaint(painter: BackgroundPainter()));
  }

  // Modern title with glassmorphism effect
  Widget _buildModernTitle(String title, {required IconData icon}) {
    return Container(
      margin: EdgeInsets.only(bottom: 30, top: 40),
      child: Column(
        children: [
          // Icon container with glassmorphism
          Container(
            padding: EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.25),
                  Colors.white.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: Colors.white.withOpacity(0.3),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 30,
                  offset: Offset(0, 10),
                ),
                BoxShadow(
                  color: Colors.white.withOpacity(0.1),
                  blurRadius: 10,
                  offset: Offset(-5, -5),
                ),
              ],
            ),
            child: Icon(icon, size: 56, color: Colors.white),
          ),

          SizedBox(height: 32),

          // Title text with enhanced styling
          Container(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              title,
              style: TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                height: 1.2,
                shadows: [
                  Shadow(
                    color: Colors.black.withOpacity(0.3),
                    offset: Offset(0, 4),
                    blurRadius: 8,
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  // Modern description with improved readability
  Widget _buildModernDescription(String description) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 32),
      child: Text(
        description,
        style: TextStyle(
          color: Colors.white.withOpacity(0.9),
          fontSize: 17,
          height: 1.7,
          letterSpacing: 0.2,
          fontWeight: FontWeight.w400,
          shadows: [
            Shadow(
              color: Colors.black.withOpacity(0.2),
              offset: Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  // Modern skip button with minimal design
  Widget _buildModernSkipButton() {
    return Container(
      width: 90,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.3), width: 1.5),
      ),
      child: Text(
        "Skip",
        style: TextStyle(
          color: Colors.white.withOpacity(0.95),
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  // Modern next button with arrow
  Widget _buildModernNextButton() {
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.3),
            Colors.white.withOpacity(0.15),
          ],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withOpacity(0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 24),
    );
  }

  // Modern done button with premium styling
  Widget _buildModernDoneButton() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Colors.white.withOpacity(0.9)],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withOpacity(0.3),
            blurRadius: 20,
            spreadRadius: 2,
            offset: Offset(0, 5),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 15,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.rocket_launch_rounded, color: Color(0xFF764ba2), size: 22),
          SizedBox(width: 12),
          Text(
            "Get Started",
            style: TextStyle(
              color: Color(0xFF764ba2),
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// Custom painter for animated background effect
class BackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;

    // Draw subtle circles for depth
    final circles = [
      {
        'x': size.width * 0.2,
        'y': size.height * 0.15,
        'radius': 80.0,
        'opacity': 0.05,
      },
      {
        'x': size.width * 0.8,
        'y': size.height * 0.3,
        'radius': 120.0,
        'opacity': 0.03,
      },
      {
        'x': size.width * 0.5,
        'y': size.height * 0.7,
        'radius': 100.0,
        'opacity': 0.04,
      },
      {
        'x': size.width * 0.1,
        'y': size.height * 0.85,
        'radius': 90.0,
        'opacity': 0.06,
      },
    ];

    for (var circle in circles) {
      paint.color = Colors.white.withOpacity(circle['opacity'] as double);
      canvas.drawCircle(
        Offset(circle['x'] as double, circle['y'] as double),
        circle['radius'] as double,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
