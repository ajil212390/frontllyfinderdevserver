// Generated from android/app/google-services.json
// For iOS: add GoogleService-Info.plist then run: flutterfire configure

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Web not configured. Run flutterfire configure.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('Platform not supported.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAqEZD11nlf3gVV59qqlwHDH2w4wCey6AY',
    appId: '1:155491314213:android:36e3d96c0f7e407c8cedcc',
    messagingSenderId: '155491314213',
    projectId: 'test-4062e',
    storageBucket: 'test-4062e.firebasestorage.app',
  );

  // iOS: replace all REPLACE_* values after running flutterfire configure
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'REPLACE_IOS_API_KEY',
    appId: 'REPLACE_IOS_APP_ID',
    messagingSenderId: '155491314213',
    projectId: 'test-4062e',
    storageBucket: 'test-4062e.firebasestorage.app',
    iosBundleId: 'com.example.app1',
  );
}
