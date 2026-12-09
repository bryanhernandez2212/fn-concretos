/// The kind of write queued for offline replay. Phase 1 only produces
/// [hito]; the enum is the shape the later offline phases (gps, firma,
/// evidencia, prueba) will extend.
enum TipoOperacion { hito }

/// A write the app couldn't send (offline, or the request failed before
/// reaching the server) and is holding on-device until connectivity returns.
/// Persisted as JSON by `cola_offline.dart` so it survives app restarts.
class OperacionPendiente {
  /// Stable id of this queued operation — also its handle for dequeuing.
  final String id;

  final TipoOperacion tipo;

  /// The remisión this operation belongs to. Replay is ordered per remisión
  /// because the server's hito state machine is sequential.
  final int remisionId;

  /// Endpoint-specific body, e.g. `{'evento': 'en_camino'}` for a hito.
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
  /// to avoid queueing the same hito twice (e.g. tapping twice while offline).
  String get clave => '${tipo.name}|$remisionId|${payload['evento'] ?? ''}';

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
        remisionId: (json['remisionId'] as num).toInt(),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        ocurridoEn:
            DateTime.tryParse(json['ocurridoEn'] as String? ?? '') ??
            DateTime.now(),
        intentos: (json['intentos'] as num?)?.toInt() ?? 0,
      );
}
