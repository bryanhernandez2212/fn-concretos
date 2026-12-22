import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../checklist/checklist_screen.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';
import '../reportes/solicitud_detail_screen.dart';

/// Maintenance Manager apartado #1: the operators' weekly check lists
/// awaiting review. Wired as its own bottom-nav tab.
class JefeChecklistsScreen extends StatefulWidget {
  final MantenimientoRepository repo;

  const JefeChecklistsScreen({super.key, required this.repo});

  @override
  State<JefeChecklistsScreen> createState() => _JefeChecklistsScreenState();
}

class _JefeChecklistsScreenState extends State<JefeChecklistsScreen> {
  String? _revisandoId;

  Color _colorEstadoChecklist(EstadoChecklist estado) => switch (estado) {
    EstadoChecklist.borrador => AppColors.warning,
    EstadoChecklist.enviado => AppColors.accent,
    EstadoChecklist.revisado => AppColors.success,
  };

  Future<void> _revisar(Checklist c) async {
    setState(() => _revisandoId = c.id);
    try {
      final revisado = await widget.repo.revisarChecklist(c.id);
      if (!mounted) return;
      if (revisado == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      AppSnack.success(
        context,
        'Check list ${c.folio} marcado como revisado',
      );
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _revisandoId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    final porRevisar = widget.repo.checklists
        .where((c) => c.estado == EstadoChecklist.enviado)
        .toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, BottomNavBar.clearance(context)),
      children: [
        // Summary strip
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Check lists',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Revisión de los check lists de los operadores',
                      style: TextStyle(fontSize: 12.5, color: mutedColor),
                    ),
                  ],
                ),
              ),
              MntEstadoBadge(
                label: '${porRevisar.length} por revisar',
                color: AppColors.accent,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        if (porRevisar.isEmpty)
          const JefePlantaMensaje(
            icon: Icons.fact_check_outlined,
            mensaje: 'No hay check lists enviados pendientes de revisión',
          )
        else
          for (final c in porRevisar) ...[
            _ChecklistReviewCard(
              checklist: c,
              color: _colorEstadoChecklist(c.estado),
              revisando: _revisandoId == c.id,
              onOpen: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ChecklistScreen(
                    checklistId: c.id,
                    repo: widget.repo,
                  ),
                ),
              ),
              onRevisar: () => _revisar(c),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Maintenance Manager apartado #2: every request (siniestros, servicios,
/// llantas) with filters by status, type, and unit. Wired as its own
/// bottom-nav tab.
class JefeReportesScreen extends StatefulWidget {
  final MantenimientoRepository repo;

  const JefeReportesScreen({super.key, required this.repo});

  @override
  State<JefeReportesScreen> createState() => _JefeReportesScreenState();
}

class _JefeReportesScreenState extends State<JefeReportesScreen> {
  TipoSolicitudMantenimiento? _filtroTipo;
  _EstadoFiltro _filtroEstado = _EstadoFiltro.todas;
  String? _filtroUnidad;

  /// Groups `en_revision` with `pendiente` — the manager still has to act on
  /// both; only `atendida`/`cerrada` mean the report is settled.
  bool _coincideEstadoPara(
    _EstadoFiltro filtro,
    EstadoSolicitudMantenimiento e,
  ) {
    return switch (filtro) {
      _EstadoFiltro.todas => true,
      _EstadoFiltro.pendientes =>
        e == EstadoSolicitudMantenimiento.pendiente ||
            e == EstadoSolicitudMantenimiento.enRevision,
      _EstadoFiltro.atendidas => e == EstadoSolicitudMantenimiento.atendida,
      _EstadoFiltro.cerradas => e == EstadoSolicitudMantenimiento.cerrada,
    };
  }

  bool _coincideEstado(EstadoSolicitudMantenimiento e) =>
      _coincideEstadoPara(_filtroEstado, e);

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    final todas = widget.repo.solicitudes;

    // Newest first, so the most recent reports surface at the top.
    final filtradas = todas.where((s) {
      if (_filtroTipo != null && s.tipo != _filtroTipo) return false;
      if (!_coincideEstado(s.estado)) return false;
      if (_filtroUnidad != null && s.unidad != _filtroUnidad) return false;
      return true;
    }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final conteosEstado = <_EstadoFiltro, int>{
      for (final f in _EstadoFiltro.values)
        f: todas.where((s) => _coincideEstadoPara(f, s.estado)).length,
    };
    final pendientesCount = conteosEstado[_EstadoFiltro.pendientes] ?? 0;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, BottomNavBar.clearance(context)),
      children: [
        // Summary strip
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reportes',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$pendientesCount pendientes de ${todas.length} reportes',
                      style: TextStyle(fontSize: 12.5, color: mutedColor),
                    ),
                  ],
                ),
              ),
              MntEstadoBadge(
                label: '${filtradas.length} visibles',
                color: AppColors.accent,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Estado (filtro principal): pestañas Pendientes / Atendidas / Cerradas
        _EstadoTabs(
          seleccionado: _filtroEstado,
          conteos: conteosEstado,
          onSelected: (f) => setState(() => _filtroEstado = f),
        ),
        const SizedBox(height: 10),

        // Tipo y unidad — selects modernos en vez de chips
        Row(
          children: [
            Expanded(
              child: _SelectField<TipoSolicitudMantenimiento>(
                label: 'Tipo',
                icon: Icons.category_outlined,
                valor: _filtroTipo,
                opciones: const [
                  null,
                  TipoSolicitudMantenimiento.siniestro,
                  TipoSolicitudMantenimiento.servicio,
                  TipoSolicitudMantenimiento.llantas,
                ],
                etiqueta: (t) => t?.label ?? 'Todos',
                onChanged: (t) => setState(() => _filtroTipo = t),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SelectField<String>(
                label: 'Unidad',
                icon: Icons.local_shipping_outlined,
                valor: _filtroUnidad,
                opciones: [
                  null,
                  for (final u in widget.repo.unidades) u.noEconomico,
                ],
                etiqueta: (u) => u ?? 'Todas',
                onChanged: (u) => setState(() => _filtroUnidad = u),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (filtradas.isEmpty)
          const JefePlantaMensaje(
            icon: Icons.inbox_outlined,
            mensaje: 'No hay solicitudes que coincidan con estos filtros',
          )
        else
          for (final s in filtradas) ...[
            SolicitudCardMnt(
              solicitud: s,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SolicitudDetailScreen(
                    solicitudId: s.id,
                    repo: widget.repo,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _ChecklistReviewCard extends StatelessWidget {
  final Checklist checklist;
  final Color color;
  final bool revisando;
  final VoidCallback onOpen;
  final VoidCallback onRevisar;

  const _ChecklistReviewCard({
    required this.checklist,
    required this.color,
    required this.revisando,
    required this.onOpen,
    required this.onRevisar,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${checklist.folio} · ${checklist.unidad}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
              ),
              MntEstadoBadge(label: checklist.estado.label, color: color),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Realizó: ${checklist.realizo.isEmpty ? '—' : checklist.realizo}',
            style: TextStyle(fontSize: 12.5, color: mutedColor),
          ),
          Text(
            'Semana ${formatoFechaMnt(checklist.semanaInicio)} - ${formatoFechaMnt(checklist.semanaFin)}',
            style: TextStyle(fontSize: 12.5, color: mutedColor),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Ver'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: AppColors.border(context)),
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
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: revisando ? null : onRevisar,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: revisando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.verified_outlined, size: 16),
                    label: const Text(
                      'Marcar revisado',
                      style: TextStyle(fontWeight: FontWeight.w700),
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

/// Status buckets for the report filter. `en_revision` is folded into
/// `pendientes` (see `_coincideEstadoPara`), so the manager only sees the
/// states that actually drive their work.
enum _EstadoFiltro {
  todas('Todas'),
  pendientes('Pendientes'),
  atendidas('Atendidas'),
  cerradas('Cerradas');

  final String label;
  const _EstadoFiltro(this.label);
}

/// Segmented tab bar for the report status — the primary filter, so the
/// states read as tabs instead of a long row of chips. Each segment shows
/// how many reports fall into it.
class _EstadoTabs extends StatelessWidget {
  final _EstadoFiltro seleccionado;
  final Map<_EstadoFiltro, int> conteos;
  final ValueChanged<_EstadoFiltro> onSelected;

  const _EstadoTabs({
    required this.seleccionado,
    required this.conteos,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.border(context, alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final f in _EstadoFiltro.values)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: f == seleccionado
                        ? AppColors.accent
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        f.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: f == seleccionado
                              ? AppColors.onAccent
                              : mutedColor,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${conteos[f] ?? 0}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: f == seleccionado
                              ? AppColors.onAccent
                              : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Wrapper so the bottom sheet can tell "an option was picked" — even the
/// null / "Todos" option — apart from "the sheet was dismissed".
class _Seleccion<T> {
  final T? valor;
  const _Seleccion(this.valor);
}

/// Compact modern select: a field-shaped button that opens a bottom sheet
/// with the options, replacing the old rows of filter chips.
class _SelectField<T> extends StatelessWidget {
  final String label;
  final IconData icon;
  final T? valor;
  final List<T?> opciones;
  final String Function(T?) etiqueta;
  final ValueChanged<T?> onChanged;

  const _SelectField({
    required this.label,
    required this.icon,
    required this.valor,
    required this.opciones,
    required this.etiqueta,
    required this.onChanged,
  });

  Future<void> _abrir(BuildContext context) async {
    final resultado = await showModalBottomSheet<_Seleccion<T>>(
      context: context,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _OpcionesSheet<T>(
        titulo: label,
        opciones: opciones,
        valor: valor,
        etiqueta: etiqueta,
      ),
    );
    if (resultado != null) onChanged(resultado.valor);
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final activo = valor != null;

    return Material(
      color: AppColors.card(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _abrir(context),
        child: Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: activo
                  ? AppColors.accent.withValues(alpha: 0.55)
                  : AppColors.border(context),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: activo ? AppColors.accent : mutedColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                        color: mutedColor,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      etiqueta(valor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.keyboard_arrow_down, size: 20, color: mutedColor),
            ],
          ),
        ),
      ),
    );
  }
}

/// Option list for [_SelectField], shown as a bottom sheet.
class _OpcionesSheet<T> extends StatelessWidget {
  final String titulo;
  final List<T?> opciones;
  final T? valor;
  final String Function(T?) etiqueta;

  const _OpcionesSheet({
    required this.titulo,
    required this.opciones,
    required this.valor,
    required this.etiqueta,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                titulo,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              children: [
                for (final o in opciones)
                  ListTile(
                    onTap: () => Navigator.of(context).pop(_Seleccion<T>(o)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    title: Text(
                      etiqueta(o),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            o == valor ? FontWeight.w800 : FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    trailing: o == valor
                        ? Icon(Icons.check, color: AppColors.accent)
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
