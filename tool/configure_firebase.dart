import 'dart:convert';
import 'dart:io';

const androidPackage = 'com.sourajit.syncspace';

Map<String, String> androidFirebaseDefines(Map<String, dynamic> input) {
  final project = input['project_info'] as Map;
  final clients = (input['client'] as List).where((client) {
    return client['client_info']?['android_client_info']?['package_name'] ==
        androidPackage;
  }).toList();
  if (clients.length != 1) {
    throw const FormatException('Expected exactly one SyncSpace Android app.');
  }
  final client = clients.single as Map;
  final keys = client['api_key'] as List;
  final value = <String, dynamic>{
    'FIREBASE_API_KEY': keys.isEmpty ? null : keys.first['current_key'],
    'FIREBASE_APP_ID': client['client_info']?['mobilesdk_app_id'],
    'FIREBASE_MESSAGING_SENDER_ID': project['project_number'],
    'FIREBASE_PROJECT_ID': project['project_id'],
  };
  return value.map((key, entry) {
    if (entry is! String || entry.trim().isEmpty) {
      throw FormatException('Missing Firebase client field: $key.');
    }
    return MapEntry(key, entry.trim());
  });
}

Future<void> main(List<String> args) async {
  if (args.length != 1 || !File('pubspec.yaml').existsSync()) {
    stderr.writeln(
      'From the SyncSpace project folder: dart tool/configure_firebase.dart "<path to google-services.json>"',
    );
    exitCode = 64;
    return;
  }
  final output = File('firebase-defines.local.json');
  if (await output.exists()) {
    stderr.writeln('firebase-defines.local.json already exists; not overwritten.');
    exitCode = 73;
    return;
  }
  try {
    final parsed = jsonDecode(await File(args.single).readAsString());
    final result = androidFirebaseDefines(parsed as Map<String, dynamic>);
    await output.writeAsString('${const JsonEncoder.withIndent('  ').convert(result)}\n');
    stdout.writeln('Firebase client settings saved to firebase-defines.local.json.');
  } on FileSystemException {
    stderr.writeln('Could not read the input file or write Firebase settings.');
    exitCode = 74;
  } catch (_) {
    stderr.writeln(
      'That file did not contain complete client settings for $androidPackage.',
    );
    exitCode = 65;
  }
}
