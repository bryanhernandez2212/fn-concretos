import 'dart:convert';
import '../config/http_client.dart' as http;
import '../auth/auth_service.dart';
import '../config/api_config.dart';
import '../offline/sincronizador_offline.dart';
import '../comercial/pedido.dart';
import 'asesor.dart';
import 'cotizaciones/cotizacion.dart';
import 'solicitudes_diseno/solicitud_diseno.dart';
import 'visitas/visita.dart';

/// Granular permission names (as returned in `/auth/me`'s `permisos`) that
/// gate the Asesor Comercial screens — same reasoning as
/// `comercial_service.dart`'s `permisoAutorizarCredito`: checked instead of
/// `AuthService.rol` so access follows the backend's permission catalog
/// rather than a hardcoded role name. `permisoAdministrarAgenda` is kept
/// even though this app dropped its Agenda tab (there was nothing to do
/// there — no screen ever created an `AgendaActividad`, only listed/marked
/// existing ones) — `auth/login/login_screen.dart`'s `destinationForSession()`
/// still routes on it to decide this role gets a mobile shell at all, since
/// that's the backend's permission name for the role, not tied to any one
/// screen inside it.
const permisoAdministrarAgenda = 'agenda.administrar';
const permisoAplicarDescuentoEspecial = 'cotizaciones.aplicar_descuento_especial';
const permisoAdministrarPreciosCatalogo = 'catalogo.precios.administrar';

/// Talks to the real fnconcretos `comercial` sandbox (same base URL as
/// `comercial/comercial_service.dart`) for the Asesor Comercial role's own
/// entities: asesores, visitas, cotizaciones, solicitudes de diseño. Reuses
/// [AuthService.authHeaders] for the bearer token; this app has no
/// state-management package, so results are returned directly rather than
/// cached anywhere.
class AsesorComercialService {
  static const _baseUrl = ApiConfig.comercial;
  static const _timeout = Duration(seconds: 20);

  /// Resolves the logged-in advisor's own `Asesor` row via `GET
  /// /asesores/me`, which answers off the bearer token itself. A 404 means
  /// this account has no asesor linked — returned as `null` rather than an
  /// error, since that's an expected answer (e.g. the Comisiones tab hides
  /// itself on it), not a failure. Any other error still throws.
  static Future<Asesor?> miAsesor() async {
    final headers = await AuthService.authHeaders();
    final http.Response response;
    try {
      response = await http
          .get(Uri.parse('$_baseUrl/asesores/me'), headers: headers)
          .timeout(_timeout);
    } catch (_) {
      throw SinConexionException();
    }
    if (response.statusCode == 404) return null;
    return Asesor.fromJson(_handleResponse(response) as Map<String, dynamic>);
  }

  static Future<List<Visita>> visitasDelDia({required int asesorId, required DateTime fecha}) async {
    final data = await _get('/visitas?asesorId=$asesorId&fecha=${_fechaSolo(fecha)}');
    return (data as List<dynamic>).map((e) => Visita.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<ResumenVisitas> resumenVisitasDelDia({required int asesorId, required DateTime fecha}) async {
    final data = await _get('/visitas/resumen-dia?asesorId=$asesorId&fecha=${_fechaSolo(fecha)}');
    return ResumenVisitas.fromJson(data as Map<String, dynamic>);
  }

  /// `POST /visitas` — "Asignar una visita a obra a un asesor". This app has
  /// no other way to schedule a visita (`visitasDelDia` only ever lists ones
  /// that already exist), so this backs `VisitaFormScreen`, reached right
  /// after registering a new Obra — the advisor's next step is usually to
  /// log the visita they're already standing at that site for.
  static Future<Visita?> crearVisita({
    required int asesorId,
    required int obraId,
    required int clienteId,
    required DateTime fechaVisita,
    int? zonaId,
    String? contactoNombre,
    String? contactoTelefono,
    double? volumenAproximado,
  }) {
    final body = {
      'asesorId': asesorId,
      'obraId': obraId,
      'clienteId': clienteId,
      'fechaVisita': _fechaSolo(fechaVisita),
      if (zonaId != null) 'zonaId': zonaId,
      if (contactoNombre != null && contactoNombre.isNotEmpty) 'contactoNombre': contactoNombre,
      if (contactoTelefono != null && contactoTelefono.isNotEmpty) 'contactoTelefono': contactoTelefono,
      if (volumenAproximado != null) 'volumenAproximado': volumenAproximado,
    };
    return SincronizadorOffline.enviarOEncolar<Visita>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/visitas',
      body: body,
      enviar: () async {
        final data = await _post('/visitas', body);
        return Visita.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// Registers a geolocated check-in for a visita. No permission requirement
  /// is documented for this beyond being logged in as the assigned asesor —
  /// unlike `OperacionesService`'s `remisiones.operar` gate, there's no
  /// analogous permission for visitas in the Asesor Comercial permission set.
  static Future<Visita?> checkin(
    int visitaId, {
    required double latitud,
    required double longitud,
    String? fotoEvidenciaUrl,
    String? contactoNombre,
    String? contactoTelefono,
    String? metodoCheckin,
  }) {
    final body = {
      'latitud': latitud,
      'longitud': longitud,
      if (fotoEvidenciaUrl != null) 'fotoEvidenciaUrl': fotoEvidenciaUrl,
      if (contactoNombre != null && contactoNombre.isNotEmpty) 'contactoNombre': contactoNombre,
      if (contactoTelefono != null && contactoTelefono.isNotEmpty) 'contactoTelefono': contactoTelefono,
      if (metodoCheckin != null) 'metodoCheckin': metodoCheckin,
    };
    return SincronizadorOffline.enviarOEncolar<Visita>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/visitas/$visitaId/checkin',
      body: body,
      enviar: () async {
        final data = await _post('/visitas/$visitaId/checkin', body);
        return Visita.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// `GET /cotizaciones` has no `asesorId` filter, so this fetches by
  /// `estatus` (optional) and narrows client-side to [asesorId] — same
  /// "fetch broad, filter client-side" idiom as
  /// `OperacionesService.remisionesEnRuta`.
  static Future<List<Cotizacion>> misCotizaciones({required int asesorId, String? estatus}) async {
    final query = estatus == null ? '' : '?estatus=$estatus';
    final data = await _get('/cotizaciones$query');
    return (data as List<dynamic>)
        .map((e) => Cotizacion.fromJson(e as Map<String, dynamic>))
        .where((c) => c.asesorId == asesorId)
        .toList();
  }

  /// `GET /pedidos?asesorId=` — unlike `/cotizaciones`, pedidos do filter
  /// by asesor server-side. The result is also checked here, so another
  /// asesor's pedido never shows up even if the backend stops honoring the
  /// param (unknown params are ignored silently). A row that carries no
  /// `asesorId` can't be checked and is kept.
  static Future<List<Pedido>> misPedidos({required int asesorId, String? estatusGeneral}) async {
    final params = {
      'asesorId': '$asesorId',
      if (estatusGeneral != null) 'estatusGeneral': estatusGeneral,
    };
    final data = await _get('/pedidos?${Uri(queryParameters: params).query}');
    return (data as List<dynamic>)
        .map((e) => Pedido.fromJson(e as Map<String, dynamic>))
        .where((p) => p.asesorId == null || p.asesorId == asesorId)
        .toList();
  }

  static Future<Cotizacion> obtenerCotizacion(int id) async {
    final data = await _get('/cotizaciones/$id');
    return Cotizacion.fromJson(data as Map<String, dynamic>);
  }

  /// `porcentajeDescuento` can be sent by anyone up to the backend's own
  /// limit per forma de pago — only exceeding that limit requires
  /// [permisoAplicarDescuentoEspecial], enforced server-side (this method
  /// doesn't gate on it). `CotizacionRequest` requires `clienteId` and
  /// `plantaId`, plus at least one entry in `productos` — a
  /// Cotizacion is no longer a single product/volumen/precio in this
  /// backend's schema.
  static Future<Cotizacion?> crearCotizacion({
    required int clienteId,
    required int plantaId,
    required List<CotizacionItem> productos,
    int? obraId,
    int? contactoId,
    int? asesorId,
    String? tipoServicio,
    DateTime? fechaSuministroEstimada,
    String? horarioEntrega,
    int? elementoConstructivoId,
    String? formaPago,
    bool? requiereFactura,
    double? porcentajeDescuento,
    String? observaciones,
  }) {
    final body = _cotizacionBody(
      clienteId: clienteId,
      plantaId: plantaId,
      productos: productos,
      obraId: obraId,
      contactoId: contactoId,
      asesorId: asesorId,
      tipoServicio: tipoServicio,
      fechaSuministroEstimada: fechaSuministroEstimada,
      horarioEntrega: horarioEntrega,
      elementoConstructivoId: elementoConstructivoId,
      formaPago: formaPago,
      requiereFactura: requiereFactura,
      porcentajeDescuento: porcentajeDescuento,
      observaciones: observaciones,
    );
    return SincronizadorOffline.enviarOEncolar<Cotizacion>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/cotizaciones',
      body: body,
      enviar: () async {
        final data = await _post('/cotizaciones', body);
        return Cotizacion.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// `PUT /cotizaciones/{id}` — "solo mientras no esté convertida a pedido".
  /// Same `CotizacionRequest` body as [crearCotizacion]; the backend replaces
  /// the whole cotización (including its `productos`), there's no partial
  /// PATCH for this, same as `AdministracionService.actualizarFotoPerfil`.
  static Future<Cotizacion?> actualizarCotizacion(
    int id, {
    required int clienteId,
    required int plantaId,
    required List<CotizacionItem> productos,
    int? obraId,
    int? contactoId,
    int? asesorId,
    String? tipoServicio,
    DateTime? fechaSuministroEstimada,
    String? horarioEntrega,
    int? elementoConstructivoId,
    String? formaPago,
    bool? requiereFactura,
    double? porcentajeDescuento,
    String? observaciones,
  }) {
    final body = _cotizacionBody(
      clienteId: clienteId,
      plantaId: plantaId,
      productos: productos,
      obraId: obraId,
      contactoId: contactoId,
      asesorId: asesorId,
      tipoServicio: tipoServicio,
      fechaSuministroEstimada: fechaSuministroEstimada,
      horarioEntrega: horarioEntrega,
      elementoConstructivoId: elementoConstructivoId,
      formaPago: formaPago,
      requiereFactura: requiereFactura,
      porcentajeDescuento: porcentajeDescuento,
      observaciones: observaciones,
    );
    return SincronizadorOffline.enviarOEncolar<Cotizacion>(
      baseUrl: _baseUrl,
      metodo: 'PUT',
      ruta: '/cotizaciones/$id',
      body: body,
      enviar: () async {
        final data = await _put('/cotizaciones/$id', body);
        return Cotizacion.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  static Map<String, dynamic> _cotizacionBody({
    required int clienteId,
    required int plantaId,
    required List<CotizacionItem> productos,
    int? obraId,
    int? contactoId,
    int? asesorId,
    String? tipoServicio,
    DateTime? fechaSuministroEstimada,
    String? horarioEntrega,
    int? elementoConstructivoId,
    String? formaPago,
    bool? requiereFactura,
    double? porcentajeDescuento,
    String? observaciones,
  }) {
    return {
      'clienteId': clienteId,
      'plantaId': plantaId,
      'productos': productos.map((p) => p.toJson()).toList(),
      if (obraId != null) 'obraId': obraId,
      if (contactoId != null) 'contactoId': contactoId,
      if (asesorId != null) 'asesorId': asesorId,
      if (tipoServicio != null) 'tipoServicio': tipoServicio,
      if (fechaSuministroEstimada != null) 'fechaSuministroEstimada': _fechaSolo(fechaSuministroEstimada),
      if (horarioEntrega != null) 'horarioEntrega': horarioEntrega,
      if (elementoConstructivoId != null) 'elementoConstructivoId': elementoConstructivoId,
      if (formaPago != null) 'formaPago': formaPago,
      if (requiereFactura != null) 'requiereFactura': requiereFactura,
      if (porcentajeDescuento != null) 'porcentajeDescuento': porcentajeDescuento,
      if (observaciones != null && observaciones!.isNotEmpty) 'observaciones': observaciones,
    };
  }

  /// `estatus` is `'negociacion'`, `'listo'`, or `'cancelada'` — `'convertida'`
  /// is set server-side by [convertirAPedido], not settable directly.
  static Future<bool> actualizarEstatusCotizacion(int id, {required String estatus}) {
    final body = {'estatus': estatus};
    return SincronizadorOffline.enviarOEncolarVoid(
      baseUrl: _baseUrl,
      metodo: 'PATCH',
      ruta: '/cotizaciones/$id/estatus',
      body: body,
      enviar: () => _patch('/cotizaciones/$id/estatus', body),
    );
  }

  static Future<Cotizacion?> duplicarCotizacion(int id) {
    const body = <String, dynamic>{};
    return SincronizadorOffline.enviarOEncolar<Cotizacion>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/cotizaciones/$id/duplicar',
      body: body,
      enviar: () async {
        final data = await _post('/cotizaciones/$id/duplicar', body);
        return Cotizacion.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// Converts a `listo` cotización into a real Pedido — the response shares
  /// `Pedido`'s field names (`volumenSolicitadoM3`, `estatusGeneral`, etc.),
  /// so it's parsed with the same DTO Dirección's screens use rather than a
  /// new one.
  static Future<Pedido?> convertirAPedido(
    int cotizacionId, {
    required DateTime fechaProgramada,
    required String condicionPago,
    int? diasCredito,
  }) {
    final body = {
      'fechaProgramada': _fechaSolo(fechaProgramada),
      'condicionPago': condicionPago,
      if (diasCredito != null) 'diasCredito': diasCredito,
    };
    return SincronizadorOffline.enviarOEncolar<Pedido>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/cotizaciones/$cotizacionId/convertir-pedido',
      body: body,
      enviar: () async {
        final data = await _post('/cotizaciones/$cotizacionId/convertir-pedido', body);
        return Pedido.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// `POST /cotizaciones/{id}/enviar-whatsapp` — Notifies the client via
  /// WhatsApp (approved template 'cotizacion_lista') that their quotation is
  /// ready, with a link to the public cotización page.
  static Future<Map<String, dynamic>?> enviarWhatsApp(int cotizacionId) {
    const body = <String, dynamic>{};
    return SincronizadorOffline.enviarOEncolar<Map<String, dynamic>>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/cotizaciones/$cotizacionId/enviar-whatsapp',
      body: body,
      enviar: () async {
        final data = await _post('/cotizaciones/$cotizacionId/enviar-whatsapp', body);
        return data as Map<String, dynamic>;
      },
    );
  }

  /// Creates a special mix-design request ahead of quoting. Resolving
  /// viabilidad is a laboratorio-side action (`PATCH .../viabilidad`), out
  /// of scope for this role.
  static Future<SolicitudDiseno?> crearSolicitudDiseno({
    required int clienteId,
    int? obraId,
    String? productoSolicitado,
    String? revenimiento,
    String? tamanoAgregado,
    String? caracteristicaEspecial,
    String? aditivosRequeridos,
    DateTime? fechaDeseada,
    DateTime? fechaLimiteRespuesta,
    String? insumosRequeridos,
    String? evidenciaUrl,
  }) {
    final body = {
      'clienteId': clienteId,
      if (obraId != null) 'obraId': obraId,
      if (productoSolicitado != null) 'productoSolicitado': productoSolicitado,
      if (revenimiento != null) 'revenimiento': revenimiento,
      if (tamanoAgregado != null) 'tamanoAgregado': tamanoAgregado,
      if (caracteristicaEspecial != null) 'caracteristicaEspecial': caracteristicaEspecial,
      if (aditivosRequeridos != null) 'aditivosRequeridos': aditivosRequeridos,
      if (fechaDeseada != null) 'fechaDeseada': _fechaSolo(fechaDeseada),
      if (fechaLimiteRespuesta != null) 'fechaLimiteRespuesta': _fechaSolo(fechaLimiteRespuesta),
      if (insumosRequeridos != null) 'insumosRequeridos': insumosRequeridos,
      if (evidenciaUrl != null) 'evidenciaUrl': evidenciaUrl,
    };
    return SincronizadorOffline.enviarOEncolar<SolicitudDiseno>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/solicitudes-diseno',
      body: body,
      enviar: () async {
        final data = await _post('/solicitudes-diseno', body);
        return SolicitudDiseno.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  static Future<List<SolicitudDiseno>> solicitudesDiseno({String? estatus}) async {
    final query = estatus == null ? '' : '?estatus=$estatus';
    final data = await _get('/solicitudes-diseno$query');
    return (data as List<dynamic>).map((e) => SolicitudDiseno.fromJson(e as Map<String, dynamic>)).toList();
  }

  static String _fechaSolo(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
  }

  static Future<dynamic> _get(String path) async {
    final headers = await AuthService.authHeaders();
    final http.Response response;
    try {
      response = await http
          .get(Uri.parse('$_baseUrl$path'), headers: headers)
          .timeout(_timeout);
    } catch (_) {
      throw SinConexionException();
    }
    return _handleResponse(response);
  }

  static Future<dynamic> _post(String path, Map<String, dynamic> body) async {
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

  static Future<dynamic> _put(String path, Map<String, dynamic> body) async {
    final headers = await AuthService.authHeaders();
    final http.Response response;
    try {
      response = await http
          .put(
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

  static Future<dynamic> _patch(String path, Map<String, dynamic> body) async {
    final headers = await AuthService.authHeaders();
    final http.Response response;
    try {
      response = await http
          .patch(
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
      final message = data is Map<String, dynamic> ? data['message'] as String? : null;
      throw AuthException(message ?? 'Ocurrió un error inesperado');
    }
    return data;
  }
}
