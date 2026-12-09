<p align="center">
  <img src="docs/screenshots/SyncSpace-Logo.png" width="90" alt="SyncSpace logo">
</p>

# SyncSpace

**One workspace for your tasks, notes, and deadlines.** A Flutter app for Android that keeps working offline, with optional Firebase login, biometric unlock, and a separate Spring Boot sync server.

[Preview](#-preview) · [Run on Android](#️-run-on-android) · [Firebase login](#firebase-login) · [Backend](#backend-and-sync)

## 📱 Preview

<p align="center">
  <img src="docs/screenshots/SyncSpace-Preview.png" width="760" alt="Flutter-rendered overview, tasks, notes, settings, onboarding, sign-in, workspace search, and biometric lock">
</p>

Screens were rendered by Flutter with example records in SQLite. The lock screen uses simulated hardware availability in the widget test; no live biometric is shown.

## ✨ Features

| Area | What you can do |
| --- | --- |
| Overview | See open tasks, progress, and upcoming deadlines |
| Tasks | Create, edit, and archive tasks. Switch between List, Board, and Calendar |
| Notes | Write in Markdown, start from a template, and check local edit history |
| Quick actions | Create tasks and notes from the overview, or search both offline |
| Accounts | Firebase email/password login, email verification, and password reset when configured |
| App lock | Optional Android 11+ biometric unlock for a signed-in account |
| Offline | Use a separate device-only workspace backed by Drift and SQLite |

## ▶️ Run on Android

1. Install the Flutter SDK (the project was developed with Flutter 3.50), Android Studio, and the Flutter IDE plugin.
2. In Android Studio, select **File → Open** and choose the extracted **`SyncSpace`** folder. This folder contains `pubspec.yaml`. Do not open the nested `android` folder as the main project.
3. In **Tools → Device Manager**, start an Android emulator, or connect an Android phone with USB debugging enabled.
4. In Android Studio’s terminal, run:

```powershell
flutter pub get
flutter run
```

5. Pick **Use device-only workspace** after onboarding. This mode does not use Firebase or the backend and its records do not merge into a signed-in workspace.

If Android Studio does not detect your tools, run `flutter doctor -v`. See the [official Android setup guide](https://docs.flutter.dev/platform-integration/android/setup).

## Firebase login

Firebase project: **SyncSpace** (`syncspace-684d2`); registered Android ID: `com.sourajit.syncspace`. Email/password provider is configured in Firebase Console.

In Firebase Console, open **Project settings → Your apps → Android**. Download the `google-services.json` for `com.sourajit.syncspace`. The setup script selects the matching Android client and does not print or commit its settings:

```powershell
dart tool/configure_firebase.dart "C:\path\to\google-services.json"
flutter run --dart-define-from-file=firebase-defines.local.json
```

If you prefer manual setup, copy `firebase-defines.example.json` as `firebase-defines.local.json` and fill it using the Android client settings. The local file is ignored by Git.

Only use the Android SDK client configuration here, never a service account or Gemini key. For a secure live login check, create and verify an account you control, then test sign-in, logout and password recovery. Google Sign-In is an explicit optional integration: enable the provider, register the correct certificate fingerprint, and supply the Android OAuth settings before enabling it. It has not been verified.

## Optional biometric lock
After verifying your email and signing in with Firebase, enable **Settings → Biometric lock** and confirm the Android prompt. It requires Android 11+ and an enrolled Class 3 (strong) biometric, such as a compatible fingerprint. The lock hides app screens on return from the background and before resuming a persisted session. If the biometric is unavailable, use **Sign in again with Firebase**. Device-only mode does not offer this setting. The app does not read or store fingerprint/face data; this is an app-access lock, not disk encryption. The Dart flow is widget-tested with a simulated Android response; physical hardware was not tested.

## Backend and sync

The Java 21 Spring Boot backend uses Firebase ID tokens, PostgreSQL and Flyway. See [backend setup](backend/README.md) for its exact configuration, REST routes, and tests. Run it locally, then use `--dart-define=SYNCSPACE_API_URL=...` as part of your Flutter launch. Android Emulator normally reaches the host via `10.0.2.2`; use HTTPS for a hosted server.

The Flutter UI reads Drift/SQLite. Writes and their pending operations persist together. With a validated account and reachable backend, foreground sync pushes versioned operations and pulls cursor-based changes. Duplicate requests are idempotent. Task and document edit conflicts are detected rather than merged silently. This app does not currently offer true CRDT editing.

## 📁 Repository structure

```text
SyncSpace/
├── android/         Android host app, Gradle wrapper, icons, biometric bridge
├── assets/          SyncSpace logo source
├── lib/             Flutter app, screens, authentication, and local data
├── test/            Flutter widget and data tests
├── tool/            Firebase setup helper
├── backend/         Spring Boot API, PostgreSQL migrations, and backend tests
├── docs/            Screenshots and architecture notes
├── pubspec.yaml     Flutter dependencies
└── README.md
```

The GitHub Actions workflow is included for Flutter tests and an Android debug build. It has not been run on GitHub. See [project status](PROJECT_STATUS.md) for what has been verified, and [architecture](docs/ARCHITECTURE.md) for data flow and sync behavior.
