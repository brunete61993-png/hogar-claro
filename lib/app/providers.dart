import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/firebase/firestore_paths.dart';
import '../core/utils/month_key.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/balance/data/balance_repository.dart';
import '../features/balance/domain/balance.dart';
import '../features/expenses/data/expense_repository.dart';
import '../features/expenses/domain/expense.dart';
import '../features/household/data/household_repository.dart';
import '../features/household/domain/household.dart';

// ---------------------------------------------------------------------------
// Infraestructura (se sobrescriben en tests)
// ---------------------------------------------------------------------------

final firebaseAuthProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);
final firestoreProvider =
    Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);
final functionsProvider = Provider<FirebaseFunctions>(
  (_) => FirebaseFunctions.instanceFor(region: functionsRegion),
);

/// Se inicializa en `main()` antes de `runApp`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (_) => throw UnimplementedError('Override en main()'),
);

final authRepositoryProvider = Provider(
  (ref) => AuthRepository(
    ref.watch(firebaseAuthProvider),
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
  ),
);
final householdRepositoryProvider = Provider(
  (ref) => HouseholdRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
  ),
);
final expenseRepositoryProvider =
    Provider((ref) => ExpenseRepository(ref.watch(firestoreProvider)));
final balanceRepositoryProvider =
    Provider((ref) => BalanceRepository(ref.watch(firestoreProvider)));

// ---------------------------------------------------------------------------
// Sesión
// ---------------------------------------------------------------------------

final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// uid del usuario logueado. Las pantallas internas solo existen con sesión,
/// el router se encarga de eso.
final currentUidProvider = Provider<String>(
  (ref) => ref.watch(authStateProvider).valueOrNull?.uid ?? '',
);

// ---------------------------------------------------------------------------
// Hogar seleccionado
// ---------------------------------------------------------------------------

final myHouseholdsProvider = StreamProvider<List<Household>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid.isEmpty) return Stream.value(const []);
  return ref.watch(householdRepositoryProvider).watchMyHouseholds(uid);
});

class SelectedHouseholdNotifier extends Notifier<String?> {
  static const _key = 'selected_household_id';

  @override
  String? build() => ref.watch(sharedPreferencesProvider).getString(_key);

  Future<void> select(String? hid) async {
    state = hid;
    final prefs = ref.read(sharedPreferencesProvider);
    if (hid == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, hid);
    }
  }
}

final selectedHouseholdIdProvider =
    NotifierProvider<SelectedHouseholdNotifier, String?>(
  SelectedHouseholdNotifier.new,
);

/// Hogar activo: el elegido si el usuario sigue siendo integrante; si no,
/// el primero de su lista. `null` = todavía no tiene hogar.
final currentHouseholdProvider = Provider<AsyncValue<Household?>>((ref) {
  final selected = ref.watch(selectedHouseholdIdProvider);
  return ref.watch(myHouseholdsProvider).whenData((list) {
    if (list.isEmpty) return null;
    return list.firstWhere((h) => h.id == selected, orElse: () => list.first);
  });
});

/// Id del hogar activo; vacío si no hay. Útil como clave de familias.
final currentHouseholdIdProvider = Provider<String>(
  (ref) => ref.watch(currentHouseholdProvider).valueOrNull?.id ?? '',
);

final currentRoleProvider = Provider<HouseholdRole>((ref) {
  final household = ref.watch(currentHouseholdProvider).valueOrNull;
  final uid = ref.watch(currentUidProvider);
  return household?.roleOf(uid) ?? HouseholdRole.guest;
});

final membersProvider = StreamProvider<List<HouseholdMember>>((ref) {
  final hid = ref.watch(currentHouseholdIdProvider);
  if (hid.isEmpty) return Stream.value(const []);
  return ref.watch(householdRepositoryProvider).watchMembers(hid);
});

/// uid → nombre visible, para mostrar en listas y balances.
final memberNamesProvider = Provider<Map<String, String>>((ref) {
  final members = ref.watch(membersProvider).valueOrNull ?? const [];
  return {for (final m in members) m.uid: m.displayName};
});

// ---------------------------------------------------------------------------
// Mes seleccionado y datos del mes
// ---------------------------------------------------------------------------

final selectedMonthProvider = StateProvider<MonthKey>((_) => MonthKey.now());

/// Tamaño de página de la lista de gastos; "Ver más" lo incrementa.
final expensePageSizeProvider = StateProvider.autoDispose<int>((_) => 50);

final monthExpensesProvider = StreamProvider.autoDispose<List<Expense>>((ref) {
  final hid = ref.watch(currentHouseholdIdProvider);
  if (hid.isEmpty) return Stream.value(const []);
  return ref.watch(expenseRepositoryProvider).watchMonth(
        hid,
        ref.watch(selectedMonthProvider),
        limit: ref.watch(expensePageSizeProvider),
      );
});

final monthStatsProvider = StreamProvider.autoDispose<MonthlyStats>((ref) {
  final hid = ref.watch(currentHouseholdIdProvider);
  final month = ref.watch(selectedMonthProvider);
  if (hid.isEmpty) return Stream.value(MonthlyStats.empty(month));
  return ref.watch(balanceRepositoryProvider).watchMonth(hid, month);
});

final trendProvider = StreamProvider.autoDispose<List<MonthlyStats>>((ref) {
  final hid = ref.watch(currentHouseholdIdProvider);
  if (hid.isEmpty) return Stream.value(const []);
  return ref
      .watch(balanceRepositoryProvider)
      .watchTrend(hid, ref.watch(selectedMonthProvider));
});

final ledgerProvider = StreamProvider.autoDispose<Map<String, int>>((ref) {
  final hid = ref.watch(currentHouseholdIdProvider);
  if (hid.isEmpty) return Stream.value(const {});
  return ref.watch(balanceRepositoryProvider).watchLedger(hid);
});

final monthSettlementsProvider =
    StreamProvider.autoDispose<List<Settlement>>((ref) {
  final hid = ref.watch(currentHouseholdIdProvider);
  if (hid.isEmpty) return Stream.value(const []);
  return ref
      .watch(balanceRepositoryProvider)
      .watchSettlements(hid, ref.watch(selectedMonthProvider));
});
