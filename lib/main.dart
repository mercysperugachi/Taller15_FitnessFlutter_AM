import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'features/auth/data/datasources/biometric_datasource.dart';
import 'features/auth/domain/usecases/authenticate_user.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/pages/login_page.dart';
import 'features/steps/presentation/widgets/step_counter_widget.dart';
import 'features/tracking/presentation/widgets/route_map_widget.dart';

// Importaciones para el Mega Reto
import 'package:sensors_plus/sensors_plus.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'dart:async';
import 'dart:math' as math;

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
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6366F1)),
        useMaterial3: true,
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

// Transformamos HomePage a StatefulWidget para agregar el Mega Reto
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // TTS
  final FlutterTts _flutterTts = FlutterTts();
  
  // Solo necesitamos el Stream del Acelerómetro
  StreamSubscription<AccelerometerEvent>? _accelSubscription;
  Timer? _debounceTimer;
  Timer? _fallWarningTimer;

  String _currentState = "Detenido";
  String _lastAnnouncedState = "";
  bool _isTracking = false;
  bool _fallDetected = false;

  // Lista para calcular el promedio de movimiento
  // Control de tiempo para evitar parpadeos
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

    // 1. DETECCIÓN DE CAÍDA
    if (magnitude > 40.0) {
      _triggerFallProtocol();
      return; 
    }

    // 2. DETECCIÓN DE IMPACTO (Picos de gravedad)
    final now = DateTime.now();
    
    // Umbrales calibrados
    if (magnitude > 16.5) {
      _lastRunTime = now; // Es un impacto muy fuerte (Correr)
    } else if (magnitude > 11.5) {
      _lastWalkTime = now; // Es un impacto medio (Caminar)
    }

    // 3. ANÁLISIS DE ESTADO FLUIDO (Ventana de 2.5 segundos)
    String newState = "Detenido";

    // Si hubo un impacto de correr en los últimos 2.5 segundos, mantenemos "Corriendo"
    if (now.difference(_lastRunTime).inMilliseconds < 2500) {
      newState = "Corriendo";
    } 
    // Si hubo un impacto de caminar en los últimos 2.5 segundos, mantenemos "Caminando"
    else if (now.difference(_lastWalkTime).inMilliseconds < 2500) {
      newState = "Caminando";
    }

    // 4. ACTUALIZAR UI Y HABLAR
    if (_currentState != newState) {
      setState(() => _currentState = newState);
      
      // Como ya no hay parpadeos, hablamos INMEDIATAMENTE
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
        title: const Text('¡Caída Detectada!', style: TextStyle(color: Colors.red)),
        content: const Text('Parece que sufriste una caída brusca. ¿Te encuentras bien?'),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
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
        title: const Text('⚠️ SIN RESPUESTA', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        content: const Text('No confirmaste tu estado. Asegúrate de pedir ayuda si estás herido.'),
        actions: [
          TextButton(
            onPressed: () {
              _fallDetected = false;
              Navigator.of(context).pop();
            },
            child: const Text('Cerrar'),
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
        title: const Text('Fitness Tracker'),
        backgroundColor: const Color(0xFF6366F1),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // ==========================================
            // TUS WIDGETS ORIGINALES INTACTOS
            // ==========================================
            const StepCounterWidget(),
            const SizedBox(height: 16),
            const RouteMapWidget(),
            
            const SizedBox(height: 30),
            const Divider(thickness: 2),
            const SizedBox(height: 20),

            // ==========================================
            // INTERFAZ DEL MEGA RETO
            // ==========================================
            const Text(
              'Mega Reto: Detector Inteligente',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.deepPurple),
            ),
            const SizedBox(height: 20),
            Icon(
              _isTracking ? Icons.directions_run : Icons.accessibility_new,
              size: 80,
              color: _isTracking ? Colors.green : Colors.grey,
            ),
            const SizedBox(height: 20),
            Text(
              'Estado Actual:',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            Text(
              _currentState,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.deepPurple),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                backgroundColor: _isTracking ? Colors.red : Colors.deepPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
              icon: Icon(_isTracking ? Icons.stop : Icons.play_arrow),
              label: Text(_isTracking ? 'Detener Detector' : 'Iniciar Detector', style: const TextStyle(fontSize: 16)),
              onPressed: _isTracking ? _stopTracking : _startTracking,
            ),
          ],
        ),
      ),
    );
  }
}