import 'parse.dart';

class Portion {
  const Portion({required this.id, required this.label, required this.priceDelta});

  factory Portion.fromMap(Map<String, dynamic> m) =>
      Portion(id: str(m['id']), label: str(m['label']), priceDelta: dbl(m['priceDelta']));

  final String id;
  final String label;
  final double priceDelta;

  Map<String, dynamic> toMap() => {'id': id, 'label': label, 'priceDelta': priceDelta};
}

class Addon {
  const Addon({required this.id, required this.label, required this.price});

  factory Addon.fromMap(Map<String, dynamic> m) =>
      Addon(id: str(m['id']), label: str(m['label']), price: dbl(m['price']));

  final String id;
  final String label;
  final double price;

  Map<String, dynamic> toMap() => {'id': id, 'label': label, 'price': price};
}

enum MenuFilter { all, available, lowBatch, soldOut, veg, nonVeg }

class MenuItem {
  const MenuItem({
    this.id = '',
    this.name = '',
    this.description = '',
    this.category = '',
    this.imageUrl = '',
    this.price = 0,
    this.isVisible = true,
    this.isRecommended = false,
    this.dietType = 'veg',
    this.spiceLevel = 'none',
    this.tags = const [],
    this.prepTimeMinutes = 10,
    this.servingInfo = '',
    this.isAvailable = true,
    this.availabilityMode = 'toggle',
    this.remainingQty,
    this.lowQtyThreshold = 3,
    this.unavailableReason = '',
    this.availableAgainAt = '',
    this.portions = const [],
    this.addons = const [],
    this.dishRequestCount = 0,
  });

  factory MenuItem.fromMap(String id, Map<String, dynamic> m) => MenuItem(
        id: id,
        name: str(m['name']),
        description: str(m['description']),
        category: str(m['category']),
        imageUrl: str(m['imageUrl']),
        price: dbl(m['price']),
        isVisible: flag(m['isVisible'], true),
        isRecommended: flag(m['isRecommended']),
        dietType: str(m['dietType'], 'veg'),
        spiceLevel: str(m['spiceLevel'], 'none'),
        tags: strings(m['tags']),
        prepTimeMinutes: integer(m['prepTimeMinutes'], 10),
        servingInfo: str(m['servingInfo']),
        isAvailable: flag(m['isAvailable'], true),
        availabilityMode: str(m['availabilityMode'], 'toggle'),
        remainingQty: m['remainingQty'] is num ? integer(m['remainingQty']) : null,
        lowQtyThreshold: integer(m['lowQtyThreshold'], 3),
        unavailableReason: str(m['unavailableReason']),
        availableAgainAt: str(m['availableAgainAt']),
        portions: maps(m['portions']).map(Portion.fromMap).toList(),
        addons: maps(m['addons']).map(Addon.fromMap).toList(),
        dishRequestCount: integer(m['dishRequestCount']),
      );

  final String id;
  final String name;
  final String description;
  final String category;
  final String imageUrl;
  final double price;
  final bool isVisible;
  final bool isRecommended;
  final String dietType;
  final String spiceLevel;
  final List<String> tags;
  final int prepTimeMinutes;
  final String servingInfo;
  final bool isAvailable;
  final String availabilityMode;
  final int? remainingQty;
  final int lowQtyThreshold;
  final String unavailableReason;
  final String availableAgainAt;
  final List<Portion> portions;
  final List<Addon> addons;
  final int dishRequestCount;

  bool get isBatch => availabilityMode == 'daily_batch';
  bool get isSoldOut => !isAvailable || (isBatch && (remainingQty ?? 0) <= 0);
  bool get isLowBatch => isBatch && !isSoldOut && (remainingQty ?? 0) <= lowQtyThreshold;

  bool matches(MenuFilter filter) => switch (filter) {
        MenuFilter.all => true,
        MenuFilter.available => !isSoldOut,
        MenuFilter.lowBatch => isLowBatch,
        MenuFilter.soldOut => isSoldOut,
        MenuFilter.veg => dietType == 'veg',
        MenuFilter.nonVeg => dietType == 'non_veg',
      };

  /// Everything the editor owns. Stock fields and the request counter are added separately,
  /// so saving a dish never overwrites plates sold while the form was open.
  Map<String, dynamic> toEditableMap() => {
        'name': name,
        'description': description,
        'category': category,
        'imageUrl': imageUrl,
        'price': price,
        'isVisible': isVisible,
        'isRecommended': isRecommended,
        'dietType': dietType,
        'spiceLevel': spiceLevel,
        'tags': tags,
        'prepTimeMinutes': prepTimeMinutes,
        'servingInfo': servingInfo,
        'availabilityMode': availabilityMode,
        'lowQtyThreshold': lowQtyThreshold,
        'unavailableReason': unavailableReason,
        'availableAgainAt': availableAgainAt,
        'portions': portions.map((p) => p.toMap()).toList(),
        'addons': addons.map((a) => a.toMap()).toList(),
      };
}
