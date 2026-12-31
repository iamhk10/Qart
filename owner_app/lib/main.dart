import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'firebase_config.dart';
import 'providers/menu_provider.dart';
import 'providers/orders_provider.dart';
import 'providers/restaurant_provider.dart';
import 'providers/session_provider.dart';
import 'providers/tables_provider.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/setup_required_screen.dart';
import 'services/alert_service.dart';
import 'services/auth_service.dart';
import 'services/restaurant_repository.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.isConfigured) {
    runApp(const QartApp(home: SetupRequiredScreen()));
    return;
  }
  await Firebase.initializeApp(options: AppConfig.options);
  final repository = RestaurantRepository();
  final alerts = AlertService();
  try {
    await alerts.init();
  } catch (error) {
    debugPrint('Notifications unavailable: $error');
  }
  runApp(MultiProvider(
    providers: [
      Provider.value(value: repository),
      Provider.value(value: alerts),
      ChangeNotifierProvider(create: (_) => SessionProvider(AuthService(), repository)),
    ],
    child: const QartApp(home: AuthGate(), scope: _restaurantScope),
  ));
}

class QartApp extends StatelessWidget {
  const QartApp({super.key, required this.home, this.scope});

  final Widget home;
  final TransitionBuilder? scope;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Qart',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        builder: scope,
        home: home,
      );
}

/// Restaurant data sits above the Navigator, so pushed screens can read it too.
Widget _restaurantScope(BuildContext context, Widget? child) {
  final session = context.watch<SessionProvider>();
  final id = session.restaurantId;
  if (session.stage != SessionStage.ready || id == null) return child!;
  final repo = context.read<RestaurantRepository>();
  final alerts = context.read<AlertService>();
  return MultiProvider(
    key: ValueKey('${session.user?.uid}/$id'),
    providers: [
      ChangeNotifierProvider(create: (_) => RestaurantProvider(repo, id)),
      // Eager: orders drive the chime and the device token from the start.
      ChangeNotifierProvider(create: (_) => OrdersProvider(repo, id, alerts), lazy: false),
      ChangeNotifierProvider(create: (_) => MenuProvider(repo, id)),
      ChangeNotifierProvider(create: (_) => TablesProvider(repo, id)),
    ],
    child: child,
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    return switch (session.stage) {
      SessionStage.loading => const Scaffold(body: Loading()),
      SessionStage.signedOut => const AuthScreen(),
      SessionStage.onboarding => const OnboardingScreen(),
      SessionStage.ready => const HomeShell(),
      SessionStage.failed => Scaffold(
          body: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load your account',
            message: 'Check the internet connection.',
            action: Wrap(
              spacing: 8,
              children: [
                FilledButton(onPressed: session.retry, child: const Text('Try again')),
                TextButton(onPressed: session.auth.signOut, child: const Text('Sign out')),
              ],
            ),
          ),
        ),
    };
  }
}
