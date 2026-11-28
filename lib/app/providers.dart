import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/month_key.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/balance/data/balance_repository.dart';
import '../features/balance/domain/balance.dart';
import '../features/expenses/data/expense_repository.dart';
import '../features/expenses/domain/expense.dart';
import '../features/members/data/member_repository.dart';
import '../features/members/domain/member.dart';

// ---------------------------------------------------------------------------
// Infraestructura (se sobrescriben en tests)
// ---------------------------------------------------------------------------

final firebaseAuthProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);
final firestoreProvider =
    Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);

final authRepositoryProvider =
    Provider((ref) => AuthRepository(ref.watch(firebaseAuthProvider)));
final memberRepositoryProvider =
    Provider((ref) => MemberRepository(ref.watch(firestoreProvider)));
final expenseRepositoryProvider =
    Provider((ref) => ExpenseRepository(ref.watch(firestoreProvider)));
final balanceRepositoryProvider =
    Provider((ref) => BalanceRepository(ref.watch(firestoreProvider)));

// ---------------------------------------------------------------------------
// Sesión e integrantes
// ---------------------------------------------------------------------------

final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// uid del usuario logueado (vacío sin sesión; el router lo impide).
final currentUidProvider = Provider<String>(
  (ref) => ref.watch(authStateProvider).valueOrNull?.uid ?? '',
);

/// Integrantes del hogar: quienes ya ingresaron y eligieron su nombre.
final membersProvider = StreamProvider<List<Member>>((ref) {
  if (ref.watch(currentUidProvider).isEmpty) return Stream.value(const []);
  return ref.watch(memberRepositoryProvider).watchAll();
});

/// uid → nombre visible.
final memberNamesProvider = Provider<Map<String, String>>((ref) {
  final members = ref.watch(membersProvider).valueOrNull ?? const [];
  return {for (final m in members) m.uid: m.displayName};
});

final memberIdsProvider = Provider<List<String>>(
  (ref) => (ref.watch(membersProvider).valueOrNull ?? const [])
      .map((m) => m.uid)
      .toList(),
);

/// Perfil propio; null si todavía no eligió su nombre.
final myProfileProvider = Provider<AsyncValue<Member?>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(membersProvider).whenData(
        (list) => list.where((m) => m.uid == uid).firstOrNull,
      );
});

// ---------------------------------------------------------------------------
// Mes seleccionado y datos del mes
// ---------------------------------------------------------------------------

final selectedMonthProvider = StateProvider<MonthKey>((_) => MonthKey.now());

final monthExpensesProvider = StreamProvider.autoDispose<List<Expense>>(
  (ref) => ref
      .watch(expenseRepositoryProvider)
      .watchMonth(ref.watch(selectedMonthProvider)),
);

final monthStatsProvider = StreamProvider.autoDispose<MonthlyStats>(
  (ref) => ref
      .watch(balanceRepositoryProvider)
      .watchMonth(ref.watch(selectedMonthProvider)),
);

final trendProvider = StreamProvider.autoDispose<List<MonthlyStats>>(
  (ref) => ref
      .watch(balanceRepositoryProvider)
      .watchTrend(ref.watch(selectedMonthProvider)),
);

final monthIncomesProvider = StreamProvider.autoDispose<List<Income>>(
  (ref) => ref
      .watch(balanceRepositoryProvider)
      .watchIncomes(ref.watch(selectedMonthProvider)),
);

/// Ingresos del mes anterior al seleccionado (para "repetir sueldos").
final previousMonthIncomesProvider =
    StreamProvider.autoDispose<List<Income>>(
  (ref) => ref
      .watch(balanceRepositoryProvider)
      .watchIncomes(ref.watch(selectedMonthProvider).previous),
);
