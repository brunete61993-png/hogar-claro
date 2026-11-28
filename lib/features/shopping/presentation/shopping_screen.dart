import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../../expenses/domain/expense.dart';
import '../../expenses/domain/expense_nature.dart';
import '../../expenses/domain/split.dart';
import '../domain/shopping_item.dart';

/// Lista del súper compartida: lo que falta, lo que ya está en el carrito
/// y lo que no había. Al terminar la compra se puede cargar el gasto y
/// avisar por WhatsApp lo que quedó pendiente.
class ShoppingScreen extends ConsumerWidget {
  const ShoppingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(shoppingItemsProvider);
    final items = itemsAsync.valueOrNull ?? const <ShoppingItem>[];
    final pending =
        items.where((i) => i.status == ShoppingStatus.pending).toList();
    final inCart = items.where((i) => i.status == ShoppingStatus.inCart).toList();
    final unavailable =
        items.where((i) => i.status == ShoppingStatus.unavailable).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Compras'),
        actions: [
          IconButton(
            tooltip: 'Consumo y compra del mes',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => context.push(Routes.consumption),
          ),
          IconButton(
            tooltip: 'Compartir la lista',
            icon: const Icon(Icons.share_outlined),
            onPressed: pending.isEmpty && unavailable.isEmpty
                ? null
                : () => _shareList([...pending, ...unavailable]),
          ),
        ],
      ),
      bottomNavigationBar: inCart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.shopping_cart_checkout),
                  label: Text('Terminar compra (${inCart.length} en el carrito)'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => _FinishSheet(items: items),
                  ),
                ),
              ),
            ),
      body: AsyncBody<List<ShoppingItem>>(
        value: itemsAsync,
        data: (_) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const _AddBar(),
            _FrequentChips(onList: {for (final i in items) i.id}),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: EmptyState(
                  icon: Icons.shopping_basket_outlined,
                  title: 'La lista está vacía',
                  message: 'Anotá lo que falta en casa; el otro lo ve al '
                      'instante y lo va tachando en el súper.',
                ),
              ),
            if (pending.isNotEmpty) ...[
              _Header('Falta comprar (${pending.length})'),
              for (final i in pending) _ItemTile(item: i),
            ],
            if (unavailable.isNotEmpty) ...[
              _Header('No había (${unavailable.length})'),
              for (final i in unavailable) _ItemTile(item: i),
            ],
            if (inCart.isNotEmpty) ...[
              _Header('En el carrito (${inCart.length})'),
              for (final i in inCart) _ItemTile(item: i),
            ],
          ],
        ),
      ),
    );
  }
}

/// Texto de la lista para WhatsApp u otra app.
String shoppingListText(List<ShoppingItem> items, {String? title}) => [
      title ?? '🛒 Lista del súper',
      for (final i in items) '• ${i.display}',
    ].join('\n');

Future<void> _shareList(List<ShoppingItem> items) =>
    Share.share(shoppingListText(items));

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
        ),
      );
}

class _AddBar extends ConsumerStatefulWidget {
  const _AddBar();

  @override
  ConsumerState<_AddBar> createState() => _AddBarState();
}

class _AddBarState extends ConsumerState<_AddBar> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    // Permite pegar varios separados por coma: "leche, pan, yerba".
    for (final name in text.split(RegExp(r'[,\n]'))) {
      if (name.trim().isEmpty) continue;
      ref.read(shoppingRepositoryProvider).add(
            name: name,
            uid: ref.read(currentUidProvider),
            onFailure: (e) {
              if (mounted) showError(context, e);
            },
          );
    }
    _controller.clear();
    _focus.requestFocus(); // listo para el siguiente
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: TextField(
          controller: _controller,
          focusNode: _focus,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            hintText: '¿Qué falta? (ej.: leche, pan, yerba)',
            prefixIcon: const Icon(Icons.add_shopping_cart),
            suffixIcon: IconButton(
              tooltip: 'Agregar',
              icon: const Icon(Icons.send),
              onPressed: _add,
            ),
          ),
        ),
      );
}

/// "Lo de siempre": productos que agregan seguido y no están en la lista.
class _FrequentChips extends ConsumerWidget {
  const _FrequentChips({required this.onList});

  final Set<String> onList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frequent = (ref.watch(frequentProductsProvider).valueOrNull ?? const [])
        .where((p) => !onList.contains(productKey(p.name)))
        .take(15)
        .toList();
    if (frequent.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'Lo de siempre · tocá para agregar',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: frequent.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final p = frequent[i];
              return GestureDetector(
                onLongPress: () async {
                  final ok = await confirm(
                    context,
                    title: 'Quitar "${p.name}"',
                    message: 'Deja de aparecer en "Lo de siempre".',
                    confirmLabel: 'Quitar',
                  );
                  if (ok) ref.read(shoppingRepositoryProvider).forgetFrequent(p.name);
                },
                child: ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(p.name),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref.read(shoppingRepositoryProvider).add(
                          name: p.name,
                          uid: ref.read(currentUidProvider),
                        );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({required this.item});

  final ShoppingItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final repo = ref.read(shoppingRepositoryProvider);
    final uid = ref.watch(currentUidProvider);
    final names = ref.watch(memberNamesProvider);
    final inCart = item.status == ShoppingStatus.inCart;
    final unavailable = item.status == ShoppingStatus.unavailable;

    final details = [
      if (item.quantity?.isNotEmpty ?? false) item.quantity!,
      if (item.note?.isNotEmpty ?? false) item.note!,
      if (item.priceMinor != null) Money.format(item.priceMinor!),
      if (item.missedCount > 0 && !inCart)
        item.missedCount == 1
            ? 'No había la última vez'
            : 'No había las últimas ${item.missedCount} veces',
      if (item.addedBy.isNotEmpty && item.addedBy != uid && !inCart)
        'Lo anotó ${names[item.addedBy] ?? 'el otro'}',
    ].join(' · ');

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline, color: theme.colorScheme.onErrorContainer),
      ),
      onDismissed: (_) => repo.delete(item),
      child: ListTile(
        leading: unavailable
            ? IconButton(
                tooltip: 'Volver a "falta"',
                icon: Icon(Icons.remove_shopping_cart_outlined,
                    color: theme.colorScheme.error,),
                onPressed: () => repo.setStatus(item, ShoppingStatus.pending),
              )
            : Checkbox(
                value: inCart,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  repo.setStatus(
                    item,
                    v == true ? ShoppingStatus.inCart : ShoppingStatus.pending,
                  );
                },
              ),
        title: Text(
          item.name,
          style: inCart
              ? TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: theme.colorScheme.onSurfaceVariant,
                )
              : null,
        ),
        subtitle: details.isEmpty ? null : Text(details),
        onTap: () => repo.setStatus(
          item,
          inCart ? ShoppingStatus.pending : ShoppingStatus.inCart,
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Opciones',
          onSelected: (action) {
            switch (action) {
              case 'edit':
                _edit(context, ref);
              case 'missing':
                repo.setStatus(item, ShoppingStatus.unavailable);
              case 'delete':
                repo.delete(item);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('Cantidad, aclaración o precio')),
            if (!unavailable)
              const PopupMenuItem(value: 'missing', child: Text('No había')),
            const PopupMenuItem(value: 'delete', child: Text('Quitar de la lista')),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final qty = TextEditingController(text: item.quantity ?? '');
    final note = TextEditingController(text: item.note ?? '');
    final price = TextEditingController(
      text: item.priceMinor == null ? '' : Money.toInput(item.priceMinor!),
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qty,
              autofocus: true,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                hintText: 'Ej.: 2, 1 kg, 3 paquetes',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Aclaración',
                hintText: 'Ej.: la descremada',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Precio (opcional)',
                helperText: 'Lo que pagaste en total por este producto.',
                prefixText: r'$ ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (save == true) {
      ref
          .read(shoppingRepositoryProvider)
          .edit(
            item,
            quantity: qty.text,
            note: note.text,
            priceMinor: Money.parse(price.text),
          );
    }
    qty.dispose();
    note.dispose();
    price.dispose();
  }
}

/// Cierre de la compra: opcionalmente carga el gasto y avisa lo pendiente.
class _FinishSheet extends ConsumerStatefulWidget {
  const _FinishSheet({required this.items});

  final List<ShoppingItem> items;

  @override
  ConsumerState<_FinishSheet> createState() => _FinishSheetState();
}

class _FinishSheetState extends ConsumerState<_FinishSheet> {
  final _amount = TextEditingController();
  final _merchant = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    super.dispose();
  }

  List<ShoppingItem> get _left =>
      widget.items.where((i) => i.status != ShoppingStatus.inCart).toList();

  void _finish({required bool notify}) {
    final uid = ref.read(currentUidProvider);
    final messenger = ScaffoldMessenger.of(context);
    final amount = Money.parse(_amount.text);
    if (_amount.text.trim().isNotEmpty && amount == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Importe no válido')));
      return;
    }

    if (amount != null) {
      final members = ref.read(memberIdsProvider);
      ref.read(expenseRepositoryProvider).save(
            Expense(
              description: 'Compra del súper',
              merchant: _merchant.text,
              categoryId: 'supermarket',
              nature: ExpenseNature.variable,
              amountMinor: amount,
              currency: householdCurrency,
              date: DateTime.now(),
              kind: ExpenseKind.family,
              splitMode: SplitMode.equal,
              purchasedBy: uid,
              paidBy: uid,
              shares: SplitCalculator.equal(
                amount,
                members.isEmpty ? [uid] : members,
              ),
              periodKey: ref.read(currentPeriodProvider).id,
            ),
            uid: uid,
            onFailure: (e) => messenger.showSnackBar(
              SnackBar(content: Text('No se guardó el gasto: ${e.message}')),
            ),
          );
    }

    final left = _left;
    ref.read(shoppingRepositoryProvider).finishShopping(
          widget.items,
          month: ref.read(currentPeriodProvider),
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se cerró la compra: ${e.message}')),
          ),
        );
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          amount == null
              ? 'Compra terminada.'
              : 'Compra terminada y gasto de ${Money.format(amount)} cargado.',
        ),
      ),
    );
    if (notify && left.isNotEmpty) {
      Share.share(
        shoppingListText(
          left,
          title: '🛒 Ya hice la compra. Quedó pendiente:',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inCart =
        widget.items.where((i) => i.status == ShoppingStatus.inCart).length;
    final left = _left;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Terminar compra', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '$inCart ${inCart == 1 ? 'producto sale' : 'productos salen'} de la lista.',
            ),
            if (left.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Quedan pendientes ${left.length}: '
                  '${left.map((i) => i.name).join(', ')}.',
                  style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
              ],
              decoration: const InputDecoration(
                labelText: '¿Cuánto salió? (opcional)',
                helperText: 'Si lo ponés, se carga como gasto del súper pagado por vos.',
                prefixText: r'$ ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _merchant,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Dónde (opcional)',
                hintText: 'Ej.: Tienda Inglesa',
              ),
            ),
            const SizedBox(height: 20),
            if (left.isNotEmpty) ...[
              FilledButton.icon(
                icon: const Icon(Icons.send),
                label: const Text('Terminar y avisar lo que falta'),
                onPressed: () => _finish(notify: true),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => _finish(notify: false),
                child: const Text('Terminar sin avisar'),
              ),
            ] else
              FilledButton(
                onPressed: () => _finish(notify: false),
                child: const Text('Terminar compra'),
              ),
          ],
        ),
      ),
    );
  }
}
