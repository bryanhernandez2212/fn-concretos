import 'dart:convert';
import '../auth/auth_service.dart';
import '../config/api_config.dart';
import '../config/http_client.dart' as http;
import '../offline/sincronizador_offline.dart';
import 'diseno_mezcla.dart';
import 'humedad_agregado.dart';

String _fechaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Talks to `operaciones-service` for the Laboratorio role:
/// - `/disenos-mezcla` (GET, POST, PUT, PATCH `/validar`, GET `/historial`)
/// - `/humedades-agregados` (GET, POST)
///
/// Programación (read-only) reuses `JefePlantaService.programacion` +
/// `JefePlantaService.contexto` + `JefePlantaService.dosificadores`.
class LaboratorioService {
  LaboratorioService._();

  static const _baseUrl = ApiConfig.operaciones;
  static const _timeout = Duration(seconds: 20);

  // -------------------------------------------------------------------------
  // Diseños de mezcla (recetas)
  // -------------------------------------------------------------------------

  static Future<List<DisenoMezcla>> disenosMezcla({
    int? productoId,
    int? plantaId,
    String? estatus,
  }) async {
    final params = <String, String>{
      'productoId': ?productoId?.toString(),
      'plantaId': ?plantaId?.toString(),
      'estatus': ?estatus,
    };
    final query = Uri(queryParameters: params).query;
    final data = await _get('/disenos-mezcla${query.isEmpty ? '' : '?$query'}');
    return (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(DisenoMezcla.fromJson)
        .toList()
      ..sort((a, b) => b.id.compareTo(a.id));
  }

  static Future<DisenoMezcla> disenoMezcla(int id) async {
    final data = await _get('/disenos-mezcla/$id');
    return DisenoMezcla.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<DisenoMezclaHistorial>> historialDiseno(int id) async {
    final data = await _get('/disenos-mezcla/$id/historial');
    return (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(DisenoMezclaHistorial.fromJson)
        .toList();
  }

  static Future<DisenoMezcla?> crearDiseno({
    required int productoId,
    required int plantaId,
    double? cementoKgM3,
    double? arenaKgM3,
    double? gravaKgM3,
    double? gravillaKgM3,
    double? polvoKgM3,
    double? aguaLtM3,
    double? fibraKgM3,
    double? impermeabilizanteLtM3,
    List<AditivoDiseno> aditivos = const [],
  }) {
    final body = _disenoBody(
      productoId: productoId,
      plantaId: plantaId,
      cementoKgM3: cementoKgM3,
      arenaKgM3: arenaKgM3,
      gravaKgM3: gravaKgM3,
      gravillaKgM3: gravillaKgM3,
      polvoKgM3: polvoKgM3,
      aguaLtM3: aguaLtM3,
      fibraKgM3: fibraKgM3,
      impermeabilizanteLtM3: impermeabilizanteLtM3,
      aditivos: aditivos,
    );
    return SincronizadorOffline.enviarOEncolar<DisenoMezcla>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/disenos-mezcla',
      body: body,
      enviar: () async {
        final data = await _send('POST', '/disenos-mezcla', body);
        return DisenoMezcla.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  static Future<DisenoMezcla?> actualizarDiseno(
    int id, {
    required int productoId,
    required int plantaId,
    double? cementoKgM3,
    double? arenaKgM3,
    double? gravaKgM3,
    double? gravillaKgM3,
    double? polvoKgM3,
    double? aguaLtM3,
    double? fibraKgM3,
    double? impermeabilizanteLtM3,
    List<AditivoDiseno> aditivos = const [],
  }) {
    final body = _disenoBody(
      productoId: productoId,
      plantaId: plantaId,
      cementoKgM3: cementoKgM3,
      arenaKgM3: arenaKgM3,
      gravaKgM3: gravaKgM3,
      gravillaKgM3: gravillaKgM3,
      polvoKgM3: polvoKgM3,
      aguaLtM3: aguaLtM3,
      fibraKgM3: fibraKgM3,
      impermeabilizanteLtM3: impermeabilizanteLtM3,
      aditivos: aditivos,
    );
    return SincronizadorOffline.enviarOEncolar<DisenoMezcla>(
      baseUrl: _baseUrl,
      metodo: 'PUT',
      ruta: '/disenos-mezcla/$id',
      body: body,
      enviar: () async {
        final data = await _send('PUT', '/disenos-mezcla/$id', body);
        return DisenoMezcla.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  static Future<DisenoMezcla?> validarDiseno(int id) {
    return SincronizadorOffline.enviarOEncolar<DisenoMezcla>(
      baseUrl: _baseUrl,
      metodo: 'PATCH',
      ruta: '/disenos-mezcla/$id/validar',
      body: null,
      enviar: () async {
        final data = await _send('PATCH', '/disenos-mezcla/$id/validar');
        return DisenoMezcla.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  static Map<String, dynamic> _disenoBody({
    required int productoId,
    required int plantaId,
    double? cementoKgM3,
    double? arenaKgM3,
    double? gravaKgM3,
    double? gravillaKgM3,
    double? polvoKgM3,
    double? aguaLtM3,
    double? fibraKgM3,
    double? impermeabilizanteLtM3,
    required List<AditivoDiseno> aditivos,
  }) {
    return {
      'productoId': productoId,
      'plantaId': plantaId,
      'cementoKgM3': ?cementoKgM3,
      'arenaKgM3': ?arenaKgM3,
      'gravaKgM3': ?gravaKgM3,
      'gravillaKgM3': ?gravillaKgM3,
      'polvoKgM3': ?polvoKgM3,
      'aguaLtM3': ?aguaLtM3,
      'fibraKgM3': ?fibraKgM3,
      'impermeabilizanteLtM3': ?impermeabilizanteLtM3,
      if (aditivos.isNotEmpty)
        'aditivos': aditivos.map((a) => a.toRequestJson()).toList(),
    };
  }

  // -------------------------------------------------------------------------
  // Humedades de agregados
  // -------------------------------------------------------------------------

  static Future<List<HumedadAgregado>> humedades({
    required int plantaId,
    required DateTime fecha,
  }) async {
    final query = Uri(
      queryParameters: {
        'plantaId': plantaId.toString(),
        'fecha': _fechaIso(fecha),
      },
    ).query;
    final data = await _get('/humedades-agregados?$query');
    return (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(HumedadAgregado.fromJson)
        .toList()
      ..sort((a, b) => b.id.compareTo(a.id));
  }

  static Future<HumedadAgregado?> registrarHumedad({
    required int plantaId,
    required DateTime fecha,
    String? hora,
    required String material,
    required double porcentajeHumedad,
    int? vigenciaHoras,
    bool recetaAjustada = false,
    String? motivoAjuste,
    bool dosificacionEnterada = false,
  }) {
    final body = <String, dynamic>{
      'plantaId': plantaId,
      'fecha': _fechaIso(fecha),
      if (hora != null && hora.trim().isNotEmpty) 'hora': hora.trim(),
      'material': material.trim(),
      'porcentajeHumedad': porcentajeHumedad,
      'vigenciaHoras': ?vigenciaHoras,
      'recetaAjustada': recetaAjustada,
      if (motivoAjuste != null && motivoAjuste.trim().isNotEmpty)
        'motivoAjuste': motivoAjuste.trim(),
      'dosificacionEnterada': dosificacionEnterada,
    };
    return SincronizadorOffline.enviarOEncolar<HumedadAgregado>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/humedades-agregados',
      body: body,
      enviar: () async {
        final data = await _send('POST', '/humedades-agregados', body);
        return HumedadAgregado.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  // -------------------------------------------------------------------------
  // HTTP helpers
  // -------------------------------------------------------------------------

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

  static Future<dynamic> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final headers = await AuthService.authHeaders();
    final uri = Uri.parse('$_baseUrl$path');
    final allHeaders = {
      ...headers,
      if (body != null) 'Content-Type': 'application/json',
    };
    final encoded = body == null ? null : jsonEncode(body);
    final http.Response response;
    try {
      response = await switch (method) {
        'POST' => http.post(uri, headers: allHeaders, body: encoded),
        'PUT' => http.put(uri, headers: allHeaders, body: encoded),
        'PATCH' => http.patch(uri, headers: allHeaders, body: encoded),
        _ => throw ArgumentError('Unsupported method: $method'),
      }.timeout(_timeout);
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
      final message = data is Map<String, dynamic>
          ? data['message'] as String?
          : null;
      throw AuthException(message ?? 'Ocurrió un error inesperado');
    }
    return data;
  }
}
