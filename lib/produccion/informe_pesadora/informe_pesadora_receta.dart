/// Mirrors `RecetaAjusteHumedadResponse` from `operaciones-service`
/// `GET /remisiones/{id}/receta-ajuste-humedad`.
///
/// All quantities are theoretical (humidity-adjusted when a valid reading
/// exists) — used ONLY as a reference label next to the real-capture field.
/// They are NEVER preloaded into the input.
class InformePesadoraReceta {
  final int? disenoMezclaId;

  // Material quantities — null means the design doesn't include that material.
  final double? cementoKg;
  final double? arenaKg;
  final double? gravaKg;
  final double? gravillaKg;
  final double? polvoKg;
  final double? aguaLt;

  /// Only present when the recipe has NO named additives — the legacy single
  /// aditivo bucket.
  final double? aditivoLt;
  final double? aceleranteLt;
  final double? retardanteLt;
  final double? fibraKg;

  /// Named additives — present when the recipe DOES have named additives.
  /// When non-empty, [aditivoLt] is null/ignored.
  final List<RecetaAditivo> aditivos;

  const InformePesadoraReceta({
    this.disenoMezclaId,
    this.cementoKg,
    this.arenaKg,
    this.gravaKg,
    this.gravillaKg,
    this.polvoKg,
    this.aguaLt,
    this.aditivoLt,
    this.aceleranteLt,
    this.retardanteLt,
    this.fibraKg,
    this.aditivos = const [],
  });

  factory InformePesadoraReceta.fromJson(Map<String, dynamic> json) {
    final aditivosJson = json['aditivos'] as List<dynamic>? ?? [];
    return InformePesadoraReceta(
      disenoMezclaId: (json['disenoMezclaId'] as num?)?.toInt(),
      cementoKg: (json['cementoKg'] as num?)?.toDouble(),
      arenaKg: (json['arenaKg'] as num?)?.toDouble(),
      gravaKg: (json['gravaKg'] as num?)?.toDouble(),
      gravillaKg: (json['gravillaKg'] as num?)?.toDouble(),
      polvoKg: (json['polvoKg'] as num?)?.toDouble(),
      aguaLt: (json['aguaLt'] as num?)?.toDouble(),
      aditivoLt: (json['aditivoLt'] as num?)?.toDouble(),
      aceleranteLt: (json['aceleranteLt'] as num?)?.toDouble(),
      retardanteLt: (json['retardanteLt'] as num?)?.toDouble(),
      fibraKg: (json['fibraKg'] as num?)?.toDouble(),
      aditivos: aditivosJson
          .whereType<Map<String, dynamic>>()
          .map(RecetaAditivo.fromJson)
          .toList(),
    );
  }
}

class RecetaAditivo {
  final int disenoMezclaAditivoId;
  final String nombre;
  final double teoricaLt;

  const RecetaAditivo({
    required this.disenoMezclaAditivoId,
    required this.nombre,
    required this.teoricaLt,
  });

  factory RecetaAditivo.fromJson(Map<String, dynamic> json) {
    return RecetaAditivo(
      disenoMezclaAditivoId: (json['disenoMezclaAditivoId'] as num).toInt(),
      nombre: json['nombre'] as String? ?? 'Aditivo',
      teoricaLt: (json['teoricaLt'] as num?)?.toDouble() ?? 0,
    );
  }
}
