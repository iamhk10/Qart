import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Build-time settings. Copy `firebase.env.example.json` to `firebase.env.json`, fill it in,
/// then run `flutter run --dart-define-from-file=firebase.env.json`.
class AppConfig {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _iosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _qrBaseUrl = String.fromEnvironment('QR_BASE_URL');

  /// Keep in step with backend/functions/index.js and web/js/config.js.
  static const functionsRegion = 'asia-south1';

  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;
  static String get apiKey => _ios && _iosApiKey.isNotEmpty ? _iosApiKey : _apiKey;
  static String get appId => _ios ? _iosAppId : _androidAppId;

  static bool get isConfigured =>
      apiKey.isNotEmpty && projectId.isNotEmpty && appId.isNotEmpty && _senderId.isNotEmpty;

  /// Where the customer web menu is hosted; used in QR codes unless the restaurant sets its own.
  static String get defaultBaseUrl => _qrBaseUrl.isNotEmpty ? _qrBaseUrl : 'https://$projectId.web.app';

  static FirebaseOptions get options => FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: _senderId,
        projectId: projectId,
        storageBucket: _bucket.isNotEmpty ? _bucket : '$projectId.firebasestorage.app',
        iosBundleId: 'com.iamhk10.qart',
      );
}
