/// Rutas de Firestore centralizadas: un único lugar que coincide con
/// `firestore.rules` y con las Cloud Functions.
abstract final class FirestorePaths {
  static const households = 'households';

  static String household(String hid) => '$households/$hid';
  static String members(String hid) => '${household(hid)}/members';
  static String expenses(String hid) => '${household(hid)}/expenses';
  static String expense(String hid, String eid) => '${expenses(hid)}/$eid';
  static String settlements(String hid) => '${household(hid)}/settlements';
  static String monthlyStats(String hid, String monthId) =>
      '${household(hid)}/monthlyStats/$monthId';
  static String ledger(String hid) => '${household(hid)}/ledger/state';
}

/// Región de las Cloud Functions: São Paulo es la más cercana a Uruguay.
const functionsRegion = 'southamerica-east1';
