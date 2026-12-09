import 'package:flutter_test/flutter_test.dart';

import '../tool/configure_firebase.dart' show androidFirebaseDefines;

void main() {
  Map<String, dynamic> client(String id) => {
    'client_info': {
      'mobilesdk_app_id': 'android-app-id',
      'android_client_info': {'package_name': id},
    },
    'api_key': [
      {'current_key': 'example-client-key'},
    ],
  };

  Map<String, dynamic> config(List<Map<String, dynamic>> clients) => {
    'project_info': {'project_id': 'example-project', 'project_number': '123'},
    'client': clients,
  };

  test('chooses the registered SyncSpace Android package', () {
    final fields = androidFirebaseDefines(
      config([
        client('com.example.unrelated'),
        client('com.sourajit.syncspace'),
      ]),
    );
    expect(fields, {
      'FIREBASE_API_KEY': 'example-client-key',
      'FIREBASE_APP_ID': 'android-app-id',
      'FIREBASE_MESSAGING_SENDER_ID': '123',
      'FIREBASE_PROJECT_ID': 'example-project',
    });
  });

  test('rejects config for a different Android package', () {
    expect(
      () => androidFirebaseDefines(config([client('com.example.unrelated')])),
      throwsFormatException,
    );
  });
}
