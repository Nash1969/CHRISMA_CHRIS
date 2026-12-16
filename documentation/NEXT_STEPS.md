# Next steps

1. **Owner:** wake the PC / reconnect the Claude desktop app (it dropped off at about 10:50 IST). Job 007 is queued on it.
2. Claude: read job 007 (analyze, regenerated goldens, tests, screenshots), inspect the goldens and the new captures,
   then queue job 008 (auth deep link + responsive/text-scale matrix).
3. Claude: port the remaining screens to the Figma specs in batches (Groups 05–08 → Round 09–14 → Tasks 15–22 → Chat 23–25 →
   Guess 26–28 → Scores 29–33 → Reveal 34–36 → Admin 37–41 → Account 42–44 → states), each batch verified by screenshots.
4. **Owner (3 min):** Supabase Auth → URL Configuration → add redirect `com.chrismachris.game://auth-callback`;
   choose how friends confirm email (DEVICE_AND_LIVE_TEST_GUIDE §1).
5. **Owner:** first registration in the app (guide §2), then reply "registered".
6. **Owner:** decide D-11 (removed players' access to history).
7. **Owner (optional):** Firebase setup (guide §5); push is verified only after a notification arrives on a device.
8. **Owner + friends:** live multiplayer test (guide §4).
9. **Owner:** keystore + release build scripts → signed `CHRISMA_CHRIS_v1.0.0.apk` + SHA-256; then final packages and report.
