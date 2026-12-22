import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';

const _tiposServicio = ['Preventivo', 'Correctivo'];
const _urgencias = ['Baja', 'Media', 'Alta'];

class ServicioFormScreen extends StatefulWidget {
  final MantenimientoRepository repo;

  const ServicioFormScreen({super.key, required this.repo});

  @override
  State<ServicioFormScreen> createState() => _ServicioFormScreenState();
}

class _ServicioFormScreenState extends State<ServicioFormScreen> {
  late String _unidad = widget.repo.unidadActiva;
  late String _planta;
  DateTime _fecha = DateTime.now();
  late final _operadorCtrl = TextEditingController(
    text: widget.repo.operadorNombre,
  );
  String _tipoServicio = 'Correctivo';
  String _urgencia = 'Media';
  final _descCtrl = TextEditingController();
  final List<String> _fotos = [];
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _planta = widget.repo.unidadPorEconomico(_unidad)?.planta ?? '';
  }

  @override
  void dispose() {
    _operadorCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_descCtrl.text.trim().isEmpty) {
      AppSnack.error(context, 'Describe el problema o servicio requerido');
      return;
    }
    final unit = widget.repo.unidadPorEconomico(_unidad);
    if (unit == null) {
      AppSnack.error(context, 'Selecciona un vehículo válido');
      return;
    }
    setState(() => _enviando = true);
    try {
      final operador = _operadorCtrl.text.trim();
      final sol = await widget.repo.crearSolicitud(
        tipo: TipoSolicitudMantenimiento.servicio,
        vehiculoId: unit.vehiculoId,
        unidad: unit.noEconomico,
        plantaId: unit.plantaId,
        planta: _planta,
        solicitanteEmpleadoId: widget.repo.idEmpleado,
        solicitante: operador,
        fotosUrls: [..._fotos],
        datos: {
          'fecha': formatoFechaMnt(_fecha),
          'operador': operador,
          'tipoServicio': _tipoServicio,
          'urgencia': _urgencia,
          'descripcion': _descCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      if (sol == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        Navigator.of(context).pop(true);
        return;
      }
      AppSnack.success(context, 'Solicitud ${sol.folio} enviada al jefe');
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Solicitud de servicio'),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          FieldGroup(
            expand: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MntReporteContextoFields(
                  repo: widget.repo,
                  unidad: _unidad,
                  planta: _planta,
                  fecha: _fecha,
                  operadorCtrl: _operadorCtrl,
                  onUnidadChanged: (v) {
                    final unit = widget.repo.unidadPorEconomico(v);
                    setState(() {
                      _unidad = v;
                      _planta = unit?.planta ?? _planta;
                    });
                  },
                  onPlantaChanged: (v) => setState(() => _planta = v),
                  onFechaChanged: (v) => setState(() => _fecha = v),
                ),
                const SizedBox(height: 16),
                Text(
                  'Tipo de servicio',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in _tiposServicio)
                      ChoiceChip(
                        label: Text(t),
                        selected: _tipoServicio == t,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _tipoServicio == t
                              ? AppColors.onAccent
                              : textColor,
                        ),
                        onSelected: (_) => setState(() => _tipoServicio = t),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Urgencia',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final u in _urgencias)
                      ChoiceChip(
                        label: Text(u),
                        selected: _urgencia == u,
                        selectedColor: switch (u) {
                          'Alta' => AppColors.error,
                          'Media' => AppColors.warning,
                          _ => AppColors.success,
                        },
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _urgencia == u ? Colors.white : textColor,
                        ),
                        onSelected: (_) => setState(() => _urgencia = u),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _descCtrl,
                  maxLines: 4,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(
                    context,
                    'Descripción del problema',
                    hint: 'Ej. Fuga de aceite en reductor de olla...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FieldGroup(
            expand: true,
            child: MntPhotoPickerSection(
              repo: widget.repo,
              fotos: _fotos,
              onAdded: (p) => setState(() => _fotos.add(p)),
              onRemoved: (i) => setState(() => _fotos.removeAt(i)),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _enviando ? null : _submit,
              style: botonPrimarioJp(),
              icon: const Icon(Icons.send_outlined),
              label: const Text(
                'Enviar solicitud de servicio',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
