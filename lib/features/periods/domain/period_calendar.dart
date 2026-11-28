import 'package:intl/intl.dart';

import '../../../core/utils/month_key.dart';

/// Meses "de la casa": por defecto coinciden con el calendario, pero un mes
/// puede empezar antes (cuando cobran antes y tocan "Finalizar mes").
///
/// [starts] guarda solo los meses que empezaron antes de su día 1:
/// `{"2026-12": 27/11/2026}` significa que diciembre arrancó el 27 de
/// noviembre, así que noviembre terminó el 26.
class PeriodCalendar {
  const PeriodCalendar([this.starts = const {}]);

  final Map<String, DateTime> starts;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Primer día del mes de la casa [m].
  DateTime startOf(MonthKey m) => starts[m.id] ?? m.start;

  /// Último día (inclusive) del mes de la casa [m].
  DateTime lastDayOf(MonthKey m) =>
      startOf(m.next).subtract(const Duration(days: 1));

  /// true si [m] empezó antes de su día 1.
  bool startedEarly(MonthKey m) => starts.containsKey(m.id);

  /// Mes de la casa al que pertenece [date].
  MonthKey periodOf(DateTime date) {
    final day = _day(date);
    final calendar = MonthKey.fromDate(day);
    final nextStart = starts[calendar.next.id];
    if (nextStart != null && !day.isBefore(_day(nextStart))) {
      return calendar.next;
    }
    return calendar;
  }

  /// "Diciembre · desde 27 nov" si empezó antes; si no, solo el mes.
  String labelOf(MonthKey m) {
    final base = m.label;
    final name = base[0].toUpperCase() + base.substring(1);
    return startedEarly(m)
        ? '$name · desde ${DateFormat.MMMd('es').format(startOf(m))}'
        : name;
  }

  /// Valida que [day] sirva para finalizar [m]: dentro del mes [m], y no
  /// antes de su segundo día.
  String? validateClose(MonthKey m, DateTime day) {
    final d = _day(day);
    if (!d.isAfter(_day(startOf(m)))) {
      return 'El mes tiene que durar al menos un día.';
    }
    if (d.isAfter(_day(m.next.start))) {
      return 'Elegí un día de ${m.label}.';
    }
    return null;
  }
}
