import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../data/mantenimiento_repository.dart';
import '../mantenimiento_widgets.dart';

/// Day names indexed by `DateTime.weekday - 1` (Monday = 0).
const _diasSemana = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

/// Jefe de Mantenimiento apartado: the global configuration of the checklist
/// cadence. The manager picks the weekday on which the 7-day window starts;
/// the backend then anchors every unit's window to that day.
///
/// Mirrors `GET/PUT /mantenimiento/configuracion/checklist`.
class JefeConfiguracionScreen extends StatefulWidget {
  final MantenimientoRepository repo;

  const JefeConfiguracionScreen({super.key, required this.repo});

  @override
  State<JefeConfiguracionScreen> createState() =>
      _JefeConfiguracionScreenState();
}

class _JefeConfiguracionScreenState extends State<JefeConfiguracionScreen> {
  bool _cargando = true;
  bool _guardando = false;
  int? _seleccion;

  @override
  void initState() {
    super.initState();
    widget.repo.addListener(_onRepo);
    _cargar();
  }

  Future<void> _cargar() async {
    if (mounted) setState(() => _cargando = true);
    await widget.repo.cargarConfiguracion(forzar: true);
    if (!mounted) return;
    setState(() {
      _seleccion = widget.repo.diaInicioSemana;
      _cargando = false;
    });
  }

  void _onRepo() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.repo.removeListener(_onRepo);
    super.dispose();
  }

  /// Most recent occurrence of [dia] (1..7) on or before [hoy] — the window
  /// start the backend would compute with that configuration.
  DateTime _inicioPara(int dia, DateTime hoy) =>
      hoy.subtract(Duration(days: (hoy.weekday - dia + 7) % 7));

  Future<void> _guardar() async {
    final dia = _seleccion;
    if (dia == null || dia == widget.repo.diaInicioSemana) return;
    setState(() => _guardando = true);
    try {
      final guardadoAhora = await widget.repo.guardarDiaInicio(dia);
      if (!mounted) return;
      if (!guardadoAhora) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      setState(() => _seleccion = widget.repo.diaInicioSemana);
      AppSnack.success(
        context,
        'Día de inicio actualizado a ${_diasSemana[dia - 1]}',
      );
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) {
        AppSnack.error(context, 'No se pudo guardar la configuración');
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final guardado = widget.repo.diaInicioSemana;
    final seleccion = _seleccion ?? guardado;
    final hayCambio = seleccion != guardado;

    final hoy = hoyMnt();
    final inicio = _inicioPara(seleccion, hoy);
    final fin = inicio.add(const Duration(days: 6));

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
                      'Configuración del checklist',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Día en que empieza la semana de check list',
                      style: TextStyle(fontSize: 12.5, color: mutedColor),
                    ),
                  ],
                ),
              ),
              MntEstadoBadge(
                label: _diasSemana[guardado - 1],
                color: AppColors.accent,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        if (_cargando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          Text(
            'DÍA DE INICIO',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: mutedColor,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 1; i <= 7; i++)
                _DiaChip(
                  label: _diasSemana[i - 1],
                  seleccionado: i == seleccion,
                  onTap: _guardando
                      ? null
                      : () => setState(() => _seleccion = i),
                ),
            ],
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.date_range_outlined,
                  size: 18,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Con "${_diasSemana[seleccion - 1]}" la ventana vigente sería '
                    'del ${formatoFechaMnt(inicio)} al ${formatoFechaMnt(fin)}. '
                    'Cada operador puede marcar cualquier día de la ventana que '
                    'no sea futuro.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Aplica a todas las unidades. El check list que ya está en curso '
            'conserva su periodo; el nuevo día de inicio se usa a partir del '
            'siguiente ciclo.',
            style: TextStyle(fontSize: 12, height: 1.35, color: mutedColor),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: (hayCambio && !_guardando) ? _guardar : null,
              style: botonPrimarioJp(),
              icon: _guardando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                hayCambio ? 'Guardar día de inicio' : 'Sin cambios',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DiaChip extends StatelessWidget {
  final String label;
  final bool seleccionado;
  final VoidCallback? onTap;

  const _DiaChip({
    required this.label,
    required this.seleccionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: seleccionado ? AppColors.accent : AppColors.card(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: seleccionado ? AppColors.accent : AppColors.border(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: seleccionado ? AppColors.onAccent : AppColors.text(context),
          ),
        ),
      ),
    );
  }
}
