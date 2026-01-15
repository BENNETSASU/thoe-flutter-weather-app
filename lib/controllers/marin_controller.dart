import 'package:get/get.dart';

class MarinController extends GetxController {
  bool isLoading = false;
  List<Map<String, dynamic>> marinData = [];

  @override
  void onInit() {
    super.onInit();
    loadMarinData();
  }

  Future<void> loadMarinData() async {
    isLoading = true;
    update();

    try {
      // TODO: Fetch marin data from your API or Firebase
      await Future.delayed(const Duration(seconds: 2)); // Simulated delay
      marinData = [
        {
          'title': 'Temperature',
          'value': '28°C',
          'icon': 'temperature',
          'trend': 'up',
        },
        {
          'title': 'Humidity',
          'value': '65%',
          'icon': 'humidity',
          'trend': 'stable',
        },
        {
          'title': 'Wind Speed',
          'value': '12 km/h',
          'icon': 'wind',
          'trend': 'down',
        },
        {
          'title': 'Precipitation',
          'value': '5mm',
          'icon': 'rain',
          'trend': 'up',
        },
      ];
    } catch (e) {
      Get.snackbar(
        'Error',
        'Failed to load marin data: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isLoading = false;
      update();
    }
  }

  Future<void> refreshData() async {
    await loadMarinData();
  }
}
