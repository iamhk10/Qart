import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

String errorText(Object error) {
  if (error is FirebaseFunctionsException) return error.message ?? 'The server refused the request.';
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Wrong email or password.',
      'email-already-in-use' => 'This email already has an account. Sign in instead.',
      'weak-password' => 'Use at least 6 characters for the password.',
      'invalid-email' => 'That email address is not valid.',
      'network-request-failed' => 'No internet connection.',
      _ => error.message ?? 'Sign-in failed.',
    };
  }
  if (error is FirebaseException) {
    if (error.code == 'permission-denied') return 'Permission denied.';
    if (error.code == 'unavailable') return 'No connection. Please try again.';
    return error.message ?? 'Something went wrong.';
  }
  return 'Something went wrong. Please try again.';
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Runs a backend action and reports failures. Returns true on success.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  void show(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  try {
    await action();
    if (success != null) show(success);
    return true;
  } catch (error) {
    show(errorText(error));
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String yes = 'Yes'}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
      ],
    ),
  );
  return answer ?? false;
}

/// Asks for one line of text. Returns null when cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  List<String> suggestions = const [],
  TextInputType? keyboard,
  String yes = 'Save',
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _TextDialog(
        title: title, label: label, initial: initial, suggestions: suggestions, keyboard: keyboard, yes: yes),
  );
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.suggestions,
    required this.keyboard,
    required this.yes,
  });

  final String title;
  final String label;
  final String initial;
  final List<String> suggestions;
  final TextInputType? keyboard;
  final String yes;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done(String value) {
    if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: widget.keyboard,
            maxLength: 200,
            decoration: InputDecoration(labelText: widget.label),
            onSubmitted: _done,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final s in widget.suggestions) ActionChip(label: Text(s), onPressed: () => _done(s)),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => _done(_controller.text), child: Text(widget.yes)),
      ],
    );
  }
}
