import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/menu_item.dart';
import '../providers/menu_provider.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/validators.dart';
import '../widgets/dish_photo.dart';

/// Label + amount inputs for one portion or add-on.
class _OptionRow {
  _OptionRow(this.id, String label, double? amount)
      : label = TextEditingController(text: label),
        amount = TextEditingController(text: amount == null ? '' : _number(amount));

  final String id;
  final TextEditingController label;
  final TextEditingController amount;

  void dispose() {
    label.dispose();
    amount.dispose();
  }
}

String _number(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

class ItemEditorScreen extends StatefulWidget {
  const ItemEditorScreen({super.key, this.item});

  /// Null to create a new dish.
  final MenuItem? item;

  @override
  State<ItemEditorScreen> createState() => _ItemEditorScreenState();
}

class _ItemEditorScreenState extends State<ItemEditorScreen> {
  static const _spices = {'none': 'Not spicy', 'mild': 'Mild', 'medium': 'Medium', 'spicy': 'Spicy'};
  static const _tagIdeas = ['Bestseller', 'Chef Special', 'Jain Available', "Today's Special"];

  late final MenuItem _original = widget.item ?? const MenuItem();
  bool get _isNew => widget.item == null;

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: _original.name);
  late final _category = TextEditingController(text: _original.category);
  late final _description = TextEditingController(text: _original.description);
  late final _price = TextEditingController(text: _isNew ? '' : _number(_original.price));
  late final _tags = TextEditingController(text: _original.tags.join(', '));
  late final _prep = TextEditingController(text: '${_original.prepTimeMinutes}');
  late final _serving = TextEditingController(text: _original.servingInfo);
  late final _plates = TextEditingController(text: '${_original.remainingQty ?? 0}');
  late final _lowAt = TextEditingController(text: '${_original.lowQtyThreshold}');
  late final _reason = TextEditingController(text: _original.unavailableReason);
  late final _again = TextEditingController(text: _original.availableAgainAt);
  late final List<_OptionRow> _portions = [
    for (final p in _original.portions) _OptionRow(p.id, p.label, p.priceDelta),
  ];
  late final List<_OptionRow> _addons = [
    for (final a in _original.addons) _OptionRow(a.id, a.label, a.price),
  ];

  late String _diet = _original.dietType;
  late String _spice = _original.spiceLevel;
  late String _mode = _original.availabilityMode;
  late bool _visible = _original.isVisible;
  late bool _recommended = _original.isRecommended;
  bool _available = true;
  Uint8List? _photo;
  String _photoType = 'image/jpeg';
  late String _imageUrl = _original.imageUrl;
  bool _saving = false;
  int _counter = 0;

  @override
  void dispose() {
    for (final c in [_name, _category, _description, _price, _tags, _prep, _serving, _plates, _lowAt, _reason, _again]) {
      c.dispose();
    }
    for (final row in [..._portions, ..._addons]) {
      row.dispose();
    }
    super.dispose();
  }

  String _optionId(String prefix) => '$prefix${DateTime.now().millisecondsSinceEpoch}_${_counter++}';

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await runAction(context, () async {
      // Resized and compressed on the phone, to keep the menu fast on slow networks.
      final file = await ImagePicker().pickImage(source: source, maxWidth: 800, maxHeight: 800, imageQuality: 70);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length >= 1024 * 1024) {
        showMessage(context, 'That photo is still over 1 MB. Please pick a smaller one.');
        return;
      }
      setState(() {
        _photo = bytes;
        _photoType = file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      });
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      showMessage(context, 'Check the highlighted fields.');
      return;
    }
    final menu = context.read<MenuProvider>();
    final rid = menu.restaurantId;
    final repo = menu.repository;
    final price = double.parse(_price.text.trim());
    final portions = [
      for (final row in _portions)
        Portion(id: row.id, label: row.label.text.trim(), priceDelta: double.tryParse(row.amount.text.trim()) ?? 0),
    ];
    if (portions.any((p) => price + p.priceDelta < 0)) {
      showMessage(context, 'A portion cannot cost less than zero.');
      return;
    }
    final id = _isNew ? repo.newItemId(rid) : _original.id;

    setState(() => _saving = true);
    final saved = await runAction(context, () async {
      var imageUrl = _imageUrl;
      if (_photo != null) imageUrl = await repo.uploadDishImage(rid, id, _photo!, _photoType);
      final item = MenuItem(
        id: id,
        name: _name.text.trim(),
        category: _category.text.trim(),
        description: _description.text.trim(),
        imageUrl: imageUrl,
        price: price,
        isVisible: _visible,
        isRecommended: _recommended,
        dietType: _diet,
        spiceLevel: _spice,
        tags: _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
        prepTimeMinutes: int.tryParse(_prep.text.trim()) ?? 10,
        servingInfo: _serving.text.trim(),
        availabilityMode: _mode,
        lowQtyThreshold: int.tryParse(_lowAt.text.trim()) ?? 3,
        unavailableReason: _reason.text.trim(),
        availableAgainAt: _again.text.trim(),
        portions: portions,
        addons: [
          for (final row in _addons)
            Addon(id: row.id, label: row.label.text.trim(), price: double.tryParse(row.amount.text.trim()) ?? 0),
        ],
      );
      final plates = int.tryParse(_plates.text.trim()) ?? 0;
      if (_isNew) {
        await repo.createItem(rid, item, isAvailable: _available, remainingQty: plates);
      } else {
        await repo.updateItem(rid, item);
        // The plate count goes through the server, and only when it was changed here.
        final countChanged = !_original.isBatch || plates != (_original.remainingQty ?? 0);
        if (item.isBatch && countChanged) await repo.adjustPlates(rid, id, setTo: plates);
      }
      if (_original.imageUrl.isNotEmpty && _original.imageUrl != imageUrl) {
        await repo.deleteImage(_original.imageUrl);
      }
    }, success: 'Saved');
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(context, 'Delete ${_original.name}?', 'This removes the dish from your menu.',
        yes: 'Delete');
    if (!yes || !mounted) return;
    final menu = context.read<MenuProvider>();
    final deleted = await runAction(
        context, () => menu.repository.deleteItem(menu.restaurantId, _original),
        success: 'Dish deleted');
    if (deleted && mounted) Navigator.pop(context);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboard,
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      validator: validator,
      keyboardType: keyboard,
      maxLines: maxLines,
      maxLength: maxLength,
    );
  }

  Widget _options(String title, String amountLabel, List<_OptionRow> rows, String prefix) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppTheme.gap,
      children: [
        Text(title, style: context.text.titleMedium),
        for (final row in rows)
          Row(
            key: ValueKey(row.id),
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Expanded(flex: 3, child: _field(row.label, 'Name', validator: validateRequired)),
              Expanded(
                flex: 2,
                child: _field(
                  row.amount,
                  amountLabel,
                  keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  validator: validateNumber(min: prefix == 'p' ? -100000 : 0, optional: true),
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                onPressed: () {
                  setState(() => rows.remove(row));
                  // Dispose after the fields that use these controllers are gone.
                  WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => rows.add(_OptionRow(_optionId(prefix), '', null))),
            icon: const Icon(Icons.add),
            label: Text('Add to ${title.toLowerCase()}'),
          ),
        ),
      ],
    );
  }

  Widget _suggestions(Iterable<String> values, void Function(String) onPick) => Wrap(
        spacing: 8,
        children: [for (final v in values) ActionChip(label: Text(v), onPressed: () => onPick(v))],
      );

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<MenuProvider>().categories;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add dish' : 'Edit dish'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete dish',
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Form(
        key: _form,
        // Not a lazy list: every field must stay mounted to be validated.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTheme.gap,
            children: [
              Row(
                spacing: AppTheme.gap,
                children: [
                  DishPhoto(url: _imageUrl, bytes: _photo, name: _name.text, size: 88),
                  OutlinedButton(onPressed: _pickPhoto, child: const Text('Choose photo')),
                  if (_photo != null || _imageUrl.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() {
                        _photo = null;
                        _imageUrl = '';
                      }),
                      child: const Text('Remove'),
                    ),
                ],
              ),
              _field(_name, 'Dish name', validator: validateRequired, maxLength: 80),
              _field(_category, 'Category', validator: validateRequired, maxLength: 40),
              if (categories.isNotEmpty) _suggestions(categories, (v) => setState(() => _category.text = v)),
              _field(_description, 'Description', maxLines: 3, maxLength: 300),
              _field(_price, 'Price (₹)',
                  keyboard: const TextInputType.numberWithOptions(decimal: true), validator: validateNumber()),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'veg', label: Text('Veg')),
                  ButtonSegment(value: 'non_veg', label: Text('Non-Veg')),
                  ButtonSegment(value: 'egg', label: Text('Egg')),
                ],
                selected: {_diet},
                onSelectionChanged: (v) => setState(() => _diet = v.first),
              ),
              DropdownButtonFormField<String>(
                initialValue: _spices.containsKey(_spice) ? _spice : 'none',
                decoration: const InputDecoration(labelText: 'Spice level'),
                items: [for (final e in _spices.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => _spice = v ?? 'none',
              ),
              _field(_tags, 'Tags (comma separated)'),
              _suggestions(_tagIdeas, (v) {
                final tags = _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
                if (!tags.contains(v)) setState(() => _tags.text = [...tags, v].join(', '));
              }),
              _field(_prep, 'Preparation time (minutes)',
                  keyboard: TextInputType.number, validator: validateNumber(max: 600, whole: true)),
              _field(_serving, 'Serving info, e.g. "Serves 2"', maxLength: 40),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show on menu'),
                value: _visible,
                onChanged: (v) => setState(() => _visible = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Recommended'),
                value: _recommended,
                onChanged: (v) => setState(() => _recommended = v),
              ),
              Text('Kitchen availability', style: context.text.titleMedium),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'toggle', label: Text('On / Off')),
                  ButtonSegment(value: 'daily_batch', label: Text('Daily batch')),
                ],
                selected: {_mode},
                onSelectionChanged: (v) => setState(() => _mode = v.first),
              ),
              if (_mode == 'daily_batch') ...[
                _field(_plates, 'Plates remaining',
                    keyboard: TextInputType.number, validator: validateNumber(max: 1000, whole: true)),
                _field(_lowAt, 'Warn when plates reach',
                    keyboard: TextInputType.number, validator: validateNumber(max: 1000, whole: true)),
              ] else if (_isNew)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Available now'),
                  value: _available,
                  onChanged: (v) => setState(() => _available = v),
                ),
              _field(_reason, 'Sold-out reason, e.g. "Prep finished"', maxLength: 80),
              _field(_again, 'Available again, e.g. "Dinner 7:00 PM"', maxLength: 60),
              _options('Portions', '+ / − ₹', _portions, 'p'),
              _options('Add-ons', 'Price ₹', _addons, 'a'),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save dish'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
