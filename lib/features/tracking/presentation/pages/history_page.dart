import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/database/database_helper.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Map<String, dynamic>> _activities = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  Future<void> _loadActivities() async {
    final data = await DatabaseHelper.instance.getAllActivities();
    setState(() {
      _activities = data;
      _isLoading = false;
    });
  }

  Future<void> _deleteActivity(int id) async {
    await DatabaseHelper.instance.deleteActivity(id);
    _loadActivities();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Actividad eliminada', style: TextStyle(color: Colors.white)),
          backgroundColor: const Color(0xFF822B3E),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  // Método para navegar a la pantalla de detalle del mapa
  void _openRouteDetails(Map<String, dynamic> activity) {
    if (activity['route_points'] != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => RouteDetailScreen(activity: activity),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta ruta antigua no tiene datos GPS guardados')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF8F9),
      appBar: AppBar(
        title: const Text('Historial de Rutas', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFB56576)))
          : _activities.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.directions_walk_rounded, size: 80, color: const Color(0xFFE5989B).withOpacity(0.5)),
                      const SizedBox(height: 16),
                      const Text('Aún no tienes rutas guardadas.', style: TextStyle(color: Colors.grey, fontSize: 16, fontWeight: FontWeight.w500)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  physics: const BouncingScrollPhysics(),
                  itemCount: _activities.length,
                  itemBuilder: (context, index) {
                    final activity = _activities[index];
                    final date = DateTime.parse(activity['date']);

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        // Al tocar la tarjeta, abrimos el mapa
                        onTap: () => _openRouteDetails(activity),
                        child: Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5989B).withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.map_rounded, color: Color(0xFFB56576)),
                            ),
                            title: Text(
                              '${activity['distance'].toStringAsFixed(2)} km',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF822B3E)),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Row(
                                children: [
                                  const Icon(Icons.calendar_today_rounded, size: 14, color: Colors.grey),
                                  const SizedBox(width: 4),
                                  Text('${date.day}/${date.month}/${date.year}', style: const TextStyle(color: Colors.grey)),
                                  const SizedBox(width: 12),
                                  const Icon(Icons.local_fire_department_rounded, size: 14, color: Colors.grey),
                                  const SizedBox(width: 4),
                                  Text('${activity['calories'].toStringAsFixed(0)} cal', style: const TextStyle(color: Colors.grey)),
                                ],
                              ),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                              onPressed: () => _deleteActivity(activity['id']),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}


class RouteDetailScreen extends StatefulWidget {
  final Map<String, dynamic> activity;

  const RouteDetailScreen({super.key, required this.activity});

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen> {
  List<LatLng> _routePoints = [];

  @override
  void initState() {
    super.initState();
    _parseRoute();
  }

  void _parseRoute() {
    // Convertimos el JSON de texto nuevamente a una Lista de coordenadas (LatLng)
    final String pointsStr = widget.activity['route_points'];
    final List<dynamic> decoded = jsonDecode(pointsStr);
    
    _routePoints = decoded.map((p) {
      return LatLng(p['lat'], p['lng']);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(widget.activity['date']);
    
    return Scaffold(
      backgroundColor: const Color(0xFFFDF8F9),
      appBar: AppBar(
        title: Text('Ruta del ${date.day}/${date.month}/${date.year}'),
      ),
      body: Column(
        children: [
          // Resumen rápido en la parte superior
          Container(
            padding: const EdgeInsets.all(20),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStat(Icons.straighten, '${widget.activity['distance'].toStringAsFixed(2)} km'),
                _buildStat(Icons.timer, '${widget.activity['duration_minutes']} min'),
                _buildStat(Icons.local_fire_department, '${widget.activity['calories'].toStringAsFixed(0)} cal'),
              ],
            ),
          ),
          
          // El mapa ocupando el resto de la pantalla
          Expanded(
            child: _routePoints.isEmpty
                ? const Center(child: Text("No se encontraron puntos de ruta válidos"))
                : FlutterMap(
                    options: MapOptions(
                      // Centrar la cámara en el punto medio de la ruta
                      initialCenter: _routePoints.isNotEmpty 
                          ? _routePoints[_routePoints.length ~/ 2] 
                          : const LatLng(0, 0),
                      initialZoom: 16.0,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.tuinstituto.fitness_tracker',
                      ),
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _routePoints,
                            strokeWidth: 5.0,
                            color: const Color(0xFF822B3E),
                            strokeJoin: StrokeJoin.round,
                            strokeCap: StrokeCap.round,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          if (_routePoints.isNotEmpty)
                            Marker(
                              point: _routePoints.first,
                              child: const Icon(Icons.location_on_rounded, color: Colors.green, size: 40),
                            ),
                          if (_routePoints.length > 1)
                            Marker(
                              point: _routePoints.last,
                              child: const Icon(Icons.location_on_rounded, color: Color(0xFF822B3E), size: 40),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStat(IconData icon, String value) {
    return Column(
      children: [
        Icon(icon, color: const Color(0xFFB56576)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF822B3E))),
      ],
    );
  }
}