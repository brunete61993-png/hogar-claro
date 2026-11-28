/// Rutas de Firestore. La app maneja un único hogar compartido por las
/// personas que tengan cuenta (se crean desde la consola de Firebase),
/// así que las colecciones están en la raíz. Coinciden con
/// `firestore.rules`.
abstract final class FirestorePaths {
  static const members = 'members';
  static const expenses = 'expenses';
  static const incomes = 'incomes';
  static const categories = 'categories';
  static const shoppingItems = 'shoppingItems';
  static const products = 'products';
  static const periods = 'settings/periods';
  static const monthlyStats = 'monthlyStats';

  static String member(String uid) => '$members/$uid';
  static String expense(String eid) => '$expenses/$eid';
  static String income(String iid) => '$incomes/$iid';
  static String stats(String monthId) => '$monthlyStats/$monthId';
}

/// Moneda del hogar.
const householdCurrency = 'UYU';
