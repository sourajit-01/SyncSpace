import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';
import 'app/syncspace_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var ready = false;

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    ready = true;
    debugPrint('Firebase connected successfully');
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  runApp(
    ProviderScope(
      child: SyncSpaceApp(firebaseReady: ready),
    ),
  );
}