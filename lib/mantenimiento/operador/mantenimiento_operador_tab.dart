import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../../widgets/notification_bell_button.dart';
import '../data/mantenimiento_repository.dart';
import 'mantenimiento_operador_screen.dart';

/// Native bottom-nav tab for field operators (`Operador de Olla` /
/// `Operador de Bomba`) inside `HomeScreen`.
///
/// Loads the logged-in operator's name, assigned plant, vehicle, and current
/// date from the real backend into [MantenimientoRepository].
class OperadorMantenimientoTab extends StatefulWidget {
  const OperadorMantenimientoTab({super.key});

  @override
  State<OperadorMantenimientoTab> createState() =>
      _OperadorMantenimientoTabState();
}

class _OperadorMantenimientoTabState extends State<OperadorMantenimientoTab> {
  final MantenimientoRepository _repo = MantenimientoRepository.instance;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _repo.addListener(_onRepoUpdate);
    _init();
  }

  Future<void> _init({bool forzar = false}) async {
    try {
      await _repo.inicializar();
      await _repo.cargarContextoOperador(forzar: forzar);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _onRepoUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _repo.removeListener(_onRepoUpdate);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final unidades = _repo.unidades;
    final unitObj = unidades.isEmpty
        ? null
        : unidades.firstWhere(
            (u) => u.noEconomico == _repo.unidadActiva,
            orElse: () => unidades.first,
          );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent,
                ),
                child: const Icon(
                  Icons.fact_check_outlined,
                  color: AppColors.onAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mantenimiento',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    Text(
                      unitObj == null
                          ? 'Check list y reportes'
                          : '${unitObj.noEconomico} · ${unitObj.planta}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: mutedColor),
                    ),
                  ],
                ),
              ),
              const NotificationBellButton(),
            ],
          ),
        ),
        Expanded(
          child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () => _init(forzar: true),
                  child: MantenimientoOperadorScreen(
                    repo: _repo,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      BottomNavBar.clearance(context) + 16,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
