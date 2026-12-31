import 'package:flutter_test/flutter_test.dart';
import 'package:qart_owner/models/menu_item.dart';
import 'package:qart_owner/models/order.dart';
import 'package:qart_owner/models/restaurant.dart';
import 'package:qart_owner/utils/format.dart';
import 'package:qart_owner/utils/validators.dart';
import 'package:qart_owner/widgets/qr_standee.dart';

void main() {
  test('batch dishes report low and sold out', () {
    const low = MenuItem(availabilityMode: 'daily_batch', remainingQty: 2, lowQtyThreshold: 3);
    const none = MenuItem(availabilityMode: 'daily_batch', remainingQty: 0);
    expect(low.matches(MenuFilter.lowBatch), isTrue);
    expect(low.matches(MenuFilter.available), isTrue);
    expect(none.matches(MenuFilter.soldOut), isTrue);
    expect(none.matches(MenuFilter.lowBatch), isFalse);
  });

  test('orders land in the right tab and alert until acknowledged', () {
    CustomerOrder order(String status, bool ack) =>
        CustomerOrder.fromMap('1', {'status': status, 'acknowledged': ack});
    expect(order('new', false).tab, OrderTab.incoming);
    expect(order('accepted', false).needsAttention, isTrue);
    expect(order('accepted', true).needsAttention, isFalse);
    expect(order('served_completed', false).tab, OrderTab.done);
    expect(order('rejected', false).needsAttention, isFalse);
  });

  test('master switch state', () {
    Restaurant r(bool open, String status) => Restaurant.fromMap('x', {'isOpen': open, 'kitchenStatus': status});
    expect(r(true, 'open').state, KitchenState.open);
    expect(r(true, 'busy').state, KitchenState.busy);
    expect(r(true, 'paused').state, KitchenState.closed);
    expect(r(false, 'open').state, KitchenState.closed);
  });

  test('slugs, money and QR links', () {
    expect(slugify('  Chai Junction! '), 'chai-junction');
    expect(validateSlug('ab'), isNotNull);
    expect(validatePhone('9876543210'), isNull);
    expect(inr(1234567), '₹12,34,567');
    expect(inr(26.5), '₹26.50');
    const table = QrTarget(tableNo: '05', title: 'Table 05');
    expect(table.url('https://qart.example/', 'chai-junction'), 'https://qart.example/r/chai-junction?table=05');
    expect(const QrTarget(title: 'Takeaway').url('https://qart.example', 'chai-junction'),
        'https://qart.example/r/chai-junction?mode=takeaway');
  });
}
