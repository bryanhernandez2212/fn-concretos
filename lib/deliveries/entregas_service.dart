import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../auth/roles.dart';
import '../comercial/comercial_service.dart';
import '../comercial/pedido.dart';
import '../operaciones/operaciones_service.dart';
import '../operaciones/produccion.dart';
import '../operaciones/remision_tracking.dart';
import 'remision.dart';

String _fechaStr(DateTime dia) =>
    '${dia.year.toString().padLeft(4, '0')}-${dia.month.toString().padLeft(2, '0')}-${dia.day.toString().padLeft(2, '0')}';

/// Fleet-wide asignadas/en ruta/entregadas/pendientes breakdown for one day
/// — same 4-way split `EntregasService.entregasDelDia` computes for one
/// conductor's own remisiones, but across every conductor, for Dirección's
/// "Rutas activas" summary card. `asignadas` is the day's total remisiones,
/// not its own bucket — `enRuta + entregadas + pendientes` always sums back
/// to it, same convention as `deliveries/listado/deliveries_widgets.dart`'s
/// `RutasResumenCard`.
class ResumenEntregasDia {
  final int asignadas;
  final int enRuta;
  final int entregadas;
  final int pendientes;

  const ResumenEntregasDia({
    required this.asignadas,
    required this.enRuta,
    required this.entregadas,
    required this.pendientes,
  });
}

/// Builds "Mis entregas del día" for the logged-in conductor by chaining
/// three services, none of which know about each other:
///
/// 1. `operaciones`'s `programacion-produccion` — the whole plant's
///    production schedule for a date (not scoped to any one conductor).
/// 2. `operaciones`'s `remisiones` — which conductor a pedido actually
///    belongs to lives on its Remisión's `conductorId`, used to keep only
///    this conductor's own deliveries. Deliberately *not* `/asignaciones`
///    (see `OperacionesService.asignacionesPorPedido`) — that endpoint
///    answers a different question and can come back empty for a pedido
///    that already has a remisión with a conductor on it, silently hiding
///    an otherwise-ready delivery.
/// 3. `comercial`'s `pedidos`/`obras`/`contactoParaEntrega` — the pedido and
///    job-site details (including the obra's lat/lng for the map/navigation,
///    and the specific contacto resolved for this obra+cliente pairing for
///    the detail screen's WhatsApp button).
///
/// An Operador de Bomba is linked to a remisión by `conductorBombaId`, not
/// `conductorId`, so for that role step 2 is a single
/// `remisiones?conductorBombaId=` call (server-filtered, not date-scoped)
/// grouped by pedido and intersected with the day's programación.
///
/// A pedido programmed for today with no Remisión yet has no way to know
/// which conductor it belongs to, so it's skipped until planta/producción
/// creates one — this app never creates a Remisión itself (see vistas.md).
class EntregasService {
  /// [fecha] defaults to today; pass a past date to build the same list for
  /// that day instead (see `HistorialEntregasScreen`).
  ///
  /// Offline-aware: the freshly built list is cached per day, and if the
  /// fetch fails because there's no connectivity the last downloaded list for
  /// that day is returned instead (see [_leerCache]).
  static Future<List<Remision>> entregasDelDia({DateTime? fecha}) async {
    final dia = fecha ?? DateTime.now();
    final fechaStr = _fechaStr(dia);
    try {
      final lista = await _entregasDelDiaRed(dia, fechaStr);
      await _guardarCache(fechaStr, lista);
      return lista;
    } on SinConexionException {
      final cache = await _leerCache(fechaStr);
      if (cache != null) return cache;
      rethrow;
    }
  }

  /// One cached list per day.
  static String _claveCache(String fechaStr) => 'entregas_cache_v1_$fechaStr';

  static Future<void> _guardarCache(
    String fechaStr,
    List<Remision> lista,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _claveCache(fechaStr),
        jsonEncode(lista.map((r) => r.toJson()).toList()),
      );
    } catch (_) {
      // Best-effort: a failed cache write just means no offline fallback.
    }
  }

  static Future<List<Remision>?> _leerCache(String fechaStr) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_claveCache(fechaStr));
      if (raw == null || raw.isEmpty) return null;
      final lista = jsonDecode(raw) as List<dynamic>;
      return lista
          .map((e) => Remision.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<List<Remision>> _entregasDelDiaRed(
    DateTime dia,
    String fechaStr,
  ) async {
    final idEmpleado = AuthService.idEmpleado;
    final esBomba = esOperadorDeBomba(AuthService.rol);

    final iniciales = await Future.wait<Object>([
      OperacionesService.programacionDelDia(fechaStr),
      if (esBomba && idEmpleado != null)
        OperacionesService.remisionesPorConductorBomba(idEmpleado),
    ]);
    final programacion = iniciales[0] as List<ProgramacionProduccion>;
    final bombaPorPedido = <int, List<RemisionResumen>>{};
    if (iniciales.length > 1) {
      for (final r in iniciales[1] as List<RemisionResumen>) {
        final pedidoId = r.pedidoId;
        if (pedidoId != null) (bombaPorPedido[pedidoId] ??= []).add(r);
      }
    }

    // The programación is the whole plant's, so most pedidos in it aren't
    // this conductor's. Every lookup below runs in parallel: one request
    // after another made load time grow with the size of the plant's day.
    // `Future.wait` keeps the programación's order.
    final porPedido = await Future.wait(
      programacion.map((item) async {
        // A "previa" row (tied to a cotización) has no pedido, so there's
        // nothing to deliver for it.
        final pedidoId = item.pedidoId;
        if (pedidoId == null) return const <Remision>[];

        try {
          return await _remisionesDePedido(
            item: item,
            esBomba: esBomba,
            idEmpleado: idEmpleado,
            bombaPorPedido: bombaPorPedido,
          );
        } on AuthException {
          // A connectivity/business failure is the whole screen's problem —
          // let it through so `entregasDelDia` can fall back to the cache.
          rethrow;
        } catch (e) {
          // Anything else here is a best-effort secondary lookup (pedido,
          // obra, contacto). One bad row must never blank the whole day's
          // list — skip just this card.
          debugPrint('EntregasService: pedido $pedidoId omitido ($e)');
          return const <Remision>[];
        }
      }),
    );
    return porPedido.expand((e) => e).toList();
  }

  /// Resolves one programación row into this conductor's remisiones for it,
  /// or an empty list when it isn't theirs.
  static Future<List<Remision>> _remisionesDePedido({
    required ProgramacionProduccion item,
    required bool esBomba,
    required int? idEmpleado,
    required Map<int, List<RemisionResumen>> bombaPorPedido,
  }) async {
    final pedidoId = item.pedidoId!;
    final List<RemisionResumen> propias;
    if (esBomba) {
      propias = bombaPorPedido[pedidoId] ?? const [];
      if (propias.isEmpty) return const <Remision>[];
    } else {
      final remisiones = await OperacionesService.remisionesPorPedido(
        pedidoId,
      );
      propias = remisiones.where((r) => r.conductorId == idEmpleado).toList();
      if (propias.isEmpty) {
        debugPrint(
          'EntregasService: pedido $pedidoId programado hoy pero sin remisión '
          'para conductorId=$idEmpleado (remisiones encontradas: '
          '${remisiones.map((r) => 'id=${r.id} conductorId=${r.conductorId}').toList()})',
        );
        return const <Remision>[];
      }
    }

    final pedido = await ComercialService.obtenerPedido(pedidoId);
    // `Future.wait` (not a record's `.wait`) so a failure surfaces as the
    // original `AuthException` rather than a `ParallelWaitError`.
    final detalles = await Future.wait<Object?>([
      ComercialService.obtenerObra(pedido.obraId),
      ComercialService.contactoParaEntrega(
        obraId: pedido.obraId,
        clienteId: pedido.clienteId,
      ),
    ]);
    final obra = detalles[0] as Obra;
    final contacto = detalles[1] as ClienteContacto?;

    // The same conductor can have more than one remisión on the same
    // pedido — e.g. the olla can't carry the whole volume in one trip, so
    // they make several. Each is its own delivery run (own hito, own
    // horaCarga/horaEntrega), so each gets its own `Remision` entry rather
    // than collapsing to just one — otherwise an already-entregada trip
    // could shadow a still-active one for the same pedido (or vice versa)
    // depending on array order, hiding whichever didn't get picked.
    return [
      for (final remisionPropia in propias)
        Remision(
          folio: pedido.folio,
          cliente: pedido.clienteNombre,
          obra: obra.nombre,
          direccion: obra.direccion,
          horaProgramada: item.horaArranque,
          tipoConcreto: pedido.tipoServicio,
          // This remisión's own volume — not the pedido's total, since a
          // pedido can be split across several remisiones.
          volumenM3: remisionPropia.volumen ?? pedido.volumenSolicitadoM3,
          volumenPedidoTotal: pedido.volumenSolicitadoM3,
          volumenPedidoEntregado: pedido.volumenEntregadoM3,
          volumenPedidoPendiente: pedido.volumenPendienteM3,
          hitoActual: HitoEntrega.fromBackendValue(
            remisionPropia.estatus,
            soloBomba: remisionPropia.esSoloBomba,
          ),
          soloBomba: remisionPropia.esSoloBomba,
          remisionId: remisionPropia.id,
          destinoLat: obra.latitud,
          destinoLng: obra.longitud,
          pedidoId: pedido.id,
          clienteId: pedido.clienteId,
          obraId: pedido.obraId,
          contactoNombre: contacto?.nombre,
          contactoCargo: contacto?.cargo,
          telefono: contacto?.telefono,
        ),
    ];
  }

  /// Fleet-wide counterpart to [entregasDelDia] — every remisión scheduled
  /// for [fecha] (default today) across every conductor, not just the
  /// logged-in one. Skips the per-pedido cliente/obra/contacto lookups
  /// [entregasDelDia] needs to build its detail cards, since a summary
  /// count only needs each remisión's `estatus` — much cheaper to poll
  /// fleet-wide than the full per-driver list would be. For today, it also
  /// counts every remisión currently en ruta even if its pedido isn't in
  /// today's programación, so the count matches the trucks on the map.
  static Future<ResumenEntregasDia> resumenFlotaDelDia({
    DateTime? fecha,
  }) async {
    final dia = fecha ?? DateTime.now();
    final fechaStr = _fechaStr(dia);

    final esHoy = fecha == null || _fechaStr(DateTime.now()) == fechaStr;
    // All in parallel — see [entregasDelDia]. The en-ruta list doesn't
    // depend on the programación, so it's fetched alongside it.
    final iniciales = await Future.wait<Object>([
      OperacionesService.programacionDelDia(fechaStr),
      if (esHoy) OperacionesService.remisionesEnRuta(),
    ]);
    final programacion = iniciales[0] as List<ProgramacionProduccion>;
    final remisionesEnRuta = esHoy
        ? iniciales[1] as List<RemisionResumen>
        : const <RemisionResumen>[];
    final porPedido = await Future.wait(
      programacion
          .where((item) => item.pedidoId != null)
          .map(
            (item) =>
                OperacionesService.remisionesPorPedido(item.pedidoId!),
          ),
    );

    var entregadas = 0;
    var enRuta = 0;
    var total = 0;
    final vistas = <int>{};
    for (final remisiones in porPedido) {
      for (final remision in remisiones) {
        if (!vistas.add(remision.id)) continue;
        total++;
        final hito = HitoEntrega.fromBackendValue(remision.estatus);
        if (hito == HitoEntrega.entregado) {
          entregadas++;
        } else if (HitoEntrega.enRutaHitos.contains(hito)) {
          enRuta++;
        }
      }
    }

    // A truck can be out on the road for a pedido that isn't in [fecha]'s
    // programación (scheduled another day, or never programmed at all) —
    // `RutasActivasScreen`'s map still shows it, since
    // `remisionesEnRuta()` doesn't filter by date, so it has to count here
    // too or "En ruta" undercounts the trucks visibly on the map. Only
    // applies to today: a past/future day's summary shouldn't pull in
    // whatever happens to be on the road right now.
    for (final remision in remisionesEnRuta) {
      if (!vistas.add(remision.id)) continue;
      total++;
      enRuta++;
    }

    return ResumenEntregasDia(
      asignadas: total,
      enRuta: enRuta,
      entregadas: entregadas,
      pendientes: total - entregadas - enRuta,
    );
  }

  /// Rebuilds a single `Remision` from just its `remisionId` — used to open
  /// `DeliveryDetailScreen` when the driver taps the Android Live Update
  /// notification (`main.dart`'s `NavigationLiveUpdate.registerNotificationTapListener`),
  /// which only has a remisionId to work with (embedded in the notification's
  /// PendingIntent extras), not the day's full "Mis entregas del día" list
  /// this app would otherwise already have in memory. Unlike [entregasDelDia]
  /// there's no `ProgramacionProduccion` item for this one remisión, so
  /// `horaProgramada` is left blank rather than guessed. Returns null if the
  /// remisión (or its pedido/obra) can no longer be resolved — the caller
  /// just skips navigating rather than showing a broken detail screen.
  static Future<Remision?> remisionPorId(int remisionId) async {
    final remisionResumen = await OperacionesService.remisionDetalle(
      remisionId,
    );
    final pedidoId = remisionResumen.pedidoId;
    if (pedidoId == null) return null;

    final pedido = await ComercialService.obtenerPedido(pedidoId);
    final obra = await ComercialService.obtenerObra(pedido.obraId);
    final contacto = await ComercialService.contactoParaEntrega(
      obraId: pedido.obraId,
      clienteId: pedido.clienteId,
    );

    return Remision(
      folio: pedido.folio,
      cliente: pedido.clienteNombre,
      obra: obra.nombre,
      direccion: obra.direccion,
      horaProgramada: '',
      tipoConcreto: pedido.tipoServicio,
      volumenM3: remisionResumen.volumen ?? pedido.volumenSolicitadoM3,
      volumenPedidoTotal: pedido.volumenSolicitadoM3,
      volumenPedidoEntregado: pedido.volumenEntregadoM3,
      volumenPedidoPendiente: pedido.volumenPendienteM3,
      hitoActual: HitoEntrega.fromBackendValue(
        remisionResumen.estatus,
        soloBomba: remisionResumen.esSoloBomba,
      ),
      soloBomba: remisionResumen.esSoloBomba,
      remisionId: remisionResumen.id,
      destinoLat: obra.latitud,
      destinoLng: obra.longitud,
      pedidoId: pedido.id,
      clienteId: pedido.clienteId,
      obraId: pedido.obraId,
      contactoNombre: contacto?.nombre,
      contactoCargo: contacto?.cargo,
      telefono: contacto?.telefono,
    );
  }
}
