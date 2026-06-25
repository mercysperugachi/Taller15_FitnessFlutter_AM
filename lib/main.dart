import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'features/auth/data/datasources/biometric_datasource.dart';
import 'features/auth/domain/usecases/authenticate_user.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/pages/login_page.dart';
import 'features/steps/presentation/widgets/step_counter_widget.dart';
import 'features/tracking/presentation/widgets/route_map_widget.dart';
import 'features/tracking/presentation/pages/history_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FitnessApp());
}

class FitnessApp extends StatelessWidget {
  const FitnessApp({super.key});

  @override
  Widget build(BuildContext context) {
    final biometricDataSource = BiometricDataSourceImpl();
    final authenticateUser = AuthenticateUser(biometricDataSource);

    return MaterialApp(
      title: 'Fitness Tracker',
      debugShowCheckedModeBanner: false,
theme: ThemeData(
        // === PALETA ROJO VINO PASTEL ===
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFB56576), // Primario
          primary: const Color(0xFFB56576),
          secondary: const Color(0xFFE5989B), // Secundario
          background: const Color(0xFFFDF8F9), // Fondo cálido
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFFDF8F9),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFB56576),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
        ),
        // ¡AQUÍ ESTÁ EL CAMBIO! (CardThemeData en lugar de CardTheme)
        cardTheme: CardThemeData(
          elevation: 4,
          shadowColor: const Color(0xFFB56576).withOpacity(0.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          color: Colors.white,
          surfaceTintColor: Colors.white,
        ),
      ),
      home: BlocProvider(
        create: (_) => AuthBloc(authenticateUser),
        child: const AuthWrapper(),
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _isAuthenticated = false;

  void _onAuthSuccess() {
    setState(() {
      _isAuthenticated = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isAuthenticated) {
      return const HomePage();
    }
    return LoginPage(onAuthSuccess: _onAuthSuccess);
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final FlutterTts _flutterTts = FlutterTts();
  
  StreamSubscription<AccelerometerEvent>? _accelSubscription;
  Timer? _debounceTimer;
  Timer? _fallWarningTimer;

  String _currentState = "Detenido";
  String _lastAnnouncedState = "";
  bool _isTracking = false;
  bool _fallDetected = false;

  DateTime _lastWalkTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastRunTime = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  Future<void> _initTts() async {
    await _flutterTts.setLanguage("es-ES");
    await _flutterTts.setSpeechRate(0.5);
    await _flutterTts.setVolume(1.0);
  }

  void _startTracking() {
    setState(() => _isTracking = true);
    _accelSubscription = accelerometerEventStream().listen((AccelerometerEvent event) {
      _handleAccelerometer(event);
    });
  }

  void _handleAccelerometer(AccelerometerEvent event) {
    if (_fallDetected) return;

    final magnitude = math.sqrt(
      (event.x * event.x) + (event.y * event.y) + (event.z * event.z),
    );

    if (magnitude > 40.0) {
      _triggerFallProtocol();
      return; 
    }

    final now = DateTime.now();
    if (magnitude > 16.5) {
      _lastRunTime = now; 
    } else if (magnitude > 11.5) {
      _lastWalkTime = now; 
    }

    String newState = "Detenido";

    if (now.difference(_lastRunTime).inMilliseconds < 2500) {
      newState = "Corriendo";
    } else if (now.difference(_lastWalkTime).inMilliseconds < 2500) {
      newState = "Caminando";
    }

    if (_currentState != newState) {
      setState(() => _currentState = newState);
      if (_lastAnnouncedState != newState) {
        _lastAnnouncedState = newState;
        String mensajeVoz = "";
        if (newState == "Detenido") {
          mensajeVoz = "te has detenido";
        } else if (newState == "Caminando") {
          mensajeVoz = "estás caminando";
        } else if (newState == "Corriendo") {
          mensajeVoz = "estás corriendo";
        }
        _announce(mensajeVoz);
      }
    }
  }

  Future<void> _triggerFallProtocol() async {
    _fallDetected = true;
    _debounceTimer?.cancel();
    
    await _announce("Alerta de caída detectada. ¿Estás bien?");
    
    if (!mounted) return;
    
    _fallWarningTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && _fallDetected) {
        _announce("No hay respuesta. Por favor, solicita ayuda inmediatamente.");
        Navigator.of(context).pop(); 
        _showSecondaryEmergencyDialog();
      }
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('¡Caída Detectada!', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        content: const Text('Parece que sufriste una caída brusca. ¿Te encuentras bien?'),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB56576),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            onPressed: () {
              _fallWarningTimer?.cancel();
              _fallDetected = false;
              Navigator.of(context).pop();
            },
            child: const Text('Sí, estoy bien', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showSecondaryEmergencyDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('⚠️ SIN RESPUESTA', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        content: const Text('No confirmaste tu estado. Asegúrate de pedir ayuda si estás herido.'),
        actions: [
          TextButton(
            onPressed: () {
              _fallDetected = false;
              Navigator.of(context).pop();
            },
            child: const Text('Cerrar', style: TextStyle(color: Color(0xFF822B3E))),
          )
        ],
      ),
    );
  }

  Future<void> _announce(String message) async {
    await _flutterTts.stop();
    await _flutterTts.speak(message);
  }

  void _stopTracking() {
    _accelSubscription?.cancel();
    _debounceTimer?.cancel();
    _fallWarningTimer?.cancel();
    setState(() {
      _isTracking = false;
      _currentState = "Detenido";
      _lastAnnouncedState = "";
    });
  }

  @override
  void dispose() {
    _stopTracking();
    _flutterTts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fitness Tracker', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24)),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded, size: 28),
            tooltip: 'Ver Historial',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistoryPage()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StepCounterWidget(),
            const SizedBox(height: 24),
            const RouteMapWidget(),
            
            const SizedBox(height: 32),
            const Divider(thickness: 1, color: Color(0xFFE5989B)),
            const SizedBox(height: 24),

            // Tarjeta del Mega Reto (Detector de Caídas)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Text(
                      'Detector Inteligente',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF822B3E)),
                    ),
                    const SizedBox(height: 24),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: _isTracking ? const Color(0xFFE5989B).withOpacity(0.3) : Colors.grey[100],
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isTracking ? Icons.directions_run_rounded : Icons.accessibility_new_rounded,
                        size: 80,
                        color: _isTracking ? const Color(0xFF822B3E) : Colors.grey[400],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Estado Actual',
                      style: TextStyle(fontSize: 14, color: Colors.grey[600], letterSpacing: 1.2, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _currentState,
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Color(0xFF822B3E)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                        backgroundColor: _isTracking ? const Color(0xFF822B3E) : const Color(0xFFB56576),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(double.infinity, 56), // Botón ancho
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: Icon(_isTracking ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 28),
                      label: Text(_isTracking ? 'DETENER' : 'INICIAR DETECTOR', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                      onPressed: _isTracking ? _stopTracking : _startTracking,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}