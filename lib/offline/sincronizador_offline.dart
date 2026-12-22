import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../auth/auth_service.dart';
import '../config/connectivity_service.dart';
import '../config/http_client.dart' as http;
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

/// Client-side offline sync for the app's writes. Anything that can't reach
/// the server is queued on-device and replayed in order once connectivity
/// returns: hito advances ([avanzarHito]), evidencia photos ([subirEvidencia]),
/// firmas ([registrarFirma]) and every other create/update/delete through
/// [enviarOEncolar]/[enviarOEncolarVoid]. Evidencia/firma files are saved to
/// the app's documents directory before being queued, so a capture survives an
/// app restart even if it never reached the server.
///
/// Hito replay reconciles against the server first (see [_reenviarHito]) to
/// avoid double-applying a step whose response was lost. The backend has no
/// idempotency for the other writes, so a generic replay whose response was
/// lost may apply twice — accepted trade-off, matching the previous behaviour.
class SincronizadorOffline {
  SincronizadorOffline._();

  static const _timeout = Duration(seconds: 20);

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

  /// Runs [enviar] — the real online call — and, when the device is offline or
  /// the request fails before reaching the server, queues a replayable copy of
  /// the write described by [baseUrl]/[metodo]/[ruta]/[body] and returns null.
  /// A null result means "guardado localmente, se sincronizará".
  static Future<T?> enviarOEncolar<T>({
    required String baseUrl,
    required String metodo,
    required String ruta,
    Map<String, dynamic>? body,
    required Future<T> Function() enviar,
  }) async {
    if (!ConnectivityService.hasInternet) {
      await _encolarEscritura(baseUrl, metodo, ruta, body);
      return null;
    }
    try {
      return await enviar();
    } on SinConexionException {
      await _encolarEscritura(baseUrl, metodo, ruta, body);
      return null;
    }
  }

  /// [enviarOEncolar] for writes whose result isn't used: returns true when it
  /// was sent now, false when it was queued.
  static Future<bool> enviarOEncolarVoid({
    required String baseUrl,
    required String metodo,
    required String ruta,
    Map<String, dynamic>? body,
    required Future<void> Function() enviar,
  }) async {
    if (!ConnectivityService.hasInternet) {
      await _encolarEscritura(baseUrl, metodo, ruta, body);
      return false;
    }
    try {
      await enviar();
      return true;
    } on SinConexionException {
      await _encolarEscritura(baseUrl, metodo, ruta, body);
      return false;
    }
  }

  /// Queues a generic create/update/delete so it can be replayed later. The
  /// `dedupe` key collapses identical re-submissions while offline.
  static Future<void> _encolarEscritura(
    String baseUrl,
    String metodo,
    String ruta,
    Map<String, dynamic>? body,
  ) {
    return ColaOffline.encolar(
      OperacionPendiente(
        id: _nuevoId(),
        tipo: TipoOperacion.escritura,
        remisionId: null,
        payload: {
          'baseUrl': baseUrl,
          'metodo': metodo,
          'ruta': ruta,
          'body': ?body,
          'dedupe': '$metodo|$ruta|${body == null ? '' : jsonEncode(body)}',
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

  /// Uploads an evidencia photo, or queues it on-device when offline (or when
  /// the request fails before reaching the server). Returns true when it was
  /// uploaded now, false when it was queued to be sent later.
  static Future<bool> subirEvidencia(
    int remisionId, {
    required List<int> bytes,
    required String contentType,
  }) async {
    return _enviarOEncolar(
      TipoOperacion.evidencia,
      remisionId,
      bytes,
      contentType,
    );
  }

  /// Registers a signature, or queues it on-device when offline. Returns true
  /// when it was registered now, false when it was queued to be sent later.
  static Future<bool> registrarFirma(
    int remisionId, {
    required List<int> bytes,
    String? comentarios,
  }) async {
    return _enviarOEncolar(
      TipoOperacion.firma,
      remisionId,
      bytes,
      'image/png',
      comentarios: comentarios,
    );
  }

  /// Shared "send now, else queue" path for evidencia/firma byte uploads.
  static Future<bool> _enviarOEncolar(
    TipoOperacion tipo,
    int remisionId,
    List<int> bytes,
    String contentType, {
    String? comentarios,
  }) async {
    // If this remisión already has operations waiting, keep the new one in
    // line too so the replay happens in the order things were captured.
    final hayPendientes = ColaOffline.deRemision(remisionId).isNotEmpty;

    if (!ConnectivityService.hasInternet || hayPendientes) {
      await _encolarArchivo(
        tipo,
        remisionId,
        bytes,
        contentType,
        comentarios: comentarios,
      );
      if (ConnectivityService.hasInternet) unawaited(drenar());
      return false;
    }

    try {
      await _subirArchivoAhora(
        tipo,
        remisionId,
        bytes,
        contentType,
        comentarios: comentarios,
      );
      return true;
    } on SinConexionException {
      await _encolarArchivo(
        tipo,
        remisionId,
        bytes,
        contentType,
        comentarios: comentarios,
      );
      return false;
    }
  }

  /// Persists [bytes] to a file inside the app's documents directory and
  /// queues the upload. The file survives app restarts, so nothing is lost if
  /// the app is closed before connectivity returns.
  static Future<void> _encolarArchivo(
    TipoOperacion tipo,
    int remisionId,
    List<int> bytes,
    String contentType, {
    String? comentarios,
  }) async {
    final id = _nuevoId();
    final extension = contentType.split('/').last;
    final dir = await _dirArchivos();
    final archivo = File('${dir.path}/${tipo.name}_$id.$extension');
    await archivo.writeAsBytes(bytes, flush: true);
    await ColaOffline.encolar(
      OperacionPendiente(
        id: id,
        tipo: tipo,
        remisionId: remisionId,
        payload: {
          'ruta': archivo.path,
          'contentType': contentType,
          'comentarios': ?comentarios,
        },
        ocurridoEn: DateTime.now(),
      ),
    );
  }

  /// Does the real presigned-upload round trip and attaches the file to the
  /// remisión — shared by the online path and the offline replay.
  static Future<void> _subirArchivoAhora(
    TipoOperacion tipo,
    int remisionId,
    List<int> bytes,
    String contentType, {
    String? comentarios,
  }) async {
    final esFirma = tipo == TipoOperacion.firma;
    final carpeta = esFirma ? 'remision-firmas' : 'remision-evidencias';
    final prefijo = esFirma ? 'firma' : 'evidencia';
    final extension = contentType.split('/').last;
    final nombreArchivo =
        '${prefijo}_${remisionId}_${DateTime.now().millisecondsSinceEpoch}.$extension';
    final presigned = await OperacionesService.presignedUploadUrl(
      carpeta: carpeta,
      nombreArchivo: nombreArchivo,
      contentType: contentType,
    );
    await OperacionesService.subirArchivoPresignado(
      presigned.uploadUrl,
      bytes,
      contentType,
    );
    if (esFirma) {
      await OperacionesService.registrarFirma(
        remisionId,
        firmaDigitalUrl: presigned.publicUrl,
        comentarios: comentarios,
      );
    } else {
      await OperacionesService.agregarArchivo(
        remisionId,
        tipoArchivo: 'foto_evidencia',
        archivoUrl: presigned.publicUrl,
      );
    }
  }

  static Future<Directory> _dirArchivos() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/offline_archivos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Returns true if [op] should be removed from the queue (applied, or a
  /// permanent rejection), false if it should be retried later.
  static Future<bool> _reenviar(OperacionPendiente op) async {
    switch (op.tipo) {
      case TipoOperacion.hito:
        return _reenviarHito(op);
      case TipoOperacion.evidencia:
        return _reenviarArchivo(op, TipoOperacion.evidencia);
      case TipoOperacion.firma:
        return _reenviarArchivo(op, TipoOperacion.firma);
      case TipoOperacion.escritura:
        return _reenviarEscritura(op);
    }
  }

  /// Replays a generic queued create/update/delete by rebuilding the HTTP
  /// request from the stored service base URL, method, route and body. The
  /// backend has no idempotency, so a write whose response was lost may apply
  /// twice — accepted trade-off.
  static Future<bool> _reenviarEscritura(OperacionPendiente op) async {
    final baseUrl = op.payload['baseUrl'] as String?;
    final metodo = op.payload['metodo'] as String?;
    final ruta = op.payload['ruta'] as String?;
    if (baseUrl == null || metodo == null || ruta == null) return true;
    if (!const {'POST', 'PUT', 'PATCH', 'DELETE'}.contains(metodo)) return true;

    final body = op.payload['body'];
    final cuerpo = body == null ? null : jsonEncode(body);

    try {
      final headers = {
        ...await AuthService.authHeaders(),
        'Content-Type': 'application/json',
      };
      final uri = Uri.parse('$baseUrl$ruta');
      final Future<http.Response> peticion = switch (metodo) {
        'POST' => http.post(uri, headers: headers, body: cuerpo),
        'PUT' => http.put(uri, headers: headers, body: cuerpo),
        'PATCH' => http.patch(uri, headers: headers, body: cuerpo),
        _ => http.delete(uri, headers: headers, body: cuerpo),
      };
      final response = await peticion.timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) return true;
      return !_reintentable(response.statusCode);
    } catch (_) {
      // Couldn't reach the server (or it errored unexpectedly) — retry later.
      return false;
    }
  }

  /// Replays a queued evidencia/firma: reads the file saved on-device, uploads
  /// it and attaches it, then deletes the local copy. A missing file means the
  /// operation can't be replayed — drop it rather than getting stuck.
  static Future<bool> _reenviarArchivo(
    OperacionPendiente op,
    TipoOperacion tipo,
  ) async {
    final ruta = op.payload['ruta'] as String?;
    final contentType = op.payload['contentType'] as String? ?? 'image/jpeg';
    final remisionId = op.remisionId;
    if (ruta == null || remisionId == null) return true;
    final archivo = File(ruta);
    if (!await archivo.exists()) return true;

    try {
      final bytes = await archivo.readAsBytes();
      await _subirArchivoAhora(
        tipo,
        remisionId,
        bytes,
        contentType,
        comentarios: op.payload['comentarios'] as String?,
      );
      await _borrarArchivo(archivo);
      return true;
    } on SinConexionException {
      return false; // still offline — retry later, keep the file
    } on AuthException catch (e) {
      // A permanent rejection (e.g. the remisión no longer accepts it) is
      // dropped along with its file; transient errors stay queued.
      final borrar = !_reintentable(e.statusCode);
      if (borrar) await _borrarArchivo(archivo);
      return borrar;
    }
  }

  static Future<void> _borrarArchivo(File archivo) async {
    try {
      await archivo.delete();
    } catch (_) {
      // Best-effort cleanup; a leftover file is harmless.
    }
  }

  static Future<bool> _reenviarHito(OperacionPendiente op) async {
    final evento = op.payload['evento'] as String?;
    if (evento == null) return true;
    final remisionId = op.remisionId;
    if (remisionId == null) return true;
    final metros = (op.payload['metrosBombeados'] as num?)?.toDouble();

    // Reconcile first: if the server already has this hito (its response was
    // lost the first time), don't send it again.
    try {
      final detalle = await OperacionesService.remisionDetalle(remisionId);
      if (_hitoYaAplicado(detalle, evento)) return true;
    } on SinConexionException {
      return false; // still offline — retry later
    } on AuthException {
      // Couldn't read the current state (e.g. 404); fall through and try to
      // send the hito anyway.
    }

    try {
      await OperacionesService.avanzarHito(
        remisionId,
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
