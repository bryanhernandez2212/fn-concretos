import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';

const _tiposSiniestro = ['Choque', 'Volcadura', 'Golpe', 'Avería', 'Robo'];

class SiniestroFormScreen extends StatefulWidget {
  final MantenimientoRepository repo;

  const SiniestroFormScreen({super.key, required this.repo});

  @override
  State<SiniestroFormScreen> createState() => _SiniestroFormScreenState();
}

class _SiniestroFormScreenState extends State<SiniestroFormScreen> {
  late String _unidad = widget.repo.unidadActiva;
  late String _planta;
  DateTime _fecha = DateTime.now();
  TimeOfDay _hora = TimeOfDay.now();
  late final _operadorCtrl = TextEditingController(
    text: widget.repo.operadorNombre,
  );
  final _lugarCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _danosCtrl = TextEditingController();
  String _tipo = _tiposSiniestro.first;
  bool _lesionados = false;
  bool _terceros = false;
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
    _lugarCtrl.dispose();
    _descCtrl.dispose();
    _danosCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_lugarCtrl.text.trim().isEmpty || _descCtrl.text.trim().isEmpty) {
      AppSnack.error(context, 'Captura al menos el lugar y la descripción');
      return;
    }
    final unit = widget.repo.unidadPorEconomico(_unidad);
    if (unit == null) {
      AppSnack.error(context, 'Selecciona un vehículo válido');
      return;
    }
    setState(() => _enviando = true);
    try {
      String two(int n) => n.toString().padLeft(2, '0');
      final fechaHora =
          '${formatoFechaMnt(_fecha)} ${two(_hora.hour)}:${two(_hora.minute)}';
      final sol = await widget.repo.crearSolicitud(
        tipo: TipoSolicitudMantenimiento.siniestro,
        vehiculoId: unit.vehiculoId,
        unidad: unit.noEconomico,
        plantaId: unit.plantaId,
        planta: _planta,
        solicitanteEmpleadoId: widget.repo.idEmpleado,
        solicitante: _operadorCtrl.text.trim(),
        fotosUrls: [..._fotos],
        datos: {
          'fechaHora': fechaHora,
          'lugar': _lugarCtrl.text.trim(),
          'operador': _operadorCtrl.text.trim(),
          'tipoSiniestro': _tipo,
          'descripcion': _descCtrl.text.trim(),
          'danos': _danosCtrl.text.trim(),
          'lesionados': _lesionados,
          'terceros': _terceros,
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
      AppSnack.success(context, 'Siniestro ${sol.folio} enviado al jefe');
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
        title: const Text('Reporte de siniestro'),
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
              children: [
                MntReporteContextoFields(
                  repo: widget.repo,
                  unidad: _unidad,
                  planta: _planta,
                  fecha: _fecha,
                  hora: _hora,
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
                  onHoraChanged: (v) => setState(() => _hora = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _lugarCtrl,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(
                    context,
                    'Lugar del siniestro',
                    hint: 'Ej. Libramiento Sur km 12',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FieldGroup(
            expand: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tipo de siniestro',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _tiposSiniestro)
                      ChoiceChip(
                        label: Text(t),
                        selected: _tipo == t,
                        selectedColor: AppColors.error,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _tipo == t ? Colors.white : textColor,
                        ),
                        onSelected: (_) => setState(() => _tipo = t),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _descCtrl,
                  maxLines: 3,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(context, 'Descripción de los hechos'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _danosCtrl,
                  maxLines: 2,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(context, 'Daños visibles en la unidad'),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.error,
                  title: Text(
                    '¿Hubo lesionados?',
                    style: TextStyle(color: textColor),
                  ),
                  value: _lesionados,
                  onChanged: (v) => setState(() => _lesionados = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.accent,
                  title: Text(
                    '¿Terceros involucrados?',
                    style: TextStyle(color: textColor),
                  ),
                  value: _terceros,
                  onChanged: (v) => setState(() => _terceros = v),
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
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.send_outlined),
              label: const Text(
                'Enviar reporte de siniestro',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
