import 'package:intl/intl.dart';

/// Los importes se guardan SIEMPRE como enteros en unidades menores
/// (centésimos). Nunca se usa `double` para dinero: evita errores de
/// redondeo acumulados en balances.
abstract final class Money {
  static const int minorPerUnit = 100;

  static final NumberFormat _whole = NumberFormat.currency(
    locale: 'es',
    symbol: r'$',
    decimalDigits: 0,
  );
  static final NumberFormat _cents = NumberFormat.currency(
    locale: 'es',
    symbol: r'$',
    decimalDigits: 2,
  );

  /// 123456 → "$ 1.234,56"; 100000 → "$ 1.000".
  static String format(int minor) {
    final value = minor / minorPerUnit;
    return minor % minorPerUnit == 0
        ? _whole.format(value)
        : _cents.format(value);
  }

  /// Acepta "1.000", "1000,50", "1000.50", "$ 1.000,5".
  /// Devuelve null si el texto no es un importe válido y positivo.
  static int? parse(String input) {
    var text = input.replaceAll(RegExp(r'[^\d,\.]'), '');
    if (text.isEmpty) return null;

    final lastComma = text.lastIndexOf(',');
    final lastDot = text.lastIndexOf('.');
    String integerPart;
    String decimalPart = '';

    if (lastComma > lastDot) {
      // Coma decimal (formato rioplatense): los puntos son de miles.
      integerPart = text.substring(0, lastComma).replaceAll('.', '');
      decimalPart = text.substring(lastComma + 1);
    } else if (lastDot > lastComma) {
      final afterDot = text.substring(lastDot + 1);
      // "1.000" es mil; "10.5" o "10.50" es decimal.
      if (afterDot.length == 3 && lastComma == -1) {
        integerPart = text.replaceAll('.', '');
      } else {
        integerPart = text.substring(0, lastDot).replaceAll(RegExp('[.,]'), '');
        decimalPart = afterDot;
      }
    } else {
      integerPart = text;
    }

    if (decimalPart.length > 2) return null;
    text = integerPart.isEmpty ? '0' : integerPart;
    final units = int.tryParse(text);
    if (units == null) return null;
    final cents = decimalPart.isEmpty
        ? 0
        : int.parse(decimalPart.padRight(2, '0'));
    final minor = units * minorPerUnit + cents;
    return minor > 0 ? minor : null;
  }

  /// Representación editable sin símbolo: 123450 → "1234,50".
  static String toInput(int minor) {
    final units = minor ~/ minorPerUnit;
    final cents = minor % minorPerUnit;
    return cents == 0
        ? '$units'
        : '$units,${cents.toString().padLeft(2, '0')}';
  }
}
