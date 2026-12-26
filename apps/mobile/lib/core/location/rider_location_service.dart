import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:odsaathi_mobile/core/network/api_client.dart';

/// Battery-aware GPS location service for active riders and transport drivers (LOC-01, LOC-07).
/// Supports Android foreground notification for screen-lock tracking, bounded offline
/// retry queue (max 25 pings), and automatic termination on logout/offline/role-switch.
class RiderLocationService {
  RiderLocationService._();
  static final RiderLocationService instance = RiderLocationService._();

  static const int maxOfflineQueueSize = 25;

  StreamSubscription<Position>? _sub;
  DateTime? _lastSentAt;
  String? _activeSubjectType;
  String? _activeSubjectId;
  final List<Map<String, dynamic>> _offlineQueue = <Map<String, dynamic>>[];

  bool get isTracking => _sub != null;
  int get queuedCount => _offlineQueue.length;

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

  LocationSettings _buildSettings(int distanceFilterMeters) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
        intervalDuration: const Duration(seconds: 20),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'OdSaathi Live Tracking Active',
          notificationText: 'Sharing location for active delivery or trip.',
          enableWakeLock: true,
        ),
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: distanceFilterMeters,
    );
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

    _sub = Geolocator.getPositionStream(
      locationSettings: _buildSettings(distanceFilterMeters),
    ).listen(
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
    final payload = <String, dynamic>{
      'latitude': pos.latitude,
      'longitude': pos.longitude,
      'accuracy_meters': pos.accuracy,
      'heading': pos.heading,
      'speed_mps': pos.speed,
      'recorded_at': now.toIso8601String(),
      if (_activeSubjectType != null) 'subject_type': _activeSubjectType,
      if (_activeSubjectId != null) 'subject_id': _activeSubjectId,
    };
    try {
      await apiClient.post('/location/update', data: payload);
      await _flushQueue();
    } catch (_) {
      // Bounded offline retry queue: drop oldest if full.
      if (_offlineQueue.length >= maxOfflineQueueSize) {
        _offlineQueue.removeAt(0);
      }
      _offlineQueue.add(payload);
    }
  }

  Future<void> _flushQueue() async {
    while (_offlineQueue.isNotEmpty) {
      final next = _offlineQueue.first;
      try {
        await apiClient.post('/location/update', data: next);
        _offlineQueue.removeAt(0);
      } catch (_) {
        break;
      }
    }
  }

  Future<void> stopTracking() async {
    await _sub?.cancel();
    _sub = null;
    _activeSubjectType = null;
    _activeSubjectId = null;
    _offlineQueue.clear();
  }
}
