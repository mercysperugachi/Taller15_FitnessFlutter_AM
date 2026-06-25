import 'dart:async';
import 'dart:math';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../domain/entities/step_data.dart';

abstract class AccelerometerDataSource {
  Stream<StepData> get stepStream;
  Future<void> startCounting();
  Future<void> stopCounting();
  Future<bool> requestPermissions();
}

class AccelerometerDataSourceImpl implements AccelerometerDataSource {
  StreamSubscription<AccelerometerEvent>? _accelSubscription;
  final StreamController<StepData> _stepController = StreamController<StepData>.broadcast();

  int _stepCount = 0;
  DateTime _lastStepTime = DateTime.now();
  ActivityType _currentActivity = ActivityType.stationary;

  @override
  Stream<StepData> get stepStream => _stepController.stream;

  @override
  Future<void> startCounting() async {
    _stepCount = 0;
    
    _accelSubscription = accelerometerEventStream().listen((AccelerometerEvent event) {
      // 1. Calcular la magnitud del vector de aceleración
      final magnitude = sqrt((event.x * event.x) + (event.y * event.y) + (event.z * event.z));
      final now = DateTime.now();

      // 2. Lógica de Podómetro (Misma que tenías en Kotlin)
      if (magnitude > 12.8) {
        if (now.difference(_lastStepTime).inMilliseconds > 300) {
          _stepCount++;
          _lastStepTime = now;
        }
      }

      // 3. Lógica de tipo de actividad
      if (magnitude < 10.5) {
        _currentActivity = ActivityType.stationary;
      } else if (magnitude < 13.5) {
        _currentActivity = ActivityType.walking;
      } else {
        _currentActivity = ActivityType.running;
      }

      // 4. Emitir el nuevo estado al Stream
      _stepController.add(StepData(
        stepCount: _stepCount,
        activityType: _currentActivity,
        magnitude: magnitude,
      ));
    });
  }

  @override
  Future<void> stopCounting() async {
    await _accelSubscription?.cancel();
    _accelSubscription = null;
  }

  @override
  Future<bool> requestPermissions() async {
    final activityStatus = await Permission.activityRecognition.request();
    await Permission.sensors.request();
    return activityStatus.isGranted;
  }
}