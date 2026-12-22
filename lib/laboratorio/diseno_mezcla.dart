/// Mirrors `AditivoItemResponse` / `AditivoItemRequest` from
/// `operaciones-service` (`/disenos-mezcla`).
class AditivoDiseno {
  final int? id;
  final String descripcion;
  final double valorLtM3;

  const AditivoDiseno({
    this.id,
    required this.descripcion,
    required this.valorLtM3,
  });

  factory AditivoDiseno.fromJson(Map<String, dynamic> json) {
    return AditivoDiseno(
      id: (json['id'] as num?)?.toInt(),
      descripcion: (json['descripcion'] as String? ?? '').trim(),
      valorLtM3: (json['valorLtM3'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toRequestJson() => {
    if (descripcion.trim().isNotEmpty) 'descripcion': descripcion.trim(),
    'valorLtM3': valorLtM3,
  };
}

/// Mirrors `DisenoMezclaResponse` from `operaciones-service` (`/disenos-mezcla`).
class DisenoMezcla {
  final int id;
  final int productoId;
  final int plantaId;
  final int version;
  final double? cementoKgM3;
  final double? arenaKgM3;
  final double? gravaKgM3;
  final double? gravillaKgM3;
  final double? polvoKgM3;
  final double? aguaLtM3;
  final double? fibraKgM3;
  final double? impermeabilizanteLtM3;
  final double? aceleranteLtM3;
  final double? retardanteLtM3;
  final List<AditivoDiseno> aditivos;
  final String estatus;
  final int? validadoPor;
  final DateTime? fechaValidacion;
  final DateTime? createdAt;

  const DisenoMezcla({
    required this.id,
    required this.productoId,
    required this.plantaId,
    required this.version,
    this.cementoKgM3,
    this.arenaKgM3,
    this.gravaKgM3,
    this.gravillaKgM3,
    this.polvoKgM3,
    this.aguaLtM3,
    this.fibraKgM3,
    this.impermeabilizanteLtM3,
    this.aceleranteLtM3,
    this.retardanteLtM3,
    this.aditivos = const [],
    required this.estatus,
    this.validadoPor,
    this.fechaValidacion,
    this.createdAt,
  });

  bool get esValidado => estatus.toLowerCase() == 'validado';

  factory DisenoMezcla.fromJson(Map<String, dynamic> json) {
    final aditivosJson = json['aditivos'] as List<dynamic>? ?? const [];
    return DisenoMezcla(
      id: (json['id'] as num).toInt(),
      productoId: (json['productoId'] as num).toInt(),
      plantaId: (json['plantaId'] as num).toInt(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      cementoKgM3: (json['cementoKgM3'] as num?)?.toDouble(),
      arenaKgM3: (json['arenaKgM3'] as num?)?.toDouble(),
      gravaKgM3: (json['gravaKgM3'] as num?)?.toDouble(),
      gravillaKgM3: (json['gravillaKgM3'] as num?)?.toDouble(),
      polvoKgM3: (json['polvoKgM3'] as num?)?.toDouble(),
      aguaLtM3: (json['aguaLtM3'] as num?)?.toDouble(),
      fibraKgM3: (json['fibraKgM3'] as num?)?.toDouble(),
      impermeabilizanteLtM3: (json['impermeabilizanteLtM3'] as num?)?.toDouble(),
      aceleranteLtM3: (json['aceleranteLtM3'] as num?)?.toDouble(),
      retardanteLtM3: (json['retardanteLtM3'] as num?)?.toDouble(),
      aditivos: aditivosJson
          .whereType<Map<String, dynamic>>()
          .map(AditivoDiseno.fromJson)
          .toList(),
      estatus: (json['estatus'] as String? ?? 'borrador').toLowerCase(),
      validadoPor: (json['validadoPor'] as num?)?.toInt(),
      fechaValidacion: DateTime.tryParse(
        json['fechaValidacion'] as String? ?? '',
      ),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}

/// Mirrors `DisenoMezclaHistorialResponse` from `operaciones-service`
/// (`GET /disenos-mezcla/{id}/historial`).
class DisenoMezclaHistorial {
  final int id;
  final String accion;
  final String? detalle;
  final String? usuario;
  final DateTime? creadoEn;

  const DisenoMezclaHistorial({
    required this.id,
    required this.accion,
    this.detalle,
    this.usuario,
    this.creadoEn,
  });

  factory DisenoMezclaHistorial.fromJson(Map<String, dynamic> json) {
    return DisenoMezclaHistorial(
      id: (json['id'] as num).toInt(),
      accion: json['accion'] as String? ?? '',
      detalle: json['detalle'] as String?,
      usuario: json['usuario'] as String?,
      creadoEn: DateTime.tryParse(json['creadoEn'] as String? ?? ''),
    );
  }
}
