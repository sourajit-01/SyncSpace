<h1 align="center">🔄 SyncSpace</h1>

<p align="center"><strong>Organize your work. Stay focused. Keep everything in sync.</strong></p>

<p align="center">
  <a href="https://github.com/sourajit-01/SyncSpace/releases/download/v1.0.0/SyncSpace.apk"><img alt="Download APK" src="https://img.shields.io/badge/Download-APK-34A853?style=for-the-badge&amp;logo=android&amp;logoColor=white"></a>
  <a href="https://github.com/sourajit-01/SyncSpace/releases/tag/v1.0.0"><img alt="Version" src="https://img.shields.io/badge/Version-v1.0.0-blue?style=for-the-badge"></a>
  <a href="https://github.com/sourajit-01/SyncSpace/actions/workflows/flutter.yml"><img alt="Flutter checks" src="https://github.com/sourajit-01/SyncSpace/actions/workflows/flutter.yml/badge.svg?branch=main"></a>
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white">
  <img alt="Dart" src="https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white">
  <img alt="Firebase" src="https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black">
  <img alt="Android" src="https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white">
  <br />
  <img alt="Riverpod" src="https://img.shields.io/badge/State%20management-Riverpod-7C3AED?style=for-the-badge" />
  <img alt="Drift" src="https://img.shields.io/badge/Database-Drift-1976D2?style=for-the-badge" />
  <img alt="SQLite" src="https://img.shields.io/badge/SQLite-003B57?style=for-the-badge&logo=sqlite&logoColor=white">
  <img alt="Status" src="https://img.shields.io/badge/Status-Pre--release-orange?style=for-the-badge">
</p>

## 👋 About

**SyncSpace** is a Flutter-based productivity and workspace management application designed to bring tasks, documents, and everyday work into one organized space. It combines local data management with Firebase authentication and a synchronization layer, with a device-only fallback when Firebase is unavailable.

## ✨ Key features

| Feature | Description |
| --- | --- |
| 🔐 Authentication | Email and password authentication through Firebase. |
| 🛡️ Biometric access | Device biometric authentication support. |
| 🗂️ Workspaces | Organize work into separate spaces. |
| 📋 Task management | Create, edit, and organize tasks. |
| 📄 Documents | Manage documents within the workspace. |
| 🔎 Workspace search | Find relevant workspace content. |
| 📊 Dashboard | Access workspace information from a central screen. |
| 📱 Device-only mode | Continue using supported local functionality when Firebase is unavailable. |
| 🔄 Synchronization | A dedicated coordination layer for data synchronization. |

> The Android APK is a testing pre-release. Authentication, biometric access, and end-to-end synchronization require device verification.

## 🛠️ Technology stack

- **Flutter + Dart** — mobile application and UI.
- **Firebase Core + Firebase Auth** — Firebase initialization and authentication.
- **Riverpod** — state management and dependency access.
- **Drift + SQLite** — local data persistence.
- **Android Studio + Gradle** — Android development and builds.

## 📲 Download for Android

[**Download SyncSpace.apk — v1.0.0**](https://github.com/sourajit-01/SyncSpace/releases/download/v1.0.0/SyncSpace.apk) · [Release notes](https://github.com/sourajit-01/SyncSpace/releases/tag/v1.0.0)

This is a debug-signed testing pre-release, not a production-signed Play Store release.

## 💻 Run locally

### Prerequisites

Flutter SDK, Android Studio, Android SDK, Git, Node.js and npm (for Firebase CLI), and an Android device or emulator.

```bash
git clone https://github.com/sourajit-01/SyncSpace.git
cd SyncSpace
flutter pub get
```

### 🔥 Firebase setup

1. Create or select a project in the [Firebase Console](https://console.firebase.google.com/).
2. Enable Email/Password under Authentication → Sign-in method.
3. Install the Firebase and FlutterFire CLIs and configure Android:

```bash
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
flutterfire configure --platforms=android
```

Use the Android application ID `com.sourajit.syncspace`. Ensure `lib/firebase_options.dart` is generated for your project and used by `lib/main.dart`. Review any additional backend requirements and security rules before enabling cloud data access.

### 🚀 Launch the app

```bash
flutter devices
flutter run
```

### 🧪 Analyze and test

```bash
flutter analyze
flutter test
```

## 📂 Project structure

| Path | Contents |
| --- | --- |
| `lib/main.dart` | Application entry point and Firebase initialization |
| `lib/app/` | App shell and branding |
| `lib/core/data/` | Local models, repository, and synchronization coordinator |
| `lib/features/auth/` | Authentication screens and biometric gate |
| `lib/features/documents/` | Document management |
| `lib/features/tasks/` | Task management and editing |
| `lib/features/workspace/` | Dashboard, workspace selection, and search |
| `android/` | Android platform configuration |
| `test/` | Application tests |

## 📸 App previews

Screenshots will be added after the Android device testing is complete.

## 🔒 Security & configuration

Never commit service account keys, private tokens, signing keystores, or passwords. Review Firebase security rules and restrict data access to authorized users before production use.

## 🤝 Connect

Developed by **Sourajit Mukherjee**.

[GitHub](https://github.com/sourajit-01) · [Developer Portfolio](https://sourajit-dev.vercel.app/)

<p align="center">
  <br />
  <strong>⭐ If you find SyncSpace useful, consider starring the repository!</strong>
  <br />
  Built with Flutter &amp; Dart 💙
</p>
