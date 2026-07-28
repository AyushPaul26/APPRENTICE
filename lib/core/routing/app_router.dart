import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'route_names.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/teach/presentation/teach_screen.dart';
import '../../features/abilities/presentation/abilities_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../app_shell.dart';

/// GoRouter configuration for Apprentice AI.
///
/// Uses StatefulShellRoute for bottom navigation with
/// separate navigation stacks per tab.
final appRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              name: RouteNames.home,
              pageBuilder: (context, state) => _buildPage(
                state: state,
                child: const HomeScreen(),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/teach',
              name: RouteNames.teach,
              pageBuilder: (context, state) => _buildPage(
                state: state,
                child: const TeachScreen(),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/abilities',
              name: RouteNames.abilities,
              pageBuilder: (context, state) => _buildPage(
                state: state,
                child: const AbilitiesScreen(),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              name: RouteNames.settings,
              pageBuilder: (context, state) => _buildPage(
                state: state,
                child: const SettingsScreen(),
              ),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/profile',
      name: RouteNames.profile,
      pageBuilder: (context, state) => _buildPage(
        state: state,
        child: const ProfileScreen(),
      ),
    ),
  ],
);

/// Builds a custom page transition — fade + slide up.
CustomTransitionPage _buildPage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 350),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final fadeAnim = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
      );
      final slideAnim = Tween<Offset>(
        begin: const Offset(0, 0.04),
        end: Offset.zero,
      ).animate(CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      ));

      return FadeTransition(
        opacity: fadeAnim,
        child: SlideTransition(
          position: slideAnim,
          child: child,
        ),
      );
    },
  );
}
