import '../models/menu_item.dart';
import '../services/restaurant_repository.dart';
import 'live_provider.dart';

class MenuProvider extends LiveProvider {
  MenuProvider(this.repository, this.restaurantId) {
    follow<List<MenuItem>>(repository.menu(restaurantId), (v) {
      items = v
        ..sort((a, b) {
          final byCategory = a.category.toLowerCase().compareTo(b.category.toLowerCase());
          return byCategory != 0 ? byCategory : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      loaded = true;
    });
  }

  final RestaurantRepository repository;
  final String restaurantId;

  List<MenuItem> items = [];
  bool loaded = false;
  MenuFilter filter = MenuFilter.all;
  String search = '';

  List<MenuItem> get visible => items
      .where((i) => i.matches(filter) && i.name.toLowerCase().contains(search.toLowerCase()))
      .toList();

  List<String> get categories => items.map((i) => i.category).toSet().toList()..sort();

  List<MenuItem> get mostRequested => items.where((i) => i.dishRequestCount > 0).toList()
    ..sort((a, b) => b.dishRequestCount.compareTo(a.dishRequestCount));

  void setFilter(MenuFilter next) {
    filter = next;
    notifyListeners();
  }

  void setSearch(String next) {
    search = next;
    notifyListeners();
  }
}
