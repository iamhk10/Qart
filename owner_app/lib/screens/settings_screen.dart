import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../firebase_config.dart';
import '../models/restaurant.dart';
import '../providers/orders_provider.dart';
import '../providers/restaurant_provider.dart';
import '../providers/session_provider.dart';
import '../services/restaurant_repository.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/validators.dart';
import '../widgets/common.dart';
import 'privacy_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final restaurant = context.watch<RestaurantProvider>().restaurant;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: restaurant == null ? const Loading() : _SettingsForm(restaurant),
    );
  }
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm(this.restaurant);

  final Restaurant restaurant;

  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  final _form = GlobalKey<FormState>();
  late final Restaurant _start = widget.restaurant;
  late final _name = TextEditingController(text: _start.name);
  late final _tagline = TextEditingController(text: _start.tagline);
  late final _phone = TextEditingController(text: _start.phone);
  late final _address = TextEditingController(text: _start.address);
  late final _prep = TextEditingController(text: '${_start.defaultPrepMinutes}');
  late final _baseUrl = TextEditingController(text: _start.publicBaseUrl);
  late final _tax = TextEditingController(text: _trim(_start.settings.taxPercent));
  late final _service = TextEditingController(text: _trim(_start.settings.serviceChargePercent));
  late String _approval = _start.settings.orderApprovalMode;
  late bool _dineIn = _start.settings.allowDineIn;
  late bool _takeaway = _start.settings.allowTakeaway;
  late bool _tab = _start.settings.enableTableTab;
  late bool _waiter = _start.settings.enableCallWaiter;
  bool _saving = false;

  static String _trim(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  @override
  void dispose() {
    for (final c in [_name, _tagline, _phone, _address, _prep, _baseUrl, _tax, _service]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      showMessage(context, 'Check the highlighted fields.');
      return;
    }
    final provider = context.read<RestaurantProvider>();
    final settings = RestaurantSettings(
      allowDineIn: _dineIn,
      allowTakeaway: _takeaway,
      enableTableTab: _tab,
      requireTablePin: widget.restaurant.settings.requireTablePin,
      orderApprovalMode: _approval,
      taxPercent: double.parse(_tax.text.trim()),
      serviceChargePercent: double.parse(_service.text.trim()),
      enableCallWaiter: _waiter,
    );
    setState(() => _saving = true);
    await runAction(
      context,
      () => provider.repository.updateRestaurant(provider.restaurantId, {
        'name': _name.text.trim(),
        'tagline': _tagline.text.trim(),
        'phone': _phone.text.trim(),
        'address': _address.text.trim(),
        'defaultPrepMinutes': int.parse(_prep.text.trim()),
        'publicBaseUrl': _baseUrl.text.trim(),
        'settings': settings.toMap(),
      }),
      success: 'Settings saved',
    );
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _setPinRequired(bool value) async {
    final provider = context.read<RestaurantProvider>();
    await runAction(context, () async {
      if (value && provider.tablePin.length != 4) {
        await provider.repository.setTablePin(provider.restaurantId, newPin());
      }
      await provider.repository.updateRestaurant(provider.restaurantId, {'settings.requireTablePin': value});
    });
  }

  Future<void> _signOut() async {
    final yes = await confirm(context, 'Sign out?', 'This phone will stop receiving order alerts.', yes: 'Sign out');
    if (!yes || !mounted) return;
    final orders = context.read<OrdersProvider>();
    final session = context.read<SessionProvider>();
    final navigator = Navigator.of(context);
    await runAction(context, orders.unregisterDevice);
    navigator.popUntil((route) => route.isFirst);
    await session.auth.signOut();
  }

  Widget _field(TextEditingController controller, String label,
          {String? Function(String?)? validator, TextInputType? keyboard, String? help}) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 2),
        validator: validator,
        keyboardType: keyboard,
      );

  Widget _switch(String title, bool value, ValueChanged<bool> onChanged, [String? help]) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: help == null ? null : Text(help),
        value: value,
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RestaurantProvider>();
    final settings = widget.restaurant.settings;
    const decimal = TextInputType.numberWithOptions(decimal: true);
    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppTheme.gap,
          children: [
            Text('Restaurant profile', style: context.text.titleMedium),
            Text('Menu link: /r/${widget.restaurant.id}'),
            _field(_name, 'Name', validator: validateRequired),
            _field(_tagline, 'Tagline'),
            _field(_phone, 'Phone', validator: validatePhone, keyboard: TextInputType.phone),
            _field(_address, 'Address'),
            _field(_prep, 'Default preparation time (minutes)',
                validator: validateNumber(min: 1, max: 600, whole: true), keyboard: TextInputType.number),
            _field(_baseUrl, 'QR base URL (optional)',
                keyboard: TextInputType.url,
                help: 'Leave empty to use ${AppConfig.defaultBaseUrl}',
                validator: (v) {
                  final text = (v ?? '').trim();
                  return text.isEmpty || RegExp(r'^https?://[^\s/]+').hasMatch(text)
                      ? null
                      : 'Start with https://';
                }),
            const Divider(),
            Text('Orders', style: context.text.titleMedium),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'manual', label: Text('Manual approval')),
                ButtonSegment(value: 'auto', label: Text('Auto accept')),
              ],
              selected: {_approval},
              onSelectionChanged: (v) => setState(() => _approval = v.first),
            ),
            _switch('Dine-in ordering', _dineIn, (v) => setState(() => _dineIn = v)),
            _switch('Takeaway ordering', _takeaway, (v) => setState(() => _takeaway = v)),
            _switch('Running table tab', _tab, (v) => setState(() => _tab = v),
                'Repeat orders join the same table bill'),
            _switch('Call waiter, water and bill buttons', _waiter, (v) => setState(() => _waiter = v)),
            _field(_tax, 'Tax %, e.g. 5 for GST', validator: validateNumber(max: 50), keyboard: decimal),
            _field(_service, 'Service charge %', validator: validateNumber(max: 30), keyboard: decimal),
            FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save settings')),
            const Divider(),
            _switch('Require Table PIN to order', settings.requireTablePin, _setPinRequired,
                'Guests type the 4-digit PIN that staff tell them'),
            if (settings.requireTablePin)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(provider.tablePin, style: context.text.headlineMedium),
                subtitle: const Text('Current PIN'),
                trailing: OutlinedButton(
                  onPressed: () => runAction(
                    context,
                    () => provider.repository.setTablePin(provider.restaurantId, newPin()),
                    success: 'New PIN set',
                  ),
                  child: const Text('Rotate PIN'),
                ),
              ),
            const Divider(),
            const Text('Payments: pay at the counter. Confirm payment with "Paid & Close Table" or "Mark paid".'),
            TextButton(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
              child: const Text('Privacy policy'),
            ),
            OutlinedButton.icon(onPressed: _signOut, icon: const Icon(Icons.logout), label: const Text('Sign out')),
          ],
        ),
      ),
    );
  }
}
