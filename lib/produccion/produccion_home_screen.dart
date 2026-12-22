import 'package:flutter/material.dart';
import '../profile/profile_screen.dart';
import '../widgets/bottom_nav_bar.dart';
import 'informe_pesadora/remisiones_pesaje_screen.dart';

/// App shell for the Produccion role.
/// Tabs: Pesaje (botonera / informe pesadora) · Perfil.
///
/// Structured like [JefePlantaHomeScreen]: every tab stays mounted and
/// cross-fades with [AnimatedOpacity] + [AnimatedScale].  Bottom nav
/// compacts on scroll-up following the standard app pattern.
class ProduccionHomeScreen extends StatefulWidget {
  const ProduccionHomeScreen({super.key});

  @override
  State<ProduccionHomeScreen> createState() => _ProduccionHomeScreenState();
}

class _ProduccionHomeScreenState extends State<ProduccionHomeScreen> {
  int _currentIndex = 0;
  bool _navCompact = false;

  static const _pages = [
    RemisionesPesajeScreen(),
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
            icon: Icons.scale_outlined,
            selectedIcon: Icons.scale,
            label: 'Pesaje',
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
