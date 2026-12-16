# Device testing and live multiplayer

## 1. Hosted authentication

Anonymous sign-ins are enabled for the CHRISMA CHRIS project. No email sender or password is needed.
The project allows 30 anonymous sign-ins per IP per hour. Friends on shared Wi-Fi can hit this together.
Keep existing sessions. Avoid repeated resets. Monitor the quota and abuse before broader distribution.

## 2. Your first player

1. Install the configured Android debug APK. A demo banner indicates a build without backend configuration.
2. After the Christmas splash, enter your full name and tap **Let's Play**. Your name is visible to group members.
3. Open **My Groups**, create or join a group, close the app and reopen it. Check that your groups and name are still there.
4. If a session is temporarily unavailable, reconnect and reopen the app. Do not reset to troubleshoot connectivity.

**Profile > Reset local identity** forgets the player on this phone after confirmation. It does not delete server data.
Uninstalling, clearing data or losing the encrypted session may permanently prevent access. Names cannot restore a player.
Install upgrades over the existing app with the same signing certificate.

## 3. Running on a real Android phone **(you)**

1. Phone: Settings → About phone → tap **Build number** 7 times → Developer options → turn on **USB debugging**.
2. Connect by USB and accept the "Allow USB debugging" prompt. **Close the emulator** first, so that only one device is
   connected and `adb install` knows where to install.
3. Tell Claude "phone connected". Claude queues `devices` → `install-debug` → `launch` on the build runner. The debug
   APK is debug-signed: fine for testing, never presented as a release.
4. Android 13+: allow notifications when the app asks (needed only once Firebase push is set up, section 5).

## 4. Live multiplayer test (3–5 consenting people) **(you + friends)**

Use real people who agreed to take part. Automated tests use fictional players only.

| Step | Who | Expected result | Evidence Claude records |
|---|---|---|---|
| 1 | You: **Create group** → schedule starting in ~15 min, **Hours per round = 1** (the minimum), 2–3 rounds, Grand Reveal right after the last round | Lobby shows an invitation code | group row exists, status `scheduled` |
| 2 | Friends: install the APK, enter a name and tap **Let's Play**, **Join a group** with the code | Lobby list grows; approval requests appear if approval is on | members count |
| 3 | Start time passes (nobody needs to be online) | Everyone sees **New round** → secret name → Chris Child | `rounds.status=active`, one assignment per player |
| 4 | Each Chris sends a task; child accepts, submits proof (text/photo), Chris approves | Points appear for the child only after approval | ledger rows = approvals |
| 5 | Chat both ways in a pair conversation; try **Report** on one message | Messages arrive live; the organizer sees the report without the author's name | report row, no author id exposed |
| 6 | Each child makes a guess | "Sealed" result; no hint of right or wrong | guesses `is_correct` null until reveal |
| 7 | Privacy check: a friend tries to find out their Chris any way they can | Impossible before a reveal | (already proven by automated tests; note anything odd) |
| 8 | Round boundary passes | Round 2 starts for everyone at the same moment; round 1 chats read-only | scheduler log |
| 9 | Grand Reveal time | Reveal countdown → identities → final results; scores match | leaderboard = ledger totals |
| 10 | Afterwards: decide whether to keep the group as history or delete it | — | — |

Claude watches only through read-only SQL and app logs. It does not create users or groups in production itself.

## 5. Push notifications (Firebase, free Spark plan) **(you)**

The `send-push` function is **deployed** (2026-12-16). Until its secrets exist it refuses every call (`403`), and
notifications stay in the in-app inbox.

1. <https://console.firebase.google.com> → **Add project** (Spark/free; Google Analytics not needed) → **Add app →
   Android** → package name `com.chrismachris.game` → register. You do **not** need to download `google-services.json`.
2. Project settings → *General* → your Android app: send Claude these four **client values** (not secret; they ship in
   the app): Web API key, App ID, Sender ID, Project ID. Claude puts them in `app/env/dev.json` (git-ignored).
3. Project settings → *Service accounts* → **Generate new private key** → a JSON file downloads. **This is a secret.**
   Do not send it to Claude.
4. Supabase Dashboard → **Edge Functions → Secrets** → add two secrets:
   - `FIREBASE_SERVICE_ACCOUNT` = paste the **whole JSON file content**.
   - `PUSH_DISPATCH_SECRET` = a long random string you make up (for example from a password manager). Keep it for step 5.
5. Supabase Dashboard → **SQL Editor** → run, replacing the placeholder with the same random string:
   ```sql
   select vault.create_secret('https://jloqyxwakocmpkybxkjk.supabase.co', 'project_url');
   select vault.create_secret('<the same random string as PUSH_DISPATCH_SECRET>', 'push_dispatch_secret');
   ```
   Then run the contents of `supabase/deploy/schedule_push.sql` (it calls `send-push` every minute through `pg_net`).
   If the editor says `pg_net` is missing: Database → Extensions → enable **pg_net**.
6. Tell Claude "push configured". Claude rebuilds with the Firebase client values and verifies delivery on the emulator
   (Google Play image) or your phone. Push is only called "verified" after a notification has actually arrived on a device.

What a push contains: a generic title and text plus an in-app route. Never secret names, never who anyone's Chris is,
never guess results (enforced in SQL and tested).

## 6. Account deletion

The `delete-account` function is **deployed** (2026-12-16). It verifies the caller's session itself, then:
- anonymises the profile (name → "Former player", avatar and devices removed), and refuses while you organise an
  unfinished game;
- deletes the login completely if you never played, or scrubs it (email replaced, banned) if you appear in other
  people's finished games, so their results stay correct.

It uses only keys the Supabase runtime injects; no secret is needed. It will be tested from the app (Settings → Delete my
account) with a throw-away account you create on the device, never with fake rows inserted into production.
