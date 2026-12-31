import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../providers/orders_provider.dart';
import '../services/export_service.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/format.dart';
import 'common.dart';
import 'kot_ticket.dart';

class OrderCard extends StatefulWidget {
  const OrderCard(this.order, {super.key});

  final CustomerOrder order;

  @override
  State<OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<OrderCard> {
  bool _busy = false;

  CustomerOrder get order => widget.order;
  OrdersProvider get _orders => context.read<OrdersProvider>();

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await runAction(context, action);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _move(String status, {String reason = ''}) {
    final orders = _orders;
    final id = order.id;
    return _run(() => orders.repository.updateOrderStatus(orders.restaurantId, id, status, reason: reason));
  }

  Future<void> _reject(String status) async {
    final reason = await askText(
      context,
      title: status == 'rejected' ? 'Reject order ${order.tokenNumber}' : 'Cancel order ${order.tokenNumber}',
      label: 'Reason (the customer sees this)',
      suggestions: const ['Item not available', 'Kitchen closing', 'Too busy right now'],
      yes: status == 'rejected' ? 'Reject' : 'Cancel order',
    );
    if (reason != null && mounted) await _move(status, reason: reason);
  }

  Future<void> _removeLine(int index) async {
    final line = order.items[index];
    final soldOut = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Remove ${line.name}?'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kitchen has run out: remove and mark the dish Sold Out'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Only remove it from this order'),
          ),
          SimpleDialogOption(onPressed: () => Navigator.pop(context), child: const Text('Keep it')),
        ],
      ),
    );
    if (soldOut == null || !mounted) return;
    final orders = _orders;
    final id = order.id;
    await _run(() => orders.repository.markItemUnavailable(orders.restaurantId, id, index, soldOut: soldOut));
  }

  Future<void> _print() => _run(() async {
        final png = await ExportService.capture(context, KotTicket(order, forPrint: true));
        await ExportService.printTicket(png, 'KOT ${order.tokenNumber}');
      });

  Future<void> _markPaid() async {
    final yes = await confirm(context, 'Payment received?', '${order.tokenNumber} · ${inr(order.total)}',
        yes: 'Mark paid');
    if (!yes || !mounted) return;
    final orders = _orders;
    final id = order.id;
    await _run(() => orders.repository.settleOrder(orders.restaurantId, id));
  }

  @override
  Widget build(BuildContext context) {
    final kitchenView = context.select<OrdersProvider, bool>((p) => p.kitchenView);
    return Card(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (kitchenView) KotTicket(order) else _details(context),
            if (_busy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ..._actions(),
                  IconButton(
                    tooltip: 'Print kitchen ticket',
                    onPressed: _busy ? null : _print,
                    icon: const Icon(Icons.print_outlined),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions() {
    Widget primary(String label, String status) =>
        FilledButton(onPressed: _busy ? null : () => _move(status), child: Text(label));
    Widget secondary(String label, VoidCallback onPressed) =>
        OutlinedButton(onPressed: _busy ? null : onPressed, child: Text(label));

    return [
      ...switch (order.status) {
        'new' => [primary('Accept', 'accepted'), secondary('Reject', () => _reject('rejected'))],
        'accepted' => [
            primary('Start preparing', 'preparing'),
            secondary('Ready', () => _move('ready')),
            secondary('Reject', () => _reject('rejected')),
          ],
        'preparing' => [primary('Ready', 'ready'), secondary('Reject', () => _reject('rejected'))],
        'ready' => [
            primary('Served / Complete', 'served_completed'),
            secondary('Cancel', () => _reject('cancelled')),
          ],
        _ => const <Widget>[],
      },
      // Table bills are settled from the Tables tab; single orders can be settled here.
      if (order.sessionId.isEmpty && !order.isPaid && !order.isDropped) secondary('Mark paid', _markPaid),
    ];
  }

  Widget _details(BuildContext context) {
    final canRemove = order.status == 'new' || order.status == 'accepted' || order.status == 'preparing';
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Text(order.tokenNumber, style: context.text.titleLarge),
              Expanded(
                child: Text(
                  order.roundNumber > 1 ? '${order.placeLabel} · Round ${order.roundNumber}' : order.placeLabel,
                  style: context.text.titleMedium,
                ),
              ),
              Pill(order.statusLabel,
                  color: order.isDropped ? context.statusColors.danger : context.colors.primary),
            ],
          ),
          Text(
            [
              minutesAgo(order.createdAt),
              if (order.customerName.isNotEmpty) order.customerName,
              if (order.customerPhone.isNotEmpty) order.customerPhone,
              if (order.isPaid) 'Paid',
            ].join(' · '),
            style: context.text.bodySmall,
          ),
          const Divider(),
          for (var i = 0; i < order.items.length; i++) _line(context, i, canRemove),
          if (order.rejectionReason.isNotEmpty)
            Text('Reason: ${order.rejectionReason}', style: TextStyle(color: context.statusColors.danger)),
          const SizedBox(height: 4),
          AmountRow('Total', inr(order.total), bold: true),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, int index, bool canRemove) {
    final line = order.items[index];
    final struck = line.isActive ? null : const TextStyle(decoration: TextDecoration.lineThrough);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${line.qty} × ${line.name}', style: struck),
                if (line.options.isNotEmpty) Text(line.options, style: context.text.bodySmall),
                if (line.cookingNote.isNotEmpty)
                  Text(
                    'Note: ${line.cookingNote}',
                    style: TextStyle(color: context.statusColors.warning, fontWeight: FontWeight.bold),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(inr(line.lineTotal), style: struck),
        ),
        if (canRemove && line.isActive)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Dish unavailable',
            onPressed: _busy ? null : () => _removeLine(index),
            icon: const Icon(Icons.remove_circle_outline, size: 20),
          ),
      ],
    );
  }
}
