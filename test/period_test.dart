import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:hogar_claro/core/utils/month_key.dart';
import 'package:hogar_claro/features/periods/domain/period_calendar.dart';
import 'package:hogar_claro/features/shopping/domain/shopping_item.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  group('PeriodCalendar', () {
    const nov = MonthKey(2026, 11);
    const dec = MonthKey(2026, 12);

    test('sin cierres, coincide con el calendario', () {
      const cal = PeriodCalendar();
      expect(cal.periodOf(DateTime(2026, 11, 28)), nov);
      expect(cal.periodOf(DateTime(2026, 12, 1)), dec);
      expect(cal.startOf(dec), DateTime(2026, 12));
    });

    test('cobraron el 27: desde ese día ya es diciembre', () {
      final cal = PeriodCalendar({dec.id: DateTime(2026, 11, 27)});
      expect(cal.periodOf(DateTime(2026, 11, 26, 23)), nov);
      expect(cal.periodOf(DateTime(2026, 11, 27)), dec);
      expect(cal.periodOf(DateTime(2026, 11, 30, 12)), dec);
      expect(cal.periodOf(DateTime(2026, 12, 15)), dec);
      expect(cal.lastDayOf(nov), DateTime(2026, 11, 26));
      expect(cal.startedEarly(dec), isTrue);
      expect(cal.labelOf(dec), contains('desde'));
    });

    test('validación del día de cierre', () {
      const cal = PeriodCalendar();
      expect(cal.validateClose(nov, DateTime(2026, 11, 27)), isNull);
      expect(cal.validateClose(nov, DateTime(2026, 11, 1)), isNotNull);
      expect(cal.validateClose(nov, DateTime(2026, 12, 5)), isNotNull);
    });
  });

  group('Consumo por producto', () {
    const nov = MonthKey(2026, 11);

    test('promedio de los últimos 3 meses', () {
      const leche = FrequentProduct(
        name: 'Leche',
        timesAdded: 12,
        lastPriceMinor: 4500,
        boughtByMonth: {'2026-09': 4, '2026-10': 3, '2026-11': 5},
      );
      expect(leche.averagePerMonth(nov), 4);
      expect(leche.estimatedMonthlyMinor(nov), 18000);
    });

    test('producto nuevo no queda subestimado', () {
      const yerba = FrequentProduct(
        name: 'Yerba',
        timesAdded: 2,
        boughtByMonth: {'2026-11': 2},
      );
      expect(yerba.averagePerMonth(nov), 2);
      expect(yerba.estimatedMonthlyMinor(nov), isNull);
    });

    test('meses sin compras bajan el promedio', () {
      const pan = FrequentProduct(
        name: 'Pan',
        timesAdded: 6,
        boughtByMonth: {'2026-08': 6, '2026-11': 3},
      );
      expect(pan.averagePerMonth(nov), 1);
    });
  });
}
