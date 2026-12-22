import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import 'data/mantenimiento_models.dart';
import 'data/mantenimiento_repository.dart';

String formatoFechaMnt(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

String formatoFechaHoraMnt(DateTime d) {
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}

Color colorEstadoSolicitud(EstadoSolicitudMantenimiento estado) =>
    switch (estado) {
      EstadoSolicitudMantenimiento.pendiente => AppColors.warning,
      EstadoSolicitudMantenimiento.enRevision => AppColors.accent,
      EstadoSolicitudMantenimiento.atendida => AppColors.success,
      EstadoSolicitudMantenimiento.cerrada => AppColors.neutral,
    };

IconData iconoTipoSolicitud(TipoSolicitudMantenimiento tipo) => switch (tipo) {
  TipoSolicitudMantenimiento.siniestro => Icons.car_crash_outlined,
  TipoSolicitudMantenimiento.servicio => Icons.build_outlined,
  TipoSolicitudMantenimiento.llantas => Icons.tire_repair_outlined,
};

Color colorTipoSolicitud(TipoSolicitudMantenimiento tipo) => switch (tipo) {
  TipoSolicitudMantenimiento.siniestro => AppColors.error,
  TipoSolicitudMantenimiento.servicio => AppColors.warning,
  TipoSolicitudMantenimiento.llantas => AppColors.accent,
};

class MntEstadoBadge extends StatelessWidget {
  final String label;
  final Color color;

  const MntEstadoBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class MntPhotoPickerSection extends StatefulWidget {
  final MantenimientoRepository repo;
  final List<String> fotos;
  final ValueChanged<String> onAdded;
  final ValueChanged<int> onRemoved;

  const MntPhotoPickerSection({
    super.key,
    required this.repo,
    required this.fotos,
    required this.onAdded,
    required this.onRemoved,
  });

  @override
  State<MntPhotoPickerSection> createState() => _MntPhotoPickerSectionState();
}

class _MntPhotoPickerSectionState extends State<MntPhotoPickerSection> {
  bool _subiendo = false;

  String _contentType(String nombre) {
    final ext = nombre.contains('.') ? nombre.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
  }

  Future<void> _pick(BuildContext context, ImageSource source) async {
    if (_subiendo) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
      );
      if (picked == null) return;
      setState(() => _subiendo = true);
      final bytes = await picked.readAsBytes();
      final url = await widget.repo.subirBytes(
        carpeta: 'mantenimiento-evidencias',
        nombreArchivo:
            'evidencia_${DateTime.now().millisecondsSinceEpoch}_${picked.name}',
        contentType: _contentType(picked.name),
        bytes: bytes,
      );
      if (!mounted) return;
      widget.onAdded(url);
    } on AuthException catch (e) {
      if (context.mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (context.mounted) {
        AppSnack.error(context, 'No se pudo subir la foto');
      }
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final borderColor = AppColors.border(context);
    final fotos = widget.fotos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _subiendo
                      ? null
                      : () => _pick(context, ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Tomar foto'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textColor,
                    side: BorderSide(color: borderColor),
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
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _subiendo
                      ? null
                      : () => _pick(context, ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Galería'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textColor,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_subiendo) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text(
                'Subiendo evidencia…',
                style: TextStyle(fontSize: 12.5, color: textColor),
              ),
            ],
          ),
        ],
        if (fotos.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: fotos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final url = fotos[index];
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        url,
                        width: 86,
                        height: 86,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 86,
                          height: 86,
                          color: AppColors.border(context),
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        onTap: () => widget.onRemoved(index),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            color: Colors.black87,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class SolicitudCardMnt extends StatelessWidget {
  final SolicitudMantenimiento solicitud;
  final VoidCallback onTap;

  const SolicitudCardMnt({
    super.key,
    required this.solicitud,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final colorTipo = colorTipoSolicitud(solicitud.tipo);
    final desc = solicitud.datos['descripcion'] as String?;
    final resumen = desc ?? solicitud.tipo.label;

    return Material(
      color: AppColors.card(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colorTipo.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  iconoTipoSolicitud(solicitud.tipo),
                  color: colorTipo,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${solicitud.folio} · ${solicitud.unidad}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                        const Spacer(),
                        MntEstadoBadge(
                          label: solicitud.estado.label,
                          color: colorEstadoSolicitud(solicitud.estado),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      resumen,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: textColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${solicitud.tipo.label} · ${formatoFechaHoraMnt(solicitud.createdAt)}',
                      style: TextStyle(fontSize: 11.5, color: mutedColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared unit, plant, date (+ optional time), and operator fields for all
/// operator maintenance report forms.
class MntReporteContextoFields extends StatelessWidget {
  final MantenimientoRepository repo;
  final String unidad;
  final String planta;
  final DateTime fecha;
  final TimeOfDay? hora;
  final TextEditingController operadorCtrl;
  final ValueChanged<String> onUnidadChanged;
  final ValueChanged<String> onPlantaChanged;
  final ValueChanged<DateTime> onFechaChanged;
  final ValueChanged<TimeOfDay>? onHoraChanged;

  const MntReporteContextoFields({
    super.key,
    required this.repo,
    required this.unidad,
    required this.planta,
    required this.fecha,
    required this.operadorCtrl,
    required this.onUnidadChanged,
    required this.onPlantaChanged,
    required this.onFechaChanged,
    this.hora,
    this.onHoraChanged,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final unidades = repo.unidades;
    final hasUnidad = unidades.any((u) => u.noEconomico == unidad);
    final plantasList = [
      ...repo.plantas,
      if (planta.isNotEmpty && !repo.plantas.contains(planta)) planta,
    ];

    return Column(
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('unidad_$unidad'),
          initialValue: unidad,
          isExpanded: true,
          decoration: campoJp(context, 'Vehículo / Unidad'),
          items: [
            if (!hasUnidad && unidad.isNotEmpty)
              DropdownMenuItem(value: unidad, child: Text(unidad)),
            for (final u in unidades)
              DropdownMenuItem(
                value: u.noEconomico,
                child: Text(
                  '${u.noEconomico}'
                  '${u.placas.isNotEmpty ? ' · ${u.placas}' : ''}'
                  '${u.modelo.isNotEmpty ? ' · ${u.modelo}' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onUnidadChanged(v);
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('planta_$planta'),
          initialValue: planta,
          isExpanded: true,
          decoration: campoJp(context, 'Planta'),
          items: [
            for (final p in plantasList)
              DropdownMenuItem(
                value: p,
                child: Text(p, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onPlantaChanged(v);
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: fecha,
                      firstDate: DateTime.now().subtract(
                        const Duration(days: 30),
                      ),
                      lastDate: DateTime.now(),
                      locale: const Locale('es'),
                    );
                    if (picked != null) onFechaChanged(picked);
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text('Fecha: ${formatoFechaMnt(fecha)}'),
                ),
              ),
            ),
            if (hora != null && onHoraChanged != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: hora!,
                      );
                      if (picked != null) onHoraChanged!(picked);
                    },
                    icon: const Icon(Icons.schedule, size: 16),
                    label: Text(hora!.format(context)),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: operadorCtrl,
          style: TextStyle(color: textColor),
          decoration: campoJp(context, 'Operador'),
        ),
      ],
    );
  }
}
