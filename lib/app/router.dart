import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/sign_in_screen.dart';
import '../features/balance/presentation/balance_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/expenses/presentation/expense_form_screen.dart';
import '../features/expenses/presentation/expenses_screen.dart';
import '../features/members/presentation/profile_setup_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/shopping/presentation/consumption_screen.dart';
import '../features/shopping/presentation/shopping_screen.dart';
import 'home_shell.dart';
import 'providers.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const signIn = '/ingresar';
  static const profile = '/perfil';
  static const dashboard = '/';
  static const expenses = '/gastos';
  static const newExpense = '/gastos/nuevo';
  static String editExpense(String id) => '/gastos/$id';
  static const shopping = '/compras';
  static const consumption = '/consumo';
  static const balance = '/balance';
  static const settings = '/ajustes';
}

/// Notifica al router cuando cambia la sesión o el perfil propio, para
/// reevaluar `redirect`.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref<Object?> ref) {
    ref
      ..listen(authStateProvider, (_, __) => notifyListeners())
      ..listen(myProfileProvider, (_, __) => notifyListeners());
  }
}

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.dashboard,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final profile = ref.read(myProfileProvider);
      final loc = state.matchedLocation;

      if (auth.isLoading) return Routes.splash;
      if (auth.valueOrNull == null) {
        return loc == Routes.signIn ? null : Routes.signIn;
      }
      if (profile.isLoading && !profile.hasValue) return Routes.splash;
      // Primer ingreso: elegir el nombre visible.
      if (profile.hasValue && profile.value == null) {
        return loc == Routes.profile ? null : Routes.profile;
      }
      if (loc == Routes.signIn || loc == Routes.profile || loc == Routes.splash) {
        return Routes.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (_, __) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(path: Routes.signIn, builder: (_, __) => const SignInScreen()),
      GoRoute(
        path: Routes.profile,
        builder: (_, __) => const ProfileSetupScreen(),
      ),
      // Formularios a pantalla completa, por encima de la barra inferior.
      GoRoute(
        path: Routes.newExpense,
        parentNavigatorKey: _rootKey,
        builder: (_, __) => const ExpenseFormScreen(),
      ),
      GoRoute(
        path: Routes.consumption,
        parentNavigatorKey: _rootKey,
        builder: (_, __) => const ConsumptionScreen(),
      ),
      GoRoute(
        path: '/gastos/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) =>
            ExpenseFormScreen(expenseId: state.pathParameters['id']),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.dashboard,
                builder: (_, __) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.expenses,
                builder: (_, __) => const ExpensesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.shopping,
                builder: (_, __) => const ShoppingScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.balance,
                builder: (_, __) => const BalanceScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.settings,
                builder: (_, __) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
