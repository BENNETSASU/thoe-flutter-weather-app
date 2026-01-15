// Controller for managing onboarding state
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class SplashController extends GetxController {
  final GetStorage _storage = GetStorage();
  static const String _onboardingKey = 'has_seen_onboarding';

  bool shouldShowOnboarding() {
    if (_storage.read(_onboardingKey) == null) {
      // If the key does not exist, it means onboarding has not been completed
      return true;
    } else if (_storage.read(_onboardingKey) == false) {
      // If the key exists and is false, show onboarding
      return true;
    }
    // If the key exists and is true, do not show onboarding
    return false;
  }

  void completeOnboarding() {
    _storage.write(_onboardingKey, true);
  }
}
