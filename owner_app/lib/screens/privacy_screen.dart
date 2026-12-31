import 'package:material_ui/material_ui.dart';

import '../firebase_config.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final url = '${AppConfig.defaultBaseUrl}/privacy.html';
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy policy')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Qart stores your sign-in email, restaurant details, menu, photos, tables, orders and a '
            'notification token for this device, using Google Firebase.\n\n'
            'Guests need no account. Their order, table, cooking notes and (when given) name and '
            'mobile number are shared with your restaurant only.\n\n'
            'Qart shows no ads, uses no analytics trackers and does not sell personal data. To delete '
            'your account or data, use the contact given in the full policy.',
          ),
          const SizedBox(height: 16),
          const Text('Full policy:'),
          SelectableText(url),
        ],
      ),
    );
  }
}
