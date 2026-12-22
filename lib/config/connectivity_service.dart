import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';

/// App-wide internet reachability monitor (`isOnline`).
///
/// Combines:
/// 1. Startup + periodic lightweight reachability probes (paused while the app
///    is backgrounded via [WidgetsBindingObserver]).
/// 2. Immediate re-check on app resume.
/// 3. Passive signals from `config/http_client.dart` whenever a real API
///    request succeeds or fails at the transport layer.
///
/// Uses a real DNS + TCP probe rather than interface-only checks so dead Wi-Fi
/// or captive networks without internet are still detected accurately, with no
/// extra native plugin dependencies.
class ConnectivityService with WidgetsBindingObserver {
  ConnectivityService._();

  static final ConnectivityService _instance = ConnectivityService._();

  /// Live internet state consumed by UI banners and any screen that wants to
  /// warn or disable network actions. Starts `true` so startup doesn't flash
  /// an offline banner before the first probe completes.
  static final ValueNotifier<bool> isOnline = ValueNotifier<bool>(true);

  static bool get hasInternet => isOnline.value;

  /// True while a manual/automatic probe is currently running.
  static final ValueNotifier<bool> checking = ValueNotifier<bool>(false);

  static const _onlineInterval = Duration(seconds: 4);
  static const _offlineInterval = Duration(seconds: 3);
  static const _probeTimeout = Duration(seconds: 2);

  static bool _initialized = false;
  static bool _inForeground = true;
  static Timer? _timer;
  static Future<bool>? _inFlightProbe;

  static void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(_instance);
    _scheduleNext();
    unawaited(verificarAhora());
  }

  /// Marks connection as available immediately when any HTTP call returns a
  /// response from the backend.
  static void reportarExitoHttp() {
    if (!isOnline.value) {
      isOnline.value = true;
      _scheduleNext();
    }
  }

  /// Runs (or joins) an active reachability check right now.
  static Future<bool> verificarAhora() {
    final active = _inFlightProbe;
    if (active != null) return active;

    final future = _runProbe().whenComplete(() {
      _inFlightProbe = null;
      if (checking.value) checking.value = false;
    });
    _inFlightProbe = future;
    return future;
  }

  static Future<bool> _runProbe() async {
    checking.value = true;
    final online = await _probeReachability();
    if (isOnline.value != online) {
      isOnline.value = online;
      _scheduleNext();
    }
    return online;
  }

  static Future<bool> _probeReachability() async {
    final completer = Completer<bool>();
    var remaining = 3;

    Future<void> probe(Future<bool> Function() check) async {
      final ok = await check();
      if (ok && !completer.isCompleted) {
        completer.complete(true);
        return;
      }
      remaining--;
      if (remaining == 0 && !completer.isCompleted) {
        completer.complete(false);
      }
    }

    unawaited(probe(() => _canConnectHost('fnconcretos.app', 443)));
    unawaited(probe(() => _canConnectIp('1.1.1.1', 53)));
    unawaited(probe(() => _canConnectIp('8.8.8.8', 53)));
    return completer.future;
  }

  static Future<bool> _canConnectHost(String host, int port) async {
    try {
      final addresses = await InternetAddress.lookup(host).timeout(_probeTimeout);
      if (addresses.isEmpty) return false;
      final socket = await Socket.connect(
        addresses.first,
        port,
        timeout: _probeTimeout,
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _canConnectIp(String ip, int port) async {
    try {
      final socket = await Socket.connect(ip, port, timeout: _probeTimeout);
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static void _scheduleNext() {
    _timer?.cancel();
    if (!_inForeground) return;
    final interval = isOnline.value ? _onlineInterval : _offlineInterval;
    _timer = Timer(interval, () {
      if (_inForeground) unawaited(verificarAhora());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _inForeground = true;
      _scheduleNext();
      unawaited(verificarAhora());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _inForeground = false;
      _timer?.cancel();
    }
  }
}
