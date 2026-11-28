# TOKEN-X

Token-based queue management, provider discovery, and service booking platform (`mobile` Flutter app + `admin-web` Next.js dashboard + `database` PostgreSQL/Supabase schema).

---

## Automated Updates & Google Play Store Release System

You can make code updates locally and release straight to GitHub Releases & Google Play Store in **one command**:

```powershell
# 1. Make your updates on main (or merge dev into main)
# 2. Bump version, analyze, test, commit, tag v*, and push:
.\mobile\scripts\ship.ps1 -Message "feat: describe your update" -Bump patch
```

Pushing a version tag (`v*`) automatically triggers [playstore_release.yml](.github/workflows/playstore_release.yml):
1. Checks for accidental hardcoded secrets.
2. Runs `flutter analyze` and tests.
3. Builds a signed Play Store Android App Bundle (`TokenX-playstore.aab`) + signed ARM64 APK (`TokenX-arm64-v8a.apk`) using your GitHub Repository Secrets.
4. Creates a **GitHub Release** with both artifacts attached.
5. Automatically uploads the `.aab` to **Google Play Console -> Internal testing track** (`com.tokenx.app`).
6. Consumers with the Play Store app installed automatically receive in-app update prompts via `AppUpdateService` (`in_app_update`).

---

## One-Time Play Store & GitHub Setup

### 1. Local Environment Setup
Copy `.env.example` to `.env.local` (gitignored) and populate your keys:

```bash
cp .env.example .env.local
```

### 2. Generate Your Play Store Upload Keystore (Run Once Locally)
```powershell
.\mobile\scripts\create_upload_keystore.ps1
```
Back up `mobile/android/upload-keystore.jks` safely offline (you cannot replace it on Google Play once registered) and add the printed **SHA-1 / SHA-256** fingerprints to **Firebase Console** and **Google Cloud Console** (`com.tokenx.app`).

### 3. Add GitHub Repository Secrets
In GitHub -> **Settings -> Secrets and variables -> Actions -> New repository secret**, add:

- **App Runtime Secrets** (matching `.env.local`):
  `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `WASENDER_API_KEY`, `MAPBOX_ACCESS_TOKEN`, `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_AUTH_DOMAIN`, `FIREBASE_STORAGE_BUCKET`, `FIREBASE_MEASUREMENT_ID`, `GOOGLE_WEB_CLIENT_ID`
- **Android Upload Signing Secrets**:
  `ANDROID_KEYSTORE_BASE64` (from `mobile/android/upload-keystore.base64.txt` — delete that file after pasting), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` (`upload`), `ANDROID_KEY_PASSWORD`
- **Google Play Console Auto-Deploy Secret** (optional until Play Console is ready):
  `PLAY_STORE_SERVICE_ACCOUNT_JSON` (Google Cloud Service Account JSON granted Release Manager access in Play Console -> Setup -> API access).

> **Google Play First-Upload Rule**: Google Play's API requires **one manual first `.aab` upload** inside Play Console (`Create app` -> `Internal testing` -> upload `TokenX-playstore.aab` once) before automated GitHub Actions uploads are permitted for `com.tokenx.app`.

---

## Local Development Commands

From `mobile/`:

```powershell
# Run app locally with compile-time config from ../.env.local
.\scripts\run_app.ps1

# Build split-per-abi release APKs and update ..\Token X.apk
.\scripts\build_apk.ps1

# Build signed Play Store App Bundle locally
flutter build appbundle --release --dart-define-from-file=../.env.local
```

---

## Architecture Highlights

- **Crash Shield (`mobile/lib/services/crash_shield_service.dart`)**: Wraps cold boot in `runZonedGuarded`, hooks `FlutterError.onError` / `PlatformDispatcher.instance.onError`, isolates startup SDK initializations with bounded timeouts (`runSafeInit`), redacts PII/secrets before persisting diagnostics, and replaces unhandled widget build failures with `ConsumerSafeErrorView` / `OfflineErrorView`.
- **Read-Through Local Backup Cache (`mobile/lib/services/local_backup_service.dart`)**: Caches provider lists, profiles, and bookings on disk and transparently serves verified backups when offline or timed out (`BackupStatusBanner`).
- **Play Store In-App Updates (`mobile/lib/services/app_update_service.dart`)**: Uses Play Core (`in_app_update`) cleanly with fault isolation so Play Store consumers receive flexible or immediate update prompts automatically while sideloaded/debug builds degrade silently.
- **Map & Registered Provider Discovery (`mobile/lib/services/map_config.dart`, `mobile/lib/screens/provider_map_screen.dart`)**: Renders category-colored provider markers separately from the user's live GPS location (`#0052CC`) with live registered-provider search suggestions.

## Git Branching Model

- `main`: Protected baseline used for Play Store releases and release tags (`v<versionName>+<versionCode>`).
- `dev`: Integration branch for upcoming work before merging into `main`.
- `feature/*` / `fix/*`: Topic branches branched from `dev` (or `main`), verified by CI (`flutter_ci.yml`) before merging.
