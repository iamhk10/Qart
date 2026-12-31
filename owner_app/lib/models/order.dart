import 'parse.dart';

class OrderLine {
  const OrderLine({
    required this.itemId,
    required this.name,
    required this.dietType,
    required this.portionLabel,
    required this.addonLabels,
    required this.unitPrice,
    required this.qty,
    required this.cookingNote,
    required this.itemStatus,
    required this.lineTotal,
  });

  factory OrderLine.fromMap(Map<String, dynamic> m) => OrderLine(
        itemId: str(m['itemId']),
        name: str(m['name']),
        dietType: str(m['dietType'], 'veg'),
        portionLabel: str(m['portionLabel']),
        addonLabels: strings(m['addonLabels']),
        unitPrice: dbl(m['unitPrice']),
        qty: integer(m['qty'], 1),
        cookingNote: str(m['cookingNote']),
        itemStatus: str(m['itemStatus'], 'active'),
        lineTotal: dbl(m['lineTotal']),
      );

  final String itemId;
  final String name;
  final String dietType;
  final String portionLabel;
  final List<String> addonLabels;
  final double unitPrice;
  final int qty;
  final String cookingNote;
  final String itemStatus;
  final double lineTotal;

  bool get isActive => itemStatus == 'active';
  String get options => [if (portionLabel.isNotEmpty) portionLabel, ...addonLabels].join(' · ');
}

enum OrderTab { incoming, preparing, ready, done }

class CustomerOrder {
  const CustomerOrder({
    required this.id,
    required this.sessionId,
    required this.tokenNumber,
    required this.roundNumber,
    required this.orderType,
    required this.tableNo,
    required this.customerName,
    required this.customerPhone,
    required this.items,
    required this.subtotal,
    required this.taxAmount,
    required this.serviceChargeAmount,
    required this.total,
    required this.paymentStatus,
    required this.status,
    required this.acknowledged,
    required this.rejectionReason,
    required this.createdAt,
  });

  factory CustomerOrder.fromMap(String id, Map<String, dynamic> m) => CustomerOrder(
        id: id,
        sessionId: str(m['sessionId']),
        tokenNumber: str(m['tokenNumber']),
        roundNumber: integer(m['roundNumber'], 1),
        orderType: str(m['orderType'], 'dine_in'),
        tableNo: str(m['tableNo']),
        customerName: str(m['customerName']),
        customerPhone: str(m['customerPhone']),
        items: maps(m['items']).map(OrderLine.fromMap).toList(),
        subtotal: dbl(m['subtotal']),
        taxAmount: dbl(m['taxAmount']),
        serviceChargeAmount: dbl(m['serviceChargeAmount']),
        total: dbl(m['total']),
        paymentStatus: str(m['paymentStatus'], 'unpaid'),
        status: str(m['status'], 'new'),
        acknowledged: flag(m['acknowledged']),
        rejectionReason: str(m['rejectionReason']),
        createdAt: date(m['createdAt']) ?? DateTime.now(),
      );

  final String id;
  final String sessionId;
  final String tokenNumber;
  final int roundNumber;
  final String orderType;
  final String tableNo;
  final String customerName;
  final String customerPhone;
  final List<OrderLine> items;
  final double subtotal;
  final double taxAmount;
  final double serviceChargeAmount;
  final double total;
  final String paymentStatus;
  final String status;
  final bool acknowledged;
  final String rejectionReason;
  final DateTime createdAt;

  bool get isDineIn => orderType == 'dine_in';
  bool get isDropped => status == 'rejected' || status == 'cancelled';
  bool get isPaid => paymentStatus == 'paid';

  /// Still waiting for the kitchen to notice it.
  bool get needsAttention => !acknowledged && (status == 'new' || status == 'accepted');

  String get placeLabel => isDineIn ? 'Table $tableNo' : 'Takeaway';
  String get statusLabel => switch (status) {
        'new' => 'New',
        'accepted' => 'Accepted',
        'preparing' => 'Preparing',
        'ready' => 'Ready',
        'served_completed' => 'Completed',
        'rejected' => 'Rejected',
        _ => 'Cancelled',
      };

  OrderTab get tab => switch (status) {
        'new' => OrderTab.incoming,
        'accepted' || 'preparing' => OrderTab.preparing,
        'ready' => OrderTab.ready,
        _ => OrderTab.done,
      };
}
