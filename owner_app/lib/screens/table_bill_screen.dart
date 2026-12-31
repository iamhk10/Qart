import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../providers/orders_provider.dart';
import '../providers/tables_provider.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// The open bill of one table: every order round, then Paid & Close Table.
class TableBillScreen extends StatefulWidget {
  const TableBillScreen({super.key, required this.tableNo});

  final String tableNo;

  @override
  State<TableBillScreen> createState() => _TableBillScreenState();
}

class _TableBillScreenState extends State<TableBillScreen> {
  Stream<List<CustomerOrder>>? _stream;
  String _streamSession = '';
  bool _paying = false;

  Future<void> _close(String sessionId, List<CustomerOrder> orders, double total) async {
    final unfinished = orders.where((o) => !o.isDropped && o.status != 'ready' && o.status != 'served_completed');
    final yes = await confirm(
      context,
      'Paid & close table?',
      '${inr(total)} received.'
          '${unfinished.isEmpty ? '' : '\n\n${unfinished.length} order(s) are not ready yet. They stay in the kitchen queue.'}',
      yes: 'Paid & Close',
    );
    if (!yes || !mounted) return;
    final tables = context.read<TablesProvider>();
    setState(() => _paying = true);
    final ok = await runAction(
      context,
      () => sessionId.isEmpty
          ? tables.repository.settleTable(tables.restaurantId, widget.tableNo)
          : tables.repository.settleSession(tables.restaurantId, sessionId),
      success: 'Table closed',
    );
    if (!mounted) return;
    setState(() => _paying = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tables = context.watch<TablesProvider>();
    final table = tables.table(widget.tableNo);
    final sessionId = table?.currentSessionId ?? '';
    final title = Text(table?.label ?? 'Table ${widget.tableNo}');

    if (sessionId.isEmpty) {
      // No running tab: the bill is the table's unpaid orders.
      final orders = context
          .watch<OrdersProvider>()
          .orders
          .where((o) => o.tableNo == widget.tableNo && o.sessionId.isEmpty && !o.isPaid)
          .toList()
          .reversed
          .toList();
      return Scaffold(appBar: AppBar(title: title), body: _bill(orders, ''));
    }

    if (_stream == null || _streamSession != sessionId) {
      _streamSession = sessionId;
      _stream = tables.repository.sessionOrders(tables.restaurantId, sessionId);
    }
    return Scaffold(
      appBar: AppBar(title: title),
      body: StreamBuilder<List<CustomerOrder>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) return ErrorState(snapshot.error!);
          if (!snapshot.hasData) return const Loading();
          return _bill(snapshot.data!, sessionId);
        },
      ),
    );
  }

  Widget _bill(List<CustomerOrder> orders, String sessionId) {
    final billable = orders.where((o) => !o.isDropped && !o.isPaid).toList();
    double sum(double Function(CustomerOrder) pick) => billable.fold(0, (total, o) => total + pick(o));
    final total = sum((o) => o.total);
    return ListView(
      padding: AppTheme.screenPadding,
      children: [
        for (final (index, order) in orders.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Round ${sessionId.isEmpty ? index + 1 : order.roundNumber} · ${order.tokenNumber} · ${order.statusLabel}',
                    style: context.text.titleSmall,
                  ),
                  for (final line in order.items.where((l) => l.isActive))
                    AmountRow(
                      '${line.qty} × ${line.name}${line.options.isEmpty ? '' : ' (${line.options})'}',
                      inr(line.lineTotal),
                    ),
                  const Divider(),
                  AmountRow(order.isDropped ? 'Not charged' : 'Round total', inr(order.total), bold: true),
                ],
              ),
            ),
          ),
        AmountRow('Subtotal', inr(sum((o) => o.subtotal))),
        if (sum((o) => o.taxAmount) > 0) AmountRow('Tax', inr(sum((o) => o.taxAmount))),
        if (sum((o) => o.serviceChargeAmount) > 0)
          AmountRow('Service charge', inr(sum((o) => o.serviceChargeAmount))),
        AmountRow('To collect', inr(total), bold: true),
        const SizedBox(height: AppTheme.gap),
        FilledButton.icon(
          onPressed: _paying ? null : () => _close(sessionId, orders, total),
          icon: const Icon(Icons.payments_outlined),
          label: Text(_paying ? 'Closing…' : 'Paid & Close Table'),
        ),
      ],
    );
  }
}
