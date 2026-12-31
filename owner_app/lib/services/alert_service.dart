import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Kitchen alerts: the Android notification channel, device push token and the repeating chime.
class AlertService {
  static const _channelId = 'qart_orders';
  static const _channelName = 'Incoming orders';
  static const _sound = RawResourceAndroidNotificationSound('order_chime');

  final _notifications = FlutterLocalNotificationsPlugin();
  final _player = AudioPlayer();
  StreamSubscription<RemoteMessage>? _foreground;
  bool _chiming = false;
  Future<void>? _ready;

  Future<void> init() => _ready ??= _init();

  Future<void> _init() async {
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_qart'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
    );
    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'New orders and table requests',
          importance: Importance.max,
          sound: _sound,
        ));
    // New orders ring through the chime below; table requests get a normal notification.
    _foreground = FirebaseMessaging.onMessage.listen((message) {
      final note = message.notification;
      if (message.data['type'] == 'service_request' && note != null) {
        _show(message.messageId.hashCode, note.title, note.body);
      }
    });
  }

  Future<void> _show(int id, String? title, String? body) => _notifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.max,
            priority: Priority.max,
            sound: _sound,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );

  /// Asks for notification permission and returns the push token, or null if unavailable.
  Future<String?> deviceToken() async {
    try {
      await init();
      await FirebaseMessaging.instance.requestPermission();
      // The server sends to classic FCM tokens (sendEachForMulticast).
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (error) {
      debugPrint('Push registration failed: $error');
      return null;
    }
  }

  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onTokenRefresh;

  Future<void> setChiming(bool on) async {
    if (on == _chiming) return;
    _chiming = on;
    try {
      if (on) {
        await _player.setReleaseMode(ReleaseMode.loop);
        if (_chiming) await _player.play(AssetSource('sounds/order_chime.wav'));
      } else {
        await _player.stop();
      }
    } catch (error) {
      debugPrint('Chime failed: $error');
    }
  }

  Future<void> dispose() async {
    _chiming = false;
    await _foreground?.cancel();
    await _player.dispose();
  }
}
