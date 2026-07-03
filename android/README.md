# Seqra Android

Seqra Android is a native Kotlin + Jetpack Compose client. It is not a Swift conversion; the iOS app is used only as the product and LAN sync protocol reference.

## Phase 1 Scope

- Save desktop IP / port as a LAN server URL.
- Test the existing desktop `/health` endpoint.
- Pull tasks from `/api/v1/tasks?includeDeleted=1`.
- Push local pending tasks to `/api/v1/sync/push`.
- Show sync success / failure state in Settings.

No cloud sync, account system, or web client is introduced.

## Open in Android Studio

Open this `android/` directory as a standalone Gradle project, then run the `app` configuration on an Android device or emulator that can reach the Mac LAN IP.

The manifest enables cleartext HTTP because the current Seqra LAN server uses local HTTP.
