import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/menu_item.dart';
import '../providers/menu_provider.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/menu_item_tile.dart';
import 'item_editor_screen.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  static const _filters = {
    MenuFilter.all: 'All',
    MenuFilter.available: 'Available',
    MenuFilter.lowBatch: 'Low Batch',
    MenuFilter.soldOut: 'Sold Out',
    MenuFilter.veg: 'Veg',
    MenuFilter.nonVeg: 'Non-Veg',
  };

  void _edit(BuildContext context, MenuItem? item) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ItemEditorScreen(item: item)));
  }

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    final items = menu.visible;
    return Scaffold(
      appBar: AppBar(title: const Text('Menu & availability')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Add dish'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            child: TextField(
              onChanged: menu.setSearch,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search dishes'),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              spacing: 8,
              children: [
                for (final entry in _filters.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: menu.filter == entry.key,
                    onSelected: (_) => menu.setFilter(entry.key),
                  ),
              ],
            ),
          ),
          Expanded(
            child: menu.error != null
                ? ErrorState(menu.error!)
                : !menu.loaded
                    ? const Loading()
                    : items.isEmpty
                        ? const EmptyState(icon: Icons.restaurant_menu, title: 'No dishes here')
                        : ListView.builder(
                            padding: AppTheme.listPadding,
                            itemCount: items.length,
                            itemBuilder: (_, i) {
                              final item = items[i];
                              final header = i == 0 || items[i - 1].category != item.category;
                              return Column(
                                key: ValueKey(item.id),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (header)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      child: Text(item.category, style: context.text.titleMedium),
                                    ),
                                  MenuItemTile(item, onEdit: () => _edit(context, item)),
                                ],
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

/// Turns a dish on or off. A batch dish with no plates left asks for the count first.
Future<void> setDishAvailability(BuildContext context, MenuItem item, bool available) async {
  final menu = context.read<MenuProvider>();
  if (available && item.isBatch && (item.remainingQty ?? 0) <= 0) {
    await askPlates(context, item);
    return;
  }
  await runAction(context, () => menu.repository.setAvailability(menu.restaurantId, item.id, available),
      success: available ? '${item.name} is available' : '${item.name} marked Sold Out · ${inr(item.price)}');
}

Future<void> askPlates(BuildContext context, MenuItem item) async {
  final menu = context.read<MenuProvider>();
  final text = await askText(
    context,
    title: item.name,
    label: 'Plates remaining today',
    initial: '${item.remainingQty ?? 0}',
    keyboard: TextInputType.number,
  );
  final qty = int.tryParse(text ?? '');
  if (qty == null || qty < 0 || qty > 1000 || !context.mounted) return;
  await runAction(context, () => menu.repository.adjustPlates(menu.restaurantId, item.id, setTo: qty));
}
