import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../config/http_client.dart' as http;
import '../auth/auth_service.dart';
import '../config/api_config.dart';
import '../offline/sincronizador_offline.dart';
import 'evidencia.dart';
import 'orden_trabajo_bombeo.dart';
import 'produccion.dart';
import 'remision_tracking.dart';
import 'vehiculo.dart';

/// Permission required by `POST /remisiones/{id}/gps` and
/// `PATCH /remisiones/{id}/hitos` — held by field-operator roles, checked
/// before `RouteNavigationScreen` bothers posting a position.
const permisoOperarRemisiones = 'remisiones.operar';

/// Permission required by `POST /vehiculos/{vehiculoId}/pendientes` — held
/// by field-operator roles, checked before `VehiclePendingScreen` lets the
/// driver submit.
const permisoReportarPendienteVehiculo = 'vehiculos.reportar_pendiente';

/// Talks to the real fnconcretos `operaciones` sandbox (see its
/// `/v3/api-docs`) — remisiones y su rastreo GPS. Reuses
/// [AuthService.authHeaders] for the bearer token; this app has no
/// state-management package, so results are returned directly rather than
/// cached anywhere.
class OperacionesService {
  static const _baseUrl = ApiConfig.operaciones;
  // Requests had no timeout at all, so a flaky connection (common in the
  // field, e.g. uploading evidencia from a job site) could hang seemingly
  // forever with just a spinner instead of failing predictably so the
  // driver could retry.
  static const _timeout = Duration(seconds: 20);

  static Future<List<RemisionResumen>> remisionesPorPedido(int pedidoId) async {
    final data = await _get('/remisiones?pedidoId=$pedidoId');
    return _listaDe(data, RemisionResumen.fromJson);
  }

  /// Every remisión where [conductorBombaId] (an idEmpleado) is the
  /// assigned Operador de Bomba — `GET /remisiones?conductorBombaId=`. Not
  /// date-scoped; callers narrow it themselves.
  static Future<List<RemisionResumen>> remisionesPorConductorBomba(int conductorBombaId) async {
    final data = await _get('/remisiones?conductorBombaId=$conductorBombaId');
    return _listaDe(data, RemisionResumen.fromJson);
  }

  static Future<RutaRemision> rutaRemision(int remisionId) async {
    final data = await _get('/remisiones/$remisionId/ruta');
    return RutaRemision.fromJson(data as Map<String, dynamic>);
  }

  /// Every remisión currently out of the plant and not yet finished, across
  /// all pedidos — for Dirección's consolidated "todas las rutas" map.
  /// `GET /remisiones` takes no filter at all here (both `pedidoId` and
  /// `estatus` are optional per the OpenAPI schema, same as the unfiltered
  /// fleet-wide [vehiculos] call below), so this fetches everything and
  /// narrows client-side to the statuses that mean "on the road right now".
  static Future<List<RemisionResumen>> remisionesEnRuta() async {
    const enRuta = {
      'salio_planta',
      'en_camino',
      'proximo_llegar',
      'en_obra',
      'descargando',
    };
    final data = await _get('/remisiones');
    return (data as List<dynamic>)
        .map((e) => RemisionResumen.fromJson(e as Map<String, dynamic>))
        .where((r) => enRuta.contains(r.estatus))
        .toList();
  }

  /// `fecha` is `yyyy-MM-dd`. Plant-wide — not scoped to any one conductor —
  /// so callers must cross-reference [asignacionesPorPedido] to know which
  /// of these are actually theirs (see `deliveries/entregas_service.dart`).
  static Future<List<ProgramacionProduccion>> programacionDelDia(
    String fecha,
  ) async {
    final data = await _get('/programacion-produccion?fecha=$fecha');
    return _listaDe(data, ProgramacionProduccion.fromJson);
  }

  /// Read-only lookup of previa/programación rows via `GET
  /// /programacion-produccion`, optionally narrowed by `pedidoId`,
  /// `cotizacionId` or `estatus`. With no filter it returns every row (the
  /// multi-fecha view the asesor's Programación tab narrows client-side).
  static Future<List<ProgramacionFila>> programacionesDe({
    int? pedidoId,
    int? cotizacionId,
    String? estatus,
  }) async {
    final params = {
      'pedidoId': ?pedidoId?.toString(),
      'cotizacionId': ?cotizacionId?.toString(),
      'estatus': ?estatus,
    };
    final query = Uri(queryParameters: params).query;
    final data = await _get(
      '/programacion-produccion${query.isEmpty ? '' : '?$query'}',
    );
    return (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(ProgramacionFila.fromJson)
        .toList();
  }

  static Future<List<AsignacionResumen>> asignacionesPorPedido(
    int pedidoId,
  ) async {
    final data = await _get('/asignaciones?pedidoId=$pedidoId');
    return (data as List<dynamic>)
        .map((e) => AsignacionResumen.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Reports the olla/bomba's current position while en route. Requires
  /// [permisoOperarRemisiones]. Only sent from the phone when the unit's
  /// `origenGps` is `app_movil` — Samsara-tracked units get their positions
  /// registered by the backend itself (see `rastreo_gps.dart`).
  static Future<bool> enviarPosicion(
    int remisionId, {
    required double latitud,
    required double longitud,
    int? vehiculoId,
  }) {
    final body = {
      'latitud': latitud,
      'longitud': longitud,
      if (vehiculoId != null) 'vehiculoId': vehiculoId,
    };
    return SincronizadorOffline.enviarOEncolarVoid(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/remisiones/$remisionId/gps',
      body: body,
      enviar: () => _post('/remisiones/$remisionId/gps', body),
    );
  }

  /// Full remisión detail — `estatus` plus the `hora*` hito timestamps
  /// `DeliveryDetailScreen` displays. Reuses [RemisionResumen] rather than a
  /// new DTO for the RemisionResponse fields still unused here (resistencia,
  /// revenimiento, metrosCargados, etc).
  static Future<RemisionResumen> remisionDetalle(int id) async {
    final data = await _get('/remisiones/$id');
    debugPrint('OperacionesService.remisionDetalle raw: ${jsonEncode(data)}'); // TEMP debug
    return RemisionResumen.fromJson(data as Map<String, dynamic>);
  }

  /// Advances a remisión to its next hito (`evento`, one of
  /// [HitoEntrega.backendValue]). Requires [permisoOperarRemisiones]. Returns
  /// the updated remisión from the response — the source of truth (new
  /// `estatus` and whichever `hora*` timestamp the backend just stamped),
  /// not an optimistic local guess.
  ///
  /// [metrosBombeados] only goes with `entregado` on a remisión that has a
  /// bomba (`vehiculoBombaId`) — `entregado` also marks the end of bombeo.
  static Future<RemisionResumen> avanzarHito(
    int remisionId,
    String evento, {
    double? metrosBombeados,
  }) async {
    final data = await _patch('/remisiones/$remisionId/hitos', {
      'evento': evento,
      if (metrosBombeados != null) 'metrosBombeados': metrosBombeados,
    });
    debugPrint('OperacionesService.avanzarHito raw: ${jsonEncode(data)}'); // TEMP debug
    return RemisionResumen.fromJson(data as Map<String, dynamic>);
  }

  /// The Operador de Bomba's open turno, if any —
  /// `GET /ordenes-trabajo-bombeo?conductorBombaId=&estatus=abierto`.
  static Future<OrdenTrabajoBombeo?> turnoBombeoAbierto(int conductorBombaId) async {
    final data = await _get('/ordenes-trabajo-bombeo?conductorBombaId=$conductorBombaId&estatus=abierto');
    final turnos = (data as List<dynamic>)
        .map((e) => OrdenTrabajoBombeo.fromJson(e as Map<String, dynamic>))
        .where((t) => t.abierto)
        .toList();
    return turnos.isEmpty ? null : turnos.first;
  }

  /// The open turnos of a pedido —
  /// `GET /ordenes-trabajo-bombeo?pedidoId=&estatus=abierto`. A pedido can
  /// have more than one open turno (e.g. two bombas), so this lists them so
  /// the operator can pick which one a new remisión goes to, without having
  /// chosen a bomba beforehand.
  static Future<List<OrdenTrabajoBombeo>> turnosBombeoAbiertosPorPedido(
    int pedidoId,
  ) async {
    final data = await _get(
      '/ordenes-trabajo-bombeo?pedidoId=$pedidoId&estatus=abierto',
    );
    return (data as List<dynamic>)
        .map((e) => OrdenTrabajoBombeo.fromJson(e as Map<String, dynamic>))
        .where((t) => t.abierto)
        .toList();
  }

  /// Opens a turno de bombeo. The backend answers 409 (with a readable
  /// Spanish `message`) when that bomba already has one open, and generates
  /// the folio itself. `tipoTurno` defaults to "propio" when omitted; use
  /// "renta" when FN only rents the pluma (see [crearRemisionManual]).
  static Future<OrdenTrabajoBombeo?> abrirTurnoBombeo({
    required int vehiculoBombaId,
    required int conductorBombaId,
    required String fecha,
    String? tipoTurno,
    double? horometroInicio,
    String? horaCitada,
    String? horaAc,
    double? metrosTuberiaVertical,
    double? metrosTuberiaHorizontal,
    double? metrosTuberiaTotal,
    String? premezclador,
    String? auxiliarNombre,
    String? clienteNombre,
    String? direccionObra,
    String? entreCalles,
    String? telefono,
    String? solicitadoPor,
    String? observaciones,
  }) {
    final body = {
      'vehiculoBombaId': vehiculoBombaId,
      'conductorBombaId': conductorBombaId,
      'fecha': fecha,
      if (tipoTurno != null) 'tipoTurno': tipoTurno,
      if (horometroInicio != null) 'horometroInicio': horometroInicio,
      if (horaCitada != null) 'horaCitada': horaCitada,
      if (horaAc != null) 'horaAc': horaAc,
      if (metrosTuberiaVertical != null)
        'metrosTuberiaVertical': metrosTuberiaVertical,
      if (metrosTuberiaHorizontal != null)
        'metrosTuberiaHorizontal': metrosTuberiaHorizontal,
      if (metrosTuberiaTotal != null) 'metrosTuberiaTotal': metrosTuberiaTotal,
      if (premezclador != null) 'premezclador': premezclador,
      if (auxiliarNombre != null) 'auxiliarNombre': auxiliarNombre,
      if (clienteNombre != null) 'clienteNombre': clienteNombre,
      if (direccionObra != null) 'direccionObra': direccionObra,
      if (entreCalles != null) 'entreCalles': entreCalles,
      if (telefono != null) 'telefono': telefono,
      if (solicitadoPor != null) 'solicitadoPor': solicitadoPor,
      if (observaciones != null) 'observaciones': observaciones,
    };
    return SincronizadorOffline.enviarOEncolar<OrdenTrabajoBombeo>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/ordenes-trabajo-bombeo',
      body: body,
      enviar: () async {
        final data = await _post('/ordenes-trabajo-bombeo', body);
        return OrdenTrabajoBombeo.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// Closes a turno. `volumenPorCobrar` is computed by the backend — from
  /// the linked remisiones' `metrosBombeados` on a "propio" turno, or from
  /// the [RemisionManual] trips on a "renta" one — so it's never sent.
  /// `encargadoObraNombre` is free text; the three `*FirmaUrl` are the
  /// `publicUrl`s from a prior [presignedUploadUrl] round trip.
  static Future<OrdenTrabajoBombeo?> cerrarTurnoBombeo(
    int id, {
    double? horometroFin,
    double? precioPorM3,
    double? importeRecibo,
    required bool tieneRecibo,
    String? folioRecibo,
    String? encargadoObraNombre,
    String? auxiliarFirmaUrl,
    String? operadorFirmaUrl,
    String? encargadoObraFirmaUrl,
    String? observaciones,
  }) {
    final body = {
      if (horometroFin != null) 'horometroFin': horometroFin,
      if (precioPorM3 != null) 'precioPorM3': precioPorM3,
      if (importeRecibo != null) 'importeRecibo': importeRecibo,
      'tieneRecibo': tieneRecibo,
      if (folioRecibo != null) 'folioRecibo': folioRecibo,
      if (encargadoObraNombre != null) 'encargadoObraNombre': encargadoObraNombre,
      if (auxiliarFirmaUrl != null) 'auxiliarFirmaUrl': auxiliarFirmaUrl,
      if (operadorFirmaUrl != null) 'operadorFirmaUrl': operadorFirmaUrl,
      if (encargadoObraFirmaUrl != null)
        'encargadoObraFirmaUrl': encargadoObraFirmaUrl,
      if (observaciones != null) 'observaciones': observaciones,
    };
    return SincronizadorOffline.enviarOEncolar<OrdenTrabajoBombeo>(
      baseUrl: _baseUrl,
      metodo: 'PATCH',
      ruta: '/ordenes-trabajo-bombeo/$id/cerrar',
      body: body,
      enviar: () async {
        final data = await _patch('/ordenes-trabajo-bombeo/$id/cerrar', body);
        return OrdenTrabajoBombeo.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// The manual trips of a "renta" turno —
  /// `GET /ordenes-trabajo-bombeo/{id}/remisiones-manuales`.
  static Future<List<RemisionManual>> remisionesManuales(int turnoId) async {
    final data = await _get(
      '/ordenes-trabajo-bombeo/$turnoId/remisiones-manuales',
    );
    return (data as List<dynamic>)
        .map((e) => RemisionManual.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Adds a manual trip to a "renta" turno —
  /// `POST /ordenes-trabajo-bombeo/{id}/remisiones-manuales`. Created in
  /// estatus "pendiente".
  static Future<RemisionManual?> crearRemisionManual(
    int turnoId, {
    required String folioManual,
    required double metrosM3,
    String? observaciones,
  }) {
    final body = {
      'folioManual': folioManual,
      'metrosM3': metrosM3,
      if (observaciones != null && observaciones.isNotEmpty)
        'observaciones': observaciones,
    };
    return SincronizadorOffline.enviarOEncolar<RemisionManual>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/ordenes-trabajo-bombeo/$turnoId/remisiones-manuales',
      body: body,
      enviar: () async {
        final data = await _post(
          '/ordenes-trabajo-bombeo/$turnoId/remisiones-manuales',
          body,
        );
        return RemisionManual.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// Advances one manual trip to its next hito —
  /// `PATCH /ordenes-trabajo-bombeo/{id}/remisiones-manuales/{rid}/hitos`.
  /// [evento] must be the next step in order (see [HitoManual]); skipping
  /// or repeating a step is a 400. [timestamp] is optional — when omitted
  /// the backend stamps the server's time.
  static Future<RemisionManual?> avanzarHitoRemisionManual(
    int turnoId,
    int remisionManualId,
    String evento, {
    DateTime? timestamp,
    String? observaciones,
  }) {
    final body = {
      'evento': evento,
      if (timestamp != null) 'timestamp': timestamp.toIso8601String(),
      if (observaciones != null && observaciones.isNotEmpty)
        'observaciones': observaciones,
    };
    return SincronizadorOffline.enviarOEncolar<RemisionManual>(
      baseUrl: _baseUrl,
      metodo: 'PATCH',
      ruta:
          '/ordenes-trabajo-bombeo/$turnoId/remisiones-manuales/$remisionManualId/hitos',
      body: body,
      enviar: () async {
        final data = await _patch(
          '/ordenes-trabajo-bombeo/$turnoId/remisiones-manuales/$remisionManualId/hitos',
          body,
        );
        return RemisionManual.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// An exact-folio remisión lookup (`GET /remisiones?folio=`) — used to
  /// resolve a folio read in the field before linking it to a turno (see
  /// [vincularRemision]). Returns null when no remisión has that folio.
  static Future<RemisionResumen?> remisionPorFolio(String folio) async {
    final data = await _get('/remisiones?folio=${Uri.encodeQueryComponent(folio)}');
    final lista = (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(RemisionResumen.fromJson)
        .toList();
    return lista.isEmpty ? null : lista.first;
  }

  /// Links an existing remisión (its [folioRemision], read in the field) to
  /// this open turno —
  /// `POST /ordenes-trabajo-bombeo/{id}/vincular-remision`. The backend
  /// answers 409 when the remisión already has a pluma/turno assigned.
  static Future<RemisionVinculada?> vincularRemision(
    int turnoId, {
    required String folioRemision,
  }) {
    final body = {'folioRemision': folioRemision};
    return SincronizadorOffline.enviarOEncolar<RemisionVinculada>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/ordenes-trabajo-bombeo/$turnoId/vincular-remision',
      body: body,
      enviar: () async {
        final data = await _post(
          '/ordenes-trabajo-bombeo/$turnoId/vincular-remision',
          body,
        );
        return RemisionVinculada.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// Registers a "prueba de concreto fresco" (slump/temperature/unit-mass
  /// field test) against a remisión. `fechaPrueba`/`horaPrueba` are stamped
  /// from the moment the test is submitted — this is a field test performed
  /// at delivery time, not something scheduled ahead. Requires
  /// [permisoOperarRemisiones].
  static Future<bool> registrarPruebaConcreto({
    required int remisionId,
    int? pedidoId,
    int? clienteId,
    int? obraId,
    required String revenimiento,
    required double masaUnitaria,
    required double temperatura,
    required double rendimiento,
    String? observaciones,
  }) {
    final ahora = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final fechaPrueba =
        '${ahora.year.toString().padLeft(4, '0')}-${two(ahora.month)}-${two(ahora.day)}';
    final horaPrueba =
        '${two(ahora.hour)}:${two(ahora.minute)}:${two(ahora.second)}';

    final body = {
      'remisionId': remisionId,
      if (pedidoId != null) 'pedidoId': pedidoId,
      if (clienteId != null) 'clienteId': clienteId,
      if (obraId != null) 'obraId': obraId,
      'revenimiento': revenimiento,
      'masaUnitaria': masaUnitaria,
      'temperatura': temperatura,
      'rendimiento': rendimiento,
      if (observaciones != null && observaciones.isNotEmpty)
        'observaciones': observaciones,
      'fechaPrueba': fechaPrueba,
      'horaPrueba': horaPrueba,
    };
    return SincronizadorOffline.enviarOEncolarVoid(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/pruebas-concreto-fresco',
      body: body,
      enviar: () => _post('/pruebas-concreto-fresco', body),
    );
  }

  /// Requests a presigned upload URL for `carpeta`/`nombreArchivo`. The app
  /// then `PUT`s the file bytes directly to the returned `uploadUrl` (see
  /// [subirArchivoPresignado]) and keeps `publicUrl` to save back onto
  /// whichever business resource needs it (e.g. [registrarFirma]'s
  /// `firmaDigitalUrl`).
  static Future<PresignedUploadResponse> presignedUploadUrl({
    required String carpeta,
    required String nombreArchivo,
    required String contentType,
  }) async {
    final data = await _post('/evidencias/presigned-url', {
      'carpeta': carpeta,
      'nombreArchivo': nombreArchivo,
      'contentType': contentType,
    });
    return PresignedUploadResponse.fromJson(data as Map<String, dynamic>);
  }

  /// Uploads raw bytes directly to a presigned URL from
  /// [presignedUploadUrl] — this goes straight to storage, not through
  /// operaciones-service, so it deliberately skips [AuthService.authHeaders]
  /// and sends only the `Content-Type` the presigned URL was issued for.
  static Future<void> subirArchivoPresignado(
    String uploadUrl,
    List<int> bytes,
    String contentType,
  ) async {
    final http.Response response;
    try {
      response = await http
          .put(
            Uri.parse(uploadUrl),
            headers: {'Content-Type': contentType},
            body: bytes,
          )
          .timeout(_timeout);
    } catch (_) {
      throw SinConexionException();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException('No se pudo subir el archivo');
    }
  }

  /// Registers the digital signature of receipt in obra for a remisión,
  /// marking it as firmada. Requires [permisoOperarRemisiones].
  ///
  /// `operadorId` would be the id of whoever receives at the job site (not
  /// the driver), but this app has no lookup against `administracion-service`
  /// to resolve a name to that id, and the schema doesn't mark it required —
  /// so it's optional here, and `comentarios` is where the driver's
  /// hand-typed name of who received goes instead.
  static Future<FirmaResponse> registrarFirma(
    int remisionId, {
    int? operadorId,
    required String firmaDigitalUrl,
    String? evidenciaUrl,
    String? comentarios,
  }) async {
    final data = await _post('/remisiones/$remisionId/firma', {
      if (operadorId != null) 'operadorId': operadorId,
      'firmaDigitalUrl': firmaDigitalUrl,
      if (evidenciaUrl != null) 'evidenciaUrl': evidenciaUrl,
      if (comentarios != null && comentarios.isNotEmpty)
        'comentarios': comentarios,
    });
    return FirmaResponse.fromJson(data as Map<String, dynamic>);
  }

  /// Lists the firmas already registered for a remisión (`GET
  /// /remisiones/{id}/firma`) — a non-empty list is how the app knows the
  /// remisión has been firmada, since [remisionDetalle]'s `RemisionResponse`
  /// has no boolean flag for it.
  static Future<List<FirmaResponse>> firmasPorRemision(int remisionId) async {
    final data = await _get('/remisiones/$remisionId/firma');
    return (data as List<dynamic>)
        .map((e) => FirmaResponse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Attaches a file/evidencia to a remisión (photo, PDF, etc). `archivoUrl`
  /// is the `publicUrl` from a prior [presignedUploadUrl] +
  /// [subirArchivoPresignado] round trip, same mechanism as
  /// [registrarFirma]. Requires [permisoOperarRemisiones].
  static Future<ArchivoResponse> agregarArchivo(
    int remisionId, {
    required String tipoArchivo,
    required String archivoUrl,
  }) async {
    final data = await _post('/remisiones/$remisionId/archivos', {
      'tipoArchivo': tipoArchivo,
      'archivoUrl': archivoUrl,
    });
    return ArchivoResponse.fromJson(data as Map<String, dynamic>);
  }

  /// Lists the archivos/evidencias already attached to a remisión (`GET
  /// /remisiones/{id}/archivos`).
  static Future<List<ArchivoResponse>> archivosPorRemision(
    int remisionId,
  ) async {
    final data = await _get('/remisiones/$remisionId/archivos');
    return (data as List<dynamic>)
        .map((e) => ArchivoResponse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Fleet-wide — no query param filters by conductor, so callers cross-
  /// reference `conductorAsignadoId` themselves (see
  /// `vehicle/vehiculo_service.dart`'s `miVehiculo`).
  static Future<List<VehiculoResumen>> vehiculos() async {
    final data = await _get('/vehiculos');
    return (data as List<dynamic>)
        .map((e) => VehiculoResumen.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<VehiculoResumen> vehiculo(int id) async {
    final data = await _get('/vehiculos/$id');
    return VehiculoResumen.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<VehiculoMantenimientoResumen>> mantenimientosVehiculo(
    int vehiculoId,
  ) async {
    final data = await _get('/vehiculos/$vehiculoId/mantenimientos');
    return (data as List<dynamic>)
        .map(
          (e) =>
              VehiculoMantenimientoResumen.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  static Future<List<VehiculoPendienteResumen>> pendientesVehiculo(
    int vehiculoId,
  ) async {
    final data = await _get('/pendientes-vehiculos?vehiculoId=$vehiculoId');
    return (data as List<dynamic>)
        .map(
          (e) => VehiculoPendienteResumen.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  static Future<List<VehiculoDocumentoResumen>> documentosVehiculo(
    int vehiculoId,
  ) async {
    final data = await _get('/vehiculos/$vehiculoId/documentos');
    return (data as List<dynamic>)
        .map(
          (e) => VehiculoDocumentoResumen.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  /// `GET /modelos-3d?tipoVehiculoId=` — the catalog entries for a vehicle
  /// type, used as a fallback when a `VehiculoResumen` hasn't been assigned
  /// its own `modelo3dId` yet (see `vehicle/vehiculo_service.dart`).
  static Future<List<Modelo3dResumen>> modelosPorTipoVehiculo(
    int tipoVehiculoId,
  ) async {
    final data = await _get('/modelos-3d?tipoVehiculoId=$tipoVehiculoId');
    return (data as List<dynamic>)
        .map((e) => Modelo3dResumen.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Reports a pendiente (falla mecánica/llanta/mantenimiento/otro) on a
  /// vehicle. `fechaDeteccion` is stamped as today — this is reported at
  /// the moment it's noticed, not scheduled ahead. `evidenciaApertura` is
  /// the `publicUrl` from a prior [presignedUploadUrl] +
  /// [subirArchivoPresignado] round trip — unlike `RemisionFirma`, there's
  /// no separate photo table/endpoint here, it's just another field on the
  /// same `VehiculoPendiente` row. Requires [permisoReportarPendienteVehiculo].
  static Future<bool> registrarPendienteVehiculo(
    int vehiculoId, {
    required String tipoPendiente,
    String? descripcion,
    String? evidenciaApertura,
  }) {
    final hoy = DateTime.now();
    final fechaDeteccion =
        '${hoy.year.toString().padLeft(4, '0')}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';

    final body = {
      'tipoPendiente': tipoPendiente,
      if (descripcion != null && descripcion.isNotEmpty)
        'descripcion': descripcion,
      if (evidenciaApertura != null) 'evidenciaApertura': evidenciaApertura,
      'fechaDeteccion': fechaDeteccion,
    };
    return SincronizadorOffline.enviarOEncolarVoid(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/vehiculos/$vehiculoId/pendientes',
      body: body,
      enviar: () => _post('/vehiculos/$vehiculoId/pendientes', body),
    );
  }

  /// `GET /vehiculos/{id}/combustible` — fuel loads, most recent first.
  static Future<List<VehiculoCombustibleResumen>> combustibleVehiculo(
    int vehiculoId,
  ) async {
    final data = await _get('/vehiculos/$vehiculoId/combustible');
    return (data as List<dynamic>)
        .map((e) => VehiculoCombustibleResumen.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `POST /vehiculos/{id}/combustible`. Only [litrosCargados] is required.
  /// The backend fills `samsaraFuelPercent` itself for Samsara vehicles, so
  /// the app never sends it. [evidenciaUrl] is a `publicUrl` from
  /// [presignedUploadUrl].
  static Future<VehiculoCombustibleResumen?> registrarCombustible(
    int vehiculoId, {
    required double litrosCargados,
    double? odometroKm,
    DateTime? fechaHora,
    String? evidenciaUrl,
  }) {
    final body = {
      'litrosCargados': litrosCargados,
      if (odometroKm != null) 'odometroKm': odometroKm,
      if (fechaHora != null) 'fechaHora': fechaHora.toUtc().toIso8601String(),
      if (evidenciaUrl != null) 'evidenciaUrl': evidenciaUrl,
    };
    return SincronizadorOffline.enviarOEncolar<VehiculoCombustibleResumen>(
      baseUrl: _baseUrl,
      metodo: 'POST',
      ruta: '/vehiculos/$vehiculoId/combustible',
      body: body,
      enviar: () async {
        final data = await _post('/vehiculos/$vehiculoId/combustible', body);
        return VehiculoCombustibleResumen.fromJson(data as Map<String, dynamic>);
      },
    );
  }

  /// Maps a list response into model objects, treating anything that isn't a
  /// JSON array (notably an empty body, which `_handleResponse` leaves as
  /// `null`) as an empty list. A 200 with no rows must read as "nothing to
  /// show", not blow up the caller with a cast error.
  static List<T> _listaDe<T>(
    dynamic data,
    T Function(Map<String, dynamic>) desdeJson,
  ) {
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(desdeJson)
        .toList();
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
      final message = data is Map<String, dynamic>
          ? data['message'] as String?
          : null;
      throw AuthException(
        message ?? 'Ocurrió un error inesperado',
        statusCode: response.statusCode,
      );
    }
    return data;
  }
}
