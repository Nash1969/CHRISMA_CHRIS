<div align="center">

<img src="documentation/media/christmas.png" width="100%" alt="CHRISMA CHRIS — Who’s behind the mask?">

**A Christmas guessing game for friends**

[**Install on iPhone or play online**](https://nash1969.github.io/CHRISMA_CHRIS_Downloads/) &nbsp; · &nbsp; [**Download the Android APK ↓**](https://github.com/Nash1969/CHRISMA_CHRIS_Downloads/releases/download/v1.0.5/CHRISMA_CHRIS_v1.0.5.apk) &nbsp; · &nbsp; [Release notes](https://github.com/Nash1969/CHRISMA_CHRIS_Downloads/releases/tag/v1.0.5) &nbsp; · &nbsp; [Screenshots](#inside-the-game) &nbsp; · &nbsp; [How to play](#how-to-play) &nbsp; · &nbsp; [Developer guide](#developer-guide)

Android 8.0+ &nbsp; · &nbsp; v1.0.5 &nbsp; · &nbsp; 180 MB &nbsp; · &nbsp; Debug build for testing

</div>

---

Every round, you get a secret name and a friend to surprise. Give them a challenge, exchange anonymous messages and look for clues about the friend setting **your** tasks. Can you work out who they are before the Grand Reveal?

## Inside the game

Captured in the Android app with fictional demo players. Tap a screenshot for a closer look.

| **Secret identity** | **Round tasks** | **Anonymous chat** |
| :---: | :---: | :---: |
| [![Secret identity in CHRISMA CHRIS](documentation/media/10-secret-identity-allocation.png)](documentation/media/10-secret-identity-allocation.png) | [![Round tasks in CHRISMA CHRIS](documentation/media/15-received-tasks.png)](documentation/media/15-received-tasks.png) | [![Anonymous chat in CHRISMA CHRIS](documentation/media/24-active-anonymous-conversation.png)](documentation/media/24-active-anonymous-conversation.png) |
| Discover your alias | View your tasks | Trade clues |

| **Guess Who** | **Leaderboard** | **Grand Reveal** |
| :---: | :---: | :---: |
| [![Guess Who in CHRISMA CHRIS](documentation/media/26-guess-your-chris-mom-dad.png)](documentation/media/26-guess-your-chris-mom-dad.png) | [![Leaderboard in CHRISMA CHRIS](documentation/media/29-leaderboard.png)](documentation/media/29-leaderboard.png) | [![Grand Reveal in CHRISMA CHRIS](documentation/media/34-grand-reveal-countdown.png)](documentation/media/34-grand-reveal-countdown.png) |
| Seal your guess | Follow the scores | Count down together |

## Join your friends

### Install on iPhone or iPad

1. Open [CHRISMA CHRIS in Safari](https://nash1969.github.io/CHRISMA_CHRIS_Downloads/).
2. Tap **Share** and choose **Add to Home Screen**. If needed, tap **Edit Actions** to add that option.
3. Turn on **Open as Web App** if shown, then tap **Add**.
4. Launch the Christmas mask icon **before entering your name**. Tap **Let’s Play**, then **Join** with the same invitation code as Android friends.

**Already playing in Safari?** The Home Screen app may have a separate identity. If it asks for your name again, return to the original Safari tab to keep playing. Keep your website data and use the same icon or browser each time. Entering the same name cannot restore a game. Multiplayer requires internet access.

**Android APK**

<a href="https://github.com/Nash1969/CHRISMA_CHRIS_Downloads/releases/download/v1.0.5/CHRISMA_CHRIS_v1.0.5.apk"><img align="right" src="documentation/media/android-qr.png" width="172" alt="Scan to download the v1.0.5 Android APK"></a>

1. **Download** the [APK](https://github.com/Nash1969/CHRISMA_CHRIS_Downloads/releases/download/v1.0.5/CHRISMA_CHRIS_v1.0.5.apk) on your phone or scan the QR code.
2. **Install** the APK. Already playing? Choose **Update**.
3. **Enter your name** and tap **Let’s Play**.
4. **Join** with your friend’s invite code or tap **Create** to host a game.

Free to play. No email, password or GitHub account required.

<br clear="right">

> [!IMPORTANT]
> **Keep your app data.** Your player identity lives on this phone. Uninstalling, clearing storage or resetting your identity can permanently lock you out of your games. Entering the same name won’t restore them.

## How to play

**Joining after the game starts**

Open **Admin > Participants** and copy the invitation code. If an older game has no valid code, tap **Create invitation code**. Your friend enters the code in **Join a group** and taps **Request to join**. Approve them in **Participants**. The group appears in their **My Groups** when the next round starts, with zero points. Joining closes when the final round begins.

| Round | Your move |
| :--- | :--- |
| 🎭 **Meet your match** | Get a fresh alias and a friend to surprise. Even the organizer can’t see the hidden pairings. |
| 💌 **Send a challenge** | Assign a task, chat under your alias and submit evidence for your own task. |
| 🔐 **Seal your guess** | Pick the friend you think is behind the messages. Your guess locks in until the reveal. |
| 🏆 **Grand Reveal** | Discover who was behind each secret name and check the final standings. |

**Default scoring** &nbsp; · &nbsp; 10 points per approved task &nbsp; · &nbsp; 5 per correct guess &nbsp; · &nbsp; 1 guess per round

<details>
<summary><strong>Hosting a game? Find group settings before the first round</strong></summary>

Open your group and tap **Group settings** in the waiting lobby. You can do this even if you are the only player. Once the game starts, use **Admin → Group settings**.

Only the owner can use **Danger Zone → Delete Group**. Typing `DELETE` and confirming permanently removes the group and its game history for everyone. Other groups and player accounts stay intact.

</details>

<details>
<summary><strong>Verify the Android download</strong></summary>

The v1.0.5+6 APK is debug-signed for testing. Compare the SHA-256 of `CHRISMA_CHRIS_v1.0.5.apk` with this value.

```text
a1764d6fb8db9350d25e1d1270d1c2b272b15294ecaa2021a243f1746f31b950
```

</details>

---

## Developer guide

[Architecture](#architecture) · [Local setup](#local-setup) · [Test and build](#test-and-build) · [Changelog](CHANGELOG.md) · [Test results](documentation/TEST_RESULTS.md)

### Architecture

| Layer | Responsibility |
| :--- | :--- |
| [Flutter client](app/lib) | Riverpod manages state, GoRouter handles navigation and Android encrypted storage keeps the anonymous session. |
| [Supabase](supabase/migrations) | Auth assigns each player a UUID. PostgreSQL enforces permissions, pairings, scores and deadlines through RPCs and row-level security. |
| [Edge Functions](supabase/functions) | Server-side workers handle push notifications, account deletion and evidence cleanup. |
| [Design system](design) | Approved artwork, source packages and design tokens for the Christmas theme. |

### Local setup

Use Flutter 3.27 or newer with compatible Dart tooling, Android SDK 36 and an Android device or emulator. Run `flutter doctor` to check your setup.

```powershell
git clone https://github.com/Nash1969/CHRISMA_CHRIS.git
cd CHRISMA_CHRIS\app
flutter pub get
flutter run
```

Without backend configuration, debug builds use fictional demo players. Release builds require a configured backend.

<details>
<summary><strong>Connect a development Supabase project</strong></summary>

1. Enable anonymous sign-ins under **Authentication → Sign In / Providers**. Keep RLS enabled.
2. Set the cleanup endpoint to your project in migration `20261216001300` before applying the [ordered migrations](supabase/migrations) through `20261217000100`.
3. Deploy `cleanup-deleted-groups` with single-use ticket authentication.
4. From the app directory, create the ignored local configuration file.

```powershell
if (!(Test-Path env/dev.json)) { Copy-Item env/dev.example.json env/dev.json }
```

Set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. See [.env.example](.env.example) for optional public identifiers. Keep service-role keys, database credentials, Firebase service accounts and signing material out of the repository and APK.

</details>

<details>
<summary><strong>Group deletion and evidence cleanup</strong></summary>

Deletion revokes group access immediately and preserves security audit records. Connected clients check access on resume and every 20 seconds. Offline clients must reconnect.

Every 15 minutes, pg_cron checks for evidence under deleted group IDs. When files are eligible, pg_net sends a five-minute single-use ticket to the worker. The database selects up to 100 paths per run. The worker removes them through the Storage API. Failed batches remain eligible for retry. Monitor cron history and function responses.

</details>

### Test and build

Run from the app directory with your local configuration in place.

```powershell
flutter analyze --no-fatal-infos
flutter test --timeout 45s
flutter run --dart-define-from-file=env/dev.json
flutter build apk --debug --dart-define-from-file=env/dev.json
```

The debug APK appears at `app/build/app/outputs/flutter-apk/app-debug.apk`. Keep binaries in GitHub Releases. The owner controls production signing.

To update an attached Android device from the download directory, run `adb install -r .\CHRISMA_CHRIS_v1.0.5.apk`.

### Project references

- **Backend** · [API contract](documentation/API_CONTRACT.md) · [Schema](documentation/DATABASE_SCHEMA.md) · [Security](documentation/SECURITY_REQUIREMENTS.md)
- **Gameplay** · [Decision register](documentation/DECISION_REGISTER.md) · [Live testing guide](documentation/DEVICE_AND_LIVE_TEST_GUIDE.md)
- **Contributing** · [Project status](PROJECT_STATUS.md) · [AGENTS.md](AGENTS.md) · [CLAUDE.md](CLAUDE.md)

## Browser deployment

The browser and Android clients share Supabase anonymous authentication, group RPCs and RLS. The browser uses encrypted web storage under HTTPS. Keep the GitHub Pages origin dedicated to trusted content because browser storage is shared across paths on that origin.

From the app directory run `flutter build web --release --no-web-resources-cdn --base-href /CHRISMA_CHRIS_Downloads/ --dart-define-from-file=env/dev.json`. Publish only the compiled build/web files with a .nojekyll marker on the downloads repository's gh-pages branch. Exclude maps, symbols and local configuration. Preserve the existing URL for returning players.
