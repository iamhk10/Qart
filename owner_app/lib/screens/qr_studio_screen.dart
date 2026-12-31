import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../firebase_config.dart';
import '../providers/restaurant_provider.dart';
import '../providers/tables_provider.dart';
import '../services/export_service.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../widgets/common.dart';
import '../widgets/qr_standee.dart';

class QrStudioScreen extends StatefulWidget {
  const QrStudioScreen({super.key, this.initialTable});

  /// Table to preview first; null previews the first one.
  final String? initialTable;

  @override
  State<QrStudioScreen> createState() => _QrStudioScreenState();
}

class _QrStudioScreenState extends State<QrStudioScreen> {
  static const _takeaway = ':takeaway';
  late String? _selected = widget.initialTable;
  bool _busy = false;

  Future<void> _export(Future<void> Function() job) async {
    setState(() => _busy = true);
    await runAction(context, job);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = context.watch<RestaurantProvider>().restaurant;
    final tables = context.watch<TablesProvider>().tables.where((t) => t.isActive).toList();
    if (restaurant == null) return const Scaffold(body: Loading());

    final targets = <String, QrTarget>{
      for (final t in tables) t.tableNo: QrTarget(tableNo: t.tableNo, title: t.label),
      if (restaurant.settings.allowTakeaway) _takeaway: const QrTarget(title: 'Takeaway'),
    };
    if (targets.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('QR standees')),
        body: const EmptyState(icon: Icons.qr_code, title: 'Add a table or turn on takeaway first'),
      );
    }
    final key = targets.containsKey(_selected) ? _selected! : targets.keys.first;
    final target = targets[key]!;
    final base = restaurant.publicBaseUrl.isNotEmpty ? restaurant.publicBaseUrl : AppConfig.defaultBaseUrl;

    Widget card(QrTarget t) =>
        QrStandee(restaurantName: restaurant.name, title: t.title, url: t.url(base, restaurant.id));

    return Scaffold(
      appBar: AppBar(title: const Text('QR standees')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey(key),
            initialValue: key,
            decoration: const InputDecoration(labelText: 'Table or counter'),
            items: [for (final e in targets.entries) DropdownMenuItem(value: e.key, child: Text(e.value.title))],
            onChanged: (v) => setState(() => _selected = v),
          ),
          const SizedBox(height: AppTheme.gap),
          Center(child: SizedBox(width: 320, child: card(target))),
          const SizedBox(height: AppTheme.gap),
          SelectableText(target.url(base, restaurant.id), textAlign: TextAlign.center),
          const SizedBox(height: AppTheme.gap),
          if (_busy) const LinearProgressIndicator(),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _export(() async {
                          final png = await ExportService.capture(context, card(target));
                          final pdf = await ExportService.cardsPdf([png]);
                          await ExportService.sharePdf(pdf, '${target.fileName}.pdf');
                        }),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF'),
              ),
              FilledButton.tonalIcon(
                onPressed: _busy
                    ? null
                    : () => _export(() async {
                          final png = await ExportService.capture(context, card(target));
                          await ExportService.sharePng(png, '${target.fileName}.png');
                        }),
                icon: const Icon(Icons.image_outlined),
                label: const Text('PNG'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _export(() async {
                          final images = <Uint8List>[];
                          for (final t in targets.values) {
                            if (!context.mounted) return;
                            images.add(await ExportService.capture(context, card(t)));
                          }
                          await ExportService.sharePdf(await ExportService.cardsPdf(images), 'qr-all.pdf');
                        }),
                child: const Text('All as one PDF'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
