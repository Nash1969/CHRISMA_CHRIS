# CHRISMA CHRIS

A secret "Christmas Chris" game for college friends: each round you secretly cheer up a classmate with kind challenges
under a secret name, try to guess who your own Chris is, and everything is revealed at the Grand Reveal.

- `app/`: Android app (Flutter). Run in debug with fictional demo data: `cd app && flutter run`.
  Connect a real backend: copy `app/env/dev.example.json` to `app/env/dev.json`, fill in the Supabase URL and **anon** key,
  then `flutter run --dart-define-from-file=env/dev.json`.
- `supabase/`: database migrations, game engine, Row Level Security, Edge Functions and tests.
- `design/`: Phase 1 design system and the original, unchanged Phase 1 packages.
- `documentation/`: user, organizer, developer, deployment, installation and security guides, plus project records.
- `scripts/`: token generator, asset checker, environment check and the local build runner.

Start with `CLAUDE.md` and `PROJECT_STATUS.md`.
