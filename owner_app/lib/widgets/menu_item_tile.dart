import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/menu_item.dart';
import '../providers/menu_provider.dart';
import '../screens/menu_screen.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/format.dart';
import 'common.dart';
import 'dish_photo.dart';

/// A dish with its one-tap kitchen controls.
class MenuItemTile extends StatelessWidget {
  const MenuItemTile(this.item, {super.key, required this.onEdit});

  final MenuItem item;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final menu = context.read<MenuProvider>();
    final status = context.statusColors;
    Future<void> step(int delta) =>
        runAction(context, () => menu.repository.adjustPlates(menu.restaurantId, item.id, delta: delta));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Row(
                spacing: 10,
                children: [
                  DishPhoto(url: item.imageUrl, name: item.name),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(item.name, style: context.text.titleSmall),
                        Text(inr(item.price)),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            DietPill(item.dietType),
                            if (item.isSoldOut) Pill('Sold Out', color: status.danger),
                            if (item.isLowBatch) Pill('Low Batch', color: status.warning),
                            if (!item.isVisible) const Pill('Hidden'),
                            if (item.dishRequestCount > 0) Pill('${item.dishRequestCount} asked'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Switch(
                        value: !item.isSoldOut,
                        onChanged: (value) => setDishAvailability(context, item, value),
                      ),
                      Text(item.isSoldOut ? 'Sold Out' : 'Available', style: context.text.labelSmall),
                    ],
                  ),
                ],
              ),
              if (item.isBatch)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: [
                    const Text('Plates remaining'),
                    IconButton.outlined(
                      tooltip: 'One plate less',
                      onPressed: (item.remainingQty ?? 0) > 0 ? () => step(-1) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    TextButton(
                      onPressed: () => askPlates(context, item),
                      child: Text('${item.remainingQty ?? 0}', style: context.text.titleLarge),
                    ),
                    IconButton.outlined(
                      tooltip: 'One plate more',
                      onPressed: () => step(1),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
