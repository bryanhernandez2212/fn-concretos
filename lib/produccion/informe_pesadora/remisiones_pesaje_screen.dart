import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../operaciones/remision_tracking.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../produccion_service.dart';
import 'informe_pesadora_screen.dart';

/// Lists the remisiones whose pesaje is pending today (estatus
/// `cargando_planta`). Tapping one opens [InformePesadoraScreen].
class RemisionesPesajeScreen extends StatefulWidget {
  const RemisionesPesajeScreen({super.key});

  @override
  State<RemisionesPesajeScreen> createState() =>
      _RemisionesPesajeScreenState();
}

class _RemisionesPesajeScreenState
    extends State<RemisionesPesajeScreen> {
  List<RemisionResumen>? _remisiones;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list =
          await ProduccionService.remisionesPendientesPesaje();
      if (!mounted) return;
      setState(() {
        _remisiones = list;
        _loading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openPesaje(RemisionResumen r) async {
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => InformePesadoraScreen(
          remisionId: r.id,
          remisionFolio: r.folioRemision,
        ),
      ),
    );
    // Refresh the list after a successful registration.
    if (registered == true && mounted) {
      AppSnack.info(context, 'Actualizando lista…');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.accent,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 32),
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  'Pesaje pendiente',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text(context),
                  ),
                ),
                const Spacer(),
                _dateChip(context),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Remisiones en planta esperando captura de báscula.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.mutedText(context),
              ),
            ),
          ),
          const SizedBox(height: 20),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.error_outline,
                      color: AppColors.error, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.mutedText(context)),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            )
          else if (_remisiones == null || _remisiones!.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: AppColors.success,
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Sin remisiones pendientes de pesaje',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Desliza hacia abajo para actualizar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.mutedText(context, alpha: 0.4),
                    ),
                  ),
                ],
              ),
            )
          else
            ...(_remisiones!.map((r) => _RemisionCard(
                  remision: r,
                  onTap: () => _openPesaje(r),
                ))),
        ],
      ),
    );
  }

  Widget _dateChip(BuildContext context) {
    final today = DateFormat('d MMM', 'es_MX').format(DateTime.now());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        today,
        style: const TextStyle(
          color: AppColors.accent,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _RemisionCard extends StatelessWidget {
  final RemisionResumen remision;
  final VoidCallback onTap;

  const _RemisionCard({required this.remision, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Material(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border(context)),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.scale_outlined,
                    color: AppColors.warning,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        remision.folioRemision,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppColors.text(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _volumenLabel(),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.mutedText(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  color: AppColors.mutedText(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _volumenLabel() {
    final v = remision.volumen;
    if (v == null || v <= 0) return 'Cargando en planta';
    return '${v.toStringAsFixed(1)} m³ · Cargando en planta';
  }
}
