import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/table.dart';
import '../providers/orders_provider.dart';
import '../providers/tables_provider.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/format.dart';
import '../utils/validators.dart';
import '../widgets/common.dart';
import 'qr_studio_screen.dart';
import 'table_bill_screen.dart';

class TablesScreen extends StatelessWidget {
  const TablesScreen({super.key});

  void _open(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _edit(BuildContext context, DiningTable? table) => showDialog<void>(
        context: context,
        builder: (_) => _TableDialog(tables: context.read<TablesProvider>(), table: table),
      );

  void _menu(BuildContext context, DiningTable table) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(table.label), subtitle: Text('${table.statusLabel} · seats ${table.capacity}')),
            if (!table.isFree)
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Open table bill'),
                onTap: () {
                  Navigator.pop(sheet);
                  _open(context, TableBillScreen(tableNo: table.tableNo));
                },
              ),
            if (table.isActive)
              ListTile(
                leading: const Icon(Icons.qr_code),
                title: const Text('QR standee'),
                onTap: () {
                  Navigator.pop(sheet);
                  _open(context, QrStudioScreen(initialTable: table.tableNo));
                },
              ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit or disable'),
              onTap: () {
                Navigator.pop(sheet);
                _edit(context, table);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TablesProvider>();
    final takeaway = context
        .watch<OrdersProvider>()
        .orders
        .where((o) => !o.isDineIn && !o.isPaid && !o.isDropped)
        .length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tables & bills'),
        actions: [
          IconButton(
            tooltip: 'QR standees',
            onPressed: () => _open(context, const QrStudioScreen()),
            icon: const Icon(Icons.qr_code_2),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Add table'),
      ),
      body: provider.error != null
          ? ErrorState(provider.error!)
          : !provider.loaded
              ? const Loading()
              : ListView(
                  padding: AppTheme.listPadding,
                  children: [
                    if (takeaway > 0)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.shopping_bag_outlined),
                          title: Text('$takeaway unpaid takeaway order${takeaway == 1 ? '' : 's'}'),
                          subtitle: const Text('Use "Mark paid" on the order in the Orders tab.'),
                        ),
                      ),
                    if (provider.tables.isEmpty)
                      const EmptyState(icon: Icons.table_restaurant_outlined, title: 'No tables yet'),
                    for (final table in provider.tables) _tile(context, provider, table),
                  ],
                ),
    );
  }

  Widget _tile(BuildContext context, TablesProvider provider, DiningTable table) {
    final session = provider.sessionFor(table);
    final colors = context.statusColors;
    final tint = switch (table.status) {
      'occupied' => colors.warning,
      'bill_requested' => colors.danger,
      _ => colors.success,
    };
    return Card(
      child: ListTile(
        leading: Icon(Icons.table_restaurant_outlined, color: tint),
        title: Text(table.label),
        subtitle: Text([
          'Table ${table.tableNo}',
          if (session != null) '${inr(session.runningTotal)} since ${clock(session.openedAt)}',
          if (!table.isActive) 'Disabled',
        ].join(' · ')),
        trailing: Pill(table.statusLabel, color: tint),
        onTap: () => _menu(context, table),
      ),
    );
  }
}

class _TableDialog extends StatefulWidget {
  const _TableDialog({required this.tables, this.table});

  final TablesProvider tables;
  final DiningTable? table;

  @override
  State<_TableDialog> createState() => _TableDialogState();
}

class _TableDialogState extends State<_TableDialog> {
  final _form = GlobalKey<FormState>();
  late final _no = TextEditingController(
      text: widget.table?.tableNo ?? tableNumber(widget.tables.tables.length + 1));
  late final _label = TextEditingController(text: widget.table?.label ?? '');
  late final _capacity = TextEditingController(text: '${widget.table?.capacity ?? 4}');
  late bool _active = widget.table?.isActive ?? true;

  @override
  void dispose() {
    _no.dispose();
    _label.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = widget.tables.repository;
    final rid = widget.tables.restaurantId;
    final no = _no.text.trim();
    final label = _label.text.trim().isEmpty ? 'Table $no' : _label.text.trim();
    final capacity = int.parse(_capacity.text.trim());
    if (widget.table == null && widget.tables.table(no) != null) {
      showMessage(context, 'Table $no already exists.');
      return;
    }
    final ok = await runAction(context, () async {
      if (widget.table == null) {
        await repo.addTable(rid, no, label, capacity);
      } else {
        await repo.updateTable(rid, no, label: label, capacity: capacity, active: _active);
      }
    });
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await runAction(
        context, () => widget.tables.repository.deleteTable(widget.tables.restaurantId, widget.table!.tableNo));
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    // A table with an open bill cannot be disabled or deleted.
    final busy = table != null && !table.isFree;
    return AlertDialog(
      title: Text(table == null ? 'Add table' : 'Edit table ${table.tableNo}'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppTheme.gap,
          children: [
            if (table == null)
              TextFormField(
                controller: _no,
                decoration: const InputDecoration(labelText: 'Table number (used in the QR)'),
                validator: validateTableNo,
              ),
            TextFormField(
              controller: _label,
              maxLength: 30,
              decoration: const InputDecoration(labelText: 'Label, e.g. "Rooftop A"'),
            ),
            TextFormField(
              controller: _capacity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Seats'),
              validator: validateNumber(min: 1, max: 100, whole: true),
            ),
            if (table != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Accepting orders'),
                value: _active,
                onChanged: busy ? null : (v) => setState(() => _active = v),
              ),
          ],
        ),
      ),
      actions: [
        if (table != null && !busy && table.currentSessionId.isEmpty)
          TextButton(onPressed: _delete, child: const Text('Delete')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
