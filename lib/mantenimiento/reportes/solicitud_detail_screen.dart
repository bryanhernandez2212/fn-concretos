import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_service.dart';
import '../mantenimiento_widgets.dart';
import '../pdf/mantenimiento_pdf.dart';

class SolicitudDetailScreen extends StatefulWidget {
  final String solicitudId;
  final MantenimientoRepository repo;
  final bool? esJefe;

  const SolicitudDetailScreen({
    super.key,
    required this.solicitudId,
    required this.repo,
    this.esJefe,
  });

  @override
  State<SolicitudDetailScreen> createState() => _SolicitudDetailScreenState();
}

class _SolicitudDetailScreenState extends State<SolicitudDetailScreen> {
  bool _imprimiendo = false;

  @override
  void initState() {
    super.initState();
    widget.repo.addListener(_onRepo);
  }

  @override
  void dispose() {
    widget.repo.removeListener(_onRepo);
    super.dispose();
  }

  void _onRepo() {
    if (mounted) setState(() {});
  }

  SolicitudMantenimiento? get _solicitud {
    for (final s in widget.repo.solicitudes) {
      if (s.id == widget.solicitudId) return s;
    }
    return null;
  }

  Future<void> _cambiarEstado(EstadoSolicitudMantenimiento estado) async {
    final actualizada = await widget.repo.cambiarEstadoSolicitud(
      widget.solicitudId,
      estado,
    );
    if (!mounted) return;
    if (actualizada == null) {
      AppSnack.info(
        context,
        'Sin conexión · se guardó y se sincronizará automáticamente',
      );
      return;
    }
    AppSnack.success(context, 'Estado actualizado a ${estado.label}');
  }

  Future<void> _imprimir(
    SolicitudMantenimiento s, {
    required bool compartir,
  }) async {
    setState(() => _imprimiendo = true);
    try {
      if (compartir) {
        await MantenimientoPdf.compartirSolicitud(s);
      } else {
        await MantenimientoPdf.imprimirSolicitud(s);
      }
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo generar el PDF');
    } finally {
      if (mounted) setState(() => _imprimiendo = false);
    }
  }

  String _etiqueta(String key) => switch (key) {
    'fechaHora' => 'Fecha y hora',
    'lugar' => 'Lugar',
    'operador' => 'Operador',
    'tipoSiniestro' => 'Tipo',
    'descripcion' => 'Descripción',
    'danos' => 'Daños',
    'lesionados' => '¿Lesionados?',
    'terceros' => '¿Terceros?',
    'tipoServicio' => 'Tipo de servicio',
    'urgencia' => 'Urgencia',
    'posiciones' => 'Posición(es)',
    'motivo' => 'Motivo',
    'estadoLlanta' => 'Estado actual',
    'comentario' => 'Comentario',
    'observaciones' => 'Observaciones',
    'fecha' => 'Fecha',
    _ => key,
  };

  String _valor(dynamic v) {
    if (v is bool) return v ? 'Sí' : 'No';
    if (v is List) return v.join(', ');
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? '—' : s;
  }

  @override
  Widget build(BuildContext context) {
    final s = _solicitud;
    final textColor = AppColors.text(context);

    if (s == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de reporte')),
        body: const Center(child: Text('No se encontró la solicitud')),
      );
    }

    final esJefe =
        widget.esJefe ??
        AuthService.permisos.contains(permisoGestionarMantenimiento);

    return Scaffold(
      appBar: AppBar(
        title: Text('${s.folio} · ${s.unidad}'),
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
            tooltip: 'Imprimir PDF',
            onPressed: _imprimiendo ? null : () => _imprimir(s, compartir: false),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          FieldGroup(
            expand: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      iconoTipoSolicitud(s.tipo),
                      color: colorTipoSolicitud(s.tipo),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tipo.label,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                    ),
                    MntEstadoBadge(
                      label: s.estado.label,
                      color: colorEstadoSolicitud(s.estado),
                    ),
                  ],
                ),
                const Divider(height: 22),
                DatoRow(label: 'Folio', value: s.folio),
                DatoRow(label: 'Unidad', value: s.unidad),
                DatoRow(label: 'Planta', value: s.planta),
                DatoRow(label: 'Solicitante', value: s.solicitante),
                DatoRow(
                  label: 'Fecha',
                  value: formatoFechaHoraMnt(s.createdAt),
                ),
                for (final e in s.datos.entries)
                  DatoRow(label: _etiqueta(e.key), value: _valor(e.value)),
              ],
            ),
          ),

          if (s.fotosUrls.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Evidencia fotográfica',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: s.fotosUrls.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    s.fotosUrls[i],
                    width: 140,
                    height: 120,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 140,
                      height: 120,
                      color: AppColors.border(context),
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: _imprimiendo
                        ? null
                        : () => _imprimir(s, compartir: false),
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: const Text('Imprimir PDF'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: AppColors.border(context)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: _imprimiendo
                        ? null
                        : () => _imprimir(s, compartir: true),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Compartir'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: AppColors.border(context)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          if (esJefe) ...[
            const SizedBox(height: 22),
            Text(
              'Cambiar estado (Jefe de Mantenimiento)',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            FieldGroup(
              expand: true,
              child: Column(
                children: [
                  for (final estado in [
                    EstadoSolicitudMantenimiento.enRevision,
                    EstadoSolicitudMantenimiento.atendida,
                    EstadoSolicitudMantenimiento.cerrada,
                  ]) ...[
                    if (estado != EstadoSolicitudMantenimiento.enRevision)
                      const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: s.estado == estado
                            ? null
                            : () => _cambiarEstado(estado),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colorEstadoSolicitud(estado),
                          foregroundColor:
                              estado == EstadoSolicitudMantenimiento.enRevision
                              ? Colors.black
                              : Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          s.estado == estado
                              ? '${estado.label} (actual)'
                              : 'Marcar como ${estado.label}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
