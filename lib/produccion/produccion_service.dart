import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../config/http_client.dart' as http;
import '../auth/auth_service.dart';
import '../config/api_config.dart';
import '../offline/sincronizador_offline.dart';
import '../operaciones/remision_tracking.dart';
import 'informe_pesadora/informe_pesadora_receta.dart';

/// Permission guarding `POST /remisiones/{id}/informe-pesadora`.
/// Held by the Produccion role.
const permisoRegistrarPesaje = 'remisiones.registrar_pesaje';

/// Service for the Produccion role — informe pesadora and listing the
/// day's remisiones whose pesaje is pending.
///
/// Uses the same HTTP client and auth pattern as `OperacionesService`.
class ProduccionService {
  static const _baseUrl = ApiConfig.operaciones;
  static const _timeout = Duration(seconds: 20);

  /// Remisiones cuyo pesaje está pendiente hoy.
  /// `GET /remisiones?estatus=cargando_planta` — the plant-wide list of
  /// remisiones currently being loaded; Produccion captures the pesaje
  /// while the olla is at the loading bay.
  static Future<List<RemisionResumen>> remisionesPendientesPesaje() async {
    final data = await _get('/remisiones?estatus=cargando_planta');
    return (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(RemisionResumen.fromJson)
        .toList();
  }

  /// Fetches the theoretical (humidity-adjusted) recipe for a remisión.
  /// Used as a reference label — NEVER preloaded into the capture fields.
  /// Returns null on 404 (remisión has no design mix) or on any error
  /// (best-effort: the form still works without it).
  static Future<InformePesadoraReceta?> recetaAjusteHumedad(
    int remisionId,
  ) async {
    try {
      final data = await _get('/remisiones/$remisionId/receta-ajuste-humedad');
      if (data == null) return null;
      return InformePesadoraReceta.fromJson(data as Map<String, dynamic>);
    } catch (e) {
      debugPrint('ProduccionService.recetaAjusteHumedad: $e');
      return null;
    }
  }

  /// Registers the weighing report (informe pesadora) for a remisión.
  /// `POST /remisiones/{id}/informe-pesadora`.
  ///
  /// The caller is responsible for summing each material's cargas before
  /// passing the totals — the backend knows nothing about individual loads.
  /// `ajustadoManualmente` is always true: every capture via this form is
  /// a real manual read, never an automated or theoretical value.
  static Future<bool> registrarInformePesadora(
    int remisionId, {
    int? disenoMezclaId,
    required double cementoKg,
    required double arenaKg,
    required double gravaKg,
    double? gravillaKg,
    double? polvoKg,
    required double aguaLt,
    // Legacy single-aditivo bucket — only when the recipe has no named
    // additives (i.e. `aditivos` is empty).
    double? aditivoLt,
    // Named additives — only when the recipe has named additives.
    List<Map<String, dynamic>>? aditivos,
    required double aceleranteLt,
    double? retardanteLt,
    double? fibraKg,
    required String fraguado,
    required String tma,
  }) {
    final body = <String, dynamic>{
      if (disenoMezclaId != null) 'disenoMezclaId': disenoMezclaId,
      'cementoKg': cementoKg,
      'arenaKg': arenaKg,
      'gravaKg': gravaKg,
      if (gravillaKg != null) 'gravillaKg': gravillaKg,
      if (polvoKg != null) 'polvoKg': polvoKg,
      'aguaLt': aguaLt,
      if (aditivoLt != null && (aditivos == null || aditivos.isEmpty))
        'aditivoLt': aditivoLt,
      if (aditivos != null && aditivos.isNotEmpty) 'aditivos': aditivos,
      'aceleranteLt': aceleranteLt,
      if (retardanteLt != null) 'retardanteLt': retardanteLt,
      if (fibraKg != null) 'fibraKg': fibraKg,
      'fraguado': fraguado,
      'tma': tma,
      'ajustadoManualmente': true,
    };
    return SincronizadorOffline.enviarOEncolarVoid(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/remisiones/$remisionId/informe-pesadora',
      body: body,
      enviar: () async {
        await _post('/remisiones/$remisionId/informe-pesadora', body);
      },
    );
  }

  static Future<dynamic> _get(String path) async {
    final headers = await AuthService.authHeaders();
    final http.Response response;
    try {
      response = await http
          .get(Uri.parse('$_baseUrl$path'), headers: headers)
          .timeout(_timeout);
    } catch (_) {
      throw AuthException('No se pudo conectar con el servidor');
    }
    return _handleResponse(response);
  }

  static Future<dynamic> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final headers = await AuthService.authHeaders();
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } catch (_) {
      throw SinConexionException();
    }
    return _handleResponse(response);
  }

  static dynamic _handleResponse(http.Response response) {
    dynamic data;
    if (response.body.isNotEmpty) {
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AuthException('Respuesta inesperada del servidor');
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message =
          data is Map<String, dynamic> ? data['message'] as String? : null;
      throw AuthException(message ?? 'Ocurrió un error inesperado');
    }
    return data;
  }
}
