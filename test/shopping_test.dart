import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_claro/features/shopping/domain/shopping_item.dart';
import 'package:hogar_claro/features/shopping/presentation/shopping_screen.dart';

void main() {
  test('productKey unifica mayúsculas, espacios y tildes', () {
    expect(productKey('  Leche '), 'leche');
    expect(productKey('Azúcar'), productKey('azucar'));
    expect(productKey('Papel   higiénico'), 'papel higienico');
    expect(productKey('1/2 kg'), isNot(contains('/')));
  });

  test('texto para compartir', () {
    const items = [
      ShoppingItem(
        id: 'leche',
        name: 'Leche',
        quantity: '2',
        status: ShoppingStatus.pending,
        addedBy: 'a',
      ),
      ShoppingItem(
        id: 'pan',
        name: 'Pan',
        note: 'flauta',
        status: ShoppingStatus.unavailable,
        addedBy: 'a',
      ),
    ];
    expect(
      shoppingListText(items),
      '🛒 Lista del súper\n• Leche (2)\n• Pan — flauta',
    );
  });
}
