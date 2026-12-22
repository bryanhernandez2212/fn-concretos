import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';

const _motivosLlantas = ['Desgaste', 'Ponchadura', 'Daño'];

class LlantasFormScreen extends StatefulWidget {
  final MantenimientoRepository repo;

  const LlantasFormScreen({super.key, required this.repo});

  @override
  State<LlantasFormScreen> createState() => _LlantasFormScreenState();
}

class _LlantasFormScreenState extends State<LlantasFormScreen> {
  late String _unidad = widget.repo.unidadActiva;
  late String _planta;
  DateTime _fecha = DateTime.now();
  late final _operadorCtrl = TextEditingController(
    text: widget.repo.operadorNombre,
  );
  final Set<String> _posiciones = {};
  String _motivo = _motivosLlantas.first;
  final _estadoCtrl = TextEditingController();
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
    _estadoCtrl.dispose();
    super.dispose();
  }

  void _togglePos(String code) {
    setState(() {
      if (!_posiciones.remove(code)) _posiciones.add(code);
    });
  }

  Future<void> _submit() async {
    if (_posiciones.isEmpty) {
      AppSnack.error(context, 'Selecciona al menos una posición de llanta');
      return;
    }
    if (_estadoCtrl.text.trim().isEmpty) {
      AppSnack.error(context, 'Describe el estado actual de la llanta');
      return;
    }

    setState(() => _enviando = true);
    try {
      final unit = widget.repo.unidadPorEconomico(_unidad);
      if (unit == null) {
        AppSnack.error(context, 'No se encontró la unidad seleccionada');
        return;
      }
      final operador = _operadorCtrl.text.trim();
      final sol = await widget.repo.crearSolicitud(
        tipo: TipoSolicitudMantenimiento.llantas,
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
          'posiciones': _posiciones.toList()..sort(),
          'motivo': _motivo,
          'estadoLlanta': _estadoCtrl.text.trim(),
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
    final mutedColor = AppColors.mutedText(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cambio de llantas'),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          FieldGroup(
            expand: true,
            child: MntReporteContextoFields(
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
          ),
          const SizedBox(height: 14),

          // Selector visual de posiciones del camión revolvedor
          FieldGroup(
            expand: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Posición(es) de llanta en la unidad',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Toca las llantas a cambiar (vista superior del camión)',
                  style: TextStyle(fontSize: 12, color: mutedColor),
                ),
                const SizedBox(height: 16),
                _TruckTireDiagram(
                  seleccionadas: _posiciones,
                  onToggle: _togglePos,
                ),
                if (_posiciones.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Seleccionadas: ${(_posiciones.toList()..sort()).join(', ')}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accentFg(context),
                    ),
                  ),
                ],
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
                  'Motivo',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in _motivosLlantas)
                      ChoiceChip(
                        label: Text(m),
                        selected: _motivo == m,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _motivo == m ? AppColors.onAccent : textColor,
                        ),
                        onSelected: (_) => setState(() => _motivo = m),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _estadoCtrl,
                  maxLines: 3,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(
                    context,
                    'Estado actual',
                    hint: 'Ej. Banda lisa, alambre expuesto, presión 0 PSI...',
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
                'Enviar solicitud de llantas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TruckTireDiagram extends StatelessWidget {
  final Set<String> seleccionadas;
  final ValueChanged<String> onToggle;

  const _TruckTireDiagram({
    required this.seleccionadas,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final border = AppColors.border(context, alpha: 0.25);

    Widget llanta(String code) {
      final sel = seleccionadas.contains(code);
      return GestureDetector(
        onTap: () => onToggle(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 48,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel
                ? AppColors.accent
                : AppColors.border(context, alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: sel ? AppColors.accent : border,
              width: sel ? 2 : 1,
            ),
          ),
          child: Text(
            code,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: sel ? AppColors.onAccent : AppColors.text(context),
            ),
          ),
        ),
      );
    }

    Widget ejeLine() => Expanded(
      child: Container(
        height: 4,
        color: border,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.border(context, alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        children: [
          Text(
            'FRENTE (CABINA)',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.mutedText(context),
            ),
          ),
          const SizedBox(height: 10),
          // Eje delantero (dirección)
          Row(
            children: [
              llanta('1I'),
              ejeLine(),
              Container(
                width: 64,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Eje 1',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text(context),
                  ),
                ),
              ),
              ejeLine(),
              llanta('1D'),
            ],
          ),
          const SizedBox(height: 16),
          // Eje trasero 1 (doble rodada)
          Row(
            children: [
              llanta('2IE'),
              const SizedBox(width: 4),
              llanta('2II'),
              ejeLine(),
              const SizedBox(width: 4),
              llanta('2DI'),
              const SizedBox(width: 4),
              llanta('2DE'),
            ],
          ),
          const SizedBox(height: 14),
          // Eje trasero 2 (doble rodada)
          Row(
            children: [
              llanta('3IE'),
              const SizedBox(width: 4),
              llanta('3II'),
              ejeLine(),
              const SizedBox(width: 4),
              llanta('3DI'),
              const SizedBox(width: 4),
              llanta('3DE'),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'TRASERA (OLLA / CANALÓN)',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.mutedText(context),
            ),
          ),
        ],
      ),
    );
  }
}
