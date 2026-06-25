import 'package:flutter/material.dart' hide Route;
import 'dart:async';
import '../../data/datasources/gps_datasource.dart';
import '../../domain/entities/location_point.dart';
import '../../../../core/database/database_helper.dart';
import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class RouteMapWidget extends StatefulWidget {
  const RouteMapWidget({super.key});

  @override
  State<RouteMapWidget> createState() => _RouteMapWidgetState();
}

class _RouteMapWidgetState extends State<RouteMapWidget> {
  final GpsDataSource _dataSource = GpsDataSourceImpl();
  Route _route = Route(); 

  StreamSubscription<LocationPoint>? _subscription;
  bool _isTracking = false;
  String _statusMessage = 'Lista para iniciar';

  final MapController _mapController = MapController();

  @override
  void dispose() {
    _subscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _toggleTracking() async {
    if (_isTracking) {
      await _stopTracking();
    } else {
      await _startTracking();
    }
  }

  Future<void> _startTracking() async {
    final hasPermission = await _dataSource.requestPermissions();
    if (!hasPermission) {
      setState(() => _statusMessage = 'Permisos denegados');
      return;
    }

    final gpsEnabled = await _dataSource.isGpsEnabled();
    if (!gpsEnabled) {
      setState(() => _statusMessage = 'Activa el GPS');
      return;
    }

    _route = Route();
    _subscription = _dataSource.locationStream.listen(
      (point) {
        if (_route.points.isEmpty) {
          setState(() {
            _route.addPoint(point);
            _statusMessage = 'Registrando ruta...';
          });
        } else {
          final lastPoint = _route.points.last;
          final distance = lastPoint.distanceTo(point);

          if (distance >= 2) {
            setState(() {
              _route.addPoint(point);
            });
            _mapController.move(LatLng(point.latitude, point.longitude), 17.5);
          }
        }
      },
      onError: (error) {
        setState(() => _statusMessage = 'Sin señal GPS');
      },
    );

    setState(() {
      _isTracking = true;
      _statusMessage = 'Buscando satélites...';
    });
  }

  Future<void> _stopTracking() async {
    _subscription?.cancel();
    _route.finish();

    if (_route.points.length >= 2 && _route.distanceKm > 0) {
      
      // 1. Convertir la lista de objetos LocationPoint a un formato guardable (JSON)
      final List<Map<String, double>> pointsList = _route.points.map((p) => {
        'lat': p.latitude,
        'lng': p.longitude,
      }).toList();
      
      final String pointsJson = jsonEncode(pointsList);

      // 2. Añadir la ruta al mapa de datos
      final activityData = {
        'date': DateTime.now().toIso8601String(),
        'distance': _route.distanceKm,
        'calories': _route.estimatedCalories,
        'duration_minutes': _route.duration.inMinutes,
        'route_points': pointsJson, // Guardamos la ruta entera como texto
      };
      try {
        await DatabaseHelper.instance.insertActivity(activityData);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Ruta guardada en el historial', style: TextStyle(color: Colors.white)),
              backgroundColor: const Color(0xFFB56576),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      } catch (e) {
        print(e);
      }
    }

    setState(() {
      _isTracking = false;
      _statusMessage = 'Ruta finalizada';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ruta GPS', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF822B3E))),
                    const SizedBox(height: 4),
                    Text(_statusMessage, style: TextStyle(color: _isTracking ? const Color(0xFFB56576) : Colors.grey, fontSize: 13, fontWeight: FontWeight.w500)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _toggleTracking,
                  icon: Icon(_isTracking ? Icons.stop_rounded : Icons.play_arrow_rounded),
                  label: Text(_isTracking ? 'DETENER' : 'INICIAR'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isTracking ? const Color(0xFF822B3E) : const Color(0xFFB56576),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Mapa Interactivo
            Container(
              height: 260,
              decoration: BoxDecoration(
                color: const Color(0xFFFDF8F9),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE5989B).withOpacity(0.5), width: 2),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 5))
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: _route.points.isEmpty
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.map_rounded, size: 60, color: const Color(0xFFE5989B).withOpacity(0.7)),
                          const SizedBox(height: 16),
                          const Text('El mapa aparecerá al iniciar', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w500)),
                        ],
                      )
                    : FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: LatLng(_route.points.last.latitude, _route.points.last.longitude),
                          initialZoom: 17.5,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.tuinstituto.fitness_tracker',
                          ),
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: _route.points.map((p) => LatLng(p.latitude, p.longitude)).toList(),
                                strokeWidth: 5.0,
                                color: const Color(0xFF822B3E),
                                strokeJoin: StrokeJoin.round,
                                strokeCap: StrokeCap.round,
                              ),
                            ],
                          ),
                          MarkerLayer(
                            markers: [
                              if (_route.points.isNotEmpty)
                                Marker(
                                  point: LatLng(_route.points.first.latitude, _route.points.first.longitude),
                                  child: const Icon(Icons.location_on_rounded, color: Colors.green, size: 35),
                                ),
                              if (_route.points.length > 1)
                                Marker(
                                  point: LatLng(_route.points.last.latitude, _route.points.last.longitude),
                                  child: const Icon(Icons.location_on_rounded, color: Color(0xFF822B3E), size: 35),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 24),

            // Métricas
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF8F9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildMetric(icon: Icons.straighten_rounded, value: '${_route.distanceKm.toStringAsFixed(2)}', unit: 'km', label: 'Distancia'),
                  _buildMetric(icon: Icons.timer_rounded, value: _formatDuration(_route.duration), unit: '', label: 'Tiempo'),
                  _buildMetric(icon: Icons.speed_rounded, value: '${_route.averageSpeed.toStringAsFixed(1)}', unit: 'km/h', label: 'Velocidad'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetric({required IconData icon, required String value, required String unit, required String label}) {
    return Column(
      children: [
        Icon(icon, color: const Color(0xFFB56576), size: 28),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF822B3E))),
            if (unit.isNotEmpty) const SizedBox(width: 2),
            if (unit.isNotEmpty) Text(unit, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}