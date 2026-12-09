import 'package:flutter/material.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../profile/profile_screen.dart';
import '../theme/app_colors.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/connectivity_banner.dart';
import '../widgets/notification_bell_button.dart';
import 'data/mantenimiento_repository.dart';
import 'jefe/jefe_configuracion_screen.dart';
import 'jefe/jefe_mantenimiento_screen.dart';

/// Entry shell for the Mantenimiento module of the Jefe de Mantenimiento
/// role — the operators' weekly check lists, their siniestro/servicio/llantas
/// reports, and the module configuration (checklist start day), plus a Perfil
/// tab like every other role's shell. Routing reaches here only for the
/// `Jefe de Mantenimiento` role (with the `mantenimiento.gestionar` permission)
/// — see `destinationForSession`.
class MantenimientoHomeScreen extends StatefulWidget {
  const MantenimientoHomeScreen({super.key});

  @override
  State<MantenimientoHomeScreen> createState() =>
      _MantenimientoHomeScreenState();
}

class _MantenimientoHomeScreenState extends State<MantenimientoHomeScreen> {
  final MantenimientoRepository _repo = MantenimientoRepository.instance;
  bool _cargando = true;
  String? _error;
  int _currentIndex = 0;
  bool _navCompact = false;

  @override
  void initState() {
    super.initState();
    _repo.addListener(_onRepoUpdate);
    _cargar();
  }

  Future<void> _cargar({bool forzar = false}) async {
    if (mounted) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }
    try {
      await _repo.inicializar();
      await _repo.cargarContextoOperador(forzar: forzar);
    } catch (_) {
      _error = 'No se pudo cargar el módulo de mantenimiento';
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
    final enPerfil = _currentIndex == 3;

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: enPerfil
            ? const Text(
                'Mi perfil',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Mantenimiento',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Jefe de Mantenimiento',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.accentFg(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 8),
            child: NotificationBellButton(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!enPerfil) const ConnectivityStatusBar(),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollUpdateNotification) {
                  final delta = notification.scrollDelta ?? 0;
                  if (delta < 0 && !_navCompact) {
                    setState(() => _navCompact = true);
                  } else if (delta > 0 && _navCompact) {
                    setState(() => _navCompact = false);
                  }
                }
                return false;
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _pagina(
                    0,
                    _contenidoDatos(JefeChecklistsScreen(repo: _repo)),
                  ),
                  _pagina(1, _contenidoDatos(JefeReportesScreen(repo: _repo))),
                  _pagina(2, JefeConfiguracionScreen(repo: _repo)),
                  _pagina(3, const ProfileScreen()),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        compact: _navCompact,
        onTap: (int index) => setState(() => _currentIndex = index),
        items: const [
          NavItem(
            icon: Icons.fact_check_outlined,
            selectedIcon: Icons.fact_check,
            label: 'Check lists',
          ),
          NavItem(
            icon: Icons.assignment_outlined,
            selectedIcon: Icons.assignment,
            label: 'Reportes',
          ),
          NavItem(
            icon: Icons.tune_outlined,
            selectedIcon: Icons.tune,
            label: 'Ajustes',
          ),
          NavItem(
            icon: Icons.person_outline,
            selectedIcon: Icons.person,
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  /// One bottom-nav page: kept mounted and cross-faded, ignoring taps while
  /// it's not the active tab.
  Widget _pagina(int index, Widget child) {
    final activa = _currentIndex == index;
    return IgnorePointer(
      ignoring: !activa,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        opacity: activa ? 1.0 : 0.0,
        child: child,
      ),
    );
  }

  /// Shared loading / error / pull-to-refresh wrapper for the two data tabs.
  Widget _contenidoDatos(Widget child) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: JefePlantaMensaje(
            icon: Icons.error_outline,
            mensaje: _error!,
            onRetry: () => _cargar(forzar: true),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _cargar(forzar: true),
      child: child,
    );
  }
}
