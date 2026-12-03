// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions belum dikonfigurasi untuk platform ini.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDZ8SE3Fkaw0iGmu0Mj9So5fLbD9cnnl24',
    appId: '1:320932760940:web:d6bfa1e040ff0e4533f749',
    messagingSenderId: '320932760940',
    projectId: 'bimora-87f9d',
    authDomain: 'bimora-87f9d.firebaseapp.com',
    storageBucket: 'bimora-87f9d.firebasestorage.app',
    measurementId: 'G-7ZQZECDX9P',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAEL5iFGEthoVn5J84DK8l7qiO4cnsGdFg',
    appId: '1:320932760940:android:39f11f64039ac02833f749',
    messagingSenderId: '320932760940',
    projectId: 'bimora-87f9d',
    storageBucket: 'bimora-87f9d.firebasestorage.app',
  );
}
