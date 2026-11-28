import 'package:intl/intl.dart';

/// Identificador de mes "YYYY-MM". Se guarda en cada gasto para que las
/// consultas mensuales usen igualdad (índice simple y barato) en lugar de
/// rangos de fechas.
class MonthKey implements Comparable<MonthKey> {
  const MonthKey(this.year, this.month) : assert(month >= 1 && month <= 12);

  factory MonthKey.fromDate(DateTime date) => MonthKey(date.year, date.month);

  factory MonthKey.now() => MonthKey.fromDate(DateTime.now());

  factory MonthKey.parse(String value) {
    final parts = value.split('-');
    return MonthKey(int.parse(parts[0]), int.parse(parts[1]));
  }

  final int year;
  final int month;

  MonthKey get previous =>
      month == 1 ? MonthKey(year - 1, 12) : MonthKey(year, month - 1);

  MonthKey get next =>
      month == 12 ? MonthKey(year + 1, 1) : MonthKey(year, month + 1);

  DateTime get start => DateTime(year, month);

  String get id => '$year-${month.toString().padLeft(2, '0')}';

  /// "noviembre 2026"
  String get label => DateFormat.yMMMM('es').format(start);

  @override
  int compareTo(MonthKey other) =>
      year != other.year ? year - other.year : month - other.month;

  @override
  bool operator ==(Object other) =>
      other is MonthKey && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => id;
}
