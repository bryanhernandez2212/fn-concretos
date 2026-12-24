import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/connectivity_service.dart';
import 'app_update_dialog.dart';
import 'app_update_info.dart';
import 'app_update_service.dart';

/// Orquesta la detección de actualizaciones:
/// - consulta al iniciar la app y cada vez que vuelve a primer plano;
/// - evita consultas repetitivas (throttle + una sola consulta a la vez);
/// - no duplica el diálogo si ya hay uno visible;
/// - recuerda una actualización opcional pospuesta para no volver a pedirla
///   por esa misma compilación (las obligatorias siempre se muestran).
///
/// No depende del resto de la UI: usa el `navigatorKey` global para mostrar el
/// diálogo sin importar en qué pantalla esté la app.
class AppUpdateManager {
  AppUpdateManager._();

  static const _claveDescartada = 'fn_concretos_update_dismissed_build';

  /// Ventana mínima entre consultas automáticas (los avisos por push la
  /// ignoran con [verificarYMostrar] `forzar: true`).
  static const _intervaloMinimo = Duration(minutes: 10);

  static final _lifecycle = _UpdateLifecycleObserver();

  /// Se completa cuando el splash ya cedió el paso a la pantalla real (ver
  /// [marcarAppLista]). Mientras el splash esté arriba, mostrar el diálogo es
  /// peligroso: el `pushReplacement` del splash reemplaza la **ruta superior**,
  /// que sería el propio diálogo, y lo descarta a mitad de la descarga.
  static final _appLista = Completer<void>();

  static GlobalKey<NavigatorState>? _navigatorKey;
  static bool _iniciado = false;
  static bool _consultando = false;
  static bool _dialogoVisible = false;
  static DateTime? _ultimaConsulta;

  /// Arranca el chequeo automático. No-op fuera de Android (la instalación de
  /// APK solo existe ahí).
  static Future<void> init({required GlobalKey<NavigatorState> navigatorKey}) async {
    if (_iniciado) return;
    if (!Platform.isAndroid) return;
    _iniciado = true;
    _navigatorKey = navigatorKey;
    WidgetsBinding.instance.addObserver(_lifecycle);
    unawaited(verificarYMostrar());
  }

  /// Entrada para avisos de actualización (push de OneSignal): consulta el
  /// backend de inmediato, ignorando el throttle, para obtener la información
  /// oficial en vez de confiar en el payload.
  static Future<void> alRecibirAvisoDeActualizacion() => verificarYMostrar(forzar: true);

  /// La llama el splash una vez que ya navegó a la pantalla real. Hasta
  /// entonces el diálogo no se muestra (ver [_appLista]).
  static void marcarAppLista() {
    if (!_appLista.isCompleted) _appLista.complete();
  }

  static Future<void> verificarYMostrar({bool forzar = false}) async {
    if (!_iniciado) return;
    if (_dialogoVisible || _consultando) return;
    if (!forzar && _dentroDelIntervalo()) return;
    // Sin conexión no se consulta (ni se descarga): se reintenta al recuperar red.
    if (!ConnectivityService.hasInternet) return;

    _consultando = true;
    try {
      final info = await AppUpdateService.consultarUltima();
      _ultimaConsulta = DateTime.now();
      if (info == null) return;
      // `forzar` (aviso push o chequeo manual del perfil) ignora el descarte
      // guardado: es una señal explícita de que hay algo que ofrecer.
      if (!forzar && !info.mandatory && await _fueDescartada(info.buildNumber)) return;
      await _mostrar(info);
    } catch (_) {
      // Best-effort: un fallo al chequear nunca debe afectar el arranque/uso.
    } finally {
      _consultando = false;
    }
  }

  /// Chequeo manual desde el perfil: ignora el throttle y el descarte guardado
  /// (es una acción deliberada del usuario) y muestra el diálogo si hay
  /// actualización. Devuelve `true` cuando efectivamente había una; `false`
  /// cuando la app ya está al día, no hay red o no se pudo consultar.
  static Future<bool> buscarAhora() async {
    if (!_iniciado || _consultando || _dialogoVisible) return false;
    if (!ConnectivityService.hasInternet) return false;

    _consultando = true;
    try {
      final info = await AppUpdateService.consultarUltima();
      _ultimaConsulta = DateTime.now();
      if (info == null) return false;
      await _mostrar(info);
      return true;
    } catch (_) {
      return false;
    } finally {
      _consultando = false;
    }
  }

  static bool _dentroDelIntervalo() {
    final ultima = _ultimaConsulta;
    return ultima != null && DateTime.now().difference(ultima) < _intervaloMinimo;
  }

  static Future<bool> _fueDescartada(int buildNumber) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_claveDescartada) == buildNumber;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _recordarDescartada(int buildNumber) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_claveDescartada, buildNumber);
    } catch (_) {}
  }

  static Future<void> _mostrar(AppUpdateInfo info) async {
    // No montar el diálogo mientras el splash sigue arriba: su
    // `pushReplacement` reemplazaría la ruta superior (el diálogo) y lo
    // cerraría a mitad de la descarga, dejando al usuario en la pantalla de
    // destino. Se espera a que el splash ceda el paso, con un tope de
    // seguridad por si nunca lo hace (p. ej. si cambia el arranque).
    try {
      await _appLista.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      // Mejor mostrar el diálogo tarde que no mostrarlo.
    }

    final context = await _contextoListo();
    if (context == null) return;
    _dialogoVisible = true;
    // El context proviene del navigatorKey global (no de un State), así que
    // no aplica el patrón `if (!mounted)` del lint — _contextoListo ya
    // esperó a que el navigator estuviera montado.
    //
    // `barrierDismissible: false` siempre: tocar fuera no debe cerrar el
    // diálogo (un toque accidental en el arranque lo descartaba y quedaba
    // registrado, dejando al usuario sin poder actualizar). La única salida
    // de una opcional es "Más tarde", que devuelve `true`.
    final pospuesta = await showDialog<bool>(
      // ignore: use_build_context_synchronously
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => AppUpdateDialog(info: info),
    ) ?? false;
    _dialogoVisible = false;
    // Solo se recuerda el descarte si el usuario lo pidió explícitamente. Si
    // el diálogo se cerró por cualquier otra vía, se vuelve a ofrecer.
    if (!info.mandatory && pospuesta) await _recordarDescartada(info.buildNumber);
  }

  /// Espera a que el navigator raíz esté montado (un chequeo en el arranque
  /// puede resolverse antes de la primera pantalla).
  static Future<BuildContext?> _contextoListo() async {
    var context = _navigatorKey?.currentContext;
    var intentos = 0;
    while (context == null && intentos < 30) {
      await Future.delayed(const Duration(milliseconds: 100));
      context = _navigatorKey?.currentContext;
      intentos++;
    }
    return context;
  }
}

class _UpdateLifecycleObserver extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(AppUpdateManager.verificarYMostrar());
    }
  }
}
