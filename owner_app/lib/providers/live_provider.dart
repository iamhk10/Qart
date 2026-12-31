import 'dart:async';

import 'package:flutter/foundation.dart';

/// A ChangeNotifier fed by Firestore streams.
abstract class LiveProvider extends ChangeNotifier {
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Object? error;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  @protected
  void follow<T>(Stream<T> stream, void Function(T value) onValue) {
    _subscriptions.add(stream.listen(
      (value) {
        onValue(value);
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Live data failed: $e');
        error = e;
        notifyListeners();
      },
    ));
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }
}
