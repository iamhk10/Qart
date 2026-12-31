import '../models/restaurant.dart';
import '../services/restaurant_repository.dart';
import 'live_provider.dart';

class RestaurantProvider extends LiveProvider {
  RestaurantProvider(this.repository, this.restaurantId) {
    follow<Restaurant?>(repository.restaurant(restaurantId), (v) => restaurant = v);
    follow<String>(repository.tablePin(restaurantId), (v) => tablePin = v);
  }

  final RestaurantRepository repository;
  final String restaurantId;

  Restaurant? restaurant;
  String tablePin = '';
}
