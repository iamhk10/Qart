import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/session_provider.dart';
import '../services/restaurant_repository.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import '../utils/validators.dart';

/// First-time setup of a restaurant.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _slug = TextEditingController();
  final _tagline = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _tables = TextEditingController(text: '6');
  final _tax = TextEditingController(text: '0');
  final _service = TextEditingController(text: '0');
  bool _tab = true;
  bool _slugEdited = false;
  bool _busy = false;
  String? _slugNote;

  @override
  void dispose() {
    for (final c in [_name, _slug, _tagline, _phone, _address, _tables, _tax, _service]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _checkSlug() async {
    final slug = _slug.text.trim();
    final invalid = validateSlug(slug);
    if (invalid != null) {
      setState(() => _slugNote = invalid);
      return false;
    }
    final repo = context.read<SessionProvider>().repository;
    var free = false;
    final ok = await runAction(context, () async => free = await repo.isSlugFree(slug));
    if (!mounted || !ok) return false;
    setState(() => _slugNote = free ? '"$slug" is available' : '"$slug" is already taken');
    return free;
  }

  Future<void> _create() async {
    if (_busy || !_form.currentState!.validate()) return;
    final session = context.read<SessionProvider>();
    setState(() => _busy = true);
    if (await _checkSlug() && mounted) {
      await runAction(
        context,
        () => session.repository.createRestaurant(
          session.user!.uid,
          NewRestaurant(
            slug: _slug.text.trim(),
            name: _name.text.trim(),
            tagline: _tagline.text.trim(),
            phone: _phone.text.trim(),
            address: _address.text.trim(),
            tableCount: int.parse(_tables.text.trim()),
            taxPercent: double.parse(_tax.text.trim()),
            serviceChargePercent: double.parse(_service.text.trim()),
            enableTableTab: _tab,
          ),
        ),
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _field(TextEditingController controller, String label,
          {String? Function(String?)? validator, TextInputType? keyboard, ValueChanged<String>? onChanged}) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: validator,
        keyboardType: keyboard,
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final auth = context.read<SessionProvider>().auth;
    const decimal = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your restaurant'),
        actions: [TextButton(onPressed: auth.signOut, child: const Text('Sign out'))],
      ),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTheme.gap,
            children: [
              _field(_name, 'Restaurant name', validator: validateRequired, onChanged: (v) {
                if (!_slugEdited) _slug.text = slugify(v);
              }),
              TextFormField(
                controller: _slug,
                decoration: InputDecoration(
                  labelText: 'Menu link name (cannot be changed later)',
                  prefixText: '/r/',
                  helperText: _slugNote,
                  suffixIcon: IconButton(
                    tooltip: 'Check availability',
                    onPressed: _checkSlug,
                    icon: const Icon(Icons.search),
                  ),
                ),
                validator: validateSlug,
                onChanged: (_) {
                  _slugEdited = true;
                  if (_slugNote != null) setState(() => _slugNote = null);
                },
              ),
              _field(_tagline, 'Tagline (optional)'),
              _field(_phone, 'Phone', validator: validatePhone, keyboard: TextInputType.phone),
              _field(_address, 'Address', validator: validateRequired),
              _field(_tables, 'Number of tables (0 for counter only)',
                  validator: validateNumber(max: 100, whole: true), keyboard: TextInputType.number),
              _field(_tax, 'Tax %, e.g. 5 for GST', validator: validateNumber(max: 50), keyboard: decimal),
              _field(_service, 'Service charge %', validator: validateNumber(max: 30), keyboard: decimal),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Running table tab'),
                subtitle: const Text('Repeat orders from a table join one bill'),
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              FilledButton(
                onPressed: _busy ? null : _create,
                child: Text(_busy ? 'Creating…' : 'Create restaurant'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
