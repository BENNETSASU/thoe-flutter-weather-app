import 'package:get/get.dart';

class AgroController extends GetxController {
  bool isLoading = false;
  List<Map<String, dynamic>> agroData = [];

  @override
  void onInit() {
    super.onInit();
    loadAgroData();
  }

  Future<void> loadAgroData() async {
    isLoading = true;
    update();

    try {
      // TODO: Fetch agro data from your API or Firebase
      await Future.delayed(const Duration(seconds: 2)); // Simulated delay
      agroData = [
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
        'Failed to load agro data: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isLoading = false;
      update();
    }
  }

  Future<void> refreshData() async {
    await loadAgroData();
  }
}
