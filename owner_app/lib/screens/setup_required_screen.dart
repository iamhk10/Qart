import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';

/// Shown by a build made without Firebase settings.
class SetupRequiredScreen extends StatelessWidget {
  const SetupRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: EmptyState(
          icon: Icons.build_outlined,
          title: 'Firebase is not set up',
          message: 'Build the app with --dart-define-from-file=firebase.env.json.\n'
              'See README.md in the Qart repository.',
        ),
      );
}
