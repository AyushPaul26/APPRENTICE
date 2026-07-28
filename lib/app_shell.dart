import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'core/widgets/glass_nav_bar.dart';
import 'core/widgets/animated_gradient_bg.dart';

/// The app shell wrapping all tabbed content.
///
/// Contains the animated gradient background and the
/// floating glass navigation bar. Each tab maintains
/// its own navigation stack via StatefulShellRoute.
class AppShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    return AnimatedGradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: navigationShell,
        bottomNavigationBar: SafeArea(
          child: GlassNavBar(
            currentIndex: navigationShell.currentIndex,
            onTap: (index) => navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            ),
            items: const [
              GlassNavItem(
                icon: Icons.auto_awesome_outlined,
                activeIcon: Icons.auto_awesome,
                label: 'Home',
              ),
              GlassNavItem(
                icon: Icons.fiber_manual_record_outlined,
                activeIcon: Icons.fiber_manual_record,
                label: 'Teach',
              ),
              GlassNavItem(
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view_rounded,
                label: 'Abilities',
              ),
              GlassNavItem(
                icon: Icons.settings_outlined,
                activeIcon: Icons.settings,
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
