import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';

/// Battery-aware GPS location service for active riders and transport drivers (LOC-01).
class RiderLocationService {
  RiderLocationService._();
  static final RiderLocationService instance = RiderLocationService._();

  StreamSubscription<Position>? _sub;
  DateTime? _lastSentAt;
  String? _activeSubjectType;
  String? _activeSubjectId;

  bool get isTracking => _sub != null;

  /// Requests foreground location permission with graceful denial handling.
  Future<bool> ensurePermission() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return false;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      return perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  /// Captures a single GPS reading for handover OTP proximity evidence.
  Future<Map<String, dynamic>?> captureOnce() async {
    final ok = await ensurePermission();
    if (!ok) return null;
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      return {
        'latitude': pos.latitude,
        'longitude': pos.longitude,
        'accuracy_meters': pos.accuracy,
      };
    } catch (_) {
      return null;
    }
  }

  /// Starts throttled, battery-aware location updates tied to online/active state.
  Future<void> startTracking({
    String? subjectType,
    String? subjectId,
    Duration minInterval = const Duration(seconds: 20),
    int distanceFilterMeters = 25,
  }) async {
    _activeSubjectType = subjectType;
    _activeSubjectId = subjectId;
    if (_sub != null) return;
    final ok = await ensurePermission();
    if (!ok) return;

    final settings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: distanceFilterMeters,
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) => _sendIfDue(pos, minInterval),
      onError: (Object err) {
        if (kDebugMode) {
          debugPrint('RiderLocationService stream error: $err');
        }
      },
    );
  }

  Future<void> _sendIfDue(Position pos, Duration minInterval) async {
    final now = DateTime.now().toUtc();
    if (_lastSentAt != null && now.difference(_lastSentAt!) < minInterval) {
      return;
    }
    _lastSentAt = now;
    try {
      await apiClient.post(
        '/location/update',
        data: {
          'latitude': pos.latitude,
          'longitude': pos.longitude,
          'accuracy_meters': pos.accuracy,
          'heading': pos.heading,
          'speed_mps': pos.speed,
          'recorded_at': now.toIso8601String(),
          if (_activeSubjectType != null) 'subject_type': _activeSubjectType,
          if (_activeSubjectId != null) 'subject_id': _activeSubjectId,
        },
      );
    } catch (_) {
      // Weak-network resilience: next stream event retries automatically.
    }
  }

  Future<void> stopTracking() async {
    await _sub?.cancel();
    _sub = null;
    _activeSubjectType = null;
    _activeSubjectId = null;
  }
}
