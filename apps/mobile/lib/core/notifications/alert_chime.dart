import 'dart:async';
import 'package:flutter/services.dart';

/// Plays a distinct system chime + haptic pattern when a new merchant order
/// or rider delivery offer arrives.
class AlertChime {
  AlertChime._();

  static DateTime? _lastAlertAt;

  static bool _shouldThrottle() {
    final now = DateTime.now();
    if (_lastAlertAt != null &&
        now.difference(_lastAlertAt!) < const Duration(seconds: 3)) {
      return true;
    }
    _lastAlertAt = now;
    return false;
  }

  /// Distinct double-chime + heavy haptic pulse for Merchant new order arrival.
  static Future<void> playNewOrderAlert() async {
    if (_shouldThrottle()) return;
    try {
      await SystemSound.play(SystemSoundType.alert);
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await HapticFeedback.heavyImpact();
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {
      // Ignore on platforms where system sound/haptics are unavailable.
    }
  }

  /// Distinct triple-pulse haptic + alert chime for Rider incoming offer.
  static Future<void> playNewOfferAlert() async {
    if (_shouldThrottle()) return;
    try {
      await SystemSound.play(SystemSoundType.alert);
      await HapticFeedback.vibrate();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await HapticFeedback.heavyImpact();
    } catch (_) {
      // Ignore on platforms where system sound/haptics are unavailable.
    }
  }
}
