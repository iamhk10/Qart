import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/menu_provider.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../widgets/common.dart';
import '../widgets/dish_photo.dart';
import 'menu_screen.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    final wanted = menu.mostRequested;
    return Scaffold(
      appBar: AppBar(title: const Text('Most Requested Sold-Out Dishes')),
      body: !menu.loaded
          ? const Loading()
          : wanted.isEmpty
              ? const EmptyState(
                  icon: Icons.insights_outlined,
                  title: 'No requests yet',
                  message: 'When guests tap "Notify kitchen" on a sold-out dish, it shows up here.',
                )
              : ListView(
                  padding: AppTheme.screenPadding,
                  children: [
                    for (final item in wanted)
                      Card(
                        child: ListTile(
                          leading: DishPhoto(url: item.imageUrl, name: item.name, size: 44),
                          title: Text(item.name),
                          subtitle: Text(
                              '${item.dishRequestCount} request(s) · ${item.isSoldOut ? 'Sold out' : 'Available now'}'),
                          trailing: PopupMenuButton<String>(
                            onSelected: (choice) {
                              if (choice == 'available') {
                                setDishAvailability(context, item, true);
                              } else {
                                runAction(context,
                                    () => menu.repository.resetRequestCount(menu.restaurantId, item.id));
                              }
                            },
                            itemBuilder: (_) => [
                              if (item.isSoldOut)
                                const PopupMenuItem(value: 'available', child: Text('Mark available')),
                              const PopupMenuItem(value: 'reset', child: Text('Reset count')),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
