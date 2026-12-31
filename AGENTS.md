# Twake Chat mobile

Instructions for coding agents. The skills of `.claude/skills/` hold the details.

## Code over instructions

When this file, a skill or `DECISION.md` and the existing code disagree,
follow the conventions in the code, and point out each mismatch in your final
reply. Engineering rules: [GUIDELINES.md](https://github.com/linagora/twake-flutter-guidelines/blob/main/GUIDELINES.md).
Product decisions: grep `DECISION.md` for the area you touch.

## Checks

- Locally, use the Flutter version of `.fvmrc`: `fvm flutter`, `fvm dart`.
- `*.g.dart` and `*.mocks.dart` are not in git. When they are missing or stale, run `fvm dart run build_runner build --delete-conflicting-outputs`, never with `--build-filter`.
- While you work, run the tests of what you changed, once: `fvm flutter test <file>`. At the end, run `fvm flutter test` once.
- The pre-commit hook (`scripts/pre-commit`) analyzes the whole tree and checks the format of `lib` and `test`: do not run both again by hand before a commit.
- Do not re-run a green check, benchmark, or compare old and new unless asked. Check as much as needed for a bug that is hard to reproduce, a migration, encryption, sync or push notifications.
- Other work worth doing goes in your final reply, not in the diff.

## Releases

- Every build that reaches a store (TestFlight for iOS or macOS, Play Store) is announced in [`#twake-chat-mobile-release-notes:linagora.com`](https://chat-ng.linagora.com/rooms/%23twake-chat-mobile-release-notes%3Alinagora.com). This covers a tag pushed for `release.yaml`, a nightly started by `nightly.yaml` and a run of `macos-testflight.yaml` started by hand, a rebuild or a CI test included. Draft the note with the `twake-mobile-release` skill and hand it to the person who deployed. Until it is posted, the deploy is not finished.
- Never move or push again a release tag that already built: cut the next version (`2.28.0` → `2.28.1`) with the `release` skill. A moved tag ships new code under a version the testers already have, and its note is wrong.
