import '../models/table.dart';
import '../services/restaurant_repository.dart';
import 'live_provider.dart';

class TablesProvider extends LiveProvider {
  TablesProvider(this.repository, this.restaurantId) {
    follow<List<DiningTable>>(repository.tables(restaurantId), (v) {
      tables = v;
      loaded = true;
    });
    follow<List<TableSession>>(repository.openSessions(restaurantId), (v) => sessions = v);
  }

  final RestaurantRepository repository;
  final String restaurantId;

  List<DiningTable> tables = [];
  List<TableSession> sessions = [];
  bool loaded = false;

  DiningTable? table(String tableNo) {
    for (final t in tables) {
      if (t.tableNo == tableNo) return t;
    }
    return null;
  }

  TableSession? sessionFor(DiningTable table) {
    for (final s in sessions) {
      if (s.id == table.currentSessionId) return s;
    }
    return null;
  }
}
