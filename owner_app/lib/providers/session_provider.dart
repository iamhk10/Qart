import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import '../services/restaurant_repository.dart';

enum SessionStage { loading, signedOut, onboarding, ready, failed }

/// Who is signed in and which restaurant they manage.
class SessionProvider extends ChangeNotifier {
  SessionProvider(this.auth, this.repository) {
    _authSubscription = auth.changes.listen(_onUser);
  }

  final AuthService auth;
  final RestaurantRepository repository;

  SessionStage stage = SessionStage.loading;
  User? user;
  String? restaurantId;

  late final StreamSubscription<User?> _authSubscription;
  StreamSubscription<String?>? _ownerSubscription;

  void _onUser(User? next) {
    _ownerSubscription?.cancel();
    user = next;
    restaurantId = null;
    stage = next == null ? SessionStage.signedOut : SessionStage.loading;
    notifyListeners();
    if (next == null) return;
    _ownerSubscription = repository.ownedRestaurantId(next.uid).listen(
      (id) {
        restaurantId = id;
        stage = id == null ? SessionStage.onboarding : SessionStage.ready;
        notifyListeners();
      },
      onError: (Object error) {
        debugPrint('Could not load account: $error');
        stage = SessionStage.failed;
        notifyListeners();
      },
    );
  }

  void retry() => _onUser(user);

  @override
  void dispose() {
    _authSubscription.cancel();
    _ownerSubscription?.cancel();
    super.dispose();
  }
}
