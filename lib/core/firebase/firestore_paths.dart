/// Rutas de Firestore. La app maneja un único hogar compartido por las
/// personas que tengan cuenta (se crean desde la consola de Firebase),
/// así que las colecciones están en la raíz. Coinciden con
/// `firestore.rules`.
abstract final class FirestorePaths {
  static const members = 'members';
  static const expenses = 'expenses';
  static const settlements = 'settlements';
  static const monthlyStats = 'monthlyStats';
  static const ledger = 'ledger/state';

  static String member(String uid) => '$members/$uid';
  static String expense(String eid) => '$expenses/$eid';
  static String settlement(String sid) => '$settlements/$sid';
  static String stats(String monthId) => '$monthlyStats/$monthId';
}

/// Moneda del hogar.
const householdCurrency = 'UYU';
