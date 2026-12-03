import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import 'api_client.dart';

enum TrackerState { off, starting, on, permissionDenied, serviceOff, paused }

/// Sends linehaul GPS pings while a trip is in transit and the app is in the foreground.
class TripTracker extends ChangeNotifier with WidgetsBindingObserver {
  TripTracker(this._api) {
    WidgetsBinding.instance.addObserver(this);
  }

  static const _distanceFilterMeters = 50;
  static const _heartbeat = Duration(seconds: 60);
  static const _minGap = Duration(seconds: 15);

  final ApiClient _api;
  StreamSubscription<Position>? _sub;
  Timer? _timer;
  bool _wanted = false;
  bool _sending = false;

  TrackerState state = TrackerState.off;
  DateTime? lastSentAt;
  Position? lastFix;

  bool get wanted => _wanted;

  /// Called on every trip refresh; only (re)starts when tracking was off, so a denied
  /// permission is not re-prompted on each refresh (use [retry]).
  Future<void> setActive(bool want) async {
    if (!want) {
      if (!_wanted) return;
      _wanted = false;
      _stopStreams();
      _set(TrackerState.off);
      return;
    }
    final wasWanted = _wanted;
    _wanted = true;
    if (!wasWanted || state == TrackerState.off) await _start();
  }

  /// Retry after the driver changed permission / turned location on.
  Future<void> retry() => _start();

  Future<void> openSettings() async {
    if (state == TrackerState.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  /// Current position for pickup / issue / handover; null when unavailable.
  Future<Map<String, double>?> currentFix() async {
    final recent = lastFix;
    if (recent != null &&
        DateTime.now().difference(recent.timestamp) <
            const Duration(minutes: 2)) {
      return {'lat': recent.latitude, 'lng': recent.longitude};
    }
    try {
      if (!await _ensurePermission(request: false)) return null;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      lastFix = p;
      return {'lat': p.latitude, 'lng': p.longitude};
    } catch (_) {
      return null;
    }
  }

  Future<void> _start() async {
    if (!_wanted) return;
    _stopStreams();
    _set(TrackerState.starting);
    if (!await _ensurePermission(request: true)) return;

    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
      ),
    ).listen(_send, onError: (_) {});
    _timer = Timer.periodic(_heartbeat, (_) async {
      try {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 20),
          ),
        );
        await _send(p, force: true);
      } catch (_) {}
    });
    _set(TrackerState.on);
  }

  Future<bool> _ensurePermission({required bool request}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (request) _set(TrackerState.serviceOff);
      return false;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied && request) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      if (request) _set(TrackerState.permissionDenied);
      return false;
    }
    return true;
  }

  Future<void> _send(Position p, {bool force = false}) async {
    lastFix = p;
    final last = lastSentAt;
    if (_sending ||
        (!force && last != null && DateTime.now().difference(last) < _minGap)) {
      return;
    }
    _sending = true;
    try {
      await _api.post('/driver/location/ping', {
        'lat': p.latitude,
        'lng': p.longitude,
        if (p.heading >= 0) 'heading': p.heading,
        if (p.speed >= 0) 'speed': p.speed,
        'timestamp': p.timestamp.toIso8601String(),
      });
      lastSentAt = DateTime.now();
      notifyListeners();
    } catch (_) {
      // No signal: drop this ping; the next fix or heartbeat sends a fresh one.
    } finally {
      _sending = false;
    }
  }

  void _stopStreams() {
    _sub?.cancel();
    _sub = null;
    _timer?.cancel();
    _timer = null;
  }

  void _set(TrackerState s) {
    state = s;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_wanted) return;
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _stopStreams();
      _set(TrackerState.paused);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopStreams();
    super.dispose();
  }
}
