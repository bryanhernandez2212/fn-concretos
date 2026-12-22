import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';
import '../pdf/mantenimiento_pdf.dart';
import 'firma_pad_sheet.dart';

/// Day labels indexed by `DateTime.weekday - 1` (Monday = 0). Use these only
/// through [_nombreDiaDe] / [_letraDiaDe]; the 7-day window may start on any
/// weekday, so the position inside the window is not the weekday index.
const _diasCortos = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
const _diasNombres = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

String _nombreDiaDe(DateTime d) => _diasNombres[d.weekday - 1];
String _letraDiaDe(DateTime d) => _diasCortos[d.weekday - 1];

class ChecklistScreen extends StatefulWidget {
  final String checklistId;
  final MantenimientoRepository repo;

  const ChecklistScreen({
    super.key,
    required this.checklistId,
    required this.repo,
  });

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  final _scrollCtrl = ScrollController();
  ChecklistSeccion _seccionActiva = ChecklistSeccion.diaria;
  late int _diaIdx; // 0..6 dentro de la ventana (arranca en el día actual)
  late TextEditingController _realizoCtrl;
  late TextEditingController _obsCtrl;
  final Map<int, TextEditingController> _semComCtrls = {};
  final Map<int, TextEditingController> _semLectCtrls = {};
  bool _enviando = false;
  bool _imprimiendo = false;
  Timer? _debounce;

  Checklist? get _checklist => widget.repo.checklistPorId(widget.checklistId);

  @override
  void initState() {
    super.initState();
    final c0 = _checklist;
    _diaIdx = c0 == null ? 0 : _idxDeFecha(c0, hoyMnt());
    final c = _checklist;
    _realizoCtrl = TextEditingController(text: c?.realizo ?? '');
    _obsCtrl = TextEditingController(text: c?.fallasObservaciones ?? '');
    for (final item in widget.repo.plantilla.semanales) {
      final r = c?.respuestaSemanalPara(item.id);
      _semComCtrls[item.id] = TextEditingController(text: r?.comentario ?? '');
      if (item.requiereLectura) {
        _semLectCtrls[item.id] = TextEditingController(text: r?.lectura ?? '');
      }
    }
    widget.repo.addListener(_onRepoChange);
  }

  void _onRepoChange() {
    if (!mounted) return;
    final c = _checklist;
    if (c != null &&
        !c.esSoloLectura &&
        _realizoCtrl.text.trim().isEmpty &&
        widget.repo.operadorNombre.isNotEmpty) {
      _realizoCtrl.text = widget.repo.operadorNombre;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.repo.removeListener(_onRepoChange);
    _scrollCtrl.dispose();
    _realizoCtrl.dispose();
    _obsCtrl.dispose();
    for (final c in _semComCtrls.values) {
      c.dispose();
    }
    for (final c in _semLectCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime _fechaDateDeIdx(Checklist c, int idx) =>
      c.semanaInicio.add(Duration(days: idx));

  /// Position (0..6) of [d] inside the checklist's 7-day window. The window may
  /// start on any weekday, so this is not `d.weekday - 1`.
  int _idxDeFecha(Checklist c, DateTime d) {
    final inicio = DateTime(
      c.semanaInicio.year,
      c.semanaInicio.month,
      c.semanaInicio.day,
    );
    final target = DateTime(d.year, d.month, d.day);
    return target.difference(inicio).inDays.clamp(0, 6);
  }

  String _fechaDeDiaIdx(Checklist c, int idx) =>
      fechaIsoMnt(_fechaDateDeIdx(c, idx));

  List<RespuestaSemanal> _construirSemanales(Checklist c) {
    final semanales = <RespuestaSemanal>[];
    for (final item in widget.repo.plantilla.semanales) {
      final prev = c.respuestaSemanalPara(item.id);
      semanales.add(
        RespuestaSemanal(
          itemId: item.id,
          fecha: prev?.fecha ?? fechaIsoMnt(hoyMnt()),
          comentario: _semComCtrls[item.id]?.text ?? '',
          lectura: item.requiereLectura ? _semLectCtrls[item.id]?.text : null,
        ),
      );
    }
    return semanales;
  }

  /// Debounces the text-field autosave so typing doesn't fire one request per
  /// keystroke.
  void _programarGuardadoTextos() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _guardarTextos);
  }

  /// Persists only [realizo] / [fallasObservaciones] — the backend rejects
  /// weekly answers until every day of the week is complete, so they are saved
  /// separately.
  Future<void> _guardarTextos() async {
    final c = _checklist;
    if (c == null || c.esSoloLectura) return;
    try {
      final guardado = await widget.repo.guardarBorrador(
        c.id,
        realizo: _realizoCtrl.text,
        fallasObservaciones: _obsCtrl.text,
      );
      if (guardado == null && mounted) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
      }
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    }
  }

  /// Persists the five weekly answers. Only called from the weekly section,
  /// which is gated behind the 7 complete days the backend requires.
  Future<void> _guardarSemanales() async {
    final c = _checklist;
    if (c == null || c.esSoloLectura) return;
    try {
      final guardado = await widget.repo.guardarBorrador(
        c.id,
        respuestasSemanales: _construirSemanales(c),
      );
      if (guardado == null && mounted) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
      }
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    }
  }

  int _diasCompletos(Checklist c, int totalDiarias) {
    var count = 0;
    for (var i = 0; i < 7; i++) {
      if (c.revisadosEnFecha(_fechaDeDiaIdx(c, i)) >= totalDiarias) {
        count++;
      }
    }
    return count;
  }

  void _seleccionarDia(Checklist c, int idx) {
    setState(() => _diaIdx = idx);
  }

  void _cambiarSeccion(Checklist c, ChecklistSeccion seccion) {
    if (seccion == ChecklistSeccion.semanal && !c.esSoloLectura) {
      final totalDiarias = widget.repo.plantilla.diarias.length;
      final completos = _diasCompletos(c, totalDiarias);
      if (completos < 7) {
        AppSnack.info(
          context,
          'Completa los $totalDiarias conceptos de cada día de la semana ($completos/7 días completos) para habilitar la semanal',
        );
        return;
      }
    }
    setState(() => _seccionActiva = seccion);
  }

  Future<void> _marcarRespuestaDiaria(
    Checklist c,
    ChecklistItem item,
    bool cumple,
  ) async {
    if (c.esSoloLectura) return;
    final fechaIso = _fechaDeDiaIdx(c, _diaIdx);
    final fechaDate = _fechaDateDeIdx(c, _diaIdx);
    if (fechaDate.isAfter(hoyMnt())) {
      AppSnack.info(
        context,
        'Aún no llega ese día (${_nombreDiaDe(fechaDate)})',
      );
      return;
    }
    final actual = c.respuestaPara(item.id, fechaIso);
    final nuevoValor = actual?.cumple == cumple ? null : cumple;
    final totalDiarias = widget.repo.plantilla.diarias.length;
    final antesRevisados = c.revisadosEnFecha(fechaIso);
    try {
      final updated = await widget.repo.registrarRespuestaDiaria(
        checklistId: c.id,
        itemId: item.id,
        fechaIso: fechaIso,
        cumple: nuevoValor,
      );
      if (updated == null) {
        if (mounted) {
          AppSnack.info(
            context,
            'Sin conexión · se guardó y se sincronizará automáticamente',
          );
        }
        return;
      }
      final ahoraRevisados = updated.revisadosEnFecha(fechaIso);
      if (mounted &&
          antesRevisados < totalDiarias &&
          ahoraRevisados >= totalDiarias) {
        AppSnack.success(
          context,
          'Check diario de ${_nombreDiaDe(_fechaDateDeIdx(c, _diaIdx))} completado y guardado',
        );
      }
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      if (mounted) AppSnack.error(context, 'No se pudo guardar: $e');
    }
  }

  Future<void> _elegirFechaSemanal(Checklist c, ChecklistItem item) async {
    if (c.esSoloLectura) return;
    final prev = c.respuestaSemanalPara(item.id);
    final initial = DateTime.tryParse(prev?.fecha ?? '') ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: c.semanaInicio.subtract(const Duration(days: 7)),
      lastDate: c.semanaFin.add(const Duration(days: 7)),
      locale: const Locale('es'),
    );
    if (picked == null || !mounted) return;

    final list = _construirSemanales(c);
    final idx = list.indexWhere((r) => r.itemId == item.id);
    list[idx] = RespuestaSemanal(
      itemId: item.id,
      fecha: fechaIsoMnt(picked),
      comentario: list[idx].comentario,
      lectura: item.requiereLectura ? list[idx].lectura : null,
    );
    try {
      final guardado = await widget.repo.guardarBorrador(
        c.id,
        respuestasSemanales: list,
      );
      if (guardado == null && mounted) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
      }
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    }
  }

  Future<void> _capturarFirma(Checklist c) async {
    if (c.esSoloLectura) return;
    _debounce?.cancel();
    await _guardarTextos();
    if (!mounted) return;
    final firmaBytes = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => const FirmaPadScreen(
          titulo: 'Firma responsable de planta',
          subtitulo: 'Firma para validar el check list semanal',
        ),
      ),
    );
    if (firmaBytes == null || !mounted) return;
    final latest = _checklist ?? c;
    setState(() => _enviando = true);
    try {
      final firmaUrl = await widget.repo.subirBytes(
        carpeta: 'mantenimiento-firmas',
        nombreArchivo:
            'firma_${latest.folio}_${DateTime.now().millisecondsSinceEpoch}.png',
        contentType: 'image/png',
        bytes: firmaBytes,
      );
      final guardado = await widget.repo.guardarBorrador(
        latest.id,
        firmaUrl: firmaUrl,
      );
      if (!mounted) return;
      if (guardado == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      AppSnack.success(context, 'Firma guardada');
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _enviar(Checklist c) async {
    final latest = _checklist ?? c;
    if (!mounted) return;

    if (latest.realizo.trim().isEmpty && _realizoCtrl.text.trim().isEmpty) {
      AppSnack.error(context, 'Captura quién realizó la revisión');
      return;
    }
    final totalDiarias = widget.repo.plantilla.diarias.length;
    final diasCompletos = _diasCompletos(latest, totalDiarias);
    if (diasCompletos < 7) {
      setState(() => _seccionActiva = ChecklistSeccion.diaria);
      AppSnack.error(
        context,
        'Completa todos los días de la semana antes de enviar ($diasCompletos/7 días completos)',
      );
      return;
    }
    final horometro =
        (_semLectCtrls[16]?.text ??
                latest.respuestaSemanalPara(16)?.lectura ??
                '')
            .trim();
    if (horometro.isEmpty) {
      setState(() => _seccionActiva = ChecklistSeccion.semanal);
      AppSnack.error(
        context,
        'Captura la lectura del horómetro en Revisión Semanal (concepto 16)',
      );
      return;
    }
    if (latest.firmaUrl == null || latest.firmaUrl!.isEmpty) {
      setState(() => _seccionActiva = ChecklistSeccion.semanal);
      AppSnack.error(
        context,
        'Captura la firma del responsable en Revisión Semanal',
      );
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt(ctx),
        title: const Text('Enviar al jefe de mantenimiento'),
        content: Text(
          'Una vez enviado el check list ${latest.folio}, pasará a solo lectura. ¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: botonPrimarioJp(),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _enviando = true);
    try {
      _debounce?.cancel();
      final guardado = await widget.repo.guardarBorrador(
        latest.id,
        realizo: _realizoCtrl.text,
        fallasObservaciones: _obsCtrl.text,
        respuestasSemanales: _construirSemanales(latest),
      );
      final enviado = await widget.repo.enviarChecklist(latest.id);
      if (!mounted) return;
      if (guardado == null || enviado == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      AppSnack.success(context, 'Check list enviado al jefe de mantenimiento');
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _exportarPdf(Checklist c, {required bool compartir}) async {
    _debounce?.cancel();
    await _guardarTextos();
    final latest = _checklist ?? c;
    setState(() => _imprimiendo = true);
    try {
      if (compartir) {
        await MantenimientoPdf.compartirChecklist(
          latest,
          widget.repo.plantilla,
        );
      } else {
        await MantenimientoPdf.imprimirChecklist(latest, widget.repo.plantilla);
      }
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo generar el PDF');
    } finally {
      if (mounted) setState(() => _imprimiendo = false);
    }
  }

  void _mostrarOpcionesPdf(Checklist c) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceAlt(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetHeader(
                title: 'Documento PDF · ${c.folio}',
                subtitle: 'Formato tamaño carta en una hoja',
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _exportarPdf(c, compartir: false);
                  },
                  style: botonPrimarioJp(),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text(
                    'Imprimir / Vista previa',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _exportarPdf(c, compartir: true);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text(ctx),
                    side: BorderSide(color: AppColors.border(ctx)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text(
                    'Compartir PDF',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _checklist;
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    if (c == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Check list semanal')),
        body: const Center(child: Text('No se encontró el check list')),
      );
    }

    final diarias = widget.repo.plantilla.diarias;
    final semanales = widget.repo.plantilla.semanales;
    final fechaDate = _fechaDateDeIdx(c, _diaIdx);
    final fechaDia = fechaIsoMnt(fechaDate);
    final hoyIso = fechaIsoMnt(hoyMnt());
    final hoyIdx = _idxDeFecha(c, hoyMnt());
    final revisadosDia = c.revisadosEnFecha(fechaDia);
    final diasCompletos = _diasCompletos(c, diarias.length);
    final todasDiariasCompletas = diasCompletos >= 7;
    final semanalBloqueada = !c.esSoloLectura && !todasDiariasCompletas;
    final esHoy = fechaDia == hoyIso;
    final bloqueadoPorDia = !c.esSoloLectura && fechaDate.isAfter(hoyMnt());

    return Scaffold(
      appBar: AppBar(
        title: Text('${c.unidad} · ${c.folio}'),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
        actions: [
          IconButton(
            icon: _imprimiendo
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print_outlined),
            tooltip: 'Imprimir / Exportar PDF',
            onPressed: _imprimiendo ? null : () => _mostrarOpcionesPdf(c),
          ),
        ],
      ),
      body: ListView(
        controller: _scrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          // Encabezado
          FieldGroup(
            expand: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'LISTA DE VERIFICACIÓN',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: AppColors.accentFg(context),
                        ),
                      ),
                    ),
                    MntEstadoBadge(
                      label: c.estado.label,
                      color: switch (c.estado) {
                        EstadoChecklist.borrador => AppColors.warning,
                        EstadoChecklist.enviado => AppColors.accent,
                        EstadoChecklist.revisado => AppColors.success,
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DatoRow(label: 'Folio', value: c.folio),
                DatoRow(label: 'Planta', value: c.planta),
                DatoRow(
                  label: 'Vehículo',
                  value: () {
                    for (final u in widget.repo.unidades) {
                      if (u.noEconomico == c.unidad) {
                        final extras = [
                          if (u.placas.isNotEmpty) u.placas,
                          if (u.modelo.isNotEmpty) u.modelo,
                        ];
                        return extras.isEmpty
                            ? c.unidad
                            : '${c.unidad} · ${extras.join(' · ')}';
                      }
                    }
                    return c.unidad;
                  }(),
                ),
                DatoRow(label: 'Fecha', value: formatoFechaMnt(hoyMnt())),
                DatoRow(
                  label: 'Semana',
                  value:
                      'Del ${formatoFechaMnt(c.semanaInicio)} al ${formatoFechaMnt(c.semanaFin)}',
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _realizoCtrl,
                  readOnly: c.esSoloLectura,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(context, 'Realizó'),
                  onChanged: (_) => _programarGuardadoTextos(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Selector de revisión: Diaria vs Semanal
          _SelectorRevision(
            activa: _seccionActiva,
            progresoDiaria: '$diasCompletos/7 días',
            semanalBloqueada: semanalBloqueada,
            onChanged: (s) => _cambiarSeccion(c, s),
          ),
          const SizedBox(height: 16),

          if (_seccionActiva == ChecklistSeccion.diaria) ...[
            // Selector del día + progreso del día elegido
            FieldGroup(
              expand: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${esHoy ? 'Hoy · ' : ''}${_nombreDiaDe(fechaDate)} ${formatoFechaMnt(fechaDate)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: textColor,
                          ),
                        ),
                      ),
                      Text(
                        '$revisadosDia de ${diarias.length} · $diasCompletos/7 días',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentFg(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: revisadosDia / diarias.length,
                      minHeight: 8,
                      backgroundColor: AppColors.border(context),
                      valueColor: const AlwaysStoppedAnimation(
                        AppColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = 0; i < 7; i++)
                        _BotonDiaSemana(
                          letra: _letraDiaDe(_fechaDateDeIdx(c, i)),
                          fecha: _fechaDateDeIdx(c, i),
                          seleccionado: i == _diaIdx,
                          esHoy: _fechaDeDiaIdx(c, i) == hoyIso,
                          revisados: c.revisadosEnFecha(_fechaDeDiaIdx(c, i)),
                          total: diarias.length,
                          onTap: () => _seleccionarDia(c, i),
                        ),
                    ],
                  ),
                  if (bloqueadoPorDia) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.schedule_outlined,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Aún no llega · Hoy es ${_nombreDiaDe(hoyMnt())}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _seleccionarDia(c, hoyIdx),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              'Ir a hoy',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.accentFg(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            Text(
              'REVISIÓN DIARIA · ${_nombreDiaDe(fechaDate).toUpperCase()}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 10),

            for (final item in diarias) ...[
              Opacity(
                opacity: bloqueadoPorDia ? 0.65 : 1,
                child: _TarjetaConceptoSiNo(
                  item: item,
                  respuesta: c.respuestaPara(item.id, fechaDia),
                  soloLectura: c.esSoloLectura,
                  onTapSi: () => _marcarRespuestaDiaria(c, item, true),
                  onTapNo: () => _marcarRespuestaDiaria(c, item, false),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (revisadosDia >= diarias.length) ...[
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 22,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Check diario de ${_nombreDiaDe(fechaDate)} completado · guardado',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (!c.esSoloLectura) ...[
              const SizedBox(height: 6),
              if (todasDiariasCompletas)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _cambiarSeccion(c, ChecklistSeccion.semanal);
                      if (_scrollCtrl.hasClients) {
                        _scrollCtrl.animateTo(
                          0,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        );
                      }
                    },
                    style: botonPrimarioJp(),
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text(
                      'Continuar a revisión semanal',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline, size: 20, color: mutedColor),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Completa los ${diarias.length} conceptos de cada día de la semana ($diasCompletos/7 días completos) para habilitar la revisión semanal.',
                          style: TextStyle(
                            fontSize: 13,
                            color: mutedColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ] else ...[
            Text(
              'REVISIÓN SEMANAL (CONCEPTOS 15 A 19)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 10),

            for (final item in semanales) ...[
              _TarjetaConceptoSemanal(
                item: item,
                fecha: c.respuestaSemanalPara(item.id)?.fecha ?? '',
                comentarioCtrl: _semComCtrls[item.id]!,
                lecturaCtrl: _semLectCtrls[item.id],
                soloLectura: c.esSoloLectura,
                onElegirFecha: () => _elegirFechaSemanal(c, item),
                onChanged: _guardarSemanales,
              ),
              const SizedBox(height: 10),
            ],

            const SizedBox(height: 12),
            Text(
              'FALLAS Y OBSERVACIONES',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 10),
            FieldGroup(
              expand: true,
              child: TextField(
                controller: _obsCtrl,
                readOnly: c.esSoloLectura,
                maxLines: 4,
                style: TextStyle(color: textColor),
                decoration: campoJp(
                  context,
                  'Observaciones generales',
                  hint: 'Anota detalles adicionales de la semana...',
                ),
                onChanged: (_) => _programarGuardadoTextos(),
              ),
            ),

            const SizedBox(height: 18),
            Text(
              'FIRMA RESPONSABLE DE LA PLANTA',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 10),
            FieldGroup(
              expand: true,
              child: Column(
                children: [
                  if (c.firmaUrl != null && c.firmaUrl!.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 110,
                        width: double.infinity,
                        color: Colors.white,
                        padding: const EdgeInsets.all(8),
                        child: Image.network(
                          c.firmaUrl!,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Center(
                            child: Text(
                              'No se pudo cargar la firma',
                              style: TextStyle(color: mutedColor),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 80,
                      alignment: Alignment.center,
                      child: Text(
                        'Sin firma capturada',
                        style: TextStyle(color: mutedColor),
                      ),
                    ),
                  if (!c.esSoloLectura) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _enviando ? null : () => _capturarFirma(c),
                        icon: const Icon(Icons.draw_outlined, size: 18),
                        label: Text(
                          c.firmaUrl == null
                              ? 'Capturar firma'
                              : 'Volver a firmar',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textColor,
                          side: BorderSide(color: AppColors.border(context)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              onPressed: _imprimiendo ? null : () => _mostrarOpcionesPdf(c),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text(
                'Imprimir / Exportar PDF',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: textColor,
                side: BorderSide(color: AppColors.border(context)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),

          if (!c.esSoloLectura &&
              _seccionActiva == ChecklistSeccion.semanal) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                onPressed: _enviando ? null : () => _enviar(c),
                style: botonPrimarioJp(),
                icon: const Icon(Icons.send_outlined),
                label: const Text(
                  'Enviar al jefe de mantenimiento',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SelectorRevision extends StatelessWidget {
  final ChecklistSeccion activa;
  final String progresoDiaria;
  final bool semanalBloqueada;
  final ValueChanged<ChecklistSeccion> onChanged;

  const _SelectorRevision({
    required this.activa,
    required this.progresoDiaria,
    required this.semanalBloqueada,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget tab(
      ChecklistSeccion seccion,
      String titulo,
      IconData icon, {
      bool bloqueada = false,
    }) {
      final sel = activa == seccion;
      final fgColor = sel
          ? AppColors.onAccent
          : bloqueada
          ? AppColors.mutedText(context).withValues(alpha: 0.65)
          : AppColors.text(context);
      final iconColor = sel
          ? AppColors.onAccent
          : bloqueada
          ? AppColors.mutedText(context).withValues(alpha: 0.65)
          : AppColors.mutedText(context);
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(seccion),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: sel ? AppColors.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    titulo,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: fgColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        children: [
          tab(
            ChecklistSeccion.diaria,
            'Diaria ($progresoDiaria)',
            Icons.today_outlined,
          ),
          const SizedBox(width: 4),
          tab(
            ChecklistSeccion.semanal,
            'Semanal',
            semanalBloqueada ? Icons.lock_outline : Icons.date_range_outlined,
            bloqueada: semanalBloqueada,
          ),
        ],
      ),
    );
  }
}

class _BotonDiaSemana extends StatelessWidget {
  final String letra;
  final DateTime fecha;
  final bool seleccionado;
  final bool esHoy;
  final int revisados;
  final int total;
  final VoidCallback onTap;

  const _BotonDiaSemana({
    required this.letra,
    required this.fecha,
    required this.seleccionado,
    required this.esHoy,
    required this.revisados,
    required this.total,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final completo = revisados >= total;
    final parcial = revisados > 0 && !completo;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 42,
        height: 54,
        decoration: BoxDecoration(
          color: seleccionado
              ? AppColors.accent
              : AppColors.border(context, alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            width: esHoy && !seleccionado ? 1.8 : 1,
            color: seleccionado
                ? AppColors.accent
                : esHoy
                ? AppColors.accent
                : completo
                ? AppColors.success
                : AppColors.border(context),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              letra,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: seleccionado
                    ? AppColors.onAccent
                    : AppColors.mutedText(context),
              ),
            ),
            Text(
              '${fecha.day}',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: seleccionado
                    ? AppColors.onAccent
                    : AppColors.text(context),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: completo
                    ? (seleccionado ? AppColors.onAccent : AppColors.success)
                    : parcial
                    ? (seleccionado ? AppColors.onAccent : AppColors.warning)
                    : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaConceptoSiNo extends StatelessWidget {
  final ChecklistItem item;
  final RespuestaDiaria? respuesta;
  final bool soloLectura;
  final VoidCallback onTapSi;
  final VoidCallback onTapNo;

  const _TarjetaConceptoSiNo({
    required this.item,
    required this.respuesta,
    required this.soloLectura,
    required this.onTapSi,
    required this.onTapNo,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final cumple = respuesta?.cumple;
    final esSi = cumple == true;
    final esNo = cumple == false;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: esNo
              ? AppColors.error.withValues(alpha: 0.6)
              : AppColors.border(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${item.orden}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: AppColors.accentFg(context),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.texto,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: soloLectura ? null : onTapSi,
                    icon: Icon(
                      Icons.check_circle_outline,
                      size: 20,
                      color: esSi ? Colors.white : AppColors.success,
                    ),
                    label: Text(
                      'Sí',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: esSi ? Colors.white : textColor,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: esSi
                          ? AppColors.success
                          : AppColors.border(context, alpha: 0.04),
                      side: BorderSide(
                        color: esSi
                            ? AppColors.success
                            : AppColors.border(context, alpha: 0.18),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: soloLectura ? null : onTapNo,
                    icon: Icon(
                      Icons.cancel_outlined,
                      size: 20,
                      color: esNo ? Colors.white : AppColors.error,
                    ),
                    label: Text(
                      'No',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: esNo ? Colors.white : textColor,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: esNo
                          ? AppColors.error
                          : AppColors.border(context, alpha: 0.04),
                      side: BorderSide(
                        color: esNo
                            ? AppColors.error
                            : AppColors.border(context, alpha: 0.18),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TarjetaConceptoSemanal extends StatelessWidget {
  final ChecklistItem item;
  final String fecha;
  final TextEditingController comentarioCtrl;
  final TextEditingController? lecturaCtrl;
  final bool soloLectura;
  final VoidCallback onElegirFecha;
  final VoidCallback onChanged;

  const _TarjetaConceptoSemanal({
    required this.item,
    required this.fecha,
    required this.comentarioCtrl,
    this.lecturaCtrl,
    required this.soloLectura,
    required this.onElegirFecha,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    return FieldGroup(
      expand: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${item.orden}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: AppColors.accentFg(context),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.texto,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: soloLectura ? null : onElegirFecha,
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(
                fecha.isEmpty ? 'Seleccionar fecha' : 'Fecha: $fecha',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: textColor,
                side: BorderSide(color: AppColors.border(context)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (lecturaCtrl != null) ...[
            const SizedBox(height: 10),
            TextField(
              controller: lecturaCtrl,
              readOnly: soloLectura,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: TextStyle(color: textColor),
              decoration: campoJp(
                context,
                'Lectura (horas)',
                hint: 'ej. 4312.5',
              ),
              onChanged: (_) => onChanged(),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: comentarioCtrl,
            readOnly: soloLectura,
            style: TextStyle(color: textColor),
            decoration: campoJp(context, 'Comentarios'),
            onChanged: (_) => onChanged(),
          ),
        ],
      ),
    );
  }
}
