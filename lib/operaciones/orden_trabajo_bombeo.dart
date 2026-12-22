/// Mirrors `OrdenTrabajoBombeoResponse` from the `operaciones` service — the
/// digital version of the paper "orden de trabajo de bombeo" an Operador de
/// Bomba fills in per turno. The backend generates `folio`
/// (`OTB-YYYYMMDD-####`) on open, and `volumenPorCobrar` on close (the sum
/// of `metrosBombeados` over the remisiones linked to it).
class OrdenTrabajoBombeo {
  final int id;
  final String folio;

  /// "propio" (default) or "renta". A "renta" turno pumps a third party's
  /// concrete, so it has no real remisiones to link — the operator captures
  /// each trip by hand instead (see [RemisionManual]).
  final String? tipoTurno;
  final int? vehiculoBombaId;
  final String? vehiculoBombaNumeroUnidad;
  final int? conductorBombaId;
  final String? auxiliarNombre;
  final String? clienteNombre;
  final String? direccionObra;
  final String? entreCalles;
  final String? telefono;
  final String? solicitadoPor;
  final String? fecha;

  /// "HH:mm" columns from the paper vale — optional, captured on open.
  final String? horaCitada;
  final String? horaAc;
  final double? horometroInicio;
  final double? horometroFin;

  /// Tubería de bombeo, three independent captures (the paper captures all
  /// three; `total` is NOT computed as vertical + horizontal).
  final double? metrosTuberiaVertical;
  final double? metrosTuberiaHorizontal;
  final double? metrosTuberiaTotal;

  /// Only meaningful on a "renta" turno.
  final String? premezclador;
  final double? precioPorM3;
  final double? volumenPorCobrar;
  final double? importeRecibo;
  final bool? tieneRecibo;
  final String? folioRecibo;
  final String? encargadoObraNombre;

  /// Signature URLs (publicUrl from a presigned upload), captured on close.
  final String? auxiliarFirmaUrl;
  final String? operadorFirmaUrl;
  final String? encargadoObraFirmaUrl;
  final String? observaciones;
  final String estatus;
  final DateTime? createdAt;
  final DateTime? cerradoEn;
  final int? totalRemisiones;

  const OrdenTrabajoBombeo({
    required this.id,
    required this.folio,
    this.tipoTurno,
    this.vehiculoBombaId,
    this.vehiculoBombaNumeroUnidad,
    this.conductorBombaId,
    this.auxiliarNombre,
    this.clienteNombre,
    this.direccionObra,
    this.entreCalles,
    this.telefono,
    this.solicitadoPor,
    this.fecha,
    this.horaCitada,
    this.horaAc,
    this.horometroInicio,
    this.horometroFin,
    this.metrosTuberiaVertical,
    this.metrosTuberiaHorizontal,
    this.metrosTuberiaTotal,
    this.premezclador,
    this.precioPorM3,
    this.volumenPorCobrar,
    this.importeRecibo,
    this.tieneRecibo,
    this.folioRecibo,
    this.encargadoObraNombre,
    this.auxiliarFirmaUrl,
    this.operadorFirmaUrl,
    this.encargadoObraFirmaUrl,
    this.observaciones,
    required this.estatus,
    this.createdAt,
    this.cerradoEn,
    this.totalRemisiones,
  });

  bool get abierto => estatus == 'abierto';
  bool get esRenta => tipoTurno == 'renta';

  factory OrdenTrabajoBombeo.fromJson(Map<String, dynamic> json) {
    return OrdenTrabajoBombeo(
      id: _toInt(json['id']) ?? 0,
      folio: json['folio'] as String? ?? '',
      tipoTurno: json['tipoTurno'] as String?,
      vehiculoBombaId: _toInt(json['vehiculoBombaId']),
      vehiculoBombaNumeroUnidad: json['vehiculoBombaNumeroUnidad'] as String?,
      conductorBombaId: _toInt(json['conductorBombaId']),
      auxiliarNombre: json['auxiliarNombre'] as String?,
      clienteNombre: json['clienteNombre'] as String?,
      direccionObra: json['direccionObra'] as String?,
      entreCalles: json['entreCalles'] as String?,
      telefono: json['telefono'] as String?,
      solicitadoPor: json['solicitadoPor'] as String?,
      fecha: json['fecha'] as String?,
      horaCitada: json['horaCitada'] as String?,
      horaAc: json['horaAc'] as String?,
      horometroInicio: _toDouble(json['horometroInicio']),
      horometroFin: _toDouble(json['horometroFin']),
      metrosTuberiaVertical: _toDouble(json['metrosTuberiaVertical']),
      metrosTuberiaHorizontal: _toDouble(json['metrosTuberiaHorizontal']),
      metrosTuberiaTotal: _toDouble(json['metrosTuberiaTotal']),
      premezclador: json['premezclador'] as String?,
      precioPorM3: _toDouble(json['precioPorM3']),
      volumenPorCobrar: _toDouble(json['volumenPorCobrar']),
      importeRecibo: _toDouble(json['importeRecibo']),
      tieneRecibo: json['tieneRecibo'] as bool?,
      folioRecibo: json['folioRecibo'] as String?,
      encargadoObraNombre: json['encargadoObraNombre'] as String?,
      auxiliarFirmaUrl: json['auxiliarFirmaUrl'] as String?,
      operadorFirmaUrl: json['operadorFirmaUrl'] as String?,
      encargadoObraFirmaUrl: json['encargadoObraFirmaUrl'] as String?,
      observaciones: json['observaciones'] as String?,
      estatus: json['estatus'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      cerradoEn: DateTime.tryParse(json['cerradoEn'] as String? ?? ''),
      totalRemisiones: _toInt(json['totalRemisiones']),
    );
  }
}

int? _toInt(dynamic v) =>
    v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

double? _toDouble(dynamic v) =>
    v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

/// The hito sequence a [RemisionManual] advances through, one at a time.
/// Mirrors the backend: skipping or repeating a step is a 400.
enum HitoManual {
  pendiente,
  enObra,
  descargando,
  completado;

  /// `evento` string the backend expects for this step (the target state).
  String get evento => switch (this) {
    HitoManual.pendiente => 'pendiente',
    HitoManual.enObra => 'en_obra',
    HitoManual.descargando => 'descargando',
    HitoManual.completado => 'completado',
  };

  String get label => switch (this) {
    HitoManual.pendiente => 'Pendiente',
    HitoManual.enObra => 'En obra',
    HitoManual.descargando => 'Descargando',
    HitoManual.completado => 'Completado',
  };

  static HitoManual fromBackend(String estatus) => switch (estatus) {
    'en_obra' => HitoManual.enObra,
    'descargando' => HitoManual.descargando,
    'completado' => HitoManual.completado,
    _ => HitoManual.pendiente,
  };
}

/// A manually captured trip on a "renta" [OrdenTrabajoBombeo] (the paper's
/// rows when pumping a third party's concrete, with no real remisión). The
/// operator adds it with a folio + m³ and advances its hitos by hand.
class RemisionManual {
  final int id;
  final int ordenTrabajoBombeoId;
  final String folioManual;
  final double? metrosM3;
  final String? observaciones;
  final String estatus;
  final DateTime? horaLlegadaObra;
  final DateTime? horaInicioDescarga;
  final DateTime? horaFinDescarga;

  const RemisionManual({
    required this.id,
    required this.ordenTrabajoBombeoId,
    required this.folioManual,
    this.metrosM3,
    this.observaciones,
    required this.estatus,
    this.horaLlegadaObra,
    this.horaInicioDescarga,
    this.horaFinDescarga,
  });

  HitoManual get hito => HitoManual.fromBackend(estatus);

  /// The next hito this trip can advance to, or null when ya completado.
  HitoManual? get siguienteHito => switch (hito) {
    HitoManual.pendiente => HitoManual.enObra,
    HitoManual.enObra => HitoManual.descargando,
    HitoManual.descargando => HitoManual.completado,
    HitoManual.completado => null,
  };

  factory RemisionManual.fromJson(Map<String, dynamic> json) {
    return RemisionManual(
      id: _toInt(json['id']) ?? 0,
      ordenTrabajoBombeoId: _toInt(json['ordenTrabajoBombeoId']) ?? 0,
      folioManual: json['folioManual'] as String? ?? '',
      metrosM3: _toDouble(json['metrosM3']),
      observaciones: json['observaciones'] as String?,
      estatus: json['estatus'] as String? ?? 'pendiente',
      horaLlegadaObra: DateTime.tryParse(
        json['horaLlegadaObra'] as String? ?? '',
      ),
      horaInicioDescarga: DateTime.tryParse(
        json['horaInicioDescarga'] as String? ?? '',
      ),
      horaFinDescarga: DateTime.tryParse(
        json['horaFinDescarga'] as String? ?? '',
      ),
    );
  }
}

/// Mirrors the `POST /ordenes-trabajo-bombeo/{id}/vincular-remision` response:
/// the remisión that was just linked to the turno.
class RemisionVinculada {
  final int remisionId;
  final String folioRemision;
  final double? metrosCargados;
  final String? vehiculoBombaNumeroUnidad;

  const RemisionVinculada({
    required this.remisionId,
    required this.folioRemision,
    this.metrosCargados,
    this.vehiculoBombaNumeroUnidad,
  });

  factory RemisionVinculada.fromJson(Map<String, dynamic> json) {
    return RemisionVinculada(
      remisionId: _toInt(json['remisionId']) ?? 0,
      folioRemision: json['folioRemision'] as String? ?? '',
      metrosCargados: _toDouble(json['metrosCargados']),
      vehiculoBombaNumeroUnidad: json['vehiculoBombaNumeroUnidad'] as String?,
    );
  }
}
