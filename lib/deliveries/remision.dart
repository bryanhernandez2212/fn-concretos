/// The real `RemisionService.avanzarHito` state machine (`PATCH
/// /remisiones/{id}/hitos`'s `evento` values): 7 sequential steps plus
/// `conIncidencia`, an exception state outside the normal sequence. `estatus`
/// (from `GET /remisiones`) can also be overridden to `con_atraso` when
/// late — that's a computed status, not a hito, so it deliberately has no
/// member here; see [HitoEntrega.fromBackendValue].
enum HitoEntrega {
  cargandoPlanta('cargando_planta', 'Cargó en planta'),
  salioPlanta('salio_planta', 'Salió de planta'),
  enCamino('en_camino', 'En camino'),
  proximoLlegar('proximo_llegar', 'Próximo a llegar'),
  enObra('en_obra', 'En obra'),
  descargando('descargando', 'Descargando'),
  entregado('entregado', 'Entregado'),
  conIncidencia('con_incidencia', 'Con incidencia');

  /// The literal snake_case string the backend expects/returns.
  final String backendValue;
  final String label;

  const HitoEntrega(this.backendValue, this.label);

  /// Parses a raw `estatus` string from the backend. A blank value, or the
  /// literal `programado` (confirmed from the real sandbox — the backend's
  /// placeholder status before any hito PATCH), means the Remisión exists
  /// but no hito has ever been PATCHed yet — since a Remisión only gets
  /// created once the truck is being loaded, that's already [cargandoPlanta]
  /// in reality, not "nothing has happened", so it resolves to that rather
  /// than `null`. Returns `null` for anything else that isn't one of the 8
  /// known hito values — notably `con_atraso`, which is a computed status
  /// override, not a hito.
  ///
  /// A [soloBomba] remisión (`RemisionResumen.esSoloBomba`) is the exception:
  /// it never loads at planta, so not started yet means nothing happened at
  /// all — blank/`programado`/a stray `cargando_planta` all resolve to `null`
  /// there (see [sinIniciar]).
  static HitoEntrega? fromBackendValue(String value, {bool soloBomba = false}) {
    if (sinIniciar(value, soloBomba: soloBomba)) return null;
    if (value.isEmpty || value == 'programado')
      return HitoEntrega.cargandoPlanta;
    for (final hito in HitoEntrega.values) {
      if (hito.backendValue == value) return hito;
    }
    return null;
  }

  /// Whether a solo-bomba remisión hasn't registered any hito yet — tells
  /// that `null` from [fromBackendValue] apart from an unrecognized estatus.
  static bool sinIniciar(String value, {required bool soloBomba}) =>
      soloBomba &&
      (value.isEmpty || value == 'programado' || value == 'cargando_planta');

  /// The sequential steps (excluding [conIncidencia]) a remisión goes
  /// through: all 7, or 6 for a solo-bomba remisión, which never sends
  /// `cargando_planta` and starts at `salio_planta`.
  static List<HitoEntrega> secuencia({required bool soloBomba}) =>
      soloBomba ? _secuencia.sublist(1) : _secuencia;

  static const _secuencia = [
    HitoEntrega.cargandoPlanta,
    HitoEntrega.salioPlanta,
    HitoEntrega.enCamino,
    HitoEntrega.proximoLlegar,
    HitoEntrega.enObra,
    HitoEntrega.descargando,
    HitoEntrega.entregado,
  ];

  /// [label], except `salio_planta` on a solo-bomba remisión reads "Salió
  /// hacia la obra" — it never was at planta. Same event, same payload.
  String labelPara({required bool soloBomba}) =>
      soloBomba && this == HitoEntrega.salioPlanta
      ? 'Salió hacia la obra'
      : label;

  /// "Out of plant, not yet finished" — same set `OperacionesService.remisionesEnRuta`
  /// narrows to for `direccion/RutasActivasScreen`'s fleet-wide map, reused
  /// here for `DeliveriesScreen`'s "En ruta" conteo so both sides of the app
  /// agree on what counts as en ruta.
  static const enRutaHitos = {
    HitoEntrega.salioPlanta,
    HitoEntrega.enCamino,
    HitoEntrega.proximoLlegar,
    HitoEntrega.enObra,
    HitoEntrega.descargando,
  };
}

/// A delivery run assigned to the driver's vehicle/shift, built from
/// `EntregasService.entregasDelDia`.
class Remision {
  final String folio;
  final String cliente;
  final String obra;
  final String direccion;
  final String horaProgramada;
  final String tipoConcreto;

  /// This specific remisión's own volume (from `RemisionResumen.metrosCargados`
  /// / `metrosSolicitados`) once a Remisión exists — a pedido's total can be
  /// split across several remisiones (e.g. 40 m³ as 4 trucks of 10 m³ each),
  /// so this is NOT the same as [volumenPedidoTotal]. Falls back to the
  /// pedido's total before a Remisión exists, since there's nothing more
  /// specific to show yet.
  final double volumenM3;

  /// The pedido's own solicitado/entregado/pendiente totals — straight from
  /// `Pedido.volumenSolicitadoM3`/`volumenEntregadoM3`/`volumenPendienteM3`,
  /// always known regardless of whether a Remisión exists. Deliberately not
  /// sourced from `RemisionResumen.metrosAcumuladosPedido`/
  /// `metrosPendientesPedido` (a remisión-derived echo of the same pedido
  /// totals) — the pedido's own fields are simpler and always available.
  final double volumenPedidoTotal;
  final double volumenPedidoEntregado;
  final double volumenPedidoPendiente;

  /// Null until a real Remisión (with its own hito state machine) exists
  /// for this delivery — today's production programming alone doesn't have
  /// one yet (see `deliveries/entregas_service.dart`).
  final HitoEntrega? hitoActual;

  /// See `RemisionResumen.esSoloBomba` — drives the 6-step hito sequence
  /// and lets "Iniciar ruta" show without a `horaCarga`.
  final bool soloBomba;

  /// The real Remisión backing this delivery, if `EntregasService` found one
  /// already created for the pedido (by planta/producción). Null means no
  /// Remisión exists yet, so there's nothing to `POST /remisiones/{id}/gps`
  /// against — [RouteNavigationScreen] simply skips sending GPS in that case
  /// rather than fabricating one (see `vistas.md`; the app doesn't create
  /// Remisiones itself).
  final int? remisionId;

  /// Job-site coordinates the delivery-detail map centers on and routes to,
  /// from the pedido's `Obra` (real, via `ComercialService.obtenerObra`).
  final double destinoLat;
  final double destinoLng;

  /// Ids of the pedido/cliente/obra this delivery belongs to — carried along
  /// so a `POST /pruebas-concreto-fresco` (see `PruebaConcretoScreen`) can
  /// link back to them without an extra lookup.
  final int pedidoId;
  final int clienteId;
  final int obraId;

  /// From `ComercialService.contactoParaEntrega` — the specific person
  /// resolved from the obra↔cliente pairing (not a generic cliente-level
  /// phone; a cliente has none of its own) that `DeliveryDetailScreen`'s
  /// `ContactoCard` shows, same idea as `direccion/PedidoDetailScreen`'s.
  /// Null means no contacto is assigned for this obra+cliente pairing.
  final String? contactoNombre;
  final String? contactoCargo;
  final String? telefono;

  const Remision({
    required this.folio,
    required this.cliente,
    required this.obra,
    required this.direccion,
    required this.horaProgramada,
    required this.tipoConcreto,
    required this.volumenM3,
    required this.volumenPedidoTotal,
    required this.volumenPedidoEntregado,
    required this.volumenPedidoPendiente,
    required this.hitoActual,
    this.soloBomba = false,
    required this.remisionId,
    required this.destinoLat,
    required this.destinoLng,
    required this.pedidoId,
    required this.clienteId,
    required this.obraId,
    required this.contactoNombre,
    required this.contactoCargo,
    required this.telefono,
  });

  /// Rebuilds with fresh pedido-level totals — used after firmar a remisión,
  /// since the backend recalculates `volumenEntregadoM3`/`volumenPendienteM3`
  /// server-side at that point (see `ComercialService`/`vistas.md`) but this
  /// object was built once, back when "Mis entregas del día" first loaded.
  Remision copyWith({
    double? volumenPedidoEntregado,
    double? volumenPedidoPendiente,
  }) {
    return Remision(
      folio: folio,
      cliente: cliente,
      obra: obra,
      direccion: direccion,
      horaProgramada: horaProgramada,
      tipoConcreto: tipoConcreto,
      volumenM3: volumenM3,
      volumenPedidoTotal: volumenPedidoTotal,
      volumenPedidoEntregado:
          volumenPedidoEntregado ?? this.volumenPedidoEntregado,
      volumenPedidoPendiente:
          volumenPedidoPendiente ?? this.volumenPedidoPendiente,
      hitoActual: hitoActual,
      soloBomba: soloBomba,
      remisionId: remisionId,
      destinoLat: destinoLat,
      destinoLng: destinoLng,
      pedidoId: pedidoId,
      clienteId: clienteId,
      obraId: obraId,
      contactoNombre: contactoNombre,
      contactoCargo: contactoCargo,
      telefono: telefono,
    );
  }

  /// Serialized form used only by the offline read cache
  /// (`EntregasService`), so the day's list can still be shown when there's
  /// no connectivity.
  Map<String, dynamic> toJson() => {
    'folio': folio,
    'cliente': cliente,
    'obra': obra,
    'direccion': direccion,
    'horaProgramada': horaProgramada,
    'tipoConcreto': tipoConcreto,
    'volumenM3': volumenM3,
    'volumenPedidoTotal': volumenPedidoTotal,
    'volumenPedidoEntregado': volumenPedidoEntregado,
    'volumenPedidoPendiente': volumenPedidoPendiente,
    'hitoActual': hitoActual?.name,
    'soloBomba': soloBomba,
    'remisionId': remisionId,
    'destinoLat': destinoLat,
    'destinoLng': destinoLng,
    'pedidoId': pedidoId,
    'clienteId': clienteId,
    'obraId': obraId,
    'contactoNombre': contactoNombre,
    'contactoCargo': contactoCargo,
    'telefono': telefono,
  };

  factory Remision.fromJson(Map<String, dynamic> json) {
    final hitoName = json['hitoActual'] as String?;
    return Remision(
      folio: json['folio'] as String,
      cliente: json['cliente'] as String,
      obra: json['obra'] as String,
      direccion: json['direccion'] as String,
      horaProgramada: json['horaProgramada'] as String,
      tipoConcreto: json['tipoConcreto'] as String,
      volumenM3: (json['volumenM3'] as num).toDouble(),
      volumenPedidoTotal: (json['volumenPedidoTotal'] as num).toDouble(),
      volumenPedidoEntregado: (json['volumenPedidoEntregado'] as num).toDouble(),
      volumenPedidoPendiente: (json['volumenPedidoPendiente'] as num)
          .toDouble(),
      hitoActual: hitoName == null
          ? null
          : HitoEntrega.values.firstWhere(
              (h) => h.name == hitoName,
              orElse: () => HitoEntrega.cargandoPlanta,
            ),
      soloBomba: json['soloBomba'] as bool? ?? false,
      remisionId: (json['remisionId'] as num?)?.toInt(),
      destinoLat: (json['destinoLat'] as num).toDouble(),
      destinoLng: (json['destinoLng'] as num).toDouble(),
      pedidoId: (json['pedidoId'] as num).toInt(),
      clienteId: (json['clienteId'] as num).toInt(),
      obraId: (json['obraId'] as num).toInt(),
      contactoNombre: json['contactoNombre'] as String?,
      contactoCargo: json['contactoCargo'] as String?,
      telefono: json['telefono'] as String?,
    );
  }
}
