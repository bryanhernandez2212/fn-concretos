import 'package:flutter/material.dart';
import '../profile/profile_screen.dart';
import '../widgets/bottom_nav_bar.dart';
import 'disenos/disenos_mezcla_screen.dart';
import 'humedades/humedades_screen.dart';
import 'programacion/programacion_lab_screen.dart';

/// App shell for the Laboratorio role: Recetas (diseños de mezcla),
/// Humedades, Programación (solo lectura) and Perfil.
class LaboratorioHomeScreen extends StatefulWidget {
  const LaboratorioHomeScreen({super.key});

  @override
  State<LaboratorioHomeScreen> createState() => _LaboratorioHomeScreenState();
}

class _LaboratorioHomeScreenState extends State<LaboratorioHomeScreen> {
  int _currentIndex = 0;
  bool _navCompact = false;

  static const _pages = [
    DisenosMezclaScreen(),
    HumedadesScreen(),
    ProgramacionLabScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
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
            children: List.generate(_pages.length, (index) {
              final isActive = index == _currentIndex;
              return IgnorePointer(
                ignoring: !isActive,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  opacity: isActive ? 1.0 : 0.0,
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOut,
                    scale: isActive ? 1.0 : 0.96,
                    child: _pages[index],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        compact: _navCompact,
        onTap: (int index) => setState(() => _currentIndex = index),
        items: const [
          NavItem(
            icon: Icons.science_outlined,
            selectedIcon: Icons.science,
            label: 'Recetas',
          ),
          NavItem(
            icon: Icons.water_drop_outlined,
            selectedIcon: Icons.water_drop,
            label: 'Humedades',
          ),
          NavItem(
            icon: Icons.event_note_outlined,
            selectedIcon: Icons.event_note,
            label: 'Programación',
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
}
