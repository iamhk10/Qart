import 'dart:async';

import '../models/order.dart';
import '../models/table.dart';
import '../services/alert_service.dart';
import '../services/restaurant_repository.dart';
import 'live_provider.dart';

class OrdersProvider extends LiveProvider {
  OrdersProvider(this.repository, this.restaurantId, this.alerts) {
    follow<List<CustomerOrder>>(repository.orders(restaurantId), (v) {
      orders = v;
      loaded = true;
      _updateChime();
    });
    follow<List<ServiceRequest>>(repository.serviceRequests(restaurantId), (v) => requests = v);
    _registerDevice();
  }

  final RestaurantRepository repository;
  final String restaurantId;
  final AlertService alerts;

  List<CustomerOrder> orders = [];
  List<ServiceRequest> requests = [];
  bool loaded = false;
  String? _token;
  StreamSubscription<String>? _tokenSubscription;

  /// Kitchen view: order cards become plain tickets with large quantities and notes.
  bool kitchenView = false;

  void toggleKitchenView() {
    kitchenView = !kitchenView;
    notifyListeners();
  }

  List<CustomerOrder> inTab(OrderTab tab) {
    final list = orders.where((o) => o.tab == tab).toList();
    // The kitchen cooks oldest first; history reads newest first.
    return tab == OrderTab.done ? list : list.reversed.toList();
  }

  void _updateChime() {
    final recent = DateTime.now().subtract(const Duration(hours: 12));
    alerts.setChiming(orders.any((o) => o.needsAttention && o.createdAt.isAfter(recent)));
  }

  Future<void> _registerDevice() async {
    final token = await alerts.deviceToken();
    if (token == null || isDisposed) return;
    await _saveToken(token);
    if (isDisposed) return;
    _tokenSubscription = alerts.tokenRefresh.listen(_saveToken);
  }

  Future<void> _saveToken(String token) async {
    _token = token;
    try {
      await repository.addDeviceToken(restaurantId, token);
    } catch (e) {
      error = e;
      notifyListeners();
    }
  }

  /// Called before signing out, so this phone stops receiving the restaurant's alerts.
  Future<void> unregisterDevice() async {
    await _tokenSubscription?.cancel();
    await alerts.setChiming(false);
    final token = _token;
    if (token != null) {
      await repository.removeDeviceToken(restaurantId, token).timeout(const Duration(seconds: 5), onTimeout: () {});
    }
  }

  @override
  void dispose() {
    _tokenSubscription?.cancel();
    alerts.setChiming(false);
    super.dispose();
  }
}
