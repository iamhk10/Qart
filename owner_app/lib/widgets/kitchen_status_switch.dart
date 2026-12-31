import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/restaurant.dart';
import '../providers/restaurant_provider.dart';
import '../utils/actions.dart';

/// The master switch: customers can order while Open or Busy.
class KitchenStatusSwitch extends StatelessWidget {
  const KitchenStatusSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RestaurantProvider>();
    final restaurant = provider.restaurant;
    if (restaurant == null) return const LinearProgressIndicator();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<KitchenState>(
          segments: const [
            ButtonSegment(value: KitchenState.open, label: Text('Open'), icon: Icon(Icons.check_circle_outline)),
            ButtonSegment(value: KitchenState.busy, label: Text('Busy'), icon: Icon(Icons.hourglass_top)),
            ButtonSegment(value: KitchenState.closed, label: Text('Closed'), icon: Icon(Icons.do_not_disturb_on_outlined)),
          ],
          selected: {restaurant.state},
          showSelectedIcon: false,
          onSelectionChanged: (next) => runAction(
            context,
            () => provider.repository.setKitchenState(provider.restaurantId, next.first),
          ),
        ),
      ),
    );
  }
}
