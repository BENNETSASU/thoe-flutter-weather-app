import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:location/location.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:gmet_weather_app/pages/map.dart';
import 'package:gmet_weather_app/pages/notification.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:gmet_weather_app/routes/route.dart' hide ServicesPage;
import 'package:gmet_weather_app/pages/services.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter/foundation.dart'; // For compute
import 'package:intl/intl.dart';

// ============================================================================
// CONSTANTS
// ============================================================================
class AppConstants {
  static const String baseApiUrl =
      'https://api.met.no/weatherapi/locationforecast/2.0/compact';
  static const Duration apiTimeout = Duration(seconds: 15);
  static const Duration autoRefreshInterval = Duration(minutes: 2);
  static const Duration searchDebounce = Duration(milliseconds: 300);
  static const Duration cacheExpiry = Duration(minutes: 5);
  static const double borderRadius = 15.0;
  static const double cardPadding = 15.0;
  static const int maxCitySuggestions = 10;
  static const Color primaryBlue = Color(0xFF4A90E2);
  static const Color accentTeal = Color(0xFF26D0CE);
  static const Color accentRed = Color(0xFFFF6B6B);
  static const Color accentOrange = Color(0xFFFFA500);
}

// ============================================================================
// EXTENSIONS
// ============================================================================
extension DateTimeExtensions on DateTime {
  String toTimeString() {
    final hour = this.hour;
    if (hour == 0) return "12AM";
    if (hour < 12) return "${hour}AM";
    if (hour == 12) return "12PM";
    return "${hour - 12}PM";
  }

  bool get isNight => hour < 6 || hour >= 18;
}

extension DoubleExtensions on double {
  String toTemperature() => '${round()}°';
  String toMetric(int decimals) => toStringAsFixed(decimals);
}

// ============================================================================
// MODELS AND DATA CLASSES
// ============================================================================
class WeatherData {
  final String city;
  final double temperature;
  final String description;
  final String icon;
  final String? localImage;
  final double? windSpeed;
  final double? windDirection;
  final int? hour;
  final double? feelsLike;
  final double? humidity;
  final double? pressure;
  final double? visibility;
  final double? uvIndex;
  final int? sunrise;
  final int? sunset;
  final double? rainfall;
  final double? dewPoint;
  final double? highTemp;
  final double? lowTemp;

  const WeatherData({
    required this.city,
    required this.temperature,
    required this.description,
    required this.icon,
    this.localImage,
    this.windSpeed,
    this.windDirection,
    this.hour,
    this.feelsLike,
    this.humidity,
    this.pressure,
    this.visibility,
    this.uvIndex,
    this.sunrise,
    this.sunset,
    this.rainfall,
    this.dewPoint,
    this.highTemp,
    this.lowTemp,
  });

  factory WeatherData.fromJson(Map<String, dynamic> json, String cityName) {
    final instant = json['instant']['details'];
    final next1Hour = json['next_1_hours'];
    final symbolCode = next1Hour?['summary']['symbol_code'] ?? 'clearsky_day';
    final currentHour = DateTime.now().hour;
    return WeatherData(
      city: cityName,
      temperature: (instant['air_temperature'] ?? 0.0).toDouble(),
      description: symbolCode.replaceAll('_', ' '),
      icon: WeatherUtils.getWeatherIconUrl(symbolCode),
      localImage: WeatherUtils.getLocalWeatherImage(symbolCode, currentHour),
      windSpeed: instant['wind_speed']?.toDouble(),
      windDirection: instant['wind_from_direction']?.toDouble(),
      hour: currentHour,
      feelsLike: instant['air_temperature']?.toDouble(),
      humidity: instant['relative_humidity']?.toDouble(),
      pressure: instant['air_pressure_at_sea_level']?.toDouble(),
      visibility: 10000.0,
      uvIndex: 0.0,
      sunrise: 0,
      sunset: 0,
      rainfall:
          next1Hour?['details']?['precipitation_amount']?.toDouble() ?? 0.0,
      highTemp: (instant['air_temperature'] ?? 0.0).toDouble() + 2,
      lowTemp: (instant['air_temperature'] ?? 0.0).toDouble() - 3,
      dewPoint: instant['dew_point_temperature']?.toDouble(),
    );
  }
}

class HourlyForecastItem {
  final int dt;
  final double temp;
  final String description;
  final String icon;
  final String? localImage;
  final double windSpeed;
  final double windDeg;
  final double? pop;

  const HourlyForecastItem({
    required this.dt,
    required this.temp,
    required this.description,
    required this.icon,
    this.localImage,
    required this.windSpeed,
    required this.windDeg,
    this.pop,
  });

  factory HourlyForecastItem.fromJson(Map<String, dynamic> json) {
    final instant = json['data']['instant']['details'];
    final next1Hour = json['data']['next_1_hours'];
    final symbolCode = next1Hour?['summary']['symbol_code'] ?? 'clearsky_day';
    final dateTime = DateTime.parse(json['time']);
    return HourlyForecastItem(
      dt: dateTime.millisecondsSinceEpoch ~/ 1000,
      temp: (instant['air_temperature'] ?? 0.0).toDouble(),
      description: symbolCode.replaceAll('_', ' '),
      icon: symbolCode,
      localImage: WeatherUtils.getLocalWeatherImage(symbolCode, dateTime.hour),
      windSpeed: instant['wind_speed']?.toDouble() ?? 0.0,
      windDeg: instant['wind_from_direction']?.toDouble() ?? 0.0,
      pop: next1Hour?['details']?['precipitation_amount']?.toDouble() ?? 0.0,
    );
  }
}

class DailyForecastItem {
  final String date;
  final double minTemp;
  final double maxTemp;
  final String description;
  final String condition;
  final String? localImage;
  final int? hour;

  const DailyForecastItem({
    required this.date,
    required this.minTemp,
    required this.maxTemp,
    required this.description,
    required this.condition,
    this.localImage,
    this.hour,
  });
}

class HourlyDataPoint {
  final DateTime time;
  final double temperature;
  final String condition;
  final double windSpeed;
  final String windDirection;
  final double humidity;
  final double precipitation;

  const HourlyDataPoint({
    required this.time,
    required this.temperature,
    required this.condition,
    required this.windSpeed,
    required this.windDirection,
    required this.humidity,
    required this.precipitation,
  });
}

class DetailedDailyForecast {
  final String date;
  final String dayName;
  final List<HourlyDataPoint> hourlyData;
  final double minTemp;
  final double maxTemp;
  final String condition;
  final String description;
  final double avgWindSpeed;
  final double avgHumidity;
  final double precipitation;

  const DetailedDailyForecast({
    required this.date,
    required this.dayName,
    required this.hourlyData,
    required this.minTemp,
    required this.maxTemp,
    required this.condition,
    required this.description,
    required this.avgWindSpeed,
    required this.avgHumidity,
    required this.precipitation,
  });
}

class City {
  final String name;
  final String region;
  final double lat;
  final double lon;

  const City({
    required this.name,
    required this.region,
    required this.lat,
    required this.lon,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is City &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          region == other.region;

  @override
  int get hashCode => name.hashCode ^ region.hashCode;
}

class Product {
  final String id;
  final String title;
  final String image;
  final String url;

  const Product({
    required this.id,
    required this.title,
    required this.image,
    required this.url,
  });
}

class WeatherDetailInfo {
  final String title;
  final String value;
  final String unit;
  final String description;
  final String detailedInfo;
  final IconData icon;
  final List<String> additionalMetrics;
  final Color? accentColor;

  const WeatherDetailInfo({
    required this.title,
    required this.value,
    required this.unit,
    required this.description,
    required this.detailedInfo,
    required this.icon,
    required this.additionalMetrics,
    this.accentColor,
  });
}

// ============================================================================
// CUSTOM EXCEPTIONS
// ============================================================================
class WeatherException implements Exception {
  final String message;
  final String? code;

  const WeatherException(this.message, {this.code});

  @override
  String toString() => 'WeatherException: $message';
}

class LocationException implements Exception {
  final String message;

  const LocationException(this.message);

  @override
  String toString() => 'LocationException: $message';
}

// ============================================================================
// CACHE SERVICE
// ============================================================================
class CachedWeatherService {
  static final Map<String, _CacheEntry> _cache = {};

  static Future<Map<String, dynamic>> fetchWeatherData(City city) async {
    final cacheKey = '${city.lat}_${city.lon}';
    final cached = _cache[cacheKey];

    if (cached != null && !cached.isExpired) {
      debugPrint('✅ Using cached weather data for ${city.name}');
      return cached.data;
    }

    debugPrint('🌐 Fetching fresh weather data for ${city.name}');
    final data = await WeatherService.fetchWeatherData(city);
    _cache[cacheKey] = _CacheEntry(data, DateTime.now());

    return data;
  }

  static void clearCache() {
    _cache.clear();
    debugPrint('🗑️ Weather cache cleared');
  }

  static void clearExpiredCache() {
    _cache.removeWhere((key, value) => value.isExpired);
  }
}

class _CacheEntry {
  final Map<String, dynamic> data;
  final DateTime timestamp;

  _CacheEntry(this.data, this.timestamp);

  bool get isExpired =>
      DateTime.now().difference(timestamp) > AppConstants.cacheExpiry;
}

// ============================================================================
// UTILITY FUNCTIONS
// ============================================================================
class WeatherUtils {
  static const Map<String, String> _iconMap = {
    'clearsky_day': '☀️',
    'clearsky_night': '🌙',
    'fair_day': '🌤️',
    'fair_night': '☁️',
    'partlycloudy_day': '⛅',
    'partlycloudy_night': '☁️',
    'cloudy': '☁️',
    'lightrain': '🌧️',
    'heavyrain': '🌧️',
    'rainshowers_day': '🌦️',
    'rainshowers_night': '🌧️',
    'snow': '❄️',
    'fog': '🌫️',
  };

  static const List<String> _windDirections = [
    'N',
    'NE',
    'E',
    'SE',
    'S',
    'SW',
    'W',
    'NW',
  ];

  static const List<String> _windDirectionsFull = [
    'North',
    'Northeast',
    'East',
    'Southeast',
    'South',
    'Southwest',
    'West',
    'Northwest',
  ];

  static const List<String> _windArrows = [
    '↑',
    '↗',
    '→',
    '↘',
    '↓',
    '↙',
    '←',
    '↖',
  ];

  static String getLocalWeatherImage(String condition, int? hour) {
    final isNight = hour != null && (hour < 6 || hour >= 18);
    final normalizedCondition = condition
        .toLowerCase()
        .replaceAll('_', '')
        .replaceAll(' ', '');
    switch (normalizedCondition) {
      case 'clearskyday':
      case 'clearsky':
        return isNight ? '🌙' : '☀️';
      case 'clearskynight':
        return '🌙';
      case 'fairday':
      case 'fair':
        return isNight ? '☁️' : '🌤️';
      case 'partlycloudyday':
      case 'partlycloudy':
        return isNight ? '☁️' : '⛅';
      case 'cloudy':
      case 'overcast':
        return '☁️';
      case 'lightrain':
      case 'heavyrain':
      case 'rain':
        return '🌧️';
      case 'rainshowersday':
      case 'rainshowers':
        return '🌦️';
      case 'thunderstorm':
        return '⛈️';
      case 'fog':
      case 'mist':
        return '🌫️';
      default:
        return isNight ? '🌙' : '☀️';
    }
  }

  static String getWindDirectionText(double? deg) {
    if (deg == null) return "Unknown";
    final index = ((deg + 22.5) / 45).floor() % 8;
    return _windDirections[index];
  }

  static String getWindDirectionFullText(double? deg) {
    if (deg == null) return "Unknown direction";
    final index = ((deg + 22.5) / 45).floor() % 8;
    return _windDirectionsFull[index];
  }

  static String getWindDirectionArrow(double deg) {
    final index = ((deg + 22.5) / 45).floor() % 8;
    return _windArrows[index];
  }

  static String getVisibilityDescription(double visibility) {
    final visibilityKm = visibility / 1000;
    if (visibilityKm >= 10) return "Excellent visibility";
    if (visibilityKm >= 5) return "Good visibility";
    if (visibilityKm >= 2) return "Moderate visibility";
    if (visibilityKm >= 1) return "Poor visibility";
    return "Very poor visibility";
  }

  static String getWeatherIconUrl(String symbolCode) {
    const defaultIcon = "01d";
    final owmIcon = _iconMap[symbolCode] ?? defaultIcon;
    return "https://openweathermap.org/img/wn/$owmIcon.png";
  }

  static String capitalizeWords(String text) {
    if (text.isEmpty) return text;
    return text
        .split(' ')
        .map(
          (word) => word.isNotEmpty
              ? '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}'
              : word,
        )
        .join(' ');
  }

  static String formatTimeAmPm(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return date.toTimeString();
  }
}

class GhanaCities {
  static const List<City> cities = [
    // Greater Accra Region
    City(name: "Accra", region: "Greater Accra", lat: 5.6037, lon: -0.187),
    City(name: "Tema", region: "Greater Accra", lat: 5.6667, lon: -0.0167),
    City(name: "Kasoa", region: "Greater Accra", lat: 5.5333, lon: -0.4167),
    City(name: "Madina", region: "Greater Accra", lat: 5.6833, lon: -0.1667),
    City(name: "Dansoman", region: "Greater Accra", lat: 5.5333, lon: -0.2833),
    City(name: "Teshie", region: "Greater Accra", lat: 5.5833, lon: -0.1),
    City(name: "Nungua", region: "Greater Accra", lat: 5.6167, lon: -0.0833),
    City(name: "Gbawe", region: "Greater Accra", lat: 5.55, lon: -0.2667),
    City(name: "Ashaiman", region: "Greater Accra", lat: 5.6833, lon: -0.05),
    City(name: "Ada Foah", region: "Greater Accra", lat: 5.6833, lon: 0.0167),
    City(name: "Labadi", region: "Greater Accra", lat: 5.5833, lon: -0.1667),
    City(name: "Legon", region: "Greater Accra", lat: 5.6667, lon: -0.1833),
    City(name: "Achimota", region: "Greater Accra", lat: 5.6, lon: -0.2167),
    City(name: "Adenta", region: "Greater Accra", lat: 5.7167, lon: -0.1667),
    City(name: "Dodowa", region: "Greater Accra", lat: 5.75, lon: -0.0833),

    // Ashanti Region
    City(name: "Kumasi", region: "Ashanti", lat: 6.6666, lon: -1.6163),
    City(name: "Obuasi", region: "Ashanti", lat: 6.2, lon: -1.6833),
    City(name: "Ejura", region: "Ashanti", lat: 7.3833, lon: -1.3667),
    City(name: "Konongo", region: "Ashanti", lat: 6.6167, lon: -1.2167),
    City(name: "Mampong", region: "Ashanti", lat: 7.0667, lon: -1.4),
    City(name: "Bekwai", region: "Ashanti", lat: 6.45, lon: -1.5833),
    City(name: "Agogo", region: "Ashanti", lat: 6.8, lon: -1.0833),
    City(name: "Effiduase", region: "Ashanti", lat: 6.85, lon: -1.4),
    City(name: "Fomena", region: "Ashanti", lat: 6.4, lon: -1.8667),
    City(name: "Offinso", region: "Ashanti", lat: 7.0667, lon: -1.7667),
    City(name: "Tepa", region: "Ashanti", lat: 6.8667, lon: -2.0667),
    City(name: "Juaso", region: "Ashanti", lat: 6.7333, lon: -1.3833),
    City(name: "Asante Mampong", region: "Ashanti", lat: 7.0667, lon: -1.4),
    City(name: "Nsuta", region: "Ashanti", lat: 6.4167, lon: -1.6167),
    City(name: "Manso", region: "Ashanti", lat: 6.5833, lon: -1.3833),
    City(name: "Dunkwa", region: "Ashanti", lat: 6.6, lon: -1.8),
    City(name: "Nyinahin", region: "Ashanti", lat: 6.6667, lon: -1.95),
    City(name: "Jacobu", region: "Ashanti", lat: 6.5167, lon: -1.8667),
    City(name: "Kumawu", region: "Ashanti", lat: 6.8667, lon: -1.35),
    City(name: "Patankru", region: "Ashanti", lat: 6.6167, lon: -1.2),
    City(name: "Sekyere", region: "Ashanti", lat: 6.8333, lon: -1.3167),
    City(name: "Hwediem", region: "Ashanti", lat: 6.8833, lon: -1.9167),
    City(name: "Nkawie", region: "Ashanti", lat: 6.6667, lon: -1.8),
    City(name: "Akrokerri", region: "Ashanti", lat: 6.7833, lon: -1.9667),
    City(name: "Drobonso", region: "Ashanti", lat: 7.1, lon: -1.3833),

    // Northern Region
    City(name: "Tamale", region: "Northern", lat: 9.4075, lon: -0.853),
    City(name: "Yendi", region: "Northern", lat: 9.4427, lon: -0.0093),
    City(name: "Savelugu", region: "Northern", lat: 9.6167, lon: -0.8167),
    City(name: "Gushiegu", region: "Northern", lat: 9.95, lon: -0.2833),
    City(name: "Karaga", region: "Northern", lat: 9.9833, lon: -0.6333),
    City(name: "Tolon", region: "Northern", lat: 9.3167, lon: -0.9667),
    City(name: "Kpandai", region: "Northern", lat: 8.4833, lon: -0.0167),
    City(name: "Bimbilla", region: "Northern", lat: 9.0667, lon: -0.3667),
    City(name: "Zabzugu", region: "Northern", lat: 9.2833, lon: -0.2167),
    City(name: "Tatale", region: "Northern", lat: 9.3167, lon: -0.3667),
    City(name: "Saboba", region: "Northern", lat: 9.4167, lon: -0.3833),
    City(name: "Wulensi", region: "Northern", lat: 8.9667, lon: -0.8167),
    City(name: "Chereponi", region: "Northern", lat: 9.65, lon: -0.3167),
    City(name: "Mion", region: "Northern", lat: 9.5333, lon: -0.65),
    City(name: "Kumbungu", region: "Northern", lat: 9.5667, lon: -0.8667),

    // Western Region
    City(
      name: "Sekondi-Takoradi",
      region: "Western",
      lat: 4.9349,
      lon: -1.7542,
    ),
    City(name: "Tarkwa", region: "Western", lat: 5.3, lon: -1.9833),
    City(name: "Axim", region: "Western", lat: 4.8699, lon: -2.2405),
    City(name: "Prestea", region: "Western", lat: 5.4333, lon: -2.15),
    City(name: "Asankragua", region: "Western", lat: 5.75, lon: -2.0833),
    City(name: "Wassa Akropong", region: "Western", lat: 5.7833, lon: -2.0833),
    City(name: "Aboso", region: "Western", lat: 5.3667, lon: -1.9333),
    City(name: "Elubo", region: "Western", lat: 5.1333, lon: -2.8333),
    City(name: "Enchi", region: "Western", lat: 5.9167, lon: -2.5667),
    City(name: "Dadieso", region: "Western", lat: 5.65, lon: -2.1333),
    City(name: "Bogoso", region: "Western", lat: 5.5833, lon: -2.1167),
    City(name: "Nsawam", region: "Western", lat: 5.5167, lon: -2.0333),
    City(name: "Shama", region: "Western", lat: 5.0333, lon: -1.6667),
    City(name: "Dixcove", region: "Western", lat: 4.7833, lon: -2.0167),
    City(name: "Busua", region: "Western", lat: 4.8, lon: -2.0333),
    City(name: "Nkroful", region: "Western", lat: 4.85, lon: -2.1333),
    City(name: "Agona", region: "Western", lat: 4.9167, lon: -2.2167),
    City(name: "Ankasa", region: "Western", lat: 5.2167, lon: -2.65),
    City(name: "Samreboi", region: "Western", lat: 5.7833, lon: -2.5167),
    City(name: "Esiama", region: "Western", lat: 4.9, lon: -2.4833),

    // Central Region
    City(name: "Cape Coast", region: "Central", lat: 5.1054, lon: -1.2466),
    City(name: "Winneba", region: "Central", lat: 5.35, lon: -0.6167),
    City(name: "Elmina", region: "Central", lat: 5.0833, lon: -1.35),
    City(name: "Kasoa", region: "Central", lat: 5.5333, lon: -0.4167),
    City(name: "Apam", region: "Central", lat: 5.2833, lon: -0.7333),
    City(name: "Agona Swedru", region: "Central", lat: 5.5333, lon: -0.7),
    City(name: "Anomabu", region: "Central", lat: 5.1667, lon: -1.1),
    City(name: "Mankessim", region: "Central", lat: 5.3, lon: -1.0667),
    City(name: "Dunkwa-on-Offin", region: "Central", lat: 5.9667, lon: -1.7833),
    City(name: "Breman Asikuma", region: "Central", lat: 5.7667, lon: -0.9667),
    City(name: "Saltpond", region: "Central", lat: 5.2, lon: -1.0667),
    City(name: "Ajumako", region: "Central", lat: 5.4167, lon: -0.8),
    City(name: "Assin Fosu", region: "Central", lat: 5.7167, lon: -1.0667),
    City(name: "Nyananfo", region: "Central", lat: 5.4833, lon: -0.8333),
    City(name: "Gomoa Buduburam", region: "Central", lat: 5.5333, lon: -0.4333),
    City(name: "Komenda", region: "Central", lat: 5.0833, lon: -1.4167),
    City(name: "Abura", region: "Central", lat: 5.1, lon: -1.2167),
    City(name: "Moree", region: "Central", lat: 5.1167, lon: -1.2833),
    City(name: "Twifo Praso", region: "Central", lat: 5.8333, lon: -1.4167),
    City(name: "Diaso", region: "Central", lat: 5.8667, lon: -1.6167),
    City(name: "Assin Bereku", region: "Central", lat: 5.7833, lon: -1.2),
    City(name: "Agona Nkwanta", region: "Central", lat: 5.4, lon: -0.8667),
    City(name: "Nyakrom", region: "Central", lat: 5.5333, lon: -0.9333),
    City(name: "Dominase", region: "Central", lat: 5.2833, lon: -1.3167),
    City(name: "Jukwa", region: "Central", lat: 5.2667, lon: -1.0833),

    // Eastern Region
    City(name: "Koforidua", region: "Eastern", lat: 6.0833, lon: -0.25),
    City(name: "Nsawam", region: "Eastern", lat: 5.8, lon: -0.35),
    City(name: "Aburi", region: "Eastern", lat: 5.8486, lon: -0.1744),
    City(name: "Akwatia", region: "Eastern", lat: 6.0402, lon: -0.8088),
    City(name: "Asamankese", region: "Eastern", lat: 5.8601, lon: -0.6635),
    City(name: "Suhum", region: "Eastern", lat: 6.0333, lon: -0.45),
    City(name: "Akim Oda", region: "Eastern", lat: 5.9167, lon: -0.9833),
    City(name: "Kade", region: "Eastern", lat: 6.0833, lon: -0.8333),
    City(name: "Mpraeso", region: "Eastern", lat: 6.5833, lon: -0.7333),
    City(name: "Nkawkaw", region: "Eastern", lat: 6.55, lon: -0.7667),
    City(name: "Atimpoku", region: "Eastern", lat: 6.2333, lon: 0.0667),
    City(name: "New Abirem", region: "Eastern", lat: 6.1833, lon: -0.7833),
    City(name: "Kyebi", region: "Eastern", lat: 6.2167, lon: -0.7167),
    City(name: "Begoro", region: "Eastern", lat: 6.3833, lon: -0.3833),
    City(name: "Somanya", region: "Eastern", lat: 6.1167, lon: -0.0333),
    City(name: "Odumase", region: "Eastern", lat: 6.0667, lon: -0.0167),
    City(name: "Adukrom", region: "Eastern", lat: 5.8833, lon: -0.1167),
    City(name: "Mampong", region: "Eastern", lat: 5.8667, lon: -0.05),
    City(name: "Pedu", region: "Eastern", lat: 6.1333, lon: -0.0167),
    City(name: "Bunso", region: "Eastern", lat: 6.1667, lon: -0.5167),
    City(name: "Tafo", region: "Eastern", lat: 6.0667, lon: -0.3167),
    City(name: "Osiem", region: "Eastern", lat: 6.1167, lon: -0.4333),
    City(name: "Kukurantumi", region: "Eastern", lat: 6.2667, lon: -0.75),
    City(name: "Ofoase", region: "Eastern", lat: 6.15, lon: -0.7833),
    City(name: "Kwabeng", region: "Eastern", lat: 6.1833, lon: -0.9167),

    // Volta Region
    City(name: "Ho", region: "Volta", lat: 6.6, lon: 0.4667),
    City(name: "Hohoe", region: "Volta", lat: 7.15, lon: 0.4667),
    City(name: "Keta", region: "Volta", lat: 5.9167, lon: 0.9833),
    City(name: "Aflao", region: "Volta", lat: 6.1198, lon: 1.1901),
    City(name: "Akatsi", region: "Volta", lat: 6.1048, lon: 0.8034),
    City(name: "Anloga", region: "Volta", lat: 5.7947, lon: 0.8973),
    City(name: "Kpandu", region: "Volta", lat: 6.9833, lon: 0.3),
    City(name: "Dzodze", region: "Volta", lat: 6.1667, lon: 0.75),
    City(name: "Adaklu", region: "Volta", lat: 6.4333, lon: 0.6333),
    City(name: "Kpetoe", region: "Volta", lat: 6.1333, lon: 0.7833),
    City(name: "Denu", region: "Volta", lat: 6.0667, lon: 1.1167),
    City(name: "Sogakope", region: "Volta", lat: 6.0167, lon: 0.5833),
    City(name: "Abor", region: "Volta", lat: 6.2833, lon: 0.6167),
    City(name: "Battor", region: "Volta", lat: 6.1333, lon: 0.4667),
    City(name: "Mepe", region: "Volta", lat: 6.0833, lon: 0.55),
    City(name: "Dabala", region: "Volta", lat: 5.9167, lon: 0.9167),
    City(name: "Weta", region: "Volta", lat: 5.9667, lon: 0.9667),
    City(name: "Agbozume", region: "Volta", lat: 6.0667, lon: 1.05),
    City(name: "Klikor", region: "Volta", lat: 6.0833, lon: 1.0667),
    City(name: "Penyi", region: "Volta", lat: 6.1167, lon: 0.85),
    City(name: "Kadjebi", region: "Volta", lat: 7.1167, lon: 0.1833),
    City(name: "Jasikan", region: "Volta", lat: 7.05, lon: 0.0167),
    City(name: "Nkwanta", region: "Volta", lat: 7.9333, lon: 0.2667),
    City(name: "Kete Krachi", region: "Volta", lat: 7.8, lon: -0.0333),
    City(name: "Worawora", region: "Volta", lat: 7.0667, lon: 0.1167),

    // Upper East Region
    City(name: "Bolgatanga", region: "Upper East", lat: 10.7856, lon: -0.8506),
    City(name: "Bawku", region: "Upper East", lat: 11.0581, lon: -0.2417),
    City(name: "Navrongo", region: "Upper East", lat: 10.8956, lon: -1.0944),
    City(name: "Paga", region: "Upper East", lat: 10.9667, lon: -1.1167),
    City(name: "Zebilla", region: "Upper East", lat: 10.8833, lon: -0.5167),
    City(name: "Binduri", region: "Upper East", lat: 10.95, lon: -0.7333),
    City(name: "Garu", region: "Upper East", lat: 10.9, lon: -0.2167),
    City(name: "Tempane", region: "Upper East", lat: 10.8167, lon: -0.4667),
    City(name: "Pusiga", region: "Upper East", lat: 11.0167, lon: -0.0833),
    City(name: "Sandema", region: "Upper East", lat: 10.5, lon: -0.9333),
    City(name: "Builsa", region: "Upper East", lat: 10.6167, lon: -1.0167),
    City(name: "Fumbisi", region: "Upper East", lat: 10.6667, lon: -1.0667),
    City(name: "Wiaga", region: "Upper East", lat: 10.4667, lon: -1.0667),
    City(name: "Zuarungu", region: "Upper East", lat: 10.7833, lon: -0.7667),
    City(name: "Tongo", region: "Upper East", lat: 10.7333, lon: -0.9167),

    // Upper West Region
    City(name: "Wa", region: "Upper West", lat: 10.0608, lon: -2.5093),
    City(name: "Lawra", region: "Upper West", lat: 10.65, lon: -2.9),
    City(name: "Jirapa", region: "Upper West", lat: 10.35, lon: -2.8),
    City(name: "Nandom", region: "Upper West", lat: 10.2833, lon: -2.7333),
    City(name: "Tumu", region: "Upper West", lat: 10.9167, lon: -2.4167),
    City(name: "Lambussie", region: "Upper West", lat: 10.5833, lon: -2.8167),
    City(name: "Hamile", region: "Upper West", lat: 10.8667, lon: -2.95),
    City(name: "Funsi", region: "Upper West", lat: 10.8333, lon: -2.5167),
    City(name: "Issa", region: "Upper West", lat: 10.1667, lon: -2.6167),
    City(name: "Nadowli", region: "Upper West", lat: 10.3833, lon: -2.5833),
    City(name: "Kaleo", region: "Upper West", lat: 10.4667, lon: -2.4667),
    City(name: "Daffiama", region: "Upper West", lat: 10.5167, lon: -2.7167),
    City(name: "Bussie", region: "Upper West", lat: 10.5667, lon: -2.8333),
    City(name: "Wechiau", region: "Upper West", lat: 10.25, lon: -2.3167),
    City(name: "Fielmon", region: "Upper West", lat: 10.6167, lon: -2.6833),

    // Bono Region
    City(name: "Sunyani", region: "Bono", lat: 7.333, lon: -2.333),
    City(name: "Berekum", region: "Bono", lat: 7.45, lon: -2.5833),
    City(name: "Wenchi", region: "Bono", lat: 7.7333, lon: -2.1),
    City(name: "Dormaa Ahenkro", region: "Bono", lat: 7.3667, lon: -2.9667),
    City(name: "Banda Ahenkro", region: "Bono", lat: 7.8, lon: -2.4667),
    City(name: "Wamfie", region: "Bono", lat: 7.6, lon: -2.5333),
    City(name: "Drobo", region: "Bono", lat: 7.5833, lon: -2.75),
    City(name: "Nsawkaw", region: "Bono", lat: 7.6333, lon: -2.2833),
    City(name: "Senase", region: "Bono", lat: 7.5667, lon: -2.1167),
    City(name: "Tanoso", region: "Bono", lat: 7.4833, lon: -2.4167),
    City(name: "Abesim", region: "Bono", lat: 7.3167, lon: -2.3833),
    City(name: "Fiapre", region: "Bono", lat: 7.2833, lon: -2.2833),
    City(name: "Chiraa", region: "Bono", lat: 7.15, lon: -2.5167),
    City(name: "Adrobaa", region: "Bono", lat: 7.4167, lon: -2.7),
    City(name: "Nkrankwanta", region: "Bono", lat: 7.5, lon: -2.8833),

    // Bono East Region
    City(name: "Techiman", region: "Bono East", lat: 7.5833, lon: -1.9333),
    City(name: "Kintampo", region: "Bono East", lat: 8.05, lon: -1.7333),
    City(name: "Nkoranza", region: "Bono East", lat: 7.45, lon: -1.7),
    City(name: "Atebubu", region: "Bono East", lat: 7.7667, lon: -1.0167),
    City(name: "Yeji", region: "Bono East", lat: 7.8167, lon: -1.2833),
    City(name: "Ejura", region: "Bono East", lat: 7.3833, lon: -1.3667),
    City(name: "Kwame Danso", region: "Bono East", lat: 7.2833, lon: -1.6167),
    City(name: "Tuobodom", region: "Bono East", lat: 7.5, lon: -1.75),
    City(name: "Prang", region: "Bono East", lat: 7.9333, lon: -1.3833),
    City(name: "Buipe", region: "Bono East", lat: 8.2167, lon: -1.7167),
    City(name: "Babiani", region: "Bono East", lat: 8.1333, lon: -1.8333),
    City(name: "Jema", region: "Bono East", lat: 8.0833, lon: -1.6167),
    City(name: "Dawadawa", region: "Bono East", lat: 7.9833, lon: -1.1833),
    City(name: "Kajaji", region: "Bono East", lat: 7.8833, lon: -1.5333),
    City(name: "Ampoma", region: "Bono East", lat: 7.6833, lon: -1.5833),

    // Ahafo Region
    City(name: "Goaso", region: "Ahafo", lat: 7.0833, lon: -2.5),
    City(name: "Bechem", region: "Ahafo", lat: 7.0833, lon: -2.2833),
    City(name: "Duayaw Nkwanta", region: "Ahafo", lat: 7.1667, lon: -2.1),
    City(name: "Mim", region: "Ahafo", lat: 7.0167, lon: -2.3167),
    City(name: "Kukuom", region: "Ahafo", lat: 6.9167, lon: -2.2167),
    City(name: "Hwidiem", region: "Ahafo", lat: 6.8833, lon: -2.1667),
    City(name: "Kenyasi", region: "Ahafo", lat: 6.9333, lon: -2.35),
    City(name: "Acherensua", region: "Ahafo", lat: 7.15, lon: -2.1167),
    City(name: "Nkasiem", region: "Ahafo", lat: 7.0333, lon: -2.4333),
    City(name: "Sankore", region: "Ahafo", lat: 7.05, lon: -2.6667),
    City(name: "Dadieso", region: "Ahafo", lat: 6.85, lon: -2.2833),
    City(name: "Asutifi", region: "Ahafo", lat: 6.9667, lon: -2.5),
    City(name: "Akomadan", region: "Ahafo", lat: 7.0, lon: -2.2667),
    City(name: "Techimantia", region: "Ahafo", lat: 7.1167, lon: -2.4333),
    City(name: "Bomaa", region: "Ahafo", lat: 7.0333, lon: -2.1833),

    // Savannah Region
    City(name: "Damongo", region: "Savannah", lat: 9.0833, lon: -1.8167),
    City(name: "Bole", region: "Savannah", lat: 9.0333, lon: -2.4833),
    City(name: "Salaga", region: "Savannah", lat: 8.55, lon: -0.5167),
    City(name: "Sawla", region: "Savannah", lat: 9.2167, lon: -2.4833),
    City(name: "Daboya", region: "Savannah", lat: 9.3667, lon: -1.8833),
    City(name: "Larabanga", region: "Savannah", lat: 9.2167, lon: -1.8667),
    City(name: "Buipe", region: "Savannah", lat: 8.7667, lon: -1.4833),
    City(name: "Yapei", region: "Savannah", lat: 8.7, lon: -0.6333),
    City(name: "Tuna", region: "Savannah", lat: 9.2167, lon: -1.3667),
    City(name: "Kpalbe", region: "Savannah", lat: 9.2667, lon: -1.2667),
    City(name: "Kpandae", region: "Savannah", lat: 8.4667, lon: -0.0167),
    City(name: "Fufulso", region: "Savannah", lat: 9.4333, lon: -1.2667),
    City(name: "Bunjai", region: "Savannah", lat: 9.0833, lon: -1.4333),
    City(name: "Mankarigu", region: "Savannah", lat: 9.3167, lon: -1.5833),
    City(name: "Kpembe", region: "Savannah", lat: 8.6167, lon: -0.0167),

    // North East Region
    City(name: "Nalerigu", region: "North East", lat: 10.5167, lon: -0.3667),
    City(name: "Gambaga", region: "North East", lat: 10.3833, lon: -0.3667),
    City(name: "Walewale", region: "North East", lat: 10.35, lon: -0.8167),
    City(name: "Bunkpurugu", region: "North East", lat: 10.8667, lon: -0.15),
    City(name: "Yagaba", region: "North East", lat: 10.3833, lon: -0.0167),
    City(name: "Nagbo", region: "North East", lat: 10.5333, lon: -0.0167),
    City(name: "Zabzugu", region: "North East", lat: 9.2833, lon: -0.2167),
    City(name: "Tatale", region: "North East", lat: 9.3167, lon: -0.3667),
    City(name: "Saboba", region: "North East", lat: 9.4167, lon: -0.3833),
    City(name: "Chereponi", region: "North East", lat: 9.65, lon: -0.3167),
    City(name: "Wulensi", region: "North East", lat: 8.9667, lon: -0.8167),
    City(name: "Nakpanduri", region: "North East", lat: 10.5167, lon: -0.15),
    City(name: "Bimbilla", region: "North East", lat: 9.0667, lon: -0.3667),
    City(name: "Kpandai", region: "North East", lat: 8.4833, lon: -0.0167),
    City(name: "Sang", region: "North East", lat: 10.3667, lon: -0.4667),

    // Oti Region
    City(name: "Dambai", region: "Oti", lat: 8.0667, lon: 0.1833),
    City(name: "Jasikan", region: "Oti", lat: 7.3833, lon: 0.4667),
    City(name: "Kadjebi", region: "Oti", lat: 7.5167, lon: 0.4667),
    City(name: "Nkwanta", region: "Oti", lat: 8.2833, lon: 0.5167),
    City(name: "Kpassa", region: "Oti", lat: 8.2333, lon: 0.5333),
    City(name: "Chinderi", region: "Oti", lat: 8.15, lon: 0.65),
    City(name: "Bimbilla", region: "Oti", lat: 9.0667, lon: -0.3667),
    City(name: "Saboba", region: "Oti", lat: 9.4167, lon: -0.3833),
    City(name: "Kete Krachi", region: "Oti", lat: 7.8, lon: -0.0333),
    City(name: "Worawora", region: "Oti", lat: 7.0667, lon: 0.1167),
    City(name: "Apesokubi", region: "Oti", lat: 7.3833, lon: 0.3),
    City(name: "Bodada", region: "Oti", lat: 7.5333, lon: 0.35),
    City(name: "Pai Katanga", region: "Oti", lat: 8.1333, lon: 0.3833),
    City(name: "Krachi Nchumuru", region: "Oti", lat: 8.0667, lon: -0.0167),
    City(name: "Krachi West", region: "Oti", lat: 7.9167, lon: -0.0167),

    // Western North Region
    City(name: "Sefwi Wiawso", region: "Western North", lat: 6.2, lon: -2.4833),
    City(name: "Bibiani", region: "Western North", lat: 6.4667, lon: -2.3333),
    City(name: "Enchi", region: "Western North", lat: 5.9167, lon: -2.5667),
    City(name: "Juaboso", region: "Western North", lat: 6.3, lon: -2.8),
    City(name: "Awaso", region: "Western North", lat: 6.2333, lon: -2.2833),
    City(
      name: "Sefwi Bekwai",
      region: "Western North",
      lat: 6.45,
      lon: -2.4833,
    ),
    City(name: "Adjoafua", region: "Western North", lat: 6.3333, lon: -2.4),
    City(name: "Asawinso", region: "Western North", lat: 6.2333, lon: -2.3333),
    City(name: "Akontombra", region: "Western North", lat: 6.2833, lon: -2.8),
    City(name: "Sefwi Debiso", region: "Western North", lat: 6.15, lon: -2.75),
    City(name: "Boako", region: "Western North", lat: 6.3667, lon: -2.4333),
    City(name: "Essam", region: "Western North", lat: 6.1667, lon: -2.5667),
    City(name: "Mpataba", region: "Western North", lat: 6.2833, lon: -2.3667),
    City(
      name: "Sefwi Akontombra",
      region: "Western North",
      lat: 6.2833,
      lon: -2.8,
    ),
    City(
      name: "Sefwi Chirano",
      region: "Western North",
      lat: 6.3,
      lon: -2.3333,
    ),
  ];

  static City? findCity(String searchTerm) {
    if (searchTerm.trim().isEmpty) return null;
    final normalizedSearch = searchTerm.trim().toLowerCase();
    for (final city in cities) {
      if (city.name.toLowerCase() == normalizedSearch) {
        return city;
      }
    }
    for (final city in cities) {
      if (city.name.toLowerCase().startsWith(normalizedSearch)) {
        return city;
      }
    }
    for (final city in cities) {
      if (city.name.toLowerCase().contains(normalizedSearch)) {
        return city;
      }
    }
    return null;
  }

  static List<City> filterCities(String searchTerm) {
    if (searchTerm.length <= 1) return [];
    final normalizedSearch = searchTerm.toLowerCase();
    return cities
        .where(
          (city) =>
              city.name.toLowerCase().contains(normalizedSearch) ||
              city.region.toLowerCase().contains(normalizedSearch),
        )
        .take(AppConstants.maxCitySuggestions)
        .toList();
  }
}

// ============================================================================
// WEATHER SERVICE
// ============================================================================
class WeatherService {
  static const Map<String, String> _headers = {
    'User-Agent': 'GhanaWeatherApp/1.0 (contact@example.com)',
    'Cache-Control': 'no-cache',
  };

  static Future<Map<String, dynamic>> fetchWeatherData(City city) async {
    try {
      final url = '${AppConstants.baseApiUrl}?lat=${city.lat}&lon=${city.lon}';
      final response = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(AppConstants.apiTimeout);

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw WeatherException(
          'Failed to fetch weather data: ${response.statusCode}',
          code: response.statusCode.toString(),
        );
      }
    } on TimeoutException {
      throw const WeatherException(
        'Request timeout. Please check your connection.',
      );
    } catch (e) {
      throw WeatherException('Network error: ${e.toString()}');
    }
  }
}

// ============================================================================
// LOCATION SERVICE
// ============================================================================
class LocationService {
  static final Location _location = Location();

  static Future<LocationData> getCurrentLocation() async {
    try {
      bool serviceEnabled = await _location.serviceEnabled();
      if (!serviceEnabled) {
        serviceEnabled = await _location.requestService();
        if (!serviceEnabled) {
          throw const LocationException('Location service is disabled');
        }
      }

      PermissionStatus permissionGranted = await _location.hasPermission();
      if (permissionGranted == PermissionStatus.denied) {
        permissionGranted = await _location.requestPermission();
        if (permissionGranted != PermissionStatus.granted) {
          throw const LocationException('Location permission denied');
        }
      }

      return await _location.getLocation().timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw const LocationException('Location timeout'),
      );
    } catch (e) {
      if (e is LocationException) rethrow;
      throw LocationException('Failed to get location: ${e.toString()}');
    }
  }

  static City findNearestCity(double lat, double lon) {
    City nearestCity = GhanaCities.cities.first;
    double minDistance = double.infinity;
    for (final city in GhanaCities.cities) {
      final distance = _getDistance(lat, lon, city.lat, city.lon);
      if (distance < minDistance) {
        minDistance = distance;
        nearestCity = city;
      }
    }
    return nearestCity;
  }

  static double _getDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double R = 6371;
    final double dLat = _toRad(lat2 - lat1);
    final double dLon = _toRad(lon2 - lon1);
    final double a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  static double _toRad(double degree) => degree * (pi / 180);
}

// ============================================================================
// APP STATE MANAGEMENT
// ============================================================================
enum WeatherState { loading, loaded, error, refreshing }

class WeatherBloc extends ChangeNotifier {
  WeatherData? _currentWeather;
  List<HourlyForecastItem> _hourlyForecast = [];
  List<DailyForecastItem> _dailyForecast = [];
  WeatherState _state = WeatherState.loading;
  String? _errorMessage;
  DateTime? _lastUpdated;

  // Separate notifiers for selective updates
  final ValueNotifier<WeatherData?> weatherNotifier = ValueNotifier(null);
  final ValueNotifier<List<HourlyForecastItem>> hourlyNotifier = ValueNotifier(
    [],
  );
  final ValueNotifier<List<DailyForecastItem>> dailyNotifier = ValueNotifier(
    [],
  );
  final ValueNotifier<Map<String, DetailedDailyForecast>>
  detailedDailyNotifier = ValueNotifier({});

  WeatherData? get currentWeather => _currentWeather;
  List<HourlyForecastItem> get hourlyForecast => _hourlyForecast;
  List<DailyForecastItem> get dailyForecast => _dailyForecast;
  WeatherState get state => _state;
  String? get errorMessage => _errorMessage;
  DateTime? get lastUpdated => _lastUpdated;

  void _setState(WeatherState newState) {
    _state = newState;
    notifyListeners();
  }

  void _setError(String message) {
    _errorMessage = message;
    _setState(WeatherState.error);
  }

  Future<void> loadWeatherForCurrentLocation() async {
    try {
      _setState(WeatherState.loading);
      final locationData = await LocationService.getCurrentLocation();
      final nearestCity = LocationService.findNearestCity(
        locationData.latitude!,
        locationData.longitude!,
      );
      await _loadWeatherForCity(nearestCity);
    } on LocationException catch (e) {
      const defaultCity = City(
        name: "Accra",
        region: "Greater Accra",
        lat: 5.6037,
        lon: -0.187,
      );
      await _loadWeatherForCity(defaultCity);
      _errorMessage = 'Using default location (Accra): ${e.message}';
    } catch (e) {
      _setError('Failed to load weather data: ${e.toString()}');
    }
  }

  Future<void> loadWeatherForCity(String cityName) async {
    final city = GhanaCities.findCity(cityName);
    if (city == null) {
      _setError('City not found. Please try a different city.');
      return;
    }
    await _loadWeatherForCity(city);
  }

  Future<void> refreshWeather() async {
    if (_currentWeather == null) return;
    try {
      _setState(WeatherState.refreshing);
      final city = GhanaCities.findCity(_currentWeather!.city);
      if (city != null) {
        await _loadWeatherForCity(city);
      }
    } catch (e) {
      _setError('Failed to refresh weather data: ${e.toString()}');
    }
  }

  Future<void> _loadWeatherForCity(City city) async {
    try {
      final data = await CachedWeatherService.fetchWeatherData(city);
      _processWeatherData(data, city);
      _setState(WeatherState.loaded);
    } on WeatherException catch (e) {
      _setError(e.message);
    } catch (e) {
      _setError('Unexpected error: ${e.toString()}');
    }
  }

  void _processWeatherData(Map<String, dynamic> data, City city) {
    final timeseries = data['properties']['timeseries'] as List;
    if (timeseries.isEmpty) {
      throw const WeatherException('No weather data available');
    }

    final currentData = timeseries[0]['data'];
    _currentWeather = WeatherData.fromJson(currentData, city.name);
    weatherNotifier.value = _currentWeather;

    _hourlyForecast = timeseries
        .take(24)
        .map<HourlyForecastItem>((item) => HourlyForecastItem.fromJson(item))
        .toList();
    hourlyNotifier.value = _hourlyForecast;

    _processDailyForecast(timeseries);
    dailyNotifier.value = _dailyForecast;

    _processDetailedDailyForecast(timeseries);

    _lastUpdated = DateTime.parse(data['properties']['meta']['updated_at']);
    _errorMessage = null;

    // Clear expired cache entries
    CachedWeatherService.clearExpiredCache();
  }

  void _processDailyForecast(List timeseries) {
    final Map<String, DailyForecastItem> dailyData = {};
    final now = DateTime.now();

    for (final entry in timeseries) {
      final entryDate = DateTime.parse(entry['time']);
      if (entryDate.isBefore(now) ||
          entryDate.isAfter(now.add(const Duration(days: 5)))) {
        continue;
      }

      final dateKey = _formatDateKey(entryDate);
      final temp =
          (entry['data']['instant']['details']['air_temperature'] ?? 0.0)
              .toDouble();
      final weatherSymbol =
          entry['data']['next_1_hours']?['summary']['symbol_code'] ??
          'clearsky_day';
      final hour = entryDate.hour;

      if (!dailyData.containsKey(dateKey)) {
        dailyData[dateKey] = DailyForecastItem(
          date: dateKey,
          minTemp: temp,
          maxTemp: temp,
          description: weatherSymbol.replaceAll('_', ' '),
          condition: weatherSymbol,
          localImage: WeatherUtils.getLocalWeatherImage(weatherSymbol, hour),
          hour: hour,
        );
      } else {
        final existing = dailyData[dateKey]!;
        dailyData[dateKey] = DailyForecastItem(
          date: existing.date,
          minTemp: min(existing.minTemp, temp),
          maxTemp: max(existing.maxTemp, temp),
          description: existing.description,
          condition: existing.condition,
          localImage: (hour >= 10 && hour <= 16)
              ? WeatherUtils.getLocalWeatherImage(weatherSymbol, hour)
              : existing.localImage,
          hour: (hour >= 10 && hour <= 16) ? hour : existing.hour,
        );
      }
    }

    _dailyForecast = dailyData.values.toList();
  }

  void _processDetailedDailyForecast(List timeseries) {
    final Map<String, List<HourlyDataPoint>> dailyHourlyData = {};
    final now = DateTime.now();

    for (final entry in timeseries) {
      final entryDate = DateTime.parse(entry['time']);
      if (entryDate.isBefore(now) ||
          entryDate.isAfter(now.add(const Duration(days: 5)))) {
        continue;
      }

      final dateKey = _formatDateKey(entryDate);
      final instant = entry['data']['instant']['details'];
      final next1Hour = entry['data']['next_1_hours'];

      final dataPoint = HourlyDataPoint(
        time: entryDate,
        temperature: (instant['air_temperature'] ?? 0.0).toDouble(),
        condition: next1Hour?['summary']['symbol_code'] ?? 'clearsky_day',
        windSpeed: instant['wind_speed']?.toDouble() ?? 0.0,
        windDirection: WeatherUtils.getWindDirectionText(
          instant['wind_from_direction']?.toDouble(),
        ),
        humidity: instant['relative_humidity']?.toDouble() ?? 0.0,
        precipitation:
            next1Hour?['details']?['precipitation_amount']?.toDouble() ?? 0.0,
      );

      dailyHourlyData.putIfAbsent(dateKey, () => []).add(dataPoint);
    }

    // Convert to DetailedDailyForecast
    final Map<String, DetailedDailyForecast> detailedForecasts = {};
    for (final entry in dailyHourlyData.entries) {
      final hourlyData = entry.value;
      if (hourlyData.isEmpty) continue;

      final temps = hourlyData.map((h) => h.temperature).toList();
      final winds = hourlyData.map((h) => h.windSpeed).toList();
      final humidities = hourlyData.map((h) => h.humidity).toList();
      final precipitations = hourlyData
          .map((h) => h.precipitation)
          .fold(0.0, (a, b) => a + b);

      final conditionCounts = <String, int>{};
      for (final h in hourlyData) {
        conditionCounts[h.condition] = (conditionCounts[h.condition] ?? 0) + 1;
      }
      final dominantCondition = conditionCounts.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;

      detailedForecasts[entry.key] = DetailedDailyForecast(
        date: hourlyData.first.time.toString().split(' ')[0],
        dayName: entry.key,
        hourlyData: hourlyData,
        minTemp: temps.reduce(min),
        maxTemp: temps.reduce(max),
        condition: dominantCondition,
        description: WeatherUtils.capitalizeWords(
          dominantCondition.replaceAll('_', ' '),
        ),
        avgWindSpeed: winds.reduce((a, b) => a + b) / winds.length,
        avgHumidity: humidities.reduce((a, b) => a + b) / humidities.length,
        precipitation: precipitations,
      );
    }

    detailedDailyNotifier.value = detailedForecasts;
  }

  String _formatDateKey(DateTime date) {
    final now = DateTime.now();
    if (date.day == now.day && date.month == now.month) {
      return 'Today';
    }
    if (date.day == now.add(Duration(days: 1)).day) {
      return 'Tomorrow';
    }
    const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return days[date.weekday % 7];
  }

  @override
  void dispose() {
    weatherNotifier.dispose();
    hourlyNotifier.dispose();
    dailyNotifier.dispose();
    detailedDailyNotifier.dispose();
    super.dispose();
  }
}

// ============================================================================
// NAVIGATION CONTROLLER
// ============================================================================
class NavigationController extends GetxController {
  var currentIndex = 0.obs;
  DateTime? _lastBackPressTime;

  void changePage(int index) {
    if (index != currentIndex.value) {
      currentIndex.value = index;
    }
  }

  void updateIndex(int index) {
    currentIndex.value = index;
  }

  Future<bool> onBackPressed() async {
    final currentRoute = Get.routing.current;
    if (currentRoute != AppRoutes.home) {
      currentIndex.value = 0;
      Get.offAllNamed(AppRoutes.home);
      return false;
    }

    final now = DateTime.now();
    if (_lastBackPressTime == null ||
        now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      Fluttertoast.showToast(
        msg: "Press back again to exit",
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.black87,
        textColor: Colors.white,
        fontSize: 14.0,
      );
      return false;
    }
    return true;
  }
}

// ============================================================================
// VIDEO BACKGROUND MANAGER
// ============================================================================
class VideoBackgroundManager {
  static const String rainAnimation = 'assets/animations/rain json.json';
  static const String dayAnimation = 'assets/animations/dayjson.json';
  static const String nightAnimation = 'assets/animations/night json1.json';

  static String getAnimationForCondition(String condition, int hour) {
    final normalizedCondition = condition
        .toLowerCase()
        .replaceAll('_', '')
        .replaceAll(' ', '');

    if (normalizedCondition.contains('rain') ||
        normalizedCondition.contains('drizzle') ||
        normalizedCondition.contains('thunderstorm')) {
      return rainAnimation;
    }

    final isNight = hour < 6 || hour >= 18;
    return isNight ? nightAnimation : dayAnimation;
  }

  static bool isRainyCondition(String condition) {
    final normalized = condition.toLowerCase();
    return normalized.contains('rain') ||
        normalized.contains('drizzle') ||
        normalized.contains('thunderstorm');
  }
}

// ============================================================================
// ANIMATED VIDEO BACKGROUND WIDGET
// ============================================================================
class AnimatedVideoBackground extends StatefulWidget {
  final String animationPath;
  final Widget child;
  final double opacity;

  const AnimatedVideoBackground({
    Key? key,
    required this.animationPath,
    required this.child,
    this.opacity = 0.3,
  }) : super(key: key);

  @override
  State<AnimatedVideoBackground> createState() =>
      _AnimatedVideoBackgroundState();
}

class _AnimatedVideoBackgroundState extends State<AnimatedVideoBackground>
    with SingleTickerProviderStateMixin {
  String? _currentAnimationPath;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  bool _isTransitioning = false;

  @override
  void initState() {
    super.initState();
    _currentAnimationPath = widget.animationPath;
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
    _fadeController.forward();
  }

  @override
  void didUpdateWidget(AnimatedVideoBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animationPath != widget.animationPath) {
      _transitionToNewAnimation();
    }
  }

  Future<void> _transitionToNewAnimation() async {
    if (_isTransitioning) return;

    setState(() => _isTransitioning = true);

    await _fadeController.reverse();

    if (mounted) {
      setState(() {
        _currentAnimationPath = widget.animationPath;
      });
      await _fadeController.forward();
    }

    setState(() => _isTransitioning = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_currentAnimationPath != null)
          FadeTransition(
            opacity: _fadeAnimation,
            child: Lottie.asset(
              _currentAnimationPath!,
              fit: BoxFit.cover,
              animate: true,
              repeat: true,
            ),
          ),
        Container(color: Colors.black.withOpacity(widget.opacity)),
        widget.child,
      ],
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }
}

// ============================================================================
// RESPONSIVE CONFIG CLASS
// ============================================================================
class ResponsiveConfig {
  final BuildContext context;
  late double screenWidth;
  late double screenHeight;
  late bool isLandscape;

  ResponsiveConfig(this.context) {
    final mediaQuery = MediaQuery.of(context);
    screenWidth = mediaQuery.size.width;
    screenHeight = mediaQuery.size.height;
    isLandscape = mediaQuery.orientation == Orientation.landscape;
  }

  double get cityFontSize => screenWidth > 600 ? 38.0 : 34.0;
  double get tempFontSize => screenWidth > 600 ? 100.0 : 90.0;
  double get descFontSize => screenWidth > 600 ? 24.0 : 22.0;
  double get rangeFontSize => screenWidth > 600 ? 24.0 : 22.0;
  double get iconFontSize => screenWidth > 600 ? 32.0 : 28.0;
  double get titleFontSize => screenWidth > 600 ? 24.0 : 22.0;

  double get loadingHeight =>
      isLandscape ? screenHeight * 0.4 : screenHeight * 0.5;

  double get hourlyItemWidth => screenWidth > 600 ? 90.0 : 80.0;
  double get horizontalPadding => screenWidth > 600 ? 25.0 : 15.0;
  double get itemWidth => screenWidth > 600 ? 150.0 : 120.0;

  int get gridColumns => screenWidth > 1200
      ? 4
      : (screenWidth > 900 ? 3 : (screenWidth > 600 ? 2 : 2));
}

// ============================================================================
// WEATHER APP WIDGET
// ============================================================================
class WeatherApp extends StatefulWidget {
  const WeatherApp({super.key});

  @override
  State<WeatherApp> createState() => _WeatherAppState();
}

class _WeatherAppState extends State<WeatherApp> with WidgetsBindingObserver {
  final WeatherBloc _weatherBloc = WeatherBloc();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchTimer;
  Timer? _autoRefreshTimer;
  List<City> _filteredCities = [];
  bool _showSuggestions = false;
  bool _isSearchMode = false;
  bool _autoRefreshEnabled = true;
  String _searchQuery = '';
  String _currentAnimationPath = VideoBackgroundManager.dayAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeWeather();
    _startAutoRefreshTimer();
    _searchController.addListener(() {
      _onSearchChanged(_searchController.text);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _weatherBloc.dispose();
    _searchTimer?.cancel();
    _stopAutoRefreshTimer();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_autoRefreshEnabled) {
        _weatherBloc.refreshWeather();
      }
    }
  }

  void _updateVideoBackground() {
    final weather = _weatherBloc.currentWeather;
    if (weather != null) {
      final newPath = VideoBackgroundManager.getAnimationForCondition(
        weather.description,
        weather.hour ?? DateTime.now().hour,
      );
      if (newPath != _currentAnimationPath) {
        setState(() {
          _currentAnimationPath = newPath;
        });
      }
    }
  }

  void _startAutoRefreshTimer() {
    if (_autoRefreshEnabled) {
      _autoRefreshTimer = Timer.periodic(AppConstants.autoRefreshInterval, (
        timer,
      ) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        if (_weatherBloc.currentWeather != null &&
            _weatherBloc.state != WeatherState.error &&
            _weatherBloc.state != WeatherState.loading) {
          debugPrint('⏰ Auto-refreshing weather data...');
          _weatherBloc.refreshWeather();
        }
      });
    }
  }

  void _stopAutoRefreshTimer() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }

  void _toggleAutoRefresh() {
    if (mounted) {
      setState(() {
        _autoRefreshEnabled = !_autoRefreshEnabled;
        if (_autoRefreshEnabled) {
          _startAutoRefreshTimer();
        } else {
          _stopAutoRefreshTimer();
        }
      });
    }
  }

  Future<void> _initializeWeather() async {
    await _weatherBloc.loadWeatherForCurrentLocation();
  }

  void _onSearchChanged(String value) {
    _searchQuery = value;
    _searchTimer?.cancel();

    if (value.length < 2) {
      if (mounted) {
        setState(() {
          _filteredCities = [];
          _showSuggestions = false;
        });
      }
      return;
    }

    _searchTimer = Timer(AppConstants.searchDebounce, () {
      if (!mounted) return;

      setState(() {
        _filteredCities = GhanaCities.filterCities(_searchQuery);
        _showSuggestions = _filteredCities.isNotEmpty;
      });
    });
  }

  void _onCitySelect(String cityName) {
    _searchController.text = cityName;
    if (mounted) {
      setState(() {
        _showSuggestions = false;
      });
    }
    _performSearch();
  }

  void _performSearch() {
    final cityName = _searchController.text.trim();
    if (cityName.isNotEmpty) {
      _weatherBloc.loadWeatherForCity(cityName);
      if (mounted) {
        setState(() {
          _isSearchMode = false;
          _showSuggestions = false;
        });
      }
      _searchController.clear();
    }
  }

  void _launchURL(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      Fluttertoast.showToast(
        msg: "Could not launch $url",
        toastLength: Toast.LENGTH_SHORT,
      );
    }
  }

  // Remove the super.build(context) call from line 2088
  // The build method in State doesn't need to call super.build()

  @override
  Widget build(BuildContext context) {
    // Remove this line: super.build(context);
    final config = ResponsiveConfig(context);

    return AnimatedVideoBackground(
      animationPath: _currentAnimationPath,
      opacity: 0.7,
      child: SafeArea(
        child: AnimatedBuilder(
          animation: _weatherBloc,
          builder: (context, child) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _updateVideoBackground();
            });

            return RefreshIndicator(
              onRefresh: _weatherBloc.refreshWeather,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    _buildSearchSection(config),
                    if (_weatherBloc.state == WeatherState.loading)
                      _buildLoadingSection(config),
                    if (_weatherBloc.state == WeatherState.error)
                      _buildErrorSection(config),
                    if (_weatherBloc.state == WeatherState.loaded ||
                        _weatherBloc.state == WeatherState.refreshing)
                      Column(
                        children: [
                          _buildCurrentWeatherSection(config),
                          _buildWeatherSummarySection(config),
                          _buildHourlyForecastSection(config),
                          _buildDailyForecastSection(config),
                          _buildWeatherMetricsSection(config),
                          _buildProductsSection(config),
                          const SizedBox(height: 20),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoadingSection(ResponsiveConfig config) {
    return SizedBox(
      height: config.loadingHeight,
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 50,
              child: LinearProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            SizedBox(height: 25),
            Text(
              'Loading weather data...',
              style: TextStyle(
                fontSize: 18,
                color: Colors.white,
                fontWeight: FontWeight.w300,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Fetching the latest forecast...',
              style: TextStyle(
                fontSize: 14,
                color: Colors.white70,
                fontWeight: FontWeight.w300,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorSection(ResponsiveConfig config) {
    return SizedBox(
      height: config.loadingHeight,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48 * (config.isLandscape ? 0.8 : 1.0),
              color: Colors.white,
            ),
            const SizedBox(height: 15),
            Text(
              _weatherBloc.errorMessage ?? 'An error occurred',
              style: const TextStyle(
                fontSize: 16,
                color: Colors.white,
                fontWeight: FontWeight.w300,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _initializeWeather,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white.withOpacity(0.2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              child: const Text('Try Again', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchSection(ResponsiveConfig config) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: config.horizontalPadding,
        vertical: config.isLandscape ? 5.0 : 10.0,
      ),
      child: Column(
        children: [
          Container(
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(20),
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () {
                    if (mounted) {
                      setState(() {
                        _isSearchMode = !_isSearchMode;
                        if (!_isSearchMode) {
                          _searchController.clear();
                          _showSuggestions = false;
                          _searchQuery = '';
                        }
                      });
                    }
                  },
                  icon: Icon(
                    _isSearchMode ? Icons.close : Icons.search,
                    color: Colors.white,
                  ),
                ),
                if (_isSearchMode)
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      onSubmitted: (_) => _performSearch(),
                      decoration: InputDecoration(
                        hintText: 'Search for a city...',
                        border: InputBorder.none,
                        hintStyle: TextStyle(
                          color: Colors.white.withOpacity(0.7),
                          fontSize: 16,
                        ),
                      ),
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      autofocus: true,
                    ),
                  )
                else
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        if (mounted) {
                          setState(() {
                            _isSearchMode = true;
                          });
                        }
                      },
                      child: Container(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _weatherBloc.currentWeather?.city ??
                              'Search cities...',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 16,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: _toggleAutoRefresh,
                  icon: Icon(
                    _autoRefreshEnabled ? Icons.sync : Icons.sync_disabled,
                    color: _autoRefreshEnabled
                        ? Colors.white
                        : Colors.white.withOpacity(0.5),
                  ),
                  tooltip: _autoRefreshEnabled
                      ? 'Auto-refresh enabled (2 min)'
                      : 'Auto-refresh disabled',
                ),
                if (_weatherBloc.state == WeatherState.loading ||
                    _weatherBloc.state == WeatherState.refreshing)
                  const Padding(
                    padding: EdgeInsets.only(right: 15),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_autoRefreshEnabled)
            Container(
              margin: const EdgeInsets.only(top: 8),
              child: Text(
                'Auto-refresh every 2 minutes',
                style: TextStyle(
                  fontSize: config.screenWidth > 600 ? 14.0 : 12.0,
                  color: Colors.white.withOpacity(0.6),
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (_showSuggestions && _filteredCities.isNotEmpty)
            _buildSuggestionsSection(config),
        ],
      ),
    );
  }

  Widget _buildSuggestionsSection(ResponsiveConfig config) {
    final suggestionWidth = config.screenWidth > 600
        ? config.screenWidth * 0.6
        : config.screenWidth * 0.9;
    final maxWidth = min(suggestionWidth, 500.0);

    return Container(
      width: maxWidth,
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.95),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      constraints: const BoxConstraints(maxHeight: 200),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _filteredCities.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final city = _filteredCities[index];
          return ListTile(
            title: Text('${city.name}, ${city.region}'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => _onCitySelect(city.name),
            dense: true,
          );
        },
      ),
    );
  }

  Widget _buildCurrentWeatherSection(ResponsiveConfig config) {
    final weather = _weatherBloc.currentWeather;
    if (weather == null) return const SizedBox.shrink();

    final verticalPadding = config.screenHeight > 700 ? 50.0 : 30.0;

    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 20,
          vertical: verticalPadding,
        ),
        child: Column(
          children: [
            Text(
              weather.city,
              style: TextStyle(
                fontSize: config.cityFontSize,
                fontWeight: FontWeight.w300,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              weather.temperature.toTemperature(),
              style: TextStyle(
                fontSize: config.tempFontSize,
                fontWeight: FontWeight.w100,
                color: Colors.white,
                height: 0.8,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              WeatherUtils.capitalizeWords(weather.description),
              style: TextStyle(
                fontSize: config.descFontSize,
                fontWeight: FontWeight.w300,
                color: Colors.white.withOpacity(0.9),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'H:${weather.highTemp?.round() ?? '--'}° L:${weather.lowTemp?.round() ?? '--'}°',
              style: TextStyle(
                fontSize: config.rangeFontSize,
                fontWeight: FontWeight.w300,
                color: Colors.white.withOpacity(0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherSummarySection(ResponsiveConfig config) {
    final weather = _weatherBloc.currentWeather;
    if (weather == null) return const SizedBox.shrink();

    final fontSize = config.screenWidth > 600 ? 18.0 : 16.0;

    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: config.horizontalPadding,
        vertical: 10,
      ),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
      ),
      child: Text(
        '${WeatherUtils.capitalizeWords(weather.description)} conditions will continue throughout the day. Wind gusts are up to ${weather.windSpeed?.round() ?? 13} m/s.',
        style: TextStyle(
          fontSize: fontSize,
          color: Colors.white.withOpacity(0.9),
          fontWeight: FontWeight.w300,
          height: 1.4,
        ),
      ),
    );
  }

  Widget _buildHourlyForecastSection(ResponsiveConfig config) {
    if (_weatherBloc.hourlyForecast.isEmpty) return const SizedBox.shrink();

    final tempFontSize = config.screenWidth > 600 ? 20.0 : 18.0;

    return RepaintBoundary(
      child: Container(
        margin: EdgeInsets.symmetric(
          horizontal: config.horizontalPadding,
          vertical: 10,
        ),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: SizedBox(
          height: 120,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            cacheExtent: 100,
            itemCount: min(_weatherBloc.hourlyForecast.length, 8),
            itemBuilder: (context, index) {
              final item = _weatherBloc.hourlyForecast[index];
              final date = DateTime.fromMillisecondsSinceEpoch(item.dt * 1000);
              final isNow = index == 0;

              return Container(
                key: ValueKey('hourly_$index'),
                width: config.hourlyItemWidth,
                margin: const EdgeInsets.only(right: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text(
                      isNow ? 'Now' : date.toTimeString(),
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.8),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    Text(
                      WeatherUtils.getLocalWeatherImage(item.icon, date.hour),
                      style: TextStyle(fontSize: config.iconFontSize),
                    ),
                    Text(
                      item.temp.toTemperature(),
                      style: TextStyle(
                        fontSize: tempFontSize,
                        color: Colors.white,
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDailyForecastSection(ResponsiveConfig config) {
    if (_weatherBloc.dailyForecast.isEmpty) return const SizedBox.shrink();

    final fontSize = config.screenWidth > 600 ? 22.0 : 20.0;
    final iconFontSize = config.screenWidth > 600 ? 32.0 : 28.0;

    return Container(
      margin: EdgeInsets.all(config.horizontalPadding),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_month,
                color: Colors.white.withOpacity(0.7),
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                '5-DAY FORECAST',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.7),
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          ...List.generate(
            min(_weatherBloc.dailyForecast.length, 10),
            (index) => _buildDailyForecastItem(
              _weatherBloc.dailyForecast[index],
              index == 0,
              index,
              fontSize,
              iconFontSize,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyForecastItem(
    DailyForecastItem item,
    bool isToday,
    int index,
    double fontSize,
    double iconFontSize,
  ) {
    return GestureDetector(
      onTap: () => _showDetailedForecastSheet(
        item,
        item.date,
      ), // ← NEW: Makes it tappable
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: index < _weatherBloc.dailyForecast.length - 1
              ? Border(
                  bottom: BorderSide(
                    color: Colors.white.withOpacity(0.2),
                    width: 0.5,
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 60,
              child: Text(
                item.date,
                style: TextStyle(
                  fontSize: fontSize,
                  color: Colors.white,
                  fontWeight: FontWeight.w300,
                ),
              ),
            ),
            const SizedBox(width: 15),
            Text(
              item.localImage ?? '☀️',
              style: TextStyle(fontSize: iconFontSize),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Text(
                '${item.minTemp.round()}°',
                style: TextStyle(
                  fontSize: fontSize,
                  color: Colors.white.withOpacity(0.6),
                  fontWeight: FontWeight.w300,
                ),
              ),
            ),
            Container(
              width: 80,
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 15),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: LinearGradient(
                  colors: [
                    Colors.blue.withOpacity(0.3),
                    Colors.orange.withOpacity(0.8),
                  ],
                ),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerRight,
                widthFactor: 0.7,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    color: Colors.orange,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 35,
              child: Text(
                '${item.maxTemp.round()}°',
                style: TextStyle(
                  fontSize: fontSize,
                  color: Colors.white,
                  fontWeight: FontWeight.w300,
                ),
                textAlign: TextAlign.right,
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              Icons.chevron_right, // ← NEW: Visual hint it's tappable
              color: Colors.white.withOpacity(0.4),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherMetricsSection(ResponsiveConfig config) {
    final weather = _weatherBloc.currentWeather;
    if (weather == null) return const SizedBox.shrink();

    final details = _getWeatherDetails(weather);

    return Container(
      margin: EdgeInsets.all(config.horizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Weather Details',
            style: TextStyle(
              fontSize: config.titleFontSize,
              fontWeight: FontWeight.w300,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 15),
          GridView.count(
            crossAxisCount: config.gridColumns,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 15,
            mainAxisSpacing: 15,
            childAspectRatio: config.gridColumns == 4
                ? 1.5
                : (config.gridColumns == 3 ? 1.4 : 1.3),
            children: [
              _buildMetricCard(
                details[0].title,
                details[0].value,
                details[0].unit,
                details[0].description,
                details[0].icon,
                windArrow: weather.windDirection != null
                    ? WeatherUtils.getWindDirectionArrow(weather.windDirection!)
                    : null,
                onTap: () => _showWeatherDetailSheet(details[0]),
              ),
              _buildMetricCard(
                details[1].title,
                details[1].value,
                details[1].unit,
                details[1].description,
                details[1].icon,
                onTap: () => _showWeatherDetailSheet(details[1]),
              ),
              _buildMetricCard(
                details[2].title,
                details[2].value,
                details[2].unit,
                details[2].description,
                details[2].icon,
                onTap: () => _showWeatherDetailSheet(details[2]),
              ),
              _buildMetricCard(
                details[3].title,
                details[3].value,
                details[3].unit,
                details[3].description,
                details[3].icon,
                onTap: () => _showWeatherDetailSheet(details[3]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(
    String label,
    String value,
    String unit,
    String description,
    IconData icon, {
    String? windArrow,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: Colors.white.withOpacity(0.8)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.white,
                      fontWeight: FontWeight.w400,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (windArrow != null) ...[
                  Text(
                    windArrow,
                    style: const TextStyle(fontSize: 20, color: Colors.white),
                  ),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 24,
                      color: Colors.white,
                      fontWeight: FontWeight.w300,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (unit.isNotEmpty)
                  Text(
                    ' $unit',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.7),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              description,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withOpacity(0.7),
                fontWeight: FontWeight.w300,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsSection(ResponsiveConfig config) {
    const products = [
      Product(
        id: '1',
        title: 'Marine',
        image: 'assets/marine-products.png',
        url:
            'https://www.meteo.gov.gh/product/coastal-and-maritime-forecast/coastline-and-maritime-evening-weather-forecast-15082025/',
      ),
      Product(
        id: '2',
        title: 'Agro',
        image: 'assets/agro-products.png',
        url: 'https://www.meteo.gov.gh/Services/agrometeorology/',
      ),
      Product(
        id: '3',
        title: 'Climate',
        image: 'assets/climo-products.png',
        url: 'https://www.meteo.gov.gh/Services/climate/',
      ),
    ];

    final textFontSize = config.screenWidth > 900
        ? 18.0
        : (config.screenWidth > 600 ? 17.0 : 16.0);
    final circleSize = config.screenWidth > 900
        ? 110.0
        : (config.screenWidth > 600 ? 100.0 : 90.0);
    final iconSize = config.screenWidth > 900
        ? 45.0
        : (config.screenWidth > 600 ? 40.0 : 35.0);

    return Container(
      margin: EdgeInsets.all(config.horizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Our Services',
            style: TextStyle(
              fontSize: config.titleFontSize,
              fontWeight: FontWeight.w300,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 15),
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(AppConstants.borderRadius),
              border: Border.all(color: Colors.white.withOpacity(0.2)),
            ),
            padding: const EdgeInsets.all(20),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: products.length,
              itemBuilder: (context, index) {
                final product = products[index];
                return Container(
                  width: config.itemWidth,
                  margin: const EdgeInsets.only(right: 20),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => _showLaunchDialog(product.url),
                        child: Container(
                          width: circleSize,
                          height: circleSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withOpacity(0.2),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              product.image,
                              width: circleSize * 0.8,
                              height: circleSize * 0.8,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Center(
                                    child: Icon(
                                      _getServiceIcon(product.title),
                                      size: iconSize,
                                      color: Colors.white,
                                    ),
                                  ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        product.title,
                        style: TextStyle(
                          fontSize: textFontSize,
                          color: Colors.white,
                          fontWeight: FontWeight.w300,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  IconData _getServiceIcon(String title) {
    switch (title.toLowerCase()) {
      case 'marine':
        return Icons.waves;
      case 'agro':
        return Icons.grass;
      case 'climate':
        return Icons.public;
      default:
        return Icons.wb_sunny;
    }
  }

  void _showLaunchDialog(String url) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: const Text('Open External Link'),
        content: const Text(
          'You are about to be redirected to your browser. Do you want to continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _launchURL(url);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppConstants.primaryBlue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Continue',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  List<WeatherDetailInfo> _getWeatherDetails(WeatherData weather) {
    return [
      WeatherDetailInfo(
        title: 'Wind Speed',
        value: weather.windSpeed?.toMetric(1) ?? '--',
        unit: 'm/s',
        description: WeatherUtils.getWindDirectionFullText(
          weather.windDirection,
        ),
        detailedInfo:
            'Current wind speed is ${weather.windSpeed?.toMetric(1) ?? '--'} meters per second, '
            'blowing from the ${WeatherUtils.getWindDirectionFullText(weather.windDirection)}. '
            '${_getWindInterpretation(weather.windSpeed)}',
        icon: Icons.air,
        accentColor: AppConstants.primaryBlue,
        additionalMetrics: [
          'Direction: ${WeatherUtils.getWindDirectionFullText(weather.windDirection)}',
          'Wind Chill: ${(weather.feelsLike ?? weather.temperature).round()}°C',
          'Intensity: ${_getWindIntensity(weather.windSpeed)}',
        ],
      ),
      WeatherDetailInfo(
        title: 'Humidity',
        value: weather.humidity?.toStringAsFixed(0) ?? '--',
        unit: '%',
        description: 'Relative humidity level',
        detailedInfo:
            'The air contains ${weather.humidity?.toStringAsFixed(0) ?? '--'}% of its maximum '
            'moisture capacity at the current temperature. '
            '${_getHumidityInterpretation(weather.humidity)}',
        icon: Icons.water_drop,
        accentColor: AppConstants.accentTeal,
        additionalMetrics: [
          'Dew Point: ${weather.dewPoint?.round() ?? '--'}°C',
          'Comfort Level: ${_getHumidityComfort(weather.humidity)}',
          'Status: ${_getHumidityStatus(weather.humidity)}',
        ],
      ),
      WeatherDetailInfo(
        title: 'Pressure',
        value: weather.pressure?.toStringAsFixed(0) ?? '--',
        unit: 'hPa',
        description: 'Atmospheric pressure',
        detailedInfo:
            'Atmospheric pressure is ${weather.pressure?.toStringAsFixed(0) ?? '--'} hectopascals (hPa). '
            '${_getPressureInterpretation(weather.pressure)}',
        icon: Icons.speed,
        accentColor: AppConstants.accentRed,
        additionalMetrics: [
          'Trend: ${_getPressureTrend()}',
          'Sea Level: ${((weather.pressure ?? 1013) + 0).toStringAsFixed(0)} hPa',
          'Status: ${_getPressureStatus(weather.pressure)}',
        ],
      ),
      WeatherDetailInfo(
        title: 'Visibility',
        value: weather.visibility != null
            ? (weather.visibility! / 1000).toStringAsFixed(1)
            : '--',
        unit: 'km',
        description: WeatherUtils.getVisibilityDescription(
          weather.visibility ?? 0,
        ),
        detailedInfo:
            'Current visibility is ${weather.visibility != null ? (weather.visibility! / 1000).toStringAsFixed(1) : '--'} kilometers. '
            '${WeatherUtils.getVisibilityDescription(weather.visibility ?? 0)}. '
            '${_getVisibilityInterpretation(weather.visibility)}',
        icon: Icons.visibility,
        accentColor: AppConstants.accentOrange,
        additionalMetrics: [
          'Quality: ${_getVisibilityQuality(weather.visibility)}',
          'UV Index: ${weather.uvIndex?.toStringAsFixed(1) ?? '--'}',
          'Conditions: ${_getVisibilityConditions(weather.visibility)}',
        ],
      ),
    ];
  }

  String _getWindIntensity(double? windSpeed) {
    if (windSpeed == null) return 'moderate';
    if (windSpeed < 5) return 'calm to light';
    if (windSpeed < 10) return 'light to moderate';
    if (windSpeed < 15) return 'moderate to strong';
    return 'strong to very strong';
  }

  String _getWindInterpretation(double? windSpeed) {
    if (windSpeed == null) return 'Wind data unavailable.';
    if (windSpeed < 5) return 'Perfect conditions for outdoor activities.';
    if (windSpeed < 10) return 'Pleasant breeze, ideal for most activities.';
    if (windSpeed < 15)
      return 'Moderate wind, some activities may be affected.';
    return 'Strong winds, exercise caution outdoors.';
  }

  String _getHumidityComfort(double? humidity) {
    if (humidity == null) return 'Unknown';
    if (humidity < 30) return 'Too Dry';
    if (humidity < 50) return 'Comfortable';
    if (humidity < 70) return 'Moist';
    return 'Very Humid';
  }

  String _getHumidityInterpretation(double? humidity) {
    if (humidity == null) return 'Humidity data unavailable.';
    if (humidity < 30)
      return 'Low humidity may cause dry skin and respiratory discomfort.';
    if (humidity < 60) return 'Comfortable humidity levels for most people.';
    return 'High humidity can make it feel warmer than it actually is.';
  }

  String _getHumidityStatus(double? humidity) {
    if (humidity == null) return 'Unknown';
    if (humidity < 40) return 'Low';
    if (humidity < 70) return 'Moderate';
    return 'High';
  }

  String _getPressureTrend() {
    return 'Stable';
  }

  String _getPressureInterpretation(double? pressure) {
    if (pressure == null) return 'Pressure data unavailable.';
    if (pressure < 1000) return 'Low pressure often indicates stormy weather.';
    if (pressure < 1020)
      return 'Normal atmospheric pressure, stable weather expected.';
    return 'High pressure typically brings clear, calm weather.';
  }

  String _getPressureStatus(double? pressure) {
    if (pressure == null) return 'Unknown';
    if (pressure < 1000) return 'Low';
    if (pressure < 1020) return 'Normal';
    return 'High';
  }

  String _getVisibilityQuality(double? visibility) {
    if (visibility == null) return 'Unknown';
    if (visibility >= 10000) return 'Excellent';
    if (visibility >= 5000) return 'Good';
    if (visibility >= 2000) return 'Moderate';
    return 'Poor';
  }

  String _getVisibilityInterpretation(double? visibility) {
    if (visibility == null) return 'Visibility data unavailable.';
    if (visibility >= 10000)
      return 'Crystal clear conditions, perfect for sightseeing.';
    if (visibility >= 5000) return 'Good visibility for most activities.';
    return 'Reduced visibility may affect driving and outdoor activities.';
  }

  String _getVisibilityConditions(double? visibility) {
    if (visibility == null) return 'Unknown';
    if (visibility >= 10000) return 'Clear';
    if (visibility >= 5000) return 'Fair';
    if (visibility >= 2000) return 'Hazy';
    return 'Foggy';
  }

  void _showWeatherDetailSheet(WeatherDetailInfo detail) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      barrierColor: Colors.black.withOpacity(0.5),
      builder: (context) => _buildWeatherDetailSheet(detail),
    );
  }

  Widget _buildWeatherDetailSheet(WeatherDetailInfo detail) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              detail.accentColor?.withOpacity(0.95) ?? const Color(0xFF1A2980),
              const Color.fromARGB(255, 20, 20, 40).withOpacity(0.95),
            ],
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: SingleChildScrollView(
          controller: scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 50,
                  height: 5,
                  margin: const EdgeInsets.only(top: 15, bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(25),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.3),
                          width: 2,
                        ),
                      ),
                      child: Icon(detail.icon, size: 35, color: Colors.white),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            detail.title,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            detail.description,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withOpacity(0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 25),
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.3),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      detail.value,
                      style: const TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    if (detail.unit.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          detail.unit,
                          style: TextStyle(
                            fontSize: 24,
                            color: Colors.white.withOpacity(0.8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'What does this mean?',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white.withOpacity(0.9),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      detail.detailedInfo,
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.white.withOpacity(0.8),
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              if (detail.additionalMetrics.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Additional Details',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white.withOpacity(0.9),
                        ),
                      ),
                      const SizedBox(height: 15),
                      ...detail.additionalMetrics.map((metric) {
                        final parts = metric.split(':');
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.2),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                parts[0].trim(),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white.withOpacity(0.7),
                                ),
                              ),
                              Text(
                                parts.length > 1 ? parts[1].trim() : '',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ],
                  ),
                ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetailedForecastSheet(DailyForecastItem item, String dayKey) {
    final detailedForecast = _weatherBloc.detailedDailyNotifier.value[dayKey];

    if (detailedForecast == null) {
      Fluttertoast.showToast(
        msg: "Detailed data not available",
        toastLength: Toast.LENGTH_SHORT,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      barrierColor: Colors.black.withOpacity(0.5),
      builder: (context) => _buildDetailedForecastSheet(detailedForecast),
    );
  }

  Widget _buildDetailedForecastSheet(DetailedDailyForecast forecast) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A2980), Color.fromARGB(255, 20, 20, 40)],
          ),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 20,
              offset: Offset(0, -5),
            ),
          ],
        ),
        child: SingleChildScrollView(
          controller: scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 50,
                  height: 5,
                  margin: const EdgeInsets.only(top: 15, bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(25, 15, 15, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          forecast.dayName,
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          DateFormat(
                            'MMMM d, yyyy',
                          ).format(DateTime.parse(forecast.date)),
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white.withOpacity(0.7),
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                      iconSize: 28,
                    ),
                  ],
                ),
              ),

              // Summary stats
              _buildSummaryStatsRow(forecast),

              const SizedBox(height: 25),

              // Temperature chart
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 25),
                child: _buildTemperatureChartSection(forecast),
              ),

              const SizedBox(height: 25),

              // Daily summary text
              _buildDailySummarySection(forecast),

              const SizedBox(height: 25),

              // Hourly breakdown
              _buildHourlyBreakdownSection(forecast),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryStatsRow(DetailedDailyForecast forecast) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25, vertical: 15),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.3), width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildConditionItem(
            '${forecast.maxTemp.round()}°',
            'High',
            Icons.arrow_upward,
            AppConstants.accentRed,
          ),
          _buildConditionItem(
            '${forecast.minTemp.round()}°',
            'Low',
            Icons.arrow_downward,
            AppConstants.accentTeal,
          ),
          _buildConditionItem(
            '${forecast.avgWindSpeed.round()}',
            'Wind (m/s)',
            Icons.air,
            AppConstants.primaryBlue,
          ),
        ],
      ),
    );
  }

  Widget _buildConditionItem(
    String value,
    String label,
    IconData icon,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.7)),
        ),
      ],
    );
  }

  Widget _buildTemperatureChartSection(DetailedDailyForecast forecast) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.show_chart,
              color: Colors.white.withOpacity(0.7),
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'HOURLY TEMPERATURE',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withOpacity(0.7),
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.2)),
          ),
          child: Column(
            children: [
              TemperatureChart(
                hourlyData: forecast.hourlyData,
                lineColor: Colors.white,
                fillColor: AppConstants.primaryBlue,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: _buildTimeLabels(forecast.hourlyData),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTimeLabels(List<HourlyDataPoint> hourlyData) {
    if (hourlyData.isEmpty) return [];
    final indices = [0, hourlyData.length ~/ 2, hourlyData.length - 1];
    return indices.map((i) {
      if (i >= hourlyData.length) return const SizedBox.shrink();
      final time = hourlyData[i].time;
      return Text(
        DateFormat('ha').format(time).toLowerCase(),
        style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.6)),
      );
    }).toList();
  }

  Widget _buildDailySummarySection(DetailedDailyForecast forecast) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Daily Summary',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white.withOpacity(0.9),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withOpacity(0.2)),
            ),
            child: Text(
              _generateDailySummary(forecast),
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withOpacity(0.8),
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _generateDailySummary(DetailedDailyForecast forecast) {
    final tempRange = forecast.maxTemp - forecast.minTemp;
    final windDesc = forecast.avgWindSpeed < 5
        ? 'light'
        : forecast.avgWindSpeed < 10
        ? 'moderate'
        : 'strong';

    return '${forecast.description} conditions throughout the day. '
        'Temperatures will range from ${forecast.minTemp.round()}° to '
        '${forecast.maxTemp.round()}° (${tempRange.round()}° variation). '
        'Expect $windDesc winds averaging ${forecast.avgWindSpeed.round()} m/s.';
  }

  Widget _buildHourlyBreakdownSection(DetailedDailyForecast forecast) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hourly Breakdown',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white.withOpacity(0.9),
            ),
          ),
          const SizedBox(height: 15),
          ...forecast.hourlyData.take(8).map((hourly) {
            return _buildHourlyBreakdownItem(hourly);
          }).toList(),
        ],
      ),
    );
  }

  Widget _buildHourlyBreakdownItem(HourlyDataPoint hourly) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Text(
              DateFormat('ha').format(hourly.time).toLowerCase(),
              style: const TextStyle(
                fontSize: 16,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 15),
          Text(
            WeatherUtils.getLocalWeatherImage(
              hourly.condition,
              hourly.time.hour,
            ),
            style: const TextStyle(fontSize: 24),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${hourly.temperature.round()}°',
                  style: const TextStyle(
                    fontSize: 20,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Wind: ${hourly.windDirection} ${hourly.windSpeed.round()} m/s',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ENHANCED WEATHER IMAGE WIDGET (Kept for compatibility)
// ============================================================================
class WeatherImageWidget extends StatelessWidget {
  final String? localImagePath;
  final String networkImageUrl;
  final String condition;
  final double size;
  final Color? fallbackColor;

  const WeatherImageWidget({
    super.key,
    this.localImagePath,
    required this.networkImageUrl,
    required this.condition,
    this.size = 80,
    this.fallbackColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          localImagePath ?? '☀️',
          style: TextStyle(fontSize: size * 0.8),
        ),
      ),
    );
  }
}

class TemperatureChart extends StatelessWidget {
  final List<HourlyDataPoint> hourlyData;
  final Color lineColor;
  final Color fillColor;

  const TemperatureChart({
    super.key,
    required this.hourlyData,
    this.lineColor = Colors.white,
    this.fillColor = const Color(0xFF4A90E2),
  });

  @override
  Widget build(BuildContext context) {
    if (hourlyData.isEmpty) {
      return const SizedBox(
        height: 200,
        child: Center(
          child: Text(
            'No data available',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    final temps = hourlyData.map((h) => h.temperature).toList();
    final minTemp = temps.reduce(min);
    final maxTemp = temps.reduce(max);
    final tempRange = maxTemp - minTemp;

    return Container(
      height: 200,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
      child: CustomPaint(
        painter: _TemperatureChartPainter(
          hourlyData: hourlyData,
          minTemp: minTemp,
          maxTemp: maxTemp,
          tempRange: tempRange,
          lineColor: lineColor,
          fillColor: fillColor,
        ),
        child: Container(),
      ),
    );
  }
}

class _TemperatureChartPainter extends CustomPainter {
  final List<HourlyDataPoint> hourlyData;
  final double minTemp;
  final double maxTemp;
  final double tempRange;
  final Color lineColor;
  final Color fillColor;

  _TemperatureChartPainter({
    required this.hourlyData,
    required this.minTemp,
    required this.maxTemp,
    required this.tempRange,
    required this.lineColor,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (hourlyData.isEmpty) return;

    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [fillColor.withOpacity(0.4), fillColor.withOpacity(0.05)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final path = Path();
    final fillPath = Path();

    final spacing = size.width / (hourlyData.length - 1);

    for (int i = 0; i < hourlyData.length; i++) {
      final x = i * spacing;
      final normalizedTemp = tempRange > 0
          ? (hourlyData[i].temperature - minTemp) / tempRange
          : 0.5;
      final y = size.height - (normalizedTemp * size.height);

      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);

    // Draw points
    final pointPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    for (int i = 0; i < hourlyData.length; i++) {
      final x = i * spacing;
      final normalizedTemp = tempRange > 0
          ? (hourlyData[i].temperature - minTemp) / tempRange
          : 0.5;
      final y = size.height - (normalizedTemp * size.height);

      canvas.drawCircle(Offset(x, y), 4, pointPaint);
      canvas.drawCircle(
        Offset(x, y),
        6,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_TemperatureChartPainter oldDelegate) => false;
}

class MainScaffold extends StatelessWidget {
  final NavigationController navController = Get.put(NavigationController());

  MainScaffold({super.key});

  final List<Widget> _screens = [
    const WeatherApp(),
    const WeatherMapScreen(),
    const NotificationPage(),
    const ServicesPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) async {
        if (!didPop) {
          final shouldPop = await navController.onBackPressed();
          if (shouldPop && context.mounted) {
            SystemNavigator.pop();
          }
        }
      },
      child: Obx(() {
        return Scaffold(
          body: IndexedStack(
            index: navController.currentIndex.value,
            children: _screens,
          ),
          bottomNavigationBar: Container(
            width: double.infinity,
            decoration: const BoxDecoration(color: Colors.transparent),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
              child: BottomNavigationBar(
                currentIndex: navController.currentIndex.value,
                onTap: navController.changePage,
                type: BottomNavigationBarType.fixed,
                backgroundColor: const Color.fromARGB(
                  47,
                  255,
                  255,
                  255,
                ).withOpacity(0.9),
                elevation: 8,
                selectedItemColor: AppConstants.primaryBlue,
                unselectedItemColor: Colors.grey.shade600,
                selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w400,
                  fontSize: 11,
                ),
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.home_outlined),
                    activeIcon: Icon(Icons.home),
                    label: 'Home',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.map_outlined),
                    activeIcon: Icon(Icons.map),
                    label: 'Map',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.notifications_outlined),
                    activeIcon: Icon(Icons.notifications),
                    label: 'Notifications',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.design_services_outlined),
                    activeIcon: Icon(Icons.design_services),
                    label: 'Services',
                  ),
                ],
                iconSize: MediaQuery.of(context).size.width > 400 ? 26.0 : 24.0,
              ),
            ),
          ),
        );
      }),
    );
  }
}
