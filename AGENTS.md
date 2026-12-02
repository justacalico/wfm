WFM is a self-hosted web film manager for schools: a Rust/axum backend, a
Flutter web management UI, the FilmCraft/ScriptCraft/DeckCraft editors for
in-browser work, and FFmpeg for rendering. The source of truth is GitLab;
GitHub is a mirror that runs builds.

- Before finishing, run the GitHub `verify` job locally (`.github/workflows/build.yml`,
  job `verify`) and do not finish until it passes. That means, in order:
  `bash scripts/sync-gitlab-release-test.sh`, `cog check`,
  `flutter pub get` in the repo root and in `landing/`,
  `dart format --set-exit-if-changed lib test landing/lib landing/test`,
  `flutter analyze --no-fatal-infos` in the repo root and in `landing/`,
  `flutter test --coverage` with 100% line coverage in `coverage/lcov.info`
  (LH must equal LF, and no `DA:` line may end in `,0`),
  `flutter test` in `landing/`, `cargo test --locked` in `server/`, and
  `cargo test --locked --features postgres` in `server/` with
  `WFM_TEST_PG=postgres://wfm:wfm@localhost:5432/wfm_test` against a local
  Postgres 16 database named `wfm_test`.
- Keep 100% Dart line coverage. The coverage check above is part of `verify`.
- Golden tests live in test/golden_test.dart; regenerate with
  `flutter test --update-goldens` and commit the PNGs.
- All user-facing strings go through lib/l10n/*.arb (en, en_GB, zh, ru, ga).
  Never hardcode strings in the UI. The landing page has its own ARB set.
- Every network call is injected (Api client, UpdateChecker, ReleaseFetcher)
  so tests never hit the real network.
- Server tests: `cd server && cargo test`. Migrations are plain SQL under
  server/migrations/<dialect>/.
- filmcraft/, scriptcraft/ and deckcraft/ hold pinned upstream versions plus
  patches and a wfm.html host page each; rebuild with scripts/build-<craft>.sh.
- Commits follow Conventional Commits; `cog check` must stay clean.
- The landing page is a separate Flutter web app in landing/.
- Releases are managed by cocogitto. Never edit the version in pubspec.yaml
  by hand.
