/// Tipo de gasto según a quién corresponde.
enum ExpenseKind {
  /// Se divide entre los participantes elegidos.
  shared('shared', 'Compartido'),

  /// Corresponde a una sola persona (aunque lo haya pagado otra).
  individual('individual', 'Individual'),

  /// Se divide entre todos los integrantes activos del hogar.
  family('family', 'Familiar');

  const ExpenseKind(this.id, this.label);

  final String id;
  final String label;

  static ExpenseKind fromId(String? id) => ExpenseKind.values
      .firstWhere((k) => k.id == id, orElse: () => ExpenseKind.shared);

  String get hint => switch (this) {
        shared => 'Se reparte entre quienes elijas.',
        individual => 'Es de una sola persona.',
        family => 'Se reparte entre todo el hogar.',
      };
}

/// Cómo se reparte el importe entre participantes.
enum SplitMode {
  equal('equal', 'Partes iguales'),
  percentage('percentage', 'Porcentajes'),
  amount('amount', 'Importes exactos');

  const SplitMode(this.id, this.label);

  final String id;
  final String label;

  static SplitMode fromId(String? id) =>
      SplitMode.values.firstWhere((m) => m.id == id, orElse: () => equal);
}

class SplitException implements Exception {
  const SplitException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Calcula cuánto le corresponde a cada participante, en unidades menores.
///
/// Garantía: la suma de las partes es SIEMPRE igual al total. Los
/// centésimos sobrantes del redondeo se asignan de forma determinista
/// (por orden de uid) para que dos dispositivos calculen lo mismo.
abstract final class SplitCalculator {
  static Map<String, int> equal(int totalMinor, Iterable<String> participants) {
    final ids = participants.toSet().toList()..sort();
    if (ids.isEmpty) {
      throw const SplitException('Elegí al menos un participante.');
    }
    if (totalMinor <= 0) {
      throw const SplitException('El importe debe ser mayor a cero.');
    }
    final base = totalMinor ~/ ids.length;
    var remainder = totalMinor - base * ids.length;
    return {
      for (final id in ids) id: base + (remainder-- > 0 ? 1 : 0),
    };
  }

  /// [weights] en puntos básicos (10000 = 100 %). Deben sumar 10000.
  static Map<String, int> byPercentage(
    int totalMinor,
    Map<String, int> weights,
  ) {
    final active = Map.fromEntries(
      weights.entries.where((e) => e.value > 0),
    );
    if (active.isEmpty) {
      throw const SplitException('Asigná un porcentaje a alguien.');
    }
    final sum = active.values.fold<int>(0, (a, b) => a + b);
    if (sum != 10000) {
      throw SplitException(
        'Los porcentajes suman ${(sum / 100).toStringAsFixed(2)} % '
        'y deben sumar 100 %.',
      );
    }
    return _largestRemainder(totalMinor, active, 10000);
  }

  static Map<String, int> byAmount(int totalMinor, Map<String, int> amounts) {
    final active = Map.fromEntries(amounts.entries.where((e) => e.value > 0));
    if (active.isEmpty) {
      throw const SplitException('Asigná un importe a alguien.');
    }
    final sum = active.values.fold<int>(0, (a, b) => a + b);
    if (sum != totalMinor) {
      throw SplitException(
        'Los importes suman distinto al total (diferencia: '
        '${((totalMinor - sum) / 100).toStringAsFixed(2)}).',
      );
    }
    return Map.unmodifiable(active);
  }

  /// Método del mayor resto (Hamilton): reparto proporcional exacto.
  static Map<String, int> _largestRemainder(
    int total,
    Map<String, int> weights,
    int weightSum,
  ) {
    final ids = weights.keys.toList()..sort();
    final result = <String, int>{};
    final remainders = <String, int>{};
    var assigned = 0;
    for (final id in ids) {
      final exact = total * weights[id]!;
      result[id] = exact ~/ weightSum;
      remainders[id] = exact % weightSum;
      assigned += result[id]!;
    }
    final byRemainder = ids.toList()
      ..sort((a, b) {
        final cmp = remainders[b]!.compareTo(remainders[a]!);
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    for (var i = 0; i < total - assigned; i++) {
      final id = byRemainder[i % byRemainder.length];
      result[id] = result[id]! + 1;
    }
    return result;
  }
}
