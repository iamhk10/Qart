import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../providers/orders_provider.dart';
import 'insights_screen.dart';
import 'menu_screen.dart';
import 'orders_screen.dart';
import 'settings_screen.dart';
import 'tables_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _screens = [OrdersScreen(), MenuScreen(), TablesScreen(), InsightsScreen(), SettingsScreen()];

  @override
  Widget build(BuildContext context) {
    final waiting = context.select<OrdersProvider, int>((p) => p.inTab(OrderTab.incoming).length);
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: waiting > 0, label: Text('$waiting'), child: const Icon(Icons.receipt_long)),
            label: 'Orders',
          ),
          const NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Menu'),
          const NavigationDestination(icon: Icon(Icons.table_restaurant_outlined), label: 'Tables'),
          const NavigationDestination(icon: Icon(Icons.insights_outlined), label: 'Demand'),
          const NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
        ],
      ),
    );
  }
}
