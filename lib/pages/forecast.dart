import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ForecastScreen extends StatefulWidget {
  const ForecastScreen({super.key});

  @override
  State<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends State<ForecastScreen> {
  Map<String, dynamic> forecast = {};
  Timer? _refreshTimer;
  bool _isAutoRefreshEnabled = true;
  DateTime? _lastUpdated;
  bool _isLoading = false;
  int _refreshInterval = 30; // seconds

  Future<void> loadData() async {
    if (_isLoading) return;

    if (!mounted) return; // safety check
    setState(() {
      _isLoading = true;
    });

    try {
      final response = await http.get(
        Uri.parse("http://10.255.0.102:8080/forecast"),
      );

      if (response.statusCode == 200) {
        if (!mounted) return;
        setState(() {
          forecast = jsonDecode(response.body);
          _lastUpdated = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load forecast: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _startAutoRefresh() {
    _refreshTimer?.cancel();
    if (_isAutoRefreshEnabled) {
      _refreshTimer = Timer.periodic(
        Duration(seconds: _refreshInterval),
        (timer) => loadData(),
      );
    }
  }

  void _toggleAutoRefresh() {
    setState(() {
      _isAutoRefreshEnabled = !_isAutoRefreshEnabled;
    });
    if (_isAutoRefreshEnabled) {
      _startAutoRefresh();
    } else {
      _refreshTimer?.cancel();
    }
  }

  void _showRefreshSettings() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Auto-Refresh Settings'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Refresh interval:'),
            const SizedBox(height: 16),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 15, label: Text('15s')),
                ButtonSegment(value: 30, label: Text('30s')),
                ButtonSegment(value: 60, label: Text('1min')),
                ButtonSegment(value: 120, label: Text('2min')),
              ],
              selected: {_refreshInterval},
              onSelectionChanged: (Set<int> newSelection) {
                setState(() {
                  _refreshInterval = newSelection.first;
                });
                if (_isAutoRefreshEnabled) {
                  _startAutoRefresh();
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    loadData();
    _startAutoRefresh();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // App Bar equivalent
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
          decoration: BoxDecoration(color: Colors.blue[700]),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Marine Forecast",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (_lastUpdated != null)
                    Text(
                      'Updated: ${_formatTime(_lastUpdated!)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                ],
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.settings),
                onPressed: _showRefreshSettings,
                tooltip: 'Refresh settings',
                color: Colors.white,
              ),
              IconButton(
                icon: Icon(
                  _isAutoRefreshEnabled ? Icons.pause : Icons.play_arrow,
                ),
                onPressed: _toggleAutoRefresh,
                tooltip: _isAutoRefreshEnabled
                    ? 'Pause auto-refresh'
                    : 'Start auto-refresh',
                color: Colors.white,
              ),
              IconButton(
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh),
                onPressed: _isLoading ? null : loadData,
                tooltip: 'Manual refresh',
                color: Colors.white,
              ),
            ],
          ),
        ),
        // Status bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: _isAutoRefreshEnabled ? Colors.green[50] : Colors.orange[50],
            border: Border(
              bottom: BorderSide(
                color: _isAutoRefreshEnabled
                    ? Colors.green[200]!
                    : Colors.orange[200]!,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                _isAutoRefreshEnabled ? Icons.autorenew : Icons.sync_disabled,
                size: 16,
                color: _isAutoRefreshEnabled
                    ? Colors.green[700]
                    : Colors.orange[700],
              ),
              const SizedBox(width: 8),
              Text(
                _isAutoRefreshEnabled
                    ? 'Auto-refresh every ${_refreshInterval}s'
                    : 'Auto-refresh disabled',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _isAutoRefreshEnabled
                      ? Colors.green[700]
                      : Colors.orange[700],
                ),
              ),
              const Spacer(),
              if (_isLoading)
                Row(
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.blue[600],
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text('Updating...', style: TextStyle(fontSize: 12)),
                  ],
                ),
            ],
          ),
        ),
        // Content
        Expanded(
          child: forecast.isEmpty && !_isLoading
              ? const Center(child: Text("No data available"))
              : forecast.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: forecast.length,
                  itemBuilder: (context, index) {
                    final entry = forecast.entries.elementAt(index);
                    return _buildExpandableTile(entry.key, entry.value);
                  },
                ),
        ),
      ],
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildExpandableTile(String parameter, Map<String, dynamic> values) {
    return ExpansionTile(
      title: Text(
        parameter,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      ),
      leading: CircleAvatar(
        backgroundColor: Colors.blue[100],
        child: Icon(
          _getParameterIcon(parameter),
          color: Colors.blue[700],
          size: 20,
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: _buildValueContainer("12 Hours", values["12h"] ?? "N/A"),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildValueContainer("24 Hours", values["24h"] ?? "N/A"),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildValueContainer(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue[50]!, Colors.blue[100]!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.blue[700],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  IconData _getParameterIcon(String parameter) {
    final param = parameter.toLowerCase();
    if (param.contains('wave') || param.contains('height')) {
      return Icons.waves;
    } else if (param.contains('wind')) {
      return Icons.air;
    } else if (param.contains('temp')) {
      return Icons.thermostat;
    } else if (param.contains('pressure')) {
      return Icons.speed;
    } else if (param.contains('visibility')) {
      return Icons.visibility;
    } else if (param.contains('tide')) {
      return Icons.water;
    }
    return Icons.analytics;
  }
}
