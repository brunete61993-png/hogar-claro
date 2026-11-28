import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/month_key.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/balance/data/balance_repository.dart';
import '../features/balance/domain/balance.dart';
import '../features/categories/data/category_repository.dart';
import '../features/categories/domain/category.dart';
import '../features/expenses/data/expense_repository.dart';
import '../features/expenses/domain/expense.dart';
import '../features/expenses/domain/expense_category.dart';
import '../features/members/data/member_repository.dart';
import '../features/members/domain/member.dart';
import '../features/periods/data/period_repository.dart';
import '../features/periods/domain/period_calendar.dart';
import '../features/shopping/data/shopping_repository.dart';
import '../features/shopping/domain/shopping_item.dart';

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
final periodRepositoryProvider =
    Provider((ref) => PeriodRepository(ref.watch(firestoreProvider)));
final shoppingRepositoryProvider =
    Provider((ref) => ShoppingRepository(ref.watch(firestoreProvider)));
final categoryRepositoryProvider =
    Provider((ref) => CategoryRepository(ref.watch(firestoreProvider)));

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
// Categorías
// ---------------------------------------------------------------------------

final customCategoriesProvider = StreamProvider<List<Category>>((ref) {
  if (ref.watch(currentUidProvider).isEmpty) return Stream.value(const []);
  return ref.watch(categoryRepositoryProvider).watchCustom();
});

/// Todas las categorías para elegir: las base y después las propias.
final categoriesProvider = Provider<List<Category>>((ref) => [
      for (final c in ExpenseCategory.values) Category.builtIn(c),
      ...?ref.watch(customCategoriesProvider).valueOrNull,
    ]);

/// Busca una categoría por id; las propias eliminadas devuelven
/// [Category.deleted].
final categoryLookupProvider = Provider<Category Function(String id)>((ref) {
  final byId = {for (final c in ref.watch(categoriesProvider)) c.id: c};
  return (id) =>
      byId[id] ??
      (id.startsWith('c_')
          ? Category.deleted
          : Category.builtIn(ExpenseCategory.other));
});

// ---------------------------------------------------------------------------
// Mes seleccionado y datos del mes
// ---------------------------------------------------------------------------

final _periodCalendarStream = StreamProvider<PeriodCalendar>((ref) {
  if (ref.watch(currentUidProvider).isEmpty) {
    return Stream.value(const PeriodCalendar());
  }
  return ref.watch(periodRepositoryProvider).watch();
});

/// Meses de la casa (algunos pueden empezar antes de su día 1).
final periodCalendarProvider = Provider<PeriodCalendar>(
  (ref) =>
      ref.watch(_periodCalendarStream).valueOrNull ?? const PeriodCalendar(),
);

/// Mes de la casa en el que estamos hoy.
final currentPeriodProvider = Provider<MonthKey>(
  (ref) => ref.watch(periodCalendarProvider).periodOf(DateTime.now()),
);

/// Mes que se está mirando. Sigue al mes actual cuando este cambia (por
/// ejemplo, al finalizar el mes antes de tiempo).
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

/// Meses ya reparados en esta sesión (para no repetir).
final _repairedMonths = <String>{};

/// Si los totales del mes no cierran (por una versión anterior de la
/// app), los recalcula solo una vez. Lo observan Resumen y Balance.
final statsAutoRepairProvider = Provider.autoDispose<void>((ref) {
  final stats = ref.watch(monthStatsProvider).valueOrNull;
  if (stats == null || !stats.isInconsistent) return;
  if (!_repairedMonths.add(stats.month.id)) return;
  unawaited(
    ref
        .read(balanceRepositoryProvider)
        .recomputeMonth(stats.month)
        .catchError((Object _) {}),
  );
});

// ---------------------------------------------------------------------------
// Lista del súper
// ---------------------------------------------------------------------------

final shoppingItemsProvider = StreamProvider<List<ShoppingItem>>((ref) {
  if (ref.watch(currentUidProvider).isEmpty) return Stream.value(const []);
  return ref.watch(shoppingRepositoryProvider).watchItems();
});

/// Cuántos productos faltan comprar (para el aviso y el número en la pestaña).
final pendingShoppingCountProvider = Provider<int>(
  (ref) => (ref.watch(shoppingItemsProvider).valueOrNull ?? const [])
      .where((i) => i.status != ShoppingStatus.inCart)
      .length,
);

final frequentProductsProvider =
    StreamProvider.autoDispose<List<FrequentProduct>>(
  (ref) => ref.watch(shoppingRepositoryProvider).watchFrequent(),
);

/// Todos los productos con historial de compras (pantalla de consumo).
final allProductsProvider = StreamProvider.autoDispose<List<FrequentProduct>>(
  (ref) => ref.watch(shoppingRepositoryProvider).watchAllProducts(),
);
