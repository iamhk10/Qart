import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/session_provider.dart';
import '../theme/app_theme.dart';
import '../utils/actions.dart';
import 'privacy_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final auth = context.read<SessionProvider>().auth;
    setState(() => _busy = true);
    await runAction(
      context,
      () => _register ? auth.register(_email.text, _password.text) : auth.signIn(_email.text, _password.text),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _reset() async {
    if (!_email.text.contains('@')) {
      showMessage(context, 'Type your email first.');
      return;
    }
    final auth = context.read<SessionProvider>().auth;
    await runAction(context, () => auth.resetPassword(_email.text), success: 'Password reset email sent');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppTheme.gap,
                  children: [
                    Text('Qart', style: context.text.displaySmall, textAlign: TextAlign.center),
                    const Text('Orders and live menu for your food business', textAlign: TextAlign.center),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email',
                    ),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(labelText: 'Password'),
                      validator: (v) => (v ?? '').length >= 6 ? null : 'At least 6 characters',
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? 'Please wait…' : _register ? 'Create account' : 'Sign in'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _register = !_register),
                      child: Text(_register ? 'I already have an account' : 'New restaurant? Create an account'),
                    ),
                    if (!_register) TextButton(onPressed: _reset, child: const Text('Forgot password?')),
                    TextButton(
                      onPressed: () => Navigator.push(
                          context, MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
                      child: const Text('Privacy policy'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
