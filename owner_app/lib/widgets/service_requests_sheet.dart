import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/orders_provider.dart';
import '../utils/actions.dart';
import '../utils/format.dart';
import 'common.dart';

/// App bar bell with the number of waiting table requests.
class ServiceRequestsButton extends StatelessWidget {
  const ServiceRequestsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersProvider>();
    final count = orders.requests.length;
    return IconButton(
      tooltip: 'Service requests',
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => ChangeNotifierProvider.value(value: orders, child: const _RequestList()),
      ),
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class _RequestList extends StatelessWidget {
  const _RequestList();

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersProvider>();
    if (orders.requests.isEmpty) {
      return const SizedBox(
        height: 200,
        child: EmptyState(icon: Icons.done_all, title: 'No pending requests'),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        for (final request in orders.requests)
          ListTile(
            title: Text(request.message),
            subtitle: Text(minutesAgo(request.createdAt)),
            trailing: FilledButton(
              onPressed: () => runAction(context, () => orders.repository.resolveRequest(request.id)),
              child: const Text('Mark Done'),
            ),
          ),
      ],
    );
  }
}
