# Device testing, first registration and live multiplayer test

Project: Supabase `chrisma-chris` (ref `jloqyxwakocmpkybxkjk`, Mumbai). App id `com.chrismachris.game`.
Nothing here needs a paid service. Steps marked **(you)** need your Supabase dashboard login or your phone.
Claude never sees passwords, service keys or secrets.

---

## 1. One-time dashboard settings **(you, about 3 minutes)**

1. **Redirect URL for email links.** Supabase Dashboard → project *chrisma-chris* → **Authentication → URL Configuration**
   → *Redirect URLs* → **Add URL** → `com.chrismachris.game://auth-callback` → Save.
   This lets the "confirm your email" and "reset password" links return to the app. The app build that contains this
   link handler is the one after job 007.
2. **Who can receive sign-up emails.** Supabase's built-in email sender only delivers to members of your Supabase
   organization and is heavily rate-limited (a few emails per hour). So:
   - **Your own first account:** works as it is, if you sign up with the email address you use for Supabase.
   - **Friends in a live test:** pick one option (both free):
     - **A (simplest for a test):** Authentication → *Sign In / Providers* → *Email* → turn **off** "Confirm email"
       for the test period, then turn it back on afterwards. Trade-off: unverified addresses can sign up while it is off.
     - **B (recommended before real use):** connect a free custom SMTP sender (for example a free transactional-email
       plan) under Authentication → *Emails* → *SMTP Settings*. You enter the SMTP password in the dashboard yourself.
   Tell Claude which option you chose. Claude will not change Auth settings for you.

## 2. Your first account registration **(you)**

Use the debug app built from `app/env/dev.json`. That file points to the hosted project with the publishable key only;
in demo mode the app shows a "Demo data" strip, and the real-backend app does not.

1. Open **CHRISMA CHRIS** on the emulator (or your phone, see section 3). Wait for the splash → **Create account**.
2. Enter your **full name** (shown to friends on leaderboards) and the **email you use for Supabase**. Choose a new
   password of at least 8 characters (not reused), type it twice, tick **"I agree to keep tasks kind, safe and free"**,
   then tap **Create account**.
3. The app says to confirm your email. Open the email "Confirm your signup" and tap the link.
   - On the phone or emulator where the app is installed, the link reopens the app and signs you in.
   - If you open it on your PC, the email is still confirmed. The browser may then show an error page for the app
     link, which is expected. Go back to the app → **I already have an account** → log in.
4. You land on **My Groups** with "No groups yet". That is the expected first screen.
5. Reply to Claude **"registered"**. Claude will then run read-only checks on the hosted database (one profile row
   exists, your email is not readable by other users, no test data) and record the result in TEST_RESULTS.md.
   Claude will not read or print your email address.

Forgot your password? Login → enter the email → **Forgot password?** → open the email link on the device with the app →
**Choose a new password**.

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
| 2 | Friends: install the APK, register (section 1 option A or B), **Join a group** with the code | Lobby list grows; approval requests appear if approval is on | members count |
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
