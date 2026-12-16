# CHRISMA CHRIS

CHRISMA CHRIS is a private Android game for groups of friends. Each round assigns everyone a person to surprise with a kind task. Players exchange messages under secret names, submit evidence, guess their giver and discover the full pairings at the Grand Reveal.

## Gameplay

- Register with email, create a group or request to join with an invite.
- Follow scheduled rounds, assign tasks, review submissions and revisit earlier conversations.
- Earn 10 points per completed task and 5 per correct guess. New groups enable the leaderboard and one guess per round.
- Organizers manage participants, rounds and moderation. They play under the same identity restrictions as everyone else.

## Architecture

The Flutter Android client in [app](app) uses Riverpod and GoRouter. Supabase Auth manages sessions. Postgres functions enforce assignments, permissions, scores and deadlines. Scheduled jobs advance rounds. Row-level security protects data, and hidden pairings stay on the server until an allowed reveal.

[Supabase](supabase) contains ordered migrations, tests and the send-push and delete-account Edge Functions. [Design](design) holds approved Phase 1 packages and tokens. See the [API contract](documentation/API_CONTRACT.md), [security requirements](documentation/SECURITY_REQUIREMENTS.md) and [decision register](documentation/DECISION_REGISTER.md).

## Install the debug MVP

Download CHRISMA_CHRIS_v1.0.0_MVP.apk from the private GitHub release tagged v1.0.0-mvp. This debug build is for private testing only and lacks production signing. Use Android 8.0 (API 26) or newer. With one authorized Android device connected, run this from the download directory.

```powershell
adb install -r .\CHRISMA_CHRIS_v1.0.0_MVP.apk
```

Open CHRISMA CHRIS and confirm your email after registration. See the [live testing guide](documentation/DEVICE_AND_LIVE_TEST_GUIDE.md) for multiplayer checks.

## Run from source

Use Flutter 3.27 or newer with compatible Dart and Android tooling, Android SDK 36 and a device or emulator. Check the toolchain with flutter doctor.

```powershell
git clone https://github.com/Nash1969/CHRISMA_CHRIS.git
cd CHRISMA_CHRIS\app
flutter pub get
flutter run
```

With no backend defines the debug app runs fictional demo data. Release builds require backend configuration.

## Configure Supabase

Use an authorized Supabase project with the migrations in [supabase/migrations](supabase/migrations) applied in order. For a separate development backend, configure email authentication and allow the redirect URI `com.chrismachris.game://auth-callback`. Keep RLS enabled. See the [database schema](documentation/DATABASE_SCHEMA.md).

From the app directory, create the local config once.

```powershell
if (!(Test-Path env/dev.json)) { Copy-Item env/dev.example.json env/dev.json }
```

Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in the ignored file. Use only public client values. The root [.env.example](.env.example) lists optional public identifiers. Keep service-role keys, database credentials, Firebase service accounts and signing material outside the repository and client. Configure server secrets through Supabase.

## Test and build

Run these commands from the app directory.

```powershell
flutter analyze --no-fatal-infos
flutter test --timeout 45s
flutter run --dart-define-from-file=env/dev.json
flutter build apk --debug --dart-define-from-file=env/dev.json
```

The debug APK is generated at `app/build/app/outputs/flutter-apk/app-debug.apk`. Distribute binaries through private release assets. Production signing remains with the owner.

Review [AGENTS.md](AGENTS.md), [CLAUDE.md](CLAUDE.md), [project status](PROJECT_STATUS.md) and [test results](documentation/TEST_RESULTS.md) before contributing.
