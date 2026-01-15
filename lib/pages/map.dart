import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:location/location.dart';
import 'package:http/http.dart' as http;

// FASTA API Configuration
class FastaConfig {
  static const String baseUri = "https://dev.fastaweather.com";
  static const String clientId = "yrXBYinyNPY";
  static const String apiKey = "E4GMQWfxtddhks6TZf1olMHq-py3K9zN2mY4N98TRxA";
  static const String token = "YL0XfvchO2YXMMUAflZMUyFNhwGVSOEIYQGzMJYfx34";
}

// West Africa geographical constants
class WestAfricaConstants {
  static const double centerLat = 7.94;
  static const double centerLon = -1.02;
  static const double northBorder = 20.0;
  static const double southBorder = 4.0;
  static const double westBorder = -18.0;
  static const double eastBorder = 15.0;
}

// Location Coordinates Model
class LocationCoords {
  final double latitude;
  final double longitude;
  LocationCoords({required this.latitude, required this.longitude});
}

// Forecast Frame Model
class ForecastFrame {
  final String timeslot;
  final int offset;
  final String timeParam;

  ForecastFrame({
    required this.timeslot,
    required this.offset,
    required this.timeParam,
  });

  factory ForecastFrame.fromJson(Map<String, dynamic> json) {
    final timeslot = json['timeslot'] as String;
    final date = DateTime.parse(timeslot);
    final timeParam =
        "${date.year}/"
        "${date.month.toString().padLeft(2, '0')}/"
        "${date.day.toString().padLeft(2, '0')}/"
        "${date.hour.toString().padLeft(2, '0')}/"
        "${date.minute.toString().padLeft(2, '0')}";

    return ForecastFrame(
      timeslot: timeslot,
      offset: json['offset'] as int,
      timeParam: timeParam,
    );
  }
}

// Frame Cache Entry
class CachedFrame {
  final List<Polygon> crrPolygons;
  final List<Polygon> rdtPolygons;
  final List<Polyline> rdtPolylines;
  final DateTime timestamp;

  CachedFrame({
    required this.crrPolygons,
    required this.rdtPolygons,
    required this.rdtPolylines,
    required this.timestamp,
  });
}

// Weather Data Models
class CRRFeature {
  final String type;
  final Geometry geometry;
  final CRRProperties properties;

  CRRFeature({
    required this.type,
    required this.geometry,
    required this.properties,
  });

  factory CRRFeature.fromJson(Map<String, dynamic> json) {
    try {
      return CRRFeature(
        type: json['type'] ?? 'Feature',
        geometry: Geometry.fromJson(
          json['geometry'] as Map<String, dynamic>? ?? {},
        ),
        properties: CRRProperties.fromJson(
          json['properties'] as Map<String, dynamic>? ?? {},
        ),
      );
    } catch (e) {
      return CRRFeature(
        type: 'Feature',
        geometry: Geometry(type: 'Point', coordinates: []),
        properties: CRRProperties(objectType: '', rainRate: ''),
      );
    }
  }
}

class RDTFeature {
  final String type;
  final Geometry geometry;
  final RDTProperties properties;

  RDTFeature({
    required this.type,
    required this.geometry,
    required this.properties,
  });

  factory RDTFeature.fromJson(Map<String, dynamic> json) {
    try {
      return RDTFeature(
        type: json['type'] ?? 'Feature',
        geometry: Geometry.fromJson(
          json['geometry'] as Map<String, dynamic>? ?? {},
        ),
        properties: RDTProperties.fromJson(
          json['properties'] as Map<String, dynamic>? ?? {},
        ),
      );
    } catch (e) {
      return RDTFeature(
        type: 'Feature',
        geometry: Geometry(type: 'Point', coordinates: []),
        properties: RDTProperties(objectType: ''),
      );
    }
  }
}

class Geometry {
  final String type;
  final dynamic coordinates;

  Geometry({required this.type, required this.coordinates});

  factory Geometry.fromJson(Map<String, dynamic> json) {
    return Geometry(
      type: json['type'] ?? 'Point',
      coordinates: json['coordinates'],
    );
  }
}

class CRRProperties {
  final String objectType;
  final String? rainRate;
  final int? level;

  CRRProperties({required this.objectType, this.rainRate, this.level});

  factory CRRProperties.fromJson(Map<String, dynamic> json) {
    return CRRProperties(
      objectType: json['object_type'] ?? '',
      rainRate: json['rain_rate'] as String?,
      level: json['level'] as int?,
    );
  }
}

class RDTProperties {
  final String objectType;
  final int? phaseLife;
  final String? phaseLifeValue;
  final int? severityIntensity;
  final String? severityIntensityValue;
  final int? level;

  RDTProperties({
    required this.objectType,
    this.phaseLife,
    this.phaseLifeValue,
    this.severityIntensity,
    this.severityIntensityValue,
    this.level,
  });

  factory RDTProperties.fromJson(Map<String, dynamic> json) {
    return RDTProperties(
      objectType: json['object_type'] ?? '',
      phaseLife: json['phase_life'] as int?,
      phaseLifeValue: json['phase_life_value'] as String?,
      severityIntensity: json['severity_intensity'] as int?,
      severityIntensityValue: json['severity_intensity_value'] as String?,
      level: json['level'] as int?,
    );
  }
}

// City Weather Model
class CityWeatherData {
  final String name;
  final String region;
  final double lat;
  final double lon;
  final double temperature;
  final String condition;
  final String icon;
  final double windSpeed;
  final double humidity;
  final String description;

  CityWeatherData({
    required this.name,
    required this.region,
    required this.lat,
    required this.lon,
    required this.temperature,
    required this.condition,
    required this.icon,
    required this.windSpeed,
    required this.humidity,
    required this.description,
  });

  factory CityWeatherData.fromJson(
    Map<String, dynamic> json,
    String cityName,
    String region,
    double lat,
    double lon,
  ) {
    final timeseries = json['properties']['timeseries'] as List;
    if (timeseries.isEmpty) {
      throw Exception('No weather data available');
    }

    final currentData = timeseries[0]['data'];
    final instant = currentData['instant']['details'];
    final next1Hour = currentData['next_1_hours'];
    final symbolCode = next1Hour?['summary']['symbol_code'] ?? 'clearsky_day';

    return CityWeatherData(
      name: cityName,
      region: region,
      lat: lat,
      lon: lon,
      temperature: (instant['air_temperature'] ?? 0.0).toDouble(),
      condition: symbolCode.replaceAll('_', ' '),
      icon: symbolCode,
      windSpeed: instant['wind_speed']?.toDouble() ?? 0.0,
      humidity: instant['relative_humidity']?.toDouble() ?? 0.0,
      description: _getWeatherDescription(symbolCode),
    );
  }

  static String _getWeatherDescription(String symbolCode) {
    switch (symbolCode) {
      case 'clearsky_day':
      case 'clearsky_night':
        return 'Clear sky';
      case 'fair_day':
      case 'fair_night':
        return 'Fair weather';
      case 'partlycloudy_day':
      case 'partlycloudy_night':
        return 'Partly cloudy';
      case 'cloudy':
        return 'Cloudy';
      case 'lightrain':
        return 'Light rain';
      case 'heavyrain':
        return 'Heavy rain';
      case 'thunderstorm':
        return 'Thunderstorm';
      case 'fog':
        return 'Foggy';
      default:
        return symbolCode.replaceAll('_', ' ');
    }
  }
}

// Weather Service for Cities
class CityWeatherService {
  static const String _baseUrl =
      'https://api.met.no/weatherapi/locationforecast/2.0/compact';
  static const Duration _timeout = Duration(seconds: 15);
  static const Map<String, String> _headers = {
    'User-Agent': 'GhanaWeatherApp/1.0 (contact@example.com)',
    'Cache-Control': 'no-cache',
  };

  static Future<CityWeatherData?> fetchCityWeatherData(
    String name,
    String region,
    double lat,
    double lon,
  ) async {
    try {
      final url = '$_baseUrl?lat=$lat&lon=$lon';
      final response = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return CityWeatherData.fromJson(data, name, region, lat, lon);
      }
    } catch (e) {
      print('Error fetching weather data for $name: $e');
    }
    return null;
  }
}

// Weather Icon Utils
class WeatherIconUtils {
  static String getWeatherEmoji(String symbolCode, int? hour) {
    final currentHour = hour ?? DateTime.now().hour;
    final isNight = currentHour < 6 || currentHour >= 18;

    switch (symbolCode.toLowerCase()) {
      case 'clearsky_day':
      case 'clearsky':
        return isNight ? '🌙' : '☀️';
      case 'clearsky_night':
        return '🌙';
      case 'fair_day':
      case 'fair':
        return isNight ? '☁️' : '🌤️';
      case 'fair_night':
        return '☁️';
      case 'partlycloudy_day':
      case 'partlycloudy':
        return isNight ? '☁️' : '⛅';
      case 'partlycloudy_night':
        return '☁️';
      case 'cloudy':
      case 'overcast':
        return '☁️';
      case 'lightrain':
      case 'rain':
        return '🌧️';
      case 'heavyrain':
        return '🌧️';
      case 'rainshowers_day':
      case 'rainshowers':
        return '🌦️';
      case 'rainshowers_night':
        return '🌧️';
      case 'thunderstorm':
      case 'heavyrainandthunder':
        return '⛈️';
      case 'fog':
      case 'mist':
        return '🌫️';
      case 'snow':
        return '❄️';
      default:
        return isNight ? '🌙' : '☀️';
    }
  }
}

// Ghana Cities Data
class GhanaCities {
  static const List<Map<String, dynamic>> cities = [
    {"name": "Accra", "region": "Greater Accra", "lat": 5.6037, "lon": -0.187},
    {"name": "Kumasi", "region": "Ashanti", "lat": 6.6666, "lon": -1.6163},
    {"name": "Tamale", "region": "Northern", "lat": 9.4075, "lon": -0.853},
    {
      "name": "Sekondi-Takoradi",
      "region": "Western",
      "lat": 4.9349,
      "lon": -1.7542,
    },
    {"name": "Cape Coast", "region": "Central", "lat": 5.1054, "lon": -1.2466},
    {"name": "Ho", "region": "Volta", "lat": 6.6008, "lon": 0.4713},
    {"name": "Sunyani", "region": "Bono", "lat": 7.333, "lon": -2.333},
    {
      "name": "Bolgatanga",
      "region": "Upper East",
      "lat": 10.7856,
      "lon": -0.8514,
    },
    {"name": "Wa", "region": "Upper West", "lat": 10.06, "lon": -2.5},
    {"name": "Koforidua", "region": "Eastern", "lat": 6.0904, "lon": -0.2608},
    {"name": "Goaso", "region": "Ahafo", "lat": 7.1667, "lon": -2.5333},
    {"name": "Techiman", "region": "Bono East", "lat": 7.5833, "lon": -1.9333},
    {
      "name": "Nalerigu",
      "region": "North East",
      "lat": 10.5333,
      "lon": -0.3667,
    },
    {"name": "Damongo", "region": "Savannah", "lat": 9.0833, "lon": -1.8167},
    {"name": "Dambai", "region": "Oti", "lat": 8.15, "lon": 0.4667},
    {
      "name": "Sefwi Wiawso",
      "region": "Western North",
      "lat": 6.2167,
      "lon": -2.4833,
    },
  ];
}

// Main Weather Map Widget
class WeatherMapScreen extends StatefulWidget {
  const WeatherMapScreen({super.key});

  @override
  State<WeatherMapScreen> createState() => _WeatherMapScreenState();
}

class _WeatherMapScreenState extends State<WeatherMapScreen>
    with TickerProviderStateMixin {
  late MapController _mapController;
  LocationCoords? _userLocation;
  bool _isLoading = true;
  bool _isLoadingWeather = false;
  String _loadingMessage = 'Initializing...';
  bool _isDarkMode = false;

  // Animation controllers
  late AnimationController _fadeController;
  late AnimationController _pulseController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _pulseAnimation;

  // Weather data
  List<CRRFeature> _crrData = [];
  List<RDTFeature> _rdtData = [];
  List<Polygon> _crrPolygons = [];
  List<Polygon> _rdtPolygons = [];
  List<Polyline> _rdtPolylines = [];

  // UNIFIED TOGGLE: Rain & Storm combined
  bool _showRainStorm = false;
  bool _showWeatherIcons = false;
  String? _lastUpdateTime;

  // Forecast timeline
  List<ForecastFrame> _forecastFrames = [];
  int _currentFrameIndex = 0;
  bool _isForecastLoading = false;

  // Playback state
  bool _isPlaying = false;
  Timer? _playbackTimer;

  // Frame cache (in-memory LRU)
  Map<int, CachedFrame> _frameCache = {};
  static const int _maxCacheSize = 8;
  static const int _prefetchWindow = 2;

  // City weather data
  List<CityWeatherData> _cityWeatherData = [];
  bool _isLoadingCityWeather = false;

  // Gradual loading control
  int _loadedItemsCount = 0;
  int _totalCoveragePoints = 0;
  int _completedRequests = 0;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _mapController = MapController();
    _initializeApp();
  }

  void _initAnimations() {
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseController.repeat(reverse: true);
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _pulseController.dispose();
    _mapController.dispose();
    _playbackTimer?.cancel();
    super.dispose();
  }

  Future<void> _initializeApp() async {
    if (!mounted) return;
    setState(() {
      _loadingMessage = 'Getting location...';
    });
    try {
      await _getCurrentLocation();
      setState(() {
        _loadingMessage = 'Map ready!';
      });
      await Future.delayed(const Duration(milliseconds: 500));
      _fadeController.forward();
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      Location locationService = Location();
      bool serviceEnabled = await locationService.serviceEnabled();
      if (!serviceEnabled) {
        serviceEnabled = await locationService.requestService();
        if (!serviceEnabled) {
          _useDefaultLocation();
          return;
        }
      }
      PermissionStatus permissionGranted = await locationService
          .hasPermission();
      if (permissionGranted == PermissionStatus.denied) {
        permissionGranted = await locationService.requestPermission();
        if (permissionGranted != PermissionStatus.granted) {
          _useDefaultLocation();
          return;
        }
      }
      LocationData locationData = await locationService.getLocation().timeout(
        const Duration(seconds: 10),
      );
      if (locationData.latitude == null || locationData.longitude == null) {
        _useDefaultLocation();
        return;
      }
      final lat = locationData.latitude!;
      final lon = locationData.longitude!;
      if (lat >= WestAfricaConstants.southBorder &&
          lat <= WestAfricaConstants.northBorder &&
          lon >= WestAfricaConstants.westBorder &&
          lon <= WestAfricaConstants.eastBorder) {
        setState(() {
          _userLocation = LocationCoords(latitude: lat, longitude: lon);
        });
      } else {
        _useDefaultLocation();
      }
    } catch (e) {
      _useDefaultLocation();
    }
  }

  void _useDefaultLocation() {
    setState(() {
      _userLocation = LocationCoords(
        latitude: WestAfricaConstants.centerLat,
        longitude: WestAfricaConstants.centerLon,
      );
    });
  }

  // Fetch forecast timeline
  Future<void> _fetchForecastTimeline() async {
    if (_userLocation == null) return;

    setState(() {
      _isForecastLoading = true;
    });

    final point = "${_userLocation!.longitude},${_userLocation!.latitude}";
    final url =
        "${FastaConfig.baseUri}/api/v1/quicklook/?point=$point&token=${FastaConfig.token}";

    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final slots = data['slots'] as List? ?? [];
        final frames = slots
            .map((slot) => ForecastFrame.fromJson(slot))
            .toList();

        if (mounted) {
          setState(() {
            _forecastFrames = frames;
            final currentIndex = frames.indexWhere((f) => f.offset == 0);
            _currentFrameIndex = currentIndex >= 0 ? currentIndex : 0;
          });

          await _fetchWeatherDataForFrame(_currentFrameIndex);
        }
      }
    } catch (e) {
      print('Error fetching timeline: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isForecastLoading = false;
        });
      }
    }
  }

  // Fetch weather data for specific frame with caching
  Future<void> _fetchWeatherDataForFrame(int frameIndex) async {
    if (frameIndex < 0 || frameIndex >= _forecastFrames.length) return;

    if (_frameCache.containsKey(frameIndex)) {
      final cached = _frameCache[frameIndex]!;
      if (mounted) {
        setState(() {
          _crrPolygons = cached.crrPolygons;
          _rdtPolygons = cached.rdtPolygons;
          _rdtPolylines = cached.rdtPolylines;
        });
      }
      return;
    }

    final frame = _forecastFrames[frameIndex];
    await _fetchWeatherData(frame.timeParam);

    _cacheFrame(frameIndex);
    _prefetchNearbyFrames(frameIndex);
  }

  void _cacheFrame(int frameIndex) {
    _frameCache[frameIndex] = CachedFrame(
      crrPolygons: List.from(_crrPolygons),
      rdtPolygons: List.from(_rdtPolygons),
      rdtPolylines: List.from(_rdtPolylines),
      timestamp: DateTime.now(),
    );

    if (_frameCache.length > _maxCacheSize) {
      final oldestKey = _frameCache.keys.first;
      _frameCache.remove(oldestKey);
    }
  }

  Future<void> _prefetchNearbyFrames(int centerIndex) async {
    final indicesToPrefetch = <int>[];

    for (int i = 1; i <= _prefetchWindow; i++) {
      final nextIndex = centerIndex + i;
      if (nextIndex < _forecastFrames.length &&
          !_frameCache.containsKey(nextIndex)) {
        indicesToPrefetch.add(nextIndex);
      }

      final prevIndex = centerIndex - i;
      if (prevIndex >= 0 && !_frameCache.containsKey(prevIndex)) {
        indicesToPrefetch.add(prevIndex);
      }
    }

    for (final index in indicesToPrefetch) {
      if (!mounted) break;
      final frame = _forecastFrames[index];

      try {
        await _fetchWeatherDataSilently(frame.timeParam, index);
      } catch (e) {
        print('Prefetch error for frame $index: $e');
      }
    }
  }

  Future<void> _fetchWeatherDataSilently(
    String timeslot,
    int frameIndex,
  ) async {
    final tempCrrData = <CRRFeature>[];
    final tempRdtData = <RDTFeature>[];

    final coveragePoints = [
      {"point": "-1.0,5.6", "radius": 1000},
      {"point": "-1.6,6.7", "radius": 1000},
      {"point": "-2.5,8.1", "radius": 1000},
      {"point": "-0.2,7.9", "radius": 1000},
    ];

    final futures = <Future>[];
    for (final coverage in coveragePoints) {
      final crrUrl =
          "${FastaConfig.baseUri}/api/v1/crr/$timeslot/?token=${FastaConfig.token}&point=${coverage['point']}&radius=${coverage['radius']}&tolerance=0.003";
      futures.add(_fetchCRRDataSilently(crrUrl, tempCrrData));

      final rdtUrl =
          "${FastaConfig.baseUri}/api/v1/rdt/$timeslot/?token=${FastaConfig.token}&point=${coverage['point']}&radius=${coverage['radius']}&forecast=15,30,45,60&level=1";
      futures.add(_fetchRDTDataSilently(rdtUrl, tempRdtData));
    }

    await Future.wait(futures).timeout(const Duration(seconds: 30));

    final crrPolygons = <Polygon>[];
    final rdtPolygons = <Polygon>[];
    final rdtPolylines = <Polyline>[];

    for (final feature in tempCrrData) {
      final polygon = _createPolygonFromCRRFeature(feature);
      if (polygon != null) crrPolygons.add(polygon);
    }

    for (final feature in tempRdtData) {
      if (feature.geometry.type == 'Polygon') {
        final polygon = _createPolygonFromRDTFeature(feature);
        if (polygon != null) rdtPolygons.add(polygon);
      } else if (feature.geometry.type == 'LineString') {
        final polyline = _createPolylineFromRDTFeature(feature);
        if (polyline != null) rdtPolylines.add(polyline);
      }
    }

    _frameCache[frameIndex] = CachedFrame(
      crrPolygons: crrPolygons,
      rdtPolygons: rdtPolygons,
      rdtPolylines: rdtPolylines,
      timestamp: DateTime.now(),
    );
  }

  Future<void> _fetchCRRDataSilently(
    String url,
    List<CRRFeature> dataList,
  ) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data != null && data is Map<String, dynamic>) {
          final featuresData = data['features'];
          if (featuresData != null && featuresData is List) {
            final features = featuresData
                .map((f) => CRRFeature.fromJson(f as Map<String, dynamic>))
                .where(
                  (f) =>
                      f.properties.rainRate != null &&
                      f.properties.rainRate!.isNotEmpty,
                )
                .toList();
            dataList.addAll(features);
          }
        }
      }
    } catch (e) {
      // Silent failure
    }
  }

  Future<void> _fetchRDTDataSilently(
    String url,
    List<RDTFeature> dataList,
  ) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data != null && data is Map<String, dynamic>) {
          final featuresData = data['features'];
          if (featuresData != null && featuresData is List) {
            final features = featuresData
                .map((f) => RDTFeature.fromJson(f as Map<String, dynamic>))
                .where((f) => f.properties.objectType.isNotEmpty)
                .toList();
            dataList.addAll(features);
          }
        }
      }
    } catch (e) {
      // Silent failure
    }
  }

  // Playback controls
  void _startPlayback() {
    if (_isPlaying) return;

    setState(() {
      _isPlaying = true;
    });

    _playbackTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted || !_isPlaying) {
        timer.cancel();
        return;
      }

      if (_currentFrameIndex < _forecastFrames.length - 1) {
        final nextIndex = _currentFrameIndex + 1;

        setState(() {
          _currentFrameIndex = nextIndex;
        });

        await _fetchWeatherDataForFrame(nextIndex);
      } else {
        _stopPlayback();
      }
    });
  }

  void _stopPlayback() {
    _playbackTimer?.cancel();
    _playbackTimer = null;

    if (mounted) {
      setState(() {
        _isPlaying = false;
      });
    }
  }

  void _resetPlayback() {
    _stopPlayback();

    if (mounted) {
      setState(() {
        _currentFrameIndex = 0;
      });
      _fetchWeatherDataForFrame(0);
    }
  }

  // Fetch city weather data
  Future<void> _fetchCityWeatherData() async {
    if (!_showWeatherIcons) return;

    setState(() {
      _isLoadingCityWeather = true;
    });

    try {
      final List<Future<CityWeatherData?>> weatherFutures = GhanaCities.cities
          .map(
            (city) => CityWeatherService.fetchCityWeatherData(
              city['name'] as String,
              city['region'] as String,
              city['lat'] as double,
              city['lon'] as double,
            ),
          )
          .toList();

      final results = await Future.wait(weatherFutures);
      final validResults = results
          .where((data) => data != null)
          .cast<CityWeatherData>()
          .toList();

      if (mounted) {
        setState(() {
          _cityWeatherData = validResults;
          _lastUpdateTime = DateTime.now().toLocal().toString().substring(
            11,
            19,
          );
        });
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackbar(
          'Failed to fetch city weather data: ${e.toString()}',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingCityWeather = false;
        });
      }
    }
  }

  Future<void> _fetchWeatherData([String? timeslot]) async {
    if (!_showRainStorm) return;

    setState(() {
      _isLoadingWeather = true;
      _loadedItemsCount = 0;
      _completedRequests = 0;
    });

    try {
      final timeParam = timeslot ?? "now";
      final coveragePoints = [
        {"point": "-1.0,5.6", "radius": 1000},
        {"point": "-1.6,6.7", "radius": 1000},
        {"point": "-2.5,8.1", "radius": 1000},
        {"point": "-0.2,7.9", "radius": 1000},
        {"point": "-1.7,5.2", "radius": 1000},
        {"point": "3.4,6.5", "radius": 1000},
        {"point": "7.5,9.1", "radius": 1000},
        {"point": "4.0,7.5", "radius": 1000},
        {"point": "7.4,11.8", "radius": 1000},
        {"point": "-4.0,5.3", "radius": 1000},
        {"point": "-5.3,7.7", "radius": 1000},
        {"point": "-17.4,14.7", "radius": 300},
        {"point": "-15.3,13.5", "radius": 250},
        {"point": "-16.6,13.4", "radius": 200},
        {"point": "-1.5,12.4", "radius": 1000},
        {"point": "-4.3,11.2", "radius": 1000},
        {"point": "1.2,6.2", "radius": 1000},
        {"point": "2.4,6.5", "radius": 1000},
        {"point": "2.3,9.3", "radius": 1000},
        {"point": "-13.2,8.5", "radius": 1000},
        {"point": "-10.8,6.3", "radius": 1000},
        {"point": "-8.0,12.6", "radius": 1000},
        {"point": "2.1,13.5", "radius": 1000},
        {"point": "12.1,9.7", "radius": 1000},
        {"point": "9.7,4.0", "radius": 1000},
        {"point": "11.5,9.3", "radius": 1000},
        {"point": "-3.0,10.0", "radius": 1000},
        {"point": "4.0,10.0", "radius": 1000},
        {"point": "-10.0,12.0", "radius": 1000},
        {"point": "10.0,12.0", "radius": 1000},
        {"point": "-5.0,7.0", "radius": 1000},
      ];

      setState(() {
        _totalCoveragePoints = coveragePoints.length;
      });

      final futures = <Future>[];
      for (int i = 0; i < coveragePoints.length; i++) {
        final coverage = coveragePoints[i];

        final crrUrl =
            "${FastaConfig.baseUri}/api/v1/crr/$timeParam/?token=${FastaConfig.token}&point=${coverage['point']}&radius=${coverage['radius']}&tolerance=0.003";
        futures.add(_fetchCRRDataWithProgress(crrUrl, i));

        final rdtUrl =
            "${FastaConfig.baseUri}/api/v1/rdt/$timeParam/?token=${FastaConfig.token}&point=${coverage['point']}&radius=${coverage['radius']}&forecast=15,30,45,60&level=1";
        futures.add(_fetchRDTDataWithProgress(rdtUrl, i));
      }

      if (futures.isNotEmpty) {
        await Future.wait(futures).timeout(const Duration(seconds: 60));
        _lastUpdateTime = DateTime.now().toLocal().toString().substring(11, 19);
      }

      if (mounted) {
        await _createPolygonsFromData();
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackbar('Failed to fetch weather data: ${e.toString()}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingWeather = false;
        });
      }
    }
  }

  Future<void> _fetchCRRDataWithProgress(String url, int requestIndex) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data != null && data is Map<String, dynamic>) {
          final featuresData = data['features'];
          if (featuresData != null && featuresData is List) {
            final newFeatures = featuresData
                .map((f) => CRRFeature.fromJson(f as Map<String, dynamic>))
                .where(
                  (feature) =>
                      feature.properties.rainRate != null &&
                      feature.properties.rainRate!.isNotEmpty,
                )
                .toList();

            if (mounted && newFeatures.isNotEmpty) {
              setState(() {
                final existingCoords = _crrData
                    .map((f) => f.geometry.coordinates.toString())
                    .toSet();
                final uniqueNewFeatures = newFeatures
                    .where(
                      (feature) => !existingCoords.contains(
                        feature.geometry.coordinates.toString(),
                      ),
                    )
                    .toList();
                _crrData.addAll(uniqueNewFeatures);
                _loadedItemsCount += uniqueNewFeatures.length;
              });
            }
          }
        }
      }
    } catch (e) {
      print('CRR fetch error for request $requestIndex: $e');
    } finally {
      if (mounted) {
        setState(() {
          _completedRequests++;
        });
      }
    }
  }

  Future<void> _fetchRDTDataWithProgress(String url, int requestIndex) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data != null && data is Map<String, dynamic>) {
          final featuresData = data['features'];
          if (featuresData != null && featuresData is List) {
            final newFeatures = featuresData
                .map((f) => RDTFeature.fromJson(f as Map<String, dynamic>))
                .where((feature) => feature.properties.objectType.isNotEmpty)
                .toList();

            if (mounted && newFeatures.isNotEmpty) {
              setState(() {
                final existingCoords = _rdtData
                    .map((f) => f.geometry.coordinates.toString())
                    .toSet();
                final uniqueNewFeatures = newFeatures
                    .where(
                      (feature) => !existingCoords.contains(
                        feature.geometry.coordinates.toString(),
                      ),
                    )
                    .toList();
                _rdtData.addAll(uniqueNewFeatures);
                _loadedItemsCount += uniqueNewFeatures.length;
              });
            }
          }
        }
      }
    } catch (e) {
      print('RDT fetch error for request $requestIndex: $e');
    } finally {
      if (mounted) {
        setState(() {
          _completedRequests++;
        });
      }
    }
  }

  Future<void> _createPolygonsFromData() async {
    List<Polygon> crrPolygons = [];
    List<Polygon> rdtPolygons = [];
    List<Polyline> rdtPolylines = [];

    if (_showRainStorm && _crrData.isNotEmpty) {
      for (int i = 0; i < _crrData.length && i < 500; i++) {
        final feature = _crrData[i];
        final polygon = _createPolygonFromCRRFeature(feature);
        if (polygon != null) {
          crrPolygons.add(polygon);
        }
      }
    }

    if (_showRainStorm && _rdtData.isNotEmpty) {
      for (int i = 0; i < _rdtData.length && i < 500; i++) {
        final feature = _rdtData[i];
        if (feature.geometry.type == 'Polygon') {
          final polygon = _createPolygonFromRDTFeature(feature);
          if (polygon != null) {
            rdtPolygons.add(polygon);
          }
        } else if (feature.geometry.type == 'LineString') {
          final polyline = _createPolylineFromRDTFeature(feature);
          if (polyline != null) {
            rdtPolylines.add(polyline);
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _crrPolygons = crrPolygons;
        _rdtPolygons = rdtPolygons;
        _rdtPolylines = rdtPolylines;
      });
    }
  }

  Polygon? _createPolygonFromCRRFeature(CRRFeature feature) {
    if (feature.geometry.type == 'Polygon' &&
        feature.geometry.coordinates != null) {
      try {
        final coordinates = feature.geometry.coordinates as List;
        if (coordinates.isNotEmpty) {
          final ring = coordinates[0] as List;
          if (ring.length >= 3) {
            final points = _parseCoordinates(ring);
            if (points.isNotEmpty && points.length >= 3) {
              final color = _getCRRColor(feature.properties.rainRate ?? '');
              final opacity = _getCRROpacity(feature.properties.rainRate ?? '');
              return Polygon(
                points: points,
                color: color.withOpacity(opacity),
                borderColor: color.withOpacity(min(opacity + 0.3, 1.0)),
                borderStrokeWidth: 1.0,
              );
            }
          }
        }
      } catch (e) {
        print('Error creating CRR polygon: $e');
      }
    }
    return null;
  }

  Polygon? _createPolygonFromRDTFeature(RDTFeature feature) {
    if (feature.geometry.type == 'Polygon' &&
        feature.geometry.coordinates != null) {
      try {
        final coordinates = feature.geometry.coordinates as List;
        if (coordinates.isNotEmpty) {
          final ring = coordinates[0] as List;
          if (ring.length >= 3) {
            final points = _parseCoordinates(ring);
            if (points.isNotEmpty && points.length >= 3) {
              final color = _getRDTColor(feature.properties.phaseLife);
              return Polygon(
                points: points,
                color: color.withOpacity(0.6),
                borderColor: color.withOpacity(0.8),
                borderStrokeWidth: 2.0,
              );
            }
          }
        }
      } catch (e) {
        print('Error creating RDT polygon: $e');
      }
    }
    return null;
  }

  Polyline? _createPolylineFromRDTFeature(RDTFeature feature) {
    if (feature.geometry.type == 'LineString' &&
        feature.geometry.coordinates != null) {
      try {
        final coordinates = feature.geometry.coordinates as List;
        final points = _parseCoordinates(coordinates);
        if (points.length >= 2) {
          return Polyline(
            points: points,
            color: Colors.red.withOpacity(0.8),
            strokeWidth: 3.0,
          );
        }
      } catch (e) {
        print('Error creating RDT polyline: $e');
      }
    }
    return null;
  }

  List<LatLng> _parseCoordinates(List coordinates) {
    final points = <LatLng>[];
    for (final coord in coordinates) {
      if (coord is List && coord.length >= 2) {
        try {
          final lon = (coord[0] as num).toDouble();
          final lat = (coord[1] as num).toDouble();
          if (lat.abs() <= 90 && lon.abs() <= 180) {
            points.add(LatLng(lat, lon));
          }
        } catch (e) {
          continue;
        }
      }
    }
    return points;
  }

  Color _getCRRColor(String rate) {
    final colorMap = {
      'CRR_02_1': const Color(0xFF87CEEB),
      'CRR_1_2': const Color(0xFF4169E1),
      'CRR_2_3': const Color(0xFF00CED1),
      'CRR_3_5': const Color(0xFF32CD32),
      'CRR_5_7': const Color(0xFF228B22),
      'CRR_7_10': const Color(0xFF9ACD32),
      'CRR_10_15': const Color(0xFFFFD700),
      'CRR_15_20': const Color(0xFFFFA500),
      'CRR_20_30': const Color(0xFFFF6347),
      'CRR_30_50': const Color(0xFFFF0000),
      'CRR_50_plus': const Color(0xFF8B0000),
    };
    return colorMap[rate] ?? Colors.grey.withOpacity(0.5);
  }

  double _getCRROpacity(String rate) {
    final opacityMap = {
      'CRR_02_1': 0.4,
      'CRR_1_2': 0.5,
      'CRR_2_3': 0.6,
      'CRR_3_5': 0.7,
      'CRR_5_7': 0.75,
      'CRR_7_10': 0.8,
      'CRR_10_15': 0.85,
      'CRR_15_20': 0.9,
      'CRR_20_30': 0.95,
      'CRR_30_50': 1.0,
      'CRR_50_plus': 1.0,
    };
    return opacityMap[rate] ?? 0.4;
  }

  Color _getRDTColor(int? phaseLife) {
    if (phaseLife == null) return Colors.grey.withOpacity(0.5);
    if (phaseLife >= 0 && phaseLife <= 1) return const Color(0xFF808080);
    if (phaseLife == 2) return const Color(0xFF32CD32);
    if (phaseLife == 3) return const Color(0xFFFFFF00);
    if (phaseLife >= 4) return const Color(0xFFFF4500);
    return Colors.purple.withOpacity(0.6);
  }

  void _refreshAllData() async {
    if (!mounted || _isLoadingWeather) return;
    setState(() {
      _crrData = [];
      _rdtData = [];
      _crrPolygons = [];
      _rdtPolygons = [];
      _rdtPolylines = [];
      _cityWeatherData = [];
      _lastUpdateTime = null;
    });

    final futures = <Future>[];
    if (_showRainStorm) {
      if (_forecastFrames.isNotEmpty) {
        futures.add(_fetchWeatherDataForFrame(_currentFrameIndex));
      } else {
        futures.add(_fetchWeatherData());
      }
    }
    if (_showWeatherIcons) {
      futures.add(_fetchCityWeatherData());
    }

    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }

    if (mounted) {
      _showSuccessSnackbar('Weather data refreshed!');
    }
  }

  void _toggleRainStorm() async {
    final newShowRainStorm = !_showRainStorm;
    setState(() {
      _showRainStorm = newShowRainStorm;
      _showWeatherIcons = false;
      _crrPolygons = [];
      _rdtPolygons = [];
      _rdtPolylines = [];
      _crrData = [];
      _rdtData = [];
      _cityWeatherData = [];
      _frameCache.clear();
    });

    if (newShowRainStorm) {
      await _fetchForecastTimeline();
    } else {
      setState(() {
        _forecastFrames = [];
        _currentFrameIndex = 0;
      });
      _stopPlayback();
    }
  }

  void _toggleWeatherIcons() async {
    final newShowWeatherIcons = !_showWeatherIcons;
    setState(() {
      _showWeatherIcons = newShowWeatherIcons;
      _showRainStorm = false;
      _crrPolygons = [];
      _rdtPolygons = [];
      _rdtPolylines = [];
      _crrData = [];
      _rdtData = [];
      _forecastFrames = [];
      _currentFrameIndex = 0;
      _frameCache.clear();
      if (!newShowWeatherIcons) {
        _cityWeatherData = [];
      }
    });
    _stopPlayback();
    if (newShowWeatherIcons) {
      await _fetchCityWeatherData();
    }
  }

  void _toggleTheme() {
    setState(() {
      _isDarkMode = !_isDarkMode;
    });
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showSuccessSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatTime(String timeslot) {
    final dt = DateTime.parse(timeslot);
    return "${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
  }

  String _getOffsetLabel(int offset) {
    if (offset < 0) return "${offset ~/ 60}h ago";
    if (offset == 0) return "Now";
    return "+${offset ~/ 60}h";
  }

  Widget _buildWeatherMarker(CityWeatherData cityData) {
    return GestureDetector(
      onTap: () => _showWeatherDetailPopup(cityData),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: _isDarkMode
                  ? Colors.grey[850]!.withOpacity(0.9)
                  : Colors.white.withOpacity(0.9),
              shape: BoxShape.circle,
              border: Border.all(
                color: _isDarkMode
                    ? Colors.white.withOpacity(0.2)
                    : Colors.blue.withOpacity(0.4),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.15),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Text(
              WeatherIconUtils.getWeatherEmoji(
                cityData.icon,
                DateTime.now().hour,
              ),
              style: const TextStyle(fontSize: 16),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: _isDarkMode
                  ? Colors.black.withOpacity(0.5)
                  : Colors.white.withOpacity(0.7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${cityData.temperature.round()}°',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: _isDarkMode ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showWeatherDetailPopup(CityWeatherData cityData) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            width: 200,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _isDarkMode
                    ? [Colors.grey[800]!, Colors.grey[850]!]
                    : [Colors.blue[100]!, Colors.blue[50]!],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: _isDarkMode
                            ? Colors.grey[700]
                            : Colors.white.withOpacity(0.4),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close,
                        size: 14,
                        color: _isDarkMode ? Colors.white : Colors.black54,
                      ),
                    ),
                  ),
                ),
                Text(
                  WeatherIconUtils.getWeatherEmoji(
                    cityData.icon,
                    DateTime.now().hour,
                  ),
                  style: const TextStyle(fontSize: 30),
                ),
                const SizedBox(height: 6),
                Text(
                  cityData.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _isDarkMode ? Colors.white : Colors.black87,
                  ),
                  textAlign: TextAlign.center,
                ),
                Text(
                  cityData.region,
                  style: TextStyle(
                    fontSize: 10,
                    color: _isDarkMode ? Colors.grey[400] : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${cityData.temperature.round()}°C',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: _isDarkMode ? Colors.white : Colors.blue[900],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  cityData.description,
                  style: TextStyle(
                    fontSize: 12,
                    color: _isDarkMode ? Colors.grey[300] : Colors.black87,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _isDarkMode
                        ? Colors.grey[700]!.withOpacity(0.4)
                        : Colors.white.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildDetailItem(
                        Icons.air,
                        'Wind',
                        '${cityData.windSpeed.toStringAsFixed(1)} m/s',
                      ),
                      _buildDetailItem(
                        Icons.water_drop,
                        'Humidity',
                        '${cityData.humidity.round()}%',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailItem(IconData icon, String label, String value) {
    return Column(
      children: [
        Icon(
          icon,
          color: _isDarkMode ? Colors.blue[300] : Colors.blue[700],
          size: 20,
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            color: _isDarkMode ? Colors.grey[400] : Colors.black54,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: _isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _isDarkMode ? ThemeData.dark() : ThemeData.light(),
      child: Scaffold(
        backgroundColor: _isDarkMode ? Colors.grey[900] : Colors.grey[100],
        body: Stack(
          children: [
            FadeTransition(
              opacity: _fadeAnimation,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: LatLng(
                    WestAfricaConstants.centerLat,
                    WestAfricaConstants.centerLon,
                  ),
                  initialZoom: 6.5,
                  minZoom: 4.0,
                  maxZoom: 18.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate: _isDarkMode
                        ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
                        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    subdomains: _isDarkMode
                        ? const ['a', 'b', 'c', 'd']
                        : const [],
                    userAgentPackageName: 'com.example.weather_app',
                    maxZoom: 19,
                  ),
                  if (_showRainStorm && _crrPolygons.isNotEmpty)
                    PolygonLayer(polygons: _crrPolygons),
                  if (_showRainStorm && _rdtPolygons.isNotEmpty)
                    PolygonLayer(polygons: _rdtPolygons),
                  if (_showRainStorm && _rdtPolylines.isNotEmpty)
                    PolylineLayer(polylines: _rdtPolylines),
                  if (_userLocation != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(
                            _userLocation!.latitude,
                            _userLocation!.longitude,
                          ),
                          width: 30,
                          height: 30,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _isDarkMode
                                    ? Colors.black
                                    : Colors.white,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.my_location,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (_showWeatherIcons && _cityWeatherData.isNotEmpty)
                    MarkerLayer(
                      markers: _cityWeatherData
                          .map(
                            (cityData) => Marker(
                              point: LatLng(cityData.lat, cityData.lon),
                              width: 80,
                              height: 60,
                              child: _buildWeatherMarker(cityData),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            ),
            if (_isLoading)
              Container(
                color: _isDarkMode
                    ? Colors.black.withOpacity(0.8)
                    : Colors.black.withOpacity(0.5),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: _isDarkMode ? Colors.grey[800] : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          strokeWidth: 3,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _isDarkMode ? Colors.white : Colors.blue,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _loadingMessage,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: _isDarkMode ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 50,
              left: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _isDarkMode
                        ? [Colors.blueGrey[700]!, Colors.blueGrey[900]!]
                        : [
                            Colors.blue.withOpacity(0.9),
                            Colors.green.withOpacity(0.9),
                          ],
                  ),
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '🌍 West Africa Weather',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _showRainStorm
                          ? 'Rain & Storm Data'
                          : _showWeatherIcons
                          ? 'City Weather Icons'
                          : 'Ready to Load',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                    if (_lastUpdateTime != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Updated: $_lastUpdateTime',
                        style: TextStyle(fontSize: 10, color: Colors.white60),
                      ),
                    ],
                    if (_isLoadingWeather && !_isForecastLoading) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Loading: $_completedRequests/$_totalCoveragePoints regions',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.yellow[100],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned(
              top: 50,
              right: 16,
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: _isDarkMode
                          ? Colors.grey[800]!.withOpacity(0.95)
                          : Colors.white.withOpacity(0.95),
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        // UNIFIED RAIN & STORM TOGGLE
                        AnimatedBuilder(
                          animation: _pulseAnimation,
                          builder: (context, child) {
                            return Transform.scale(
                              scale:
                                  _showRainStorm &&
                                      (_isLoadingWeather || _isForecastLoading)
                                  ? _pulseAnimation.value
                                  : 1.0,
                              child: GestureDetector(
                                onTap: (_isLoadingWeather || _isForecastLoading)
                                    ? null
                                    : _toggleRainStorm,
                                child: Container(
                                  width: 70,
                                  height: 70,
                                  decoration: BoxDecoration(
                                    gradient: _showRainStorm
                                        ? LinearGradient(
                                            colors: [
                                              Colors.purple[400]!,
                                              Colors.purple[600]!,
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          )
                                        : LinearGradient(
                                            colors: _isDarkMode
                                                ? [
                                                    Colors.grey[700]!,
                                                    Colors.grey[900]!,
                                                  ]
                                                : [
                                                    Colors.grey[100]!,
                                                    Colors.grey[200]!,
                                                  ],
                                          ),
                                    borderRadius: BorderRadius.circular(35),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _showRainStorm
                                            ? Colors.purple.withOpacity(0.3)
                                            : Colors.grey.withOpacity(0.2),
                                        blurRadius: 8,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.thunderstorm,
                                        color: _showRainStorm
                                            ? Colors.white
                                            : (_isDarkMode
                                                  ? Colors.purple[200]
                                                  : Colors.purple),
                                        size: 24,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Rain &\nStorm',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: _showRainStorm
                                              ? Colors.white
                                              : (_isDarkMode
                                                    ? Colors.purple[200]
                                                    : Colors.purple),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 9,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        // Weather Icons Toggle
                        AnimatedBuilder(
                          animation: _pulseAnimation,
                          builder: (context, child) {
                            return Transform.scale(
                              scale: _showWeatherIcons && _isLoadingCityWeather
                                  ? _pulseAnimation.value
                                  : 1.0,
                              child: GestureDetector(
                                onTap: _isLoadingCityWeather
                                    ? null
                                    : _toggleWeatherIcons,
                                child: Container(
                                  width: 70,
                                  height: 70,
                                  decoration: BoxDecoration(
                                    gradient: _showWeatherIcons
                                        ? LinearGradient(
                                            colors: [
                                              Colors.orange[400]!,
                                              Colors.orange[600]!,
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          )
                                        : LinearGradient(
                                            colors: _isDarkMode
                                                ? [
                                                    Colors.grey[700]!,
                                                    Colors.grey[900]!,
                                                  ]
                                                : [
                                                    Colors.grey[100]!,
                                                    Colors.grey[200]!,
                                                  ],
                                          ),
                                    borderRadius: BorderRadius.circular(35),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _showWeatherIcons
                                            ? Colors.orange.withOpacity(0.3)
                                            : Colors.grey.withOpacity(0.2),
                                        blurRadius: 8,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.wb_sunny,
                                        color: _showWeatherIcons
                                            ? Colors.white
                                            : (_isDarkMode
                                                  ? Colors.orange[200]
                                                  : Colors.orange),
                                        size: 24,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Weather',
                                        style: TextStyle(
                                          color: _showWeatherIcons
                                              ? Colors.white
                                              : (_isDarkMode
                                                    ? Colors.orange[200]
                                                    : Colors.orange),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        // Theme Toggle
                        GestureDetector(
                          onTap: _toggleTheme,
                          child: Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: _isDarkMode
                                    ? [Colors.grey[600]!, Colors.grey[800]!]
                                    : [Colors.amber[400]!, Colors.amber[600]!],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(35),
                              boxShadow: [
                                BoxShadow(
                                  color: _isDarkMode
                                      ? Colors.grey.withOpacity(0.3)
                                      : Colors.amber.withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _isDarkMode
                                      ? Icons.wb_sunny
                                      : Icons.nightlight_round,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _isDarkMode ? 'Light' : 'Dark',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: (_isLoadingWeather || _isLoadingCityWeather)
                        ? null
                        : _refreshAllData,
                    child: Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        gradient: (_isLoadingWeather || _isLoadingCityWeather)
                            ? LinearGradient(
                                colors: [Colors.grey[300]!, Colors.grey[400]!],
                              )
                            : LinearGradient(
                                colors: [
                                  Colors.green[400]!,
                                  Colors.green[600]!,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                        borderRadius: BorderRadius.circular(35),
                        boxShadow: [
                          BoxShadow(
                            color: (_isLoadingWeather || _isLoadingCityWeather)
                                ? Colors.grey.withOpacity(0.2)
                                : Colors.green.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: (_isLoadingWeather || _isLoadingCityWeather)
                            ? SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Icon(
                                Icons.refresh,
                                color: Colors.white,
                                size: 28,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Forecast timeline bar
            if (_forecastFrames.isNotEmpty && _showRainStorm)
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: _isDarkMode
                        ? Colors.grey[850]!.withOpacity(0.95)
                        : Colors.white.withOpacity(0.95),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                icon: Icon(
                                  _isPlaying ? Icons.pause : Icons.play_arrow,
                                  color: _isDarkMode
                                      ? Colors.white
                                      : Colors.blue,
                                  size: 24,
                                ),
                                onPressed: _isForecastLoading
                                    ? null
                                    : () {
                                        if (_isPlaying) {
                                          _stopPlayback();
                                        } else {
                                          _startPlayback();
                                        }
                                      },
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.replay,
                                  color: _isDarkMode
                                      ? Colors.white
                                      : Colors.blue,
                                  size: 24,
                                ),
                                onPressed: _isForecastLoading
                                    ? null
                                    : _resetPlayback,
                              ),
                            ],
                          ),
                          Text(
                            _formatTime(
                              _forecastFrames[_currentFrameIndex].timeslot,
                            ),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _isDarkMode
                                  ? Colors.white
                                  : Colors.black87,
                            ),
                          ),
                          Text(
                            _getOffsetLabel(
                              _forecastFrames[_currentFrameIndex].offset,
                            ),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _isDarkMode
                                  ? Colors.white
                                  : Colors.black87,
                            ),
                          ),
                          if (_isForecastLoading)
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  _isDarkMode ? Colors.white : Colors.blue,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SliderTheme(
                        data: SliderThemeData(
                          activeTrackColor: Colors.blue,
                          inactiveTrackColor: Colors.grey.withOpacity(0.3),
                          thumbColor: Colors.blue,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 16,
                          ),
                        ),
                        child: Slider(
                          value: _currentFrameIndex.toDouble(),
                          min: 0,
                          max: (_forecastFrames.length - 1).toDouble(),
                          divisions: _forecastFrames.length - 1,
                          onChanged: (value) async {
                            final newIndex = value.round();
                            if (newIndex != _currentFrameIndex) {
                              setState(() {
                                _currentFrameIndex = newIndex;
                              });
                              await _fetchWeatherDataForFrame(
                                _currentFrameIndex,
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // Status indicator
            Positioned(
              bottom: 120,
              left: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _isDarkMode
                      ? Colors.grey[800]!.withOpacity(0.9)
                      : Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _showRainStorm
                            ? Colors.purple
                            : _showWeatherIcons
                            ? Colors.orange
                            : Colors.grey,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _showRainStorm
                              ? 'Rain & Storm Active'
                              : _showWeatherIcons
                              ? 'Weather Icons Active'
                              : 'No Layer Active',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _isDarkMode ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (_showRainStorm)
                          Text(
                            '${_crrPolygons.length + _rdtPolygons.length} areas',
                            style: TextStyle(
                              fontSize: 10,
                              color: _isDarkMode
                                  ? Colors.grey[300]
                                  : Colors.black54,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Legend
            if (_showRainStorm &&
                (_crrPolygons.isNotEmpty || _rdtPolygons.isNotEmpty))
              Positioned(
                bottom: 120,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isDarkMode
                        ? Colors.grey[800]!.withOpacity(0.9)
                        : Colors.white.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rain & Storm',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _isDarkMode ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_crrPolygons.isNotEmpty) ...[
                        _buildLegendItem('Light', _getCRRColor('CRR_02_1')),
                        _buildLegendItem('Moderate', _getCRRColor('CRR_5_7')),
                        _buildLegendItem('Heavy', _getCRRColor('CRR_20_30')),
                        _buildLegendItem(
                          'Extreme',
                          _getCRRColor('CRR_50_plus'),
                        ),
                      ],
                      if (_rdtPolygons.isNotEmpty ||
                          _rdtPolylines.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Storm Phases',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: _isDarkMode ? Colors.white : Colors.black87,
                          ),
                        ),
                        _buildLegendItem('Initiating', _getRDTColor(1)),
                        _buildLegendItem('Growing', _getRDTColor(2)),
                        _buildLegendItem('Mature', _getRDTColor(3)),
                        _buildLegendItem('Decaying', _getRDTColor(4)),
                        if (_rdtPolylines.isNotEmpty)
                          _buildLegendItem(
                            'Storm Track',
                            Colors.red.withOpacity(0.8),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: _isDarkMode ? Colors.grey[300] : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
