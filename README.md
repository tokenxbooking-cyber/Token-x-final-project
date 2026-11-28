# TOKEN-X

Token-based queue management, provider discovery, and service booking platform (`mobile` Flutter app + `admin-web` Next.js dashboard + `database` PostgreSQL/Supabase schema).

## Environment Setup (Required Before Running or Building)

Secrets and API keys are **never committed** to Git. Configure `.env.local` locally at the repository root:

```bash
cp .env.example .env.local
```

Fill in `.env.local` with your Supabase/InsForge URL & keys, Mapbox token, WasenderAPI key, and Firebase config.

## Running & Building the Flutter App

From `mobile/`:

```powershell
# Run tests
flutter test

# Run app locally with compile-time config from ../.env.local
.\scripts\run_app.ps1

# Build split-per-abi release APKs and update ..\Token X.apk
.\scripts\build_apk.ps1
```

Or pass the env file directly to any Flutter CLI command:

```bash
cd mobile
flutter build apk --split-per-abi --dart-define-from-file=../.env.local
```

## Architecture Highlights

- **Crash Shield (`mobile/lib/services/crash_shield_service.dart`)**: Wraps cold boot in `runZonedGuarded`, hooks `FlutterError.onError` / `PlatformDispatcher.instance.onError`, isolates startup SDK initializations with bounded timeouts (`runSafeInit`), redacts PII/secrets before persisting diagnostics, and replaces unhandled widget build failures with `ConsumerSafeErrorView` / `OfflineErrorView`.
- **Read-Through Local Backup Cache (`mobile/lib/services/local_backup_service.dart`)**: Caches provider lists, profiles, and bookings on disk and transparently serves verified backups when offline or timed out (`BackupStatusBanner`).
- **Map & Registered Provider Discovery (`mobile/lib/services/map_config.dart`, `mobile/lib/screens/provider_map_screen.dart`)**: Renders category-colored provider markers separately from the user's live GPS location (`#0052CC`) with live registered-provider search suggestions.

## Git Workflow

- `main`: Protected, tested baseline ready for release builds.
- `dev`: Integration branch for upcoming features before merging to `main`.
- `feature/*` / `fix/*`: Short-lived topic branches branched from `dev` (or `main`), merged via PR after `flutter analyze` & `flutter test` pass.
- Release tags follow `v<versionName>+<versionCode>` matching `mobile/pubspec.yaml` (e.g., `v1.0.3+4`).
