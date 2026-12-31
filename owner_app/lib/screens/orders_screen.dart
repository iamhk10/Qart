import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../providers/orders_provider.dart';
import '../providers/restaurant_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/kitchen_status_switch.dart';
import '../widgets/order_card.dart';
import '../widgets/service_requests_sheet.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  static const _tabs = [
    (OrderTab.incoming, 'New'),
    (OrderTab.preparing, 'Preparing'),
    (OrderTab.ready, 'Ready'),
    (OrderTab.done, 'Completed / Rejected'),
  ];

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersProvider>();
    final name = context.select<RestaurantProvider, String>((p) => p.restaurant?.name ?? 'Orders');
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(name),
          actions: [
            IconButton(
              tooltip: orders.kitchenView ? 'Order view' : 'Kitchen (KOT) view',
              isSelected: orders.kitchenView,
              onPressed: orders.toggleKitchenView,
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
            ),
            const ServiceRequestsButton(),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final (tab, label) in _tabs)
                Tab(
                  text: tab == OrderTab.done || orders.inTab(tab).isEmpty
                      ? label
                      : '$label (${orders.inTab(tab).length})',
                ),
            ],
          ),
        ),
        body: Column(
          children: [
            const KitchenStatusSwitch(),
            Expanded(
              child: orders.error != null
                  ? ErrorState(orders.error!)
                  : !orders.loaded
                      ? const Loading()
                      : TabBarView(
                          children: [for (final (tab, _) in _tabs) _OrderList(orders.inTab(tab))],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList(this.orders);

  final List<CustomerOrder> orders;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) return const EmptyState(icon: Icons.receipt_long_outlined, title: 'Nothing here');
    return ListView.builder(
      padding: AppTheme.screenPadding,
      itemCount: orders.length,
      itemBuilder: (_, i) => OrderCard(orders[i], key: ValueKey(orders[i].id)),
    );
  }
}
