extension StringCase on String {
  /// "noviembre 2026" → "Noviembre 2026".
  String get capitalized =>
      isEmpty ? this : this[0].toUpperCase() + substring(1);
}
