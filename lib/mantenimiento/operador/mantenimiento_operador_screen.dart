import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../checklist/checklist_screen.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';
import '../reportes/llantas_form_screen.dart';
import '../reportes/servicio_form_screen.dart';
import '../reportes/siniestro_form_screen.dart';
import '../reportes/solicitud_detail_screen.dart';

/// Operator view for Mantenimiento (Phase 2):
/// Operator/unit/plant/date summary, 4 main cards (Check list semanal, Reporte
/// de siniestro, Solicitud de servicio, Cambio de llantas) + "Mis reportes".
class MantenimientoOperadorScreen extends StatelessWidget {
  final MantenimientoRepository repo;
  final EdgeInsetsGeometry padding;

  const MantenimientoOperadorScreen({
    super.key,
    required this.repo,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 40),
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final unidad = repo.unidadActiva;

    if (repo.unidades.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: const [
          JefePlantaMensaje(
            icon: Icons.local_shipping_outlined,
            mensaje: 'No hay vehículos asignados a tu usuario',
          ),
        ],
      );
    }

    final unitObj = repo.unidades.firstWhere(
      (u) => u.noEconomico == unidad,
      orElse: () => repo.unidades.first,
    );
    final chkActual = repo.checklistSemanaActual(unidad);
    final hoy = hoyMnt();
    final hoyIso = fechaIsoMnt(hoy);
    final inicioVentana = chkActual?.semanaInicio ?? hoy;
    final finVentana =
        chkActual?.semanaFin ?? hoy.add(const Duration(days: 6));
    final esAsignado = repo.unidadAsignada == unidad;

    String estadoChecklistTexto() {
      if (chkActual == null) {
        return 'Sin iniciar · Del ${formatoFechaMnt(inicioVentana)} al ${formatoFechaMnt(finVentana)}';
      }
      if (chkActual.estado == EstadoChecklist.borrador) {
        final hoyCount = chkActual.revisadosEnFecha(hoyIso);
        return 'En curso · $hoyCount de 14 hoy';
      }
      return '${chkActual.estado.label} · ${chkActual.folio}';
    }

    Color colorChecklistEstado() {
      if (chkActual == null) return AppColors.neutral;
      return switch (chkActual.estado) {
        EstadoChecklist.borrador => AppColors.warning,
        EstadoChecklist.enviado => AppColors.accent,
        EstadoChecklist.revisado => AppColors.success,
      };
    }

    Future<void> abrirChecklist() async {
      try {
        final chk = await repo.obtenerOCrearChecklistActual(unidad);
        if (!context.mounted) return;
        if (chk == null) {
          AppSnack.info(
            context,
            'Sin conexión · se guardó y se sincronizará automáticamente',
          );
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChecklistScreen(checklistId: chk.id, repo: repo),
          ),
        );
      } on AuthException catch (e) {
        if (context.mounted) AppSnack.error(context, e.message);
      }
    }

    final solicitudes = repo.solicitudes;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: [
        if (repo.contextoCargando) ...[
          const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            child: LinearProgressIndicator(minHeight: 3),
          ),
          const SizedBox(height: 12),
        ],

        // Resumen cargado automáticamente del operador, planta, vehículo y fecha
        FieldGroup(
          expand: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'DATOS DE TURNO',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.accentFg(context),
                      ),
                    ),
                  ),
                  if (esAsignado)
                    const MntEstadoBadge(
                      label: 'Unidad asignada',
                      color: AppColors.success,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              DatoRow(label: 'Operador', value: repo.operadorNombre),
              DatoRow(label: 'Planta', value: unitObj.planta),
              DatoRow(
                label: 'Vehículo',
                value: [
                  unitObj.noEconomico,
                  if (unitObj.placas.isNotEmpty) unitObj.placas,
                  if (unitObj.modelo.isNotEmpty) unitObj.modelo,
                ].join(' · '),
              ),
              DatoRow(label: 'Fecha', value: formatoFechaMnt(hoy)),
              if (repo.unidades.length > 1) ...[
                const SizedBox(height: 10),
                if (repo.unidades.length <= 4)
                  FiltroChips<String>(
                    valores: [for (final u in repo.unidades) u.noEconomico],
                    seleccionado: unidad,
                    etiqueta: (u) => u ?? '',
                    onSelected: (u) {
                      if (u != null) repo.seleccionarUnidad(u);
                    },
                  )
                else
                  DropdownButtonFormField<String>(
                    key: ValueKey('op_unidad_$unidad'),
                    initialValue: repo.unidades.any((u) => u.noEconomico == unidad)
                        ? unidad
                        : repo.unidades.first.noEconomico,
                    isExpanded: true,
                    decoration: campoJp(context, 'Cambiar vehículo'),
                    items: [
                      for (final u in repo.unidades)
                        DropdownMenuItem(
                          value: u.noEconomico,
                          child: Text(
                            '${u.noEconomico}'
                            '${u.placas.isNotEmpty ? ' · ${u.placas}' : ''}'
                            ' (${u.planta})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) repo.seleccionarUnidad(v);
                    },
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4 Tarjetas principales
        _AccionCard(
          icon: Icons.fact_check_outlined,
          color: AppColors.accent,
          titulo: 'Check list semanal',
          subtitulo: '$unidad · ${estadoChecklistTexto()}',
          badge: MntEstadoBadge(
            label: chkActual == null ? 'Sin iniciar' : chkActual.estado.label,
            color: colorChecklistEstado(),
          ),
          onTap: abrirChecklist,
        ),
        const SizedBox(height: 12),

        _AccionCard(
          icon: Icons.car_crash_outlined,
          color: AppColors.error,
          titulo: 'Reporte de siniestro',
          subtitulo: 'Choque, golpe, volcadura, avería o robo',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SiniestroFormScreen(repo: repo),
            ),
          ),
        ),
        const SizedBox(height: 12),

        _AccionCard(
          icon: Icons.build_outlined,
          color: AppColors.warning,
          titulo: 'Solicitud de servicio',
          subtitulo: 'Mantenimiento preventivo o correctivo',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ServicioFormScreen(repo: repo),
            ),
          ),
        ),
        const SizedBox(height: 12),

        _AccionCard(
          icon: Icons.tire_repair_outlined,
          color: AppColors.success,
          titulo: 'Cambio de llantas',
          subtitulo: 'Selección de posición, desgaste o ponchadura',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => LlantasFormScreen(repo: repo),
            ),
          ),
        ),
        const SizedBox(height: 24),

        Row(
          children: [
            Text(
              'Mis reportes',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(width: 8),
            MntEstadoBadge(
              label: '${solicitudes.length}',
              color: AppColors.accent,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Los cambios de estado del jefe se actualizan aquí.',
          style: TextStyle(fontSize: 12.5, color: mutedColor),
        ),
        const SizedBox(height: 12),

        if (solicitudes.isEmpty)
          const JefePlantaMensaje(
            icon: Icons.assignment_outlined,
            mensaje: 'Aún no has enviado reportes',
          )
        else
          for (final s in solicitudes) ...[
            SolicitudCardMnt(
              solicitud: s,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SolicitudDetailScreen(
                    solicitudId: s.id,
                    repo: repo,
                    esJefe: false,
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

class _AccionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String titulo;
  final String subtitulo;
  final Widget? badge;
  final VoidCallback onTap;

  const _AccionCard({
    required this.icon,
    required this.color,
    required this.titulo,
    required this.subtitulo,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return Material(
      color: AppColors.card(context),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            titulo,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          badge!,
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitulo,
                      style: TextStyle(fontSize: 12.5, color: mutedColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: mutedColor),
            ],
          ),
        ),
      ),
    );
  }
}
