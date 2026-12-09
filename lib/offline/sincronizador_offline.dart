import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';
import '../config/connectivity_service.dart';
import '../deliveries/remision.dart' show HitoEntrega;
import '../operaciones/operaciones_service.dart';
import '../operaciones/remision_tracking.dart';
import 'cola_offline.dart';
import 'operacion_pendiente.dart';

/// Outcome of an offline-aware hito advance: either the server already applied
/// it ([remision] set, [pendiente] false) or it was queued on-device to be
/// sent later ([pendiente] true).
class ResultadoHito {
  final RemisionResumen? remision;
  final bool pendiente;

  const ResultadoHito._(this.remision, this.pendiente);

  factory ResultadoHito.enviado(RemisionResumen remision) =>
      ResultadoHito._(remision, false);

  factory ResultadoHito.encolado() => const ResultadoHito._(null, true);
}

/// Client-side offline sync for hito advances (offline Phase 1). Writes that
/// can't reach the server are queued on-device and replayed in order once
/// connectivity returns.
///
/// The backend has no idempotency support, so replay reconciles against the
/// server first (see [_reenviarHito]) to avoid double-applying an operation
/// whose response was lost the first time.
class SincronizadorOffline {
  SincronizadorOffline._();

  static bool _iniciado = false;
  static bool _drenando = false;

  /// Bumped after every operation that syncs successfully — screens watch it
  /// to re-fetch the now-updated server state.
  static final ValueNotifier<int> cambios = ValueNotifier<int>(0);

  static Future<void> init() async {
    if (_iniciado) return;
    _iniciado = true;
    await ColaOffline.init();
    ConnectivityService.isOnline.addListener(_alRecuperarConexion);
  }

  static void _alRecuperarConexion() {
    if (ConnectivityService.isOnline.value) unawaited(drenar());
  }

  /// Advances a hito through the server, queueing it locally instead of
  /// throwing when the device is offline (or the request fails before reaching
  /// the server).
  static Future<ResultadoHito> avanzarHito(
    int remisionId,
    String evento, {
    double? metrosBombeados,
  }) async {
    // If this remisión already has hitos waiting, keep the new one in line
    // too — sending it now would reach the server out of sequence.
    final hayPendientes = ColaOffline.hitosDe(remisionId).isNotEmpty;

    if (!ConnectivityService.hasInternet || hayPendientes) {
      await _encolarHito(remisionId, evento, metrosBombeados);
      if (ConnectivityService.hasInternet) unawaited(drenar());
      return ResultadoHito.encolado();
    }

    try {
      final remision = await OperacionesService.avanzarHito(
        remisionId,
        evento,
        metrosBombeados: metrosBombeados,
      );
      return ResultadoHito.enviado(remision);
    } on SinConexionException {
      await _encolarHito(remisionId, evento, metrosBombeados);
      return ResultadoHito.encolado();
    }
  }

  static Future<void> _encolarHito(
    int remisionId,
    String evento,
    double? metrosBombeados,
  ) {
    return ColaOffline.encolar(
      OperacionPendiente(
        id: _nuevoId(),
        tipo: TipoOperacion.hito,
        remisionId: remisionId,
        payload: {
          'evento': evento,
          'metrosBombeados': ?metrosBombeados,
        },
        ocurridoEn: DateTime.now(),
      ),
    );
  }

  /// Replays the queue in order. Stops at the first operation that must be
  /// retried later, keeping it (and everything after it) for the next drain.
  static Future<void> drenar() async {
    if (_drenando || !ConnectivityService.hasInternet) return;
    _drenando = true;
    try {
      for (final op in ColaOffline.todas) {
        if (!ConnectivityService.hasInternet) break;
        final resolvio = await _reenviar(op);
        if (!resolvio) break;
        await ColaOffline.quitar(op.id);
        cambios.value++;
      }
    } finally {
      _drenando = false;
    }
  }

  /// Returns true if [op] should be removed from the queue (applied, or a
  /// permanent rejection), false if it should be retried later.
  static Future<bool> _reenviar(OperacionPendiente op) async {
    switch (op.tipo) {
      case TipoOperacion.hito:
        return _reenviarHito(op);
    }
  }

  static Future<bool> _reenviarHito(OperacionPendiente op) async {
    final evento = op.payload['evento'] as String?;
    if (evento == null) return true;
    final metros = (op.payload['metrosBombeados'] as num?)?.toDouble();

    // Reconcile first: if the server already has this hito (its response was
    // lost the first time), don't send it again.
    try {
      final detalle = await OperacionesService.remisionDetalle(op.remisionId);
      if (_hitoYaAplicado(detalle, evento)) return true;
    } on SinConexionException {
      return false; // still offline — retry later
    } on AuthException {
      // Couldn't read the current state (e.g. 404); fall through and try to
      // send the hito anyway.
    }

    try {
      await OperacionesService.avanzarHito(
        op.remisionId,
        evento,
        metrosBombeados: metros,
      );
      return true;
    } on SinConexionException {
      return false;
    } on AuthException catch (e) {
      return !_reintentable(e.statusCode);
    }
  }

  /// Whether an HTTP [statusCode] is worth retrying later (transient) rather
  /// than a permanent rejection we should drop.
  static bool _reintentable(int? statusCode) {
    if (statusCode == null) return true;
    if (statusCode == 401 || statusCode == 403) return true;
    if (statusCode == 408 || statusCode == 429) return true;
    return statusCode >= 500;
  }

  /// Whether the remisión's current `estatus` is already at or past [evento]
  /// in its sequence — same rule as the detail screen's own stepper.
  static bool _hitoYaAplicado(RemisionResumen detalle, String evento) {
    final objetivo = HitoEntrega.values.firstWhere(
      (h) => h.backendValue == evento,
      orElse: () => HitoEntrega.conIncidencia,
    );
    if (objetivo == HitoEntrega.conIncidencia) return false;
    final actual = HitoEntrega.fromBackendValue(
      detalle.estatus,
      soloBomba: detalle.esSoloBomba,
    );
    if (actual == null) return false;
    final secuencia = HitoEntrega.secuencia(soloBomba: detalle.esSoloBomba);
    final iActual = secuencia.indexOf(actual);
    final iObjetivo = secuencia.indexOf(objetivo);
    if (iActual < 0 || iObjetivo < 0) return false;
    return iActual >= iObjetivo;
  }

  static final _random = Random();
  static String _nuevoId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
}
