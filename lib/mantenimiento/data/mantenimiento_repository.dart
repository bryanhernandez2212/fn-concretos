import 'package:flutter/foundation.dart';
import '../../administracion/administracion_service.dart';
import '../../administracion/empleado.dart';
import '../../auth/auth_service.dart';
import '../../catalogo/catalogo_service.dart';
import '../../catalogo/planta.dart';
import '../../operaciones/operaciones_service.dart';
import '../../operaciones/vehiculo.dart';
import '../mantenimiento_service.dart';
import 'mantenimiento_models.dart';

String fechaIsoMnt(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "Today" as the backend evaluates it: the business timezone is
/// America/Mexico_City (UTC−6, without DST since 2022). Mirroring it here keeps
/// the daily answer on the server's day even if a device is set to another
/// timezone.
DateTime hoyMnt() {
  final cdmx = DateTime.now().toUtc().subtract(const Duration(hours: 6));
  return DateTime(cdmx.year, cdmx.month, cdmx.day);
}

/// Official paper format catalog (19 items: 14 daily + 5 weekly). Used as a
/// fallback/offline copy of `GET /mantenimiento/plantillas/revolvedor`.
const plantillaRevolvedorOficial = ChecklistPlantilla(
  id: 'rev_semanal_v1',
  titulo: 'LISTA DE VERIFICACIÓN DE UNIDAD REVOLVEDOR',
  items: [
    ChecklistItem(
      id: 1,
      seccion: ChecklistSeccion.diaria,
      orden: 1,
      texto: 'Revisa niveles de aceite de: Motor, Hidráulico',
    ),
    ChecklistItem(
      id: 2,
      seccion: ChecklistSeccion.diaria,
      orden: 2,
      texto: 'Revisar Nivel de Refrigerante.',
    ),
    ChecklistItem(
      id: 3,
      seccion: ChecklistSeccion.diaria,
      orden: 3,
      texto: 'Revisar Bandas y Mangueras.',
    ),
    ChecklistItem(
      id: 4,
      seccion: ChecklistSeccion.diaria,
      orden: 4,
      texto: 'Purgar Tanques de Combustible.',
    ),
    ChecklistItem(
      id: 5,
      seccion: ChecklistSeccion.diaria,
      orden: 5,
      texto: 'Purgar Tanques de Aire.',
    ),
    ChecklistItem(
      id: 6,
      seccion: ChecklistSeccion.diaria,
      orden: 6,
      texto:
          'Sistema Eléctrico (Marcha, Alternador, Indicadores, Claxon y Alarma Reversa).',
    ),
    ChecklistItem(
      id: 7,
      seccion: ChecklistSeccion.diaria,
      orden: 7,
      texto:
          'Sistema de Luces: Delanteras, Traseras, Direccionales, Stop e Intermitentes.',
    ),
    ChecklistItem(
      id: 8,
      seccion: ChecklistSeccion.diaria,
      orden: 8,
      texto:
          'Revisar Funcionamiento Correcto de Sistema de Frenos y Presión de Aire.',
    ),
    ChecklistItem(
      id: 9,
      seccion: ChecklistSeccion.diaria,
      orden: 9,
      texto: 'Revisar Presión de Aire en Llantas y su Estado.',
    ),
    ChecklistItem(
      id: 10,
      seccion: ChecklistSeccion.diaria,
      orden: 10,
      texto: 'Estado de la Transmisión, Diferenciales, Clutch y Dirección.',
    ),
    ChecklistItem(
      id: 11,
      seccion: ChecklistSeccion.diaria,
      orden: 11,
      texto: 'Estado de Suspensión Delantera y Trasera.',
    ),
    ChecklistItem(
      id: 12,
      seccion: ChecklistSeccion.diaria,
      orden: 12,
      texto: 'Alineación de Rodillos de la Olla, Canalón, Embudo y Pasarelas.',
    ),
    ChecklistItem(
      id: 13,
      seccion: ChecklistSeccion.diaria,
      orden: 13,
      texto: 'Limpieza General de Unidad Revolvedor.',
    ),
    ChecklistItem(
      id: 14,
      seccion: ChecklistSeccion.diaria,
      orden: 14,
      texto: 'Equipo de Seguridad (Casco, Extintor, Faja, Cinturón y Zapatos).',
    ),
    ChecklistItem(
      id: 15,
      seccion: ChecklistSeccion.semanal,
      orden: 15,
      texto:
          'Documentos: placas, tarjeta de circulación, licencia y póliza de seguro.',
    ),
    ChecklistItem(
      id: 16,
      seccion: ChecklistSeccion.semanal,
      orden: 16,
      texto: 'Funcionamiento del horómetro (anotar lectura).',
      requiereLectura: true,
    ),
    ChecklistItem(
      id: 17,
      seccion: ChecklistSeccion.semanal,
      orden: 17,
      texto: 'Revisar aspas y limpieza interior si es necesario.',
    ),
    ChecklistItem(
      id: 18,
      seccion: ChecklistSeccion.semanal,
      orden: 18,
      texto: 'Revisar filtro de aire (sacudir, no soplar).',
    ),
    ChecklistItem(
      id: 19,
      seccion: ChecklistSeccion.semanal,
      orden: 19,
      texto: 'Condiciones generales de engrasado.',
    ),
  ],
);

/// Shared, in-memory state for the Mantenimiento module, backed by the real
/// `operaciones-service` endpoints (see [MantenimientoService]). Held as a
/// singleton with [ChangeNotifier] because this app has no state-management
/// package — screens listen and rebuild.
class MantenimientoRepository extends ChangeNotifier {
  MantenimientoRepository._();

  static final MantenimientoRepository instance = MantenimientoRepository._();

  ChecklistPlantilla _plantilla = plantillaRevolvedorOficial;
  ChecklistPlantilla get plantilla => _plantilla;

  final List<UnidadMantenimiento> _unidades = [];
  List<UnidadMantenimiento> get unidades => List.unmodifiable(_unidades);

  final List<Planta> _plantasCat = [];
  List<String> get plantas =>
      List.unmodifiable([for (final p in _plantasCat) p.nombre]);

  String _operadorNombre = '';
  String get operadorNombre => _operadorNombre;

  int? get idEmpleado => AuthService.idEmpleado;

  String? _unidadAsignada;
  String? get unidadAsignada => _unidadAsignada;

  String _unidadActiva = '';
  String get unidadActiva => _unidadActiva;

  bool _contextoCargando = false;
  bool get contextoCargando => _contextoCargando;

  bool _cargado = false;
  bool get cargado => _cargado;

  final List<Checklist> _checklists = [];
  List<Checklist> get checklists => List.unmodifiable(_checklists);

  final List<SolicitudMantenimiento> _solicitudes = [];
  List<SolicitudMantenimiento> get solicitudes =>
      List.unmodifiable(_solicitudes);

  String? _lastSessionKey;
  bool _plantillaCargada = false;

  /// Global start weekday of the 7-day checklist window (1 = lunes … 7 =
  /// domingo), set by the Jefe de Mantenimiento. Mirrors
  /// `GET/PUT /mantenimiento/configuracion/checklist`.
  int _diaInicioSemana = DateTime.monday;
  int get diaInicioSemana => _diaInicioSemana;

  bool _configuracionCargada = false;
  bool get configuracionCargada => _configuracionCargada;

  // -------------------------------------------------------------------
  // Lookups
  // -------------------------------------------------------------------

  UnidadMantenimiento? unidadPorEconomico(String noEconomico) {
    for (final u in _unidades) {
      if (u.noEconomico == noEconomico) return u;
    }
    return null;
  }

  UnidadMantenimiento? get unidadActivaObj => unidadPorEconomico(_unidadActiva);

  Planta? plantaPorNombre(String nombre) {
    for (final p in _plantasCat) {
      if (p.nombre == nombre) return p;
    }
    return null;
  }

  Planta? plantaPorId(int? id) {
    if (id == null) return null;
    for (final p in _plantasCat) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Returns the checklist whose 7-day window contains today for [unidad]. The
  /// backend may start the window on any day (not necessarily Monday), so match
  /// by date range instead of a fixed weekday.
  Checklist? checklistSemanaActual(String unidad) {
    final hoyDate = hoyMnt();
    Checklist? candidato;
    for (final c in _checklists) {
      if (c.unidad != unidad) continue;
      final inicio = DateTime(
        c.semanaInicio.year,
        c.semanaInicio.month,
        c.semanaInicio.day,
      );
      final fin = DateTime(
        c.semanaFin.year,
        c.semanaFin.month,
        c.semanaFin.day,
      );
      final dentro = !hoyDate.isBefore(inicio) && !hoyDate.isAfter(fin);
      if (!dentro) continue;
      if (candidato == null || c.semanaInicio.isAfter(candidato.semanaInicio)) {
        candidato = c;
      }
    }
    return candidato;
  }

  Checklist? checklistPorId(String id) {
    for (final c in _checklists) {
      if (c.id == id) return c;
    }
    return null;
  }

  SolicitudMantenimiento? solicitudEnCache(String id) {
    for (final s in _solicitudes) {
      if (s.id == id) return s;
    }
    return null;
  }

  // -------------------------------------------------------------------
  // Carga inicial
  // -------------------------------------------------------------------

  Future<void> inicializar() async {
    if (_cargado) return;
    if (!_plantillaCargada) {
      try {
        final remota = await MantenimientoService.plantillaRevolvedor();
        _plantilla = _conTextosOficiales(remota);
        _plantillaCargada = true;
      } catch (_) {
        // Fallback: the local copy of the official plantilla.
        _plantilla = plantillaRevolvedorOficial;
      }
    }
    _cargado = true;
    notifyListeners();
  }

  /// The backend owns the plantilla structure (ids, sections, order), but the
  /// official paper wording lives in [plantillaRevolvedorOficial]. Override each
  /// concept's text by id so the app and the PDF always print the official
  /// format even if the backend wording drifts.
  static ChecklistPlantilla _conTextosOficiales(ChecklistPlantilla remota) {
    final textos = {
      for (final i in plantillaRevolvedorOficial.items) i.id: i.texto,
    };
    return ChecklistPlantilla(
      id: remota.id,
      titulo: remota.titulo,
      items: [
        for (final i in remota.items)
          ChecklistItem(
            id: i.id,
            seccion: i.seccion,
            orden: i.orden,
            texto: textos[i.id] ?? i.texto,
            requiereLectura: i.requiereLectura,
          ),
      ],
    );
  }

  Future<void> cargarContextoOperador({bool forzar = false}) async {
    await inicializar();

    if (!AuthService.isLoggedIn) {
      if (_lastSessionKey != null) {
        _unidades.clear();
        _plantasCat.clear();
        _operadorNombre = '';
        _unidadAsignada = null;
        _unidadActiva = '';
        _checklists.clear();
        _solicitudes.clear();
        _lastSessionKey = null;
        notifyListeners();
      }
      return;
    }

    final sessionKey = '${AuthService.idEmpleado}_${AuthService.username}';
    if (!forzar && _lastSessionKey == sessionKey && _unidades.isNotEmpty) {
      await Future.wait([
        _refrescarChecklists(silencioso: true),
        _refrescarSolicitudes(silencioso: true),
      ]);
      return;
    }

    _contextoCargando = true;
    notifyListeners();

    try {
      Future<T?> safe<T>(Future<T> Function() fn) async {
        try {
          return await fn();
        } catch (_) {
          return null;
        }
      }

      final idEmp = AuthService.idEmpleado;
      final results = await Future.wait([
        idEmp == null
            ? Future<EmpleadoResponse?>.value(null)
            : safe(() => AdministracionService.obtenerEmpleado(idEmp)),
        safe(() => CatalogoService.plantas()),
        safe(() => OperacionesService.vehiculos()),
      ]);

      final empleado = results[0] as EmpleadoResponse?;
      final plantasCat = results[1] as List<Planta>?;
      final vehiculos = results[2] as List<VehiculoResumen>?;

      final nombre = empleado?.nombreCompleto.trim();
      final user = AuthService.username?.trim();
      _operadorNombre = (nombre != null && nombre.isNotEmpty)
          ? nombre
          : ((user != null && user.isNotEmpty) ? user : '');

      _plantasCat
        ..clear()
        ..addAll(plantasCat ?? const <Planta>[]);

      final plantasMap = {for (final p in _plantasCat) p.id: p.nombre};

      _unidades.clear();
      _unidadAsignada = null;
      if (vehiculos != null && vehiculos.isNotEmpty) {
        UnidadMantenimiento? asignada;
        for (final v in vehiculos) {
          final numEco = v.numeroUnidad.trim();
          if (numEco.isEmpty) continue;
          final plantaNombre = plantasMap[v.plantaAsignadaId] ?? '';
          final item = UnidadMantenimiento(
            vehiculoId: v.id,
            noEconomico: numEco,
            placas: v.placas.trim(),
            modelo: '${v.marca} ${v.modelo}'.trim(),
            plantaId: v.plantaAsignadaId,
            planta: plantaNombre,
          );
          if (idEmp != null &&
              v.conductorAsignadoId == idEmp &&
              asignada == null) {
            asignada = item;
          } else {
            _unidades.add(item);
          }
        }
        if (asignada != null) {
          _unidades.insert(0, asignada);
          _unidadAsignada = asignada.noEconomico;
        }
        if (_unidades.isNotEmpty) {
          final existeActiva = _unidades.any(
            (u) => u.noEconomico == _unidadActiva,
          );
          if (!existeActiva) {
            _unidadActiva = _unidadAsignada ?? _unidades.first.noEconomico;
          }
        } else {
          _unidadActiva = '';
        }
      }

      _lastSessionKey = sessionKey;
      notifyListeners();

      await Future.wait([
        _refrescarChecklists(silencioso: true),
        _refrescarSolicitudes(silencioso: true),
      ]);
    } finally {
      _contextoCargando = false;
      notifyListeners();
    }
  }

  void seleccionarUnidad(String noEconomico) {
    if (_unidadActiva == noEconomico) return;
    _unidadActiva = noEconomico;
    notifyListeners();
  }

  Future<void> refrescar({bool silencioso = false}) async {
    await Future.wait([
      _refrescarChecklists(silencioso: silencioso),
      _refrescarSolicitudes(silencioso: silencioso),
    ]);
  }

  Future<void> _refrescarChecklists({bool silencioso = false}) async {
    if (!silencioso) {
      _contextoCargando = true;
      notifyListeners();
    }
    try {
      final lista = await MantenimientoService.checklists();
      _checklists
        ..clear()
        ..addAll(lista);
      if (!silencioso) notifyListeners();
    } catch (_) {
      // Best-effort: keep whatever was cached.
    } finally {
      if (!silencioso) {
        _contextoCargando = false;
        notifyListeners();
      }
    }
  }

  Future<void> _refrescarSolicitudes({bool silencioso = false}) async {
    try {
      final lista = await MantenimientoService.solicitudes();
      _solicitudes
        ..clear()
        ..addAll(lista);
      if (!silencioso) notifyListeners();
    } catch (_) {
      // Best-effort: keep whatever was cached.
    }
  }

  // -------------------------------------------------------------------
  // Checklists
  // -------------------------------------------------------------------

  Future<Checklist?> obtenerOCrearChecklistActual(String unidad) async {
    final unitObj = unidadPorEconomico(unidad);
    if (unitObj == null) {
      throw Exception('Unidad no encontrada');
    }
    final chk = await MantenimientoService.checklistActual(
      vehiculoId: unitObj.vehiculoId,
    );
    if (chk == null) return null;
    // `POST /checklists/actual` only returns the draft header; the daily
    // answers live in the authoritative detail endpoint. Re-read it so the
    // marks persist across screen re-entries. Fall back to the draft header
    // if the detail read fails (e.g. offline) so the screen still opens.
    Checklist autoritativo = chk;
    try {
      autoritativo = await MantenimientoService.checklist(chk.id);
    } catch (_) {
      // Keep the draft header as a best-effort fallback.
    }
    _upsertChecklist(autoritativo);
    notifyListeners();
    return autoritativo;
  }

  Future<Checklist?> guardarBorrador(
    String checklistId, {
    String? realizo,
    String? fallasObservaciones,
    String? firmaUrl,
    List<RespuestaSemanal>? respuestasSemanales,
  }) async {
    final chk = await MantenimientoService.actualizarChecklist(
      checklistId,
      realizo: realizo,
      fallasObservaciones: fallasObservaciones,
      firmaUrl: firmaUrl,
      respuestasSemanales: respuestasSemanales,
    );
    if (chk == null) return null;
    _upsertChecklist(chk);
    notifyListeners();
    return chk;
  }

  Future<Checklist?> registrarRespuestaDiaria({
    required String checklistId,
    required int itemId,
    required String fechaIso,
    required bool? cumple,
  }) async {
    final chk = await MantenimientoService.registrarRespuestaDiaria(
      checklistId,
      itemId: itemId,
      fecha: fechaIso,
      cumple: cumple,
    );
    if (chk == null) return null;
    _upsertChecklist(chk);
    notifyListeners();
    return chk;
  }

  Future<Checklist?> enviarChecklist(String checklistId) async {
    final chk = await MantenimientoService.enviarChecklist(checklistId);
    if (chk == null) return null;
    _upsertChecklist(chk);
    notifyListeners();
    return chk;
  }

  Future<Checklist?> revisarChecklist(String checklistId) async {
    final chk = await MantenimientoService.revisarChecklist(checklistId);
    if (chk == null) return null;
    _upsertChecklist(chk);
    notifyListeners();
    return chk;
  }

  void _upsertChecklist(Checklist chk) {
    final idx = _checklists.indexWhere((c) => c.id == chk.id);
    if (idx == -1) {
      _checklists.insert(0, chk);
    } else {
      _checklists[idx] = chk;
    }
  }

  // -------------------------------------------------------------------
  // Solicitudes
  // -------------------------------------------------------------------

  Future<SolicitudMantenimiento?> crearSolicitud({
    required TipoSolicitudMantenimiento tipo,
    required int vehiculoId,
    required String unidad,
    int? plantaId,
    required String planta,
    int? solicitanteEmpleadoId,
    required String solicitante,
    required Map<String, dynamic> datos,
    List<String> fotosUrls = const [],
  }) async {
    final sol = await MantenimientoService.crearSolicitud(
      tipo: tipo,
      vehiculoId: vehiculoId,
      unidad: unidad,
      plantaId: plantaId,
      planta: planta,
      solicitanteEmpleadoId: solicitanteEmpleadoId,
      solicitante: solicitante,
      datos: datos,
      fotosUrls: fotosUrls,
    );
    if (sol == null) return null;
    _solicitudes.insert(0, sol);
    notifyListeners();
    return sol;
  }

  Future<SolicitudMantenimiento> solicitudPorId(String id) async {
    final cached = solicitudEnCache(id);
    if (cached != null) return cached;
    final sol = await MantenimientoService.solicitud(id);
    final idx = _solicitudes.indexWhere((s) => s.id == sol.id);
    if (idx == -1) {
      _solicitudes.insert(0, sol);
    } else {
      _solicitudes[idx] = sol;
    }
    notifyListeners();
    return sol;
  }

  Future<SolicitudMantenimiento?> cambiarEstadoSolicitud(
    String solicitudId,
    EstadoSolicitudMantenimiento nuevoEstado, {
    String? comentario,
  }) async {
    final sol = await MantenimientoService.cambiarEstatus(
      solicitudId,
      estado: nuevoEstado,
      comentarioResolucion: comentario,
    );
    if (sol == null) return null;
    final idx = _solicitudes.indexWhere((s) => s.id == sol.id);
    if (idx == -1) {
      _solicitudes.insert(0, sol);
    } else {
      _solicitudes[idx] = sol;
    }
    notifyListeners();
    return sol;
  }

  // -------------------------------------------------------------------
  // Configuración del checklist
  // -------------------------------------------------------------------

  /// Loads the global start weekday the Jefe de Mantenimiento configured.
  /// Best-effort: on failure the current/default (Monday) value is kept.
  Future<void> cargarConfiguracion({bool forzar = false}) async {
    if (_configuracionCargada && !forzar) return;
    try {
      final cfg = await MantenimientoService.configuracionChecklist();
      _diaInicioSemana = cfg.diaInicioSemana;
      _configuracionCargada = true;
      notifyListeners();
    } catch (_) {
      // Best-effort: keep whatever was cached (default Monday).
    }
  }

  /// Persists the global start weekday (Jefe de Mantenimiento only). Returns
  /// true when it was saved now, false when it was queued to be sent later.
  Future<bool> guardarDiaInicio(int dia) async {
    final cfg = await MantenimientoService.actualizarDiaInicio(dia);
    if (cfg == null) return false;
    _diaInicioSemana = cfg.diaInicioSemana;
    _configuracionCargada = true;
    notifyListeners();
    return true;
  }

  // -------------------------------------------------------------------
  // Evidencias / firmas (presigned)
  // -------------------------------------------------------------------

  /// Requests a presigned URL for [carpeta]/[nombreArchivo], uploads [bytes]
  /// directly to storage, and returns the resulting `publicUrl` — ready to be
  /// saved onto a checklist's `firmaUrl` or a solicitud's `fotosUrls`.
  Future<String> subirEvidencia({
    required String carpeta,
    required String nombreArchivo,
    required String contentType,
    required List<int> bytes,
  }) async {
    final presigned = await OperacionesService.presignedUploadUrl(
      carpeta: carpeta,
      nombreArchivo: nombreArchivo,
      contentType: contentType,
    );
    await OperacionesService.subirArchivoPresignado(
      presigned.uploadUrl,
      bytes,
      contentType,
    );
    return presigned.publicUrl;
  }

  /// Convenience for callers that hold raw [Uint8List] (e.g. a PNG signature).
  Future<String> subirBytes({
    required String carpeta,
    required String nombreArchivo,
    required String contentType,
    required Uint8List bytes,
  }) => subirEvidencia(
    carpeta: carpeta,
    nombreArchivo: nombreArchivo,
    contentType: contentType,
    bytes: bytes,
  );
}
