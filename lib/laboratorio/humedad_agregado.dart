/// Mirrors `HumedadAgregadoResponse` from `operaciones-service`
/// (`GET` / `POST /humedades-agregados`).
class HumedadAgregado {
  final int id;
  final int plantaId;
  final DateTime fecha;
  final String? hora;
  final String material;
  final double porcentajeHumedad;
  final int? vigenciaHoras;
  final DateTime? vigenteHasta;
  final bool vigente;
  final int? capturadoPor;
  final bool recetaAjustada;
  final String? motivoAjuste;
  final bool dosificacionEnterada;
  final DateTime? createdAt;

  const HumedadAgregado({
    required this.id,
    required this.plantaId,
    required this.fecha,
    this.hora,
    required this.material,
    required this.porcentajeHumedad,
    this.vigenciaHoras,
    this.vigenteHasta,
    required this.vigente,
    this.capturadoPor,
    required this.recetaAjustada,
    this.motivoAjuste,
    required this.dosificacionEnterada,
    this.createdAt,
  });

  factory HumedadAgregado.fromJson(Map<String, dynamic> json) {
    final rawHora = (json['hora'] as String?)?.trim();
    return HumedadAgregado(
      id: (json['id'] as num).toInt(),
      plantaId: (json['plantaId'] as num).toInt(),
      fecha:
          DateTime.tryParse(json['fecha'] as String? ?? '') ?? DateTime.now(),
      hora: rawHora == null || rawHora.length < 5
          ? rawHora
          : rawHora.substring(0, 5),
      material: (json['material'] as String? ?? '').trim(),
      porcentajeHumedad: (json['porcentajeHumedad'] as num?)?.toDouble() ?? 0,
      vigenciaHoras: (json['vigenciaHoras'] as num?)?.toInt(),
      vigenteHasta: DateTime.tryParse(json['vigenteHasta'] as String? ?? ''),
      vigente: json['vigente'] as bool? ?? false,
      capturadoPor: (json['capturadoPor'] as num?)?.toInt(),
      recetaAjustada: json['recetaAjustada'] as bool? ?? false,
      motivoAjuste: (json['motivoAjuste'] as String?)?.trim(),
      dosificacionEnterada: json['dosificacionEnterada'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
