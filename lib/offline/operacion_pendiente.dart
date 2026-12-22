/// The kind of write queued for offline replay. [hito] advances a remisión's
/// status; [evidencia] attaches a photo/PDF to it; [firma] registers its
/// signature; [escritura] is any other create/update/delete across the app
/// (see `sincronizador_offline.dart`). Every evidencia/firma is backed by a
/// file already saved on the device so nothing is lost if the app closes
/// before it can be uploaded.
enum TipoOperacion { hito, evidencia, firma, escritura }

/// A write the app couldn't send (offline, or the request failed before
/// reaching the server) and is holding on-device until connectivity returns.
/// Persisted as JSON by `cola_offline.dart` so it survives app restarts.
class OperacionPendiente {
  /// Stable id of this queued operation — also its handle for dequeuing.
  final String id;

  final TipoOperacion tipo;

  /// The remisión this operation belongs to, when it has one. Null for the
  /// generic [TipoOperacion.escritura] writes (e.g. a cotización, a
  /// mantenimiento checklist), which aren't tied to a delivery.
  final int? remisionId;

  /// Endpoint-specific data. For a hito it's the request body, e.g.
  /// `{'evento': 'en_camino'}`; for an evidencia/firma it holds the local
  /// file `ruta` plus the metadata needed to upload and attach it; for an
  /// [TipoOperacion.escritura] it holds `baseUrl`, `metodo`, `ruta` and
  /// `body`, enough to replay the request.
  final Map<String, dynamic> payload;

  /// When the event actually happened on the device. Used only for local
  /// display — the backend still stamps its own `hora*` on receipt, so a
  /// queued hito synced later ends up recorded with the sync time.
  final DateTime ocurridoEn;

  /// Failed replay attempts so far (diagnostics only).
  int intentos;

  OperacionPendiente({
    required this.id,
    required this.tipo,
    required this.remisionId,
    required this.payload,
    required this.ocurridoEn,
    this.intentos = 0,
  });

  /// Two operations are "the same" when they'd apply the same change — used
  /// to avoid queueing the same operation twice. Hitos are keyed by
  /// (remisión, evento) so tapping twice while offline doesn't queue it
  /// twice; each evidencia/firma is a distinct capture, so it's keyed by its
  /// own unique [id] and never collapses with another; a generic escritura
  /// is keyed by its method+route+body so re-submitting the same form twice
  /// while offline only queues once.
  String get clave => switch (tipo) {
    TipoOperacion.hito =>
      '${tipo.name}|$remisionId|${payload['evento'] ?? ''}',
    TipoOperacion.evidencia || TipoOperacion.firma => '${tipo.name}|$id',
    TipoOperacion.escritura => '${tipo.name}|${payload['dedupe'] ?? id}',
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'tipo': tipo.name,
    'remisionId': remisionId,
    'payload': payload,
    'ocurridoEn': ocurridoEn.toIso8601String(),
    'intentos': intentos,
  };

  factory OperacionPendiente.fromJson(Map<String, dynamic> json) =>
      OperacionPendiente(
        id: json['id'] as String,
        tipo: TipoOperacion.values.firstWhere(
          (t) => t.name == json['tipo'],
          orElse: () => TipoOperacion.hito,
        ),
        remisionId: (json['remisionId'] as num?)?.toInt(),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        ocurridoEn:
            DateTime.tryParse(json['ocurridoEn'] as String? ?? '') ??
            DateTime.now(),
        intentos: (json['intentos'] as num?)?.toInt() ?? 0,
      );
}
