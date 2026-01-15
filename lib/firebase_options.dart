import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyASStYB3J9DlGbAE2tgIHLgVsgS75F6rAk',
    appId: '1:1053558504481:android:6ebf226b7be6295cf17760',
    messagingSenderId: '1053558504481',
    projectId: 'device-streaming-68bb32cb',
    storageBucket: 'device-streaming-68bb32cb.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCWeHEMObDmddWXmd70SkyvA06gGj92-EQ',
    appId: '1:1053558504481:ios:4236ff889b5555e4f17760',
    messagingSenderId: '1053558504481',
    projectId: 'device-streaming-68bb32cb',
    storageBucket: 'device-streaming-68bb32cb.firebasestorage.app',
    iosBundleId: 'com.example.artlab',
  );


  static FirebaseOptions get currentPlatform {
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    if (defaultTargetPlatform == TargetPlatform.iOS) return ios;
    throw UnsupportedError('Unsupported platform');
  }
}
