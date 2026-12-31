import 'parse.dart';

class RestaurantSettings {
  const RestaurantSettings({
    this.allowDineIn = true,
    this.allowTakeaway = true,
    this.enableTableTab = true,
    this.requireTablePin = false,
    this.orderApprovalMode = 'manual',
    this.taxPercent = 0,
    this.serviceChargePercent = 0,
    this.enableCallWaiter = true,
  });

  factory RestaurantSettings.fromMap(Map<String, dynamic> m) => RestaurantSettings(
        allowDineIn: flag(m['allowDineIn'], true),
        allowTakeaway: flag(m['allowTakeaway'], true),
        enableTableTab: flag(m['enableTableTab'], true),
        requireTablePin: flag(m['requireTablePin']),
        orderApprovalMode: str(m['orderApprovalMode'], 'manual'),
        taxPercent: dbl(m['taxPercent']),
        serviceChargePercent: dbl(m['serviceChargePercent']),
        enableCallWaiter: flag(m['enableCallWaiter'], true),
      );

  final bool allowDineIn;
  final bool allowTakeaway;
  final bool enableTableTab;
  final bool requireTablePin;
  final String orderApprovalMode;
  final double taxPercent;
  final double serviceChargePercent;
  final bool enableCallWaiter;

  Map<String, dynamic> toMap() => {
        'allowDineIn': allowDineIn,
        'allowTakeaway': allowTakeaway,
        'enableTableTab': enableTableTab,
        'requireTablePin': requireTablePin,
        'orderApprovalMode': orderApprovalMode,
        'taxPercent': taxPercent,
        'serviceChargePercent': serviceChargePercent,
        'enableCallWaiter': enableCallWaiter,
      };
}

/// The master switch combines `isOpen` and `kitchenStatus`.
enum KitchenState { open, busy, closed }

class Restaurant {
  const Restaurant({
    required this.id,
    required this.name,
    required this.tagline,
    required this.isOpen,
    required this.kitchenStatus,
    required this.phone,
    required this.address,
    required this.defaultPrepMinutes,
    required this.publicBaseUrl,
    required this.settings,
  });

  factory Restaurant.fromMap(String id, Map<String, dynamic> m) => Restaurant(
        id: id,
        name: str(m['name']),
        tagline: str(m['tagline']),
        isOpen: flag(m['isOpen']),
        kitchenStatus: str(m['kitchenStatus'], 'open'),
        phone: str(m['phone']),
        address: str(m['address']),
        defaultPrepMinutes: integer(m['defaultPrepMinutes'], 15),
        publicBaseUrl: str(m['publicBaseUrl']),
        settings: RestaurantSettings.fromMap(map(m['settings'])),
      );

  final String id;
  final String name;
  final String tagline;
  final bool isOpen;
  final String kitchenStatus;
  final String phone;
  final String address;
  final int defaultPrepMinutes;
  final String publicBaseUrl;
  final RestaurantSettings settings;

  KitchenState get state => !isOpen || kitchenStatus == 'paused'
      ? KitchenState.closed
      : kitchenStatus == 'busy'
          ? KitchenState.busy
          : KitchenState.open;
}
