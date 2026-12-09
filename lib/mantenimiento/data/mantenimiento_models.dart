import 'dart:convert';

/// Models backing the real Mantenimiento module (`operaciones-service`,
/// `/sandbox/operaciones/v3/api-docs`). IDs (`vehiculoId`, `plantaId`,
/// `conductorId`, `solicitanteEmpleadoId`) reference the existing
/// `operaciones-service` vehículos and `catalogo-service` plantas /
/// `administracion-service` empleados so nothing is duplicated here.

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

enum ChecklistSeccion {
  diaria('diaria'),
  semanal('semanal');

  final String value;
  const ChecklistSeccion(this.value);

  static ChecklistSeccion fromValue(String? v) =>
      v == 'semanal' ? ChecklistSeccion.semanal : ChecklistSeccion.diaria;
}

enum EstadoChecklist {
  borrador('borrador', 'En curso'),
  enviado('enviado', 'Enviado'),
  revisado('revisado', 'Revisado');

  final String value;
  final String label;
  const EstadoChecklist(this.value, this.label);

  static EstadoChecklist fromValue(String? v) {
    return values.firstWhere(
      (e) => e.value == v,
      orElse: () => EstadoChecklist.borrador,
    );
  }
}

/// The three report types the backend accepts (`mantenimiento_solicitud.tipo`).
enum TipoSolicitudMantenimiento {
  siniestro('siniestro', 'Siniestro'),
  servicio('servicio', 'Servicio'),
  llantas('llantas', 'Llantas');

  final String value;
  final String label;
  const TipoSolicitudMantenimiento(this.value, this.label);

  static TipoSolicitudMantenimiento fromValue(String? v) {
    return values.firstWhere(
      (e) => e.value == v,
      orElse: () => TipoSolicitudMantenimiento.servicio,
    );
  }
}

enum EstadoSolicitudMantenimiento {
  pendiente('pendiente', 'Pendiente'),
  enRevision('en_revision', 'En revisión'),
  atendida('atendida', 'Atendida'),
  cerrada('cerrada', 'Cerrada');

  final String value;
  final String label;
  const EstadoSolicitudMantenimiento(this.value, this.label);

  static EstadoSolicitudMantenimiento fromValue(String? v) {
    return values.firstWhere(
      (e) => e.value == v,
      orElse: () => EstadoSolicitudMantenimiento.pendiente,
    );
  }
}

/// A unit the logged-in operator can file checklists/reports against,
/// resolved from the real `GET /vehiculos` catalog. Keeps the backend IDs
/// ([vehiculoId], [plantaId]) alongside the display strings.
class UnidadMantenimiento {
  final int vehiculoId;
  final String noEconomico;
  final String placas;
  final String modelo;
  final int? plantaId;
  final String planta;

  const UnidadMantenimiento({
    required this.vehiculoId,
    required this.noEconomico,
    required this.placas,
    required this.modelo,
    required this.plantaId,
    required this.planta,
  });
}

class ChecklistItem {
  final int id;
  final ChecklistSeccion seccion;
  final int orden;
  final String texto;
  final bool requiereLectura;

  const ChecklistItem({
    required this.id,
    required this.seccion,
    required this.orden,
    required this.texto,
    this.requiereLectura = false,
  });

  factory ChecklistItem.fromJson(Map<String, dynamic> json) {
    return ChecklistItem(
      id: _asInt(json['id']),
      seccion: ChecklistSeccion.fromValue(json['seccion'] as String?),
      orden: _asInt(json['orden']),
      texto: json['texto'] as String? ?? '',
      requiereLectura: json['requiereLectura'] as bool? ?? false,
    );
  }
}

class ChecklistPlantilla {
  final String id;
  final String titulo;
  final List<ChecklistItem> items;

  const ChecklistPlantilla({
    required this.id,
    required this.titulo,
    required this.items,
  });

  List<ChecklistItem> get diarias =>
      items.where((i) => i.seccion == ChecklistSeccion.diaria).toList()
        ..sort((a, b) => a.orden.compareTo(b.orden));

  List<ChecklistItem> get semanales =>
      items.where((i) => i.seccion == ChecklistSeccion.semanal).toList()
        ..sort((a, b) => a.orden.compareTo(b.orden));

  /// Parses `ChecklistPlantillaResponse` from
  /// `GET /mantenimiento/plantillas/revolvedor`, which splits the concepts
  /// into a `diaria` array and a `semanal` array (not a single `items` list).
  /// The section is taken from the array key so the split is authoritative.
  factory ChecklistPlantilla.fromJson(Map<String, dynamic> json) {
    final items = <ChecklistItem>[];
    for (final (key, seccion) in const [
      ('diaria', ChecklistSeccion.diaria),
      ('semanal', ChecklistSeccion.semanal),
    ]) {
      final list = json[key];
      if (list is! List) continue;
      for (final e in list.whereType<Map<String, dynamic>>()) {
        items.add(
          ChecklistItem(
            id: _asInt(e['id']),
            seccion: seccion,
            orden: _asInt(e['orden']),
            texto: e['texto'] as String? ?? '',
            requiereLectura: e['requiereLectura'] as bool? ?? false,
          ),
        );
      }
    }
    return ChecklistPlantilla(
      id: json['id']?.toString() ?? 'rev_semanal_v1',
      titulo:
          json['titulo'] as String? ??
          'LISTA DE VERIFICACIÓN DE UNIDAD REVOLVEDOR',
      items: items,
    );
  }
}

/// One daily answer: `cumple == null` means "sin marcar" (the user cleared
/// it). Daily items capture neither comment nor photo per the backend
/// contract.
class RespuestaDiaria {
  final int itemId;
  final String fecha; // yyyy-MM-dd
  final bool? cumple;

  const RespuestaDiaria({
    required this.itemId,
    required this.fecha,
    this.cumple,
  });

  factory RespuestaDiaria.fromJson(Map<String, dynamic> json) {
    return RespuestaDiaria(
      itemId: _asInt(json['itemId']),
      fecha: json['fecha'] as String? ?? '',
      cumple: json['cumple'] as bool?,
    );
  }
}

class RespuestaSemanal {
  final int itemId;
  final String? fecha; // yyyy-MM-dd
  final String comentario;
  final String? lectura;

  const RespuestaSemanal({
    required this.itemId,
    this.fecha,
    this.comentario = '',
    this.lectura,
  });

  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    if (fecha != null) 'fecha': fecha,
    'comentario': comentario,
    if (lectura != null) 'lectura': lectura,
  };

  factory RespuestaSemanal.fromJson(Map<String, dynamic> json) {
    return RespuestaSemanal(
      itemId: _asInt(json['itemId']),
      fecha: json['fecha'] as String?,
      comentario: json['comentario'] as String? ?? '',
      lectura: json['lectura'] as String?,
    );
  }

  RespuestaSemanal copyWith({
    String? fecha,
    String? comentario,
    String? lectura,
  }) {
    return RespuestaSemanal(
      itemId: itemId,
      fecha: fecha ?? this.fecha,
      comentario: comentario ?? this.comentario,
      lectura: lectura ?? this.lectura,
    );
  }
}

/// Mirrors `MantenimientoChecklistResponse` from `operaciones-service`.
class Checklist {
  final String id;
  final String folio;
  final int? vehiculoId;
  final String unidad;
  final int? plantaId;
  final String planta;
  final int? conductorId;
  final String realizo;
  final DateTime semanaInicio;
  final DateTime semanaFin;
  final EstadoChecklist estado;
  final String fallasObservaciones;
  final String? firmaUrl;
  final List<RespuestaDiaria> respuestasDiarias;
  final List<RespuestaSemanal> respuestasSemanales;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Checklist({
    required this.id,
    required this.folio,
    this.vehiculoId,
    required this.unidad,
    this.plantaId,
    required this.planta,
    this.conductorId,
    required this.realizo,
    required this.semanaInicio,
    required this.semanaFin,
    required this.estado,
    this.fallasObservaciones = '',
    this.firmaUrl,
    this.respuestasDiarias = const [],
    this.respuestasSemanales = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  bool get esSoloLectura => estado != EstadoChecklist.borrador;

  RespuestaDiaria? respuestaPara(int itemId, String fechaIso) {
    for (final r in respuestasDiarias) {
      if (r.itemId == itemId && r.fecha == fechaIso) return r;
    }
    return null;
  }

  RespuestaSemanal? respuestaSemanalPara(int itemId) {
    for (final r in respuestasSemanales) {
      if (r.itemId == itemId) return r;
    }
    return null;
  }

  int revisadosEnFecha(String fechaIso) {
    return respuestasDiarias
        .where((r) => r.fecha == fechaIso && r.cumple != null)
        .length;
  }

  Checklist copyWith({
    String? planta,
    String? unidad,
    String? realizo,
    EstadoChecklist? estado,
    String? fallasObservaciones,
    String? Function()? firmaUrl,
    List<RespuestaDiaria>? respuestasDiarias,
    List<RespuestaSemanal>? respuestasSemanales,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Checklist(
      id: id,
      folio: folio,
      vehiculoId: vehiculoId,
      unidad: unidad ?? this.unidad,
      plantaId: plantaId,
      planta: planta ?? this.planta,
      conductorId: conductorId,
      realizo: realizo ?? this.realizo,
      semanaInicio: semanaInicio,
      semanaFin: semanaFin,
      estado: estado ?? this.estado,
      fallasObservaciones: fallasObservaciones ?? this.fallasObservaciones,
      firmaUrl: firmaUrl != null ? firmaUrl() : this.firmaUrl,
      respuestasDiarias: respuestasDiarias ?? this.respuestasDiarias,
      respuestasSemanales: respuestasSemanales ?? this.respuestasSemanales,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Checklist.fromJson(Map<String, dynamic> json) {
    return Checklist(
      id: json['id']?.toString() ?? '',
      folio: json['folio'] as String? ?? '',
      vehiculoId: (json['vehiculoId'] as num?)?.toInt(),
      unidad: json['unidad'] as String? ?? '',
      plantaId: (json['plantaId'] as num?)?.toInt(),
      planta: json['planta'] as String? ?? '',
      conductorId: (json['conductorId'] as num?)?.toInt(),
      realizo: json['realizo'] as String? ?? '',
      semanaInicio:
          DateTime.tryParse(json['semanaInicio'] as String? ?? '') ??
          DateTime.now(),
      semanaFin:
          DateTime.tryParse(json['semanaFin'] as String? ?? '') ??
          DateTime.now(),
      estado: EstadoChecklist.fromValue(json['estado'] as String?),
      fallasObservaciones: json['fallasObservaciones'] as String? ?? '',
      firmaUrl: json['firmaUrl'] as String?,
      respuestasDiarias:
          (json['respuestasDiarias'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(RespuestaDiaria.fromJson)
              .toList(),
      respuestasSemanales:
          (json['respuestasSemanales'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(RespuestaSemanal.fromJson)
              .toList(),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Mirrors `MantenimientoSolicitudResponse`. [datos] carries the
/// type-specific payload (siniestro / servicio / llantas).
class SolicitudMantenimiento {
  final String id;
  final String folio;
  final TipoSolicitudMantenimiento tipo;
  final int? vehiculoId;
  final String unidad;
  final int? plantaId;
  final String planta;
  final int? solicitanteEmpleadoId;
  final String solicitante;
  final EstadoSolicitudMantenimiento estado;
  final DateTime? fechaReporte;
  final Map<String, dynamic> datos;
  final List<String> fotosUrls;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const SolicitudMantenimiento({
    required this.id,
    required this.folio,
    required this.tipo,
    this.vehiculoId,
    required this.unidad,
    this.plantaId,
    required this.planta,
    this.solicitanteEmpleadoId,
    required this.solicitante,
    required this.estado,
    this.fechaReporte,
    this.datos = const {},
    this.fotosUrls = const [],
    required this.createdAt,
    this.updatedAt,
  });

  SolicitudMantenimiento copyWith({EstadoSolicitudMantenimiento? estado}) {
    return SolicitudMantenimiento(
      id: id,
      folio: folio,
      tipo: tipo,
      vehiculoId: vehiculoId,
      unidad: unidad,
      plantaId: plantaId,
      planta: planta,
      solicitanteEmpleadoId: solicitanteEmpleadoId,
      solicitante: solicitante,
      estado: estado ?? this.estado,
      fechaReporte: fechaReporte,
      datos: datos,
      fotosUrls: fotosUrls,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory SolicitudMantenimiento.fromJson(Map<String, dynamic> json) {
    dynamic datosRaw = json['datos'];
    if (datosRaw is String && datosRaw.isNotEmpty) {
      try {
        datosRaw = _decodeDatos(datosRaw);
      } catch (_) {
        datosRaw = const <String, dynamic>{};
      }
    }
    return SolicitudMantenimiento(
      id: json['id']?.toString() ?? '',
      folio: json['folio'] as String? ?? '',
      tipo: TipoSolicitudMantenimiento.fromValue(json['tipo'] as String?),
      vehiculoId: (json['vehiculoId'] as num?)?.toInt(),
      unidad: json['unidad'] as String? ?? '',
      plantaId: (json['plantaId'] as num?)?.toInt(),
      planta: json['planta'] as String? ?? '',
      solicitanteEmpleadoId: (json['solicitanteEmpleadoId'] as num?)?.toInt(),
      solicitante: json['solicitante'] as String? ?? '',
      estado: EstadoSolicitudMantenimiento.fromValue(json['estado'] as String?),
      fechaReporte: DateTime.tryParse(json['fechaReporte'] as String? ?? ''),
      datos: datosRaw is Map
          ? Map<String, dynamic>.from(datosRaw)
          : const <String, dynamic>{},
      fotosUrls:
          ((json['fotosUrls'] ?? json['fotos']) as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    );
  }
}

Map<String, dynamic> _decodeDatos(String raw) {
  final decoded = jsonDecode(raw);
  return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
}

/// Global mantenimiento checklist configuration (`GET/PUT
/// /mantenimiento/configuracion/checklist`). [diaInicioSemana] is the ISO
/// weekday (1 = lunes … 7 = domingo) on which the 7-day window starts, the
/// same shape as `DateTime.weekday`.
class ConfiguracionChecklistMantenimiento {
  final int diaInicioSemana;

  const ConfiguracionChecklistMantenimiento({required this.diaInicioSemana});

  factory ConfiguracionChecklistMantenimiento.fromJson(
    Map<String, dynamic> json,
  ) {
    final dia = _asInt(json['diaInicioSemana']);
    return ConfiguracionChecklistMantenimiento(
      diaInicioSemana: (dia >= 1 && dia <= 7) ? dia : DateTime.monday,
    );
  }
}
