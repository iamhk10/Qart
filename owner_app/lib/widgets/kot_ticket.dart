import 'package:material_ui/material_ui.dart';

import '../models/order.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// Kitchen Order Ticket: table, token, round, quantities, options and highlighted notes.
/// Used on screen and, rendered to an image, for printing.
class KotTicket extends StatelessWidget {
  const KotTicket(this.order, {super.key, this.forPrint = false});

  final CustomerOrder order;
  final bool forPrint;

  @override
  Widget build(BuildContext context) {
    final ink = forPrint ? Colors.black : context.colors.onSurface;
    final big = context.text.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: ink);
    final body = context.text.bodyLarge?.copyWith(color: ink);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(order.isDineIn ? 'TABLE ${order.tableNo}' : 'TAKEAWAY', style: big)),
              Text(order.tokenNumber, style: big),
            ],
          ),
          Text(
            [
              'Round ${order.roundNumber}',
              clock(order.createdAt),
              if (order.customerName.isNotEmpty) order.customerName,
            ].join('  ·  '),
            style: body,
          ),
          Divider(color: ink),
          for (final line in order.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 44, child: Text('${line.qty}×', style: big)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.name,
                          style: body?.copyWith(
                            fontWeight: FontWeight.bold,
                            decoration: line.isActive ? null : TextDecoration.lineThrough,
                          ),
                        ),
                        if (line.options.isNotEmpty) Text(line.options, style: body),
                        if (!line.isActive) Text('REMOVED', style: body),
                        if (line.cookingNote.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.all(6),
                            // Inverted on paper so it stands out on a black-and-white printer.
                            color: forPrint ? Colors.black : context.statusColors.warning.withValues(alpha: 0.22),
                            child: Text(
                              'NOTE: ${line.cookingNote}',
                              style: body?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: forPrint ? Colors.white : ink,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
