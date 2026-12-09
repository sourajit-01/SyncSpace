# SyncSpace project status

## Working source included

- Android-first Flutter shell, onboarding, responsive navigation and a custom SyncSpace mark.
- Always-dark black-and-blue theme with platform-native typography.
- Offline workspace search across notes and tasks, with type filters and shortcuts to the existing editors.
- Optional Android 11+ biometric app lock for verified Firebase sessions. Device hardware and live Firebase login were not verified in this environment.
- Firebase Auth client: email/password registration, verification, sign in, password recovery and logout, with a separate device-only flow.
- Local workspace dashboard, task list, three-column Kanban, calendar, task filtering and editing, Markdown notes, and local note history.
- Drift/SQLite local store, operation queue, retry and whole-record conflict handling.
- Spring Boot API with Firebase token checks, PostgreSQL migrations, roles, invite redemption, and cursor-based synchronization.

## Verification boundaries

- Five backend tests passed against a disposable PostgreSQL 17 database, covering authorization, version conflicts, idempotency, document history, and workspace-restricted notification hints.
- A no-cost Firebase project was created and its Android package was registered. Signed-in Android account verification, Google OAuth, and cross-device testing are separate from local tests.
- No paid option, public deployment, store release, or real customer data was used.

## Not in this version

Team chat and DM, live WebSocket presence, CRDT collaboration, FCM notifications, Gemini/RAG, profile attachments, richer project/task controls, OS-scheduled background sync, iOS and web support, production monitoring and load testing. The backend has authorized SSE cursor hints; the Flutter app uses foreground polling, not SSE or WebSockets.

## Flutter verification

- Whole-app Dart analysis found no errors or warnings; informational Flutter compatibility/style messages remain.
- Six Drift and sync-adapter tests passed using actual SQLite and scripted HTTP responses. The subsequent fixes to the app shell did not alter these tests or their repository code.
- Flutter widget tests passed. The Flutter engine rendered the dashboard, task screen, notes, settings, onboarding, sign-in entry and custom logo. Screenshots contain clearly named local example content, seeded through the real database.
- A signed Android APK and end-to-end Firebase login were not verified in this environment.
