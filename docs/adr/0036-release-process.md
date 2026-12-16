# 36. Release Process

Date: 2026-04-22

## Status

Accepted

## Context

The project ships to multiple platforms (Android Play Store internal track, iOS TestFlight, Docker Hub). A reproducible, documented release process is needed so any team member can cut a release consistently.

## Decision

### 1. Ensure main branch is ready

All feature/fix commits that are intended for the release must be merged into `main` before starting the release process. No half-merged PRs or WIP commits should be present.

### 2. Pull translations from Weblate

Weblate pushes translation commits to the `l10n` branch. Merge the latest
translations into `main` by following the sync workflow documented in
[`docs/l10n_weblate_workflow.md`](../l10n_weblate_workflow.md) (rebase `l10n`
on `main`, trigger the Weblate update, open a PR from `l10n` into `main`).
Confirm that PR is merged before continuing to the next step.

### 3. Update CHANGELOG.md

Follow the format already established in the file:

```text
## [x.y.z] - YYYY-MM-DD
### Added
- TW-XXXX: Short description, < 80 chars per line

### Changed
- TW-XXXX: Short description, < 80 chars per line

### Fixed
- TW-XXXX: Short description, < 80 chars per line
```

Rules:
- Group all commits that share the same ticket ID (`TW-XXXX`) into **one** line item.
- Lines must be ≤ 80 characters. Wrap onto a second line only if absolutely necessary; never more than 2 lines per item.
- Weblate translations → single entry under `### Added`: `Translated using Weblate (…languages…)`
- Commits without a ticket ID use a short imperative phrase (same ≤ 80 chars, ≤ 2 lines rule).

### 4. Bump version

Edit **`pubspec.yaml`** — `version: x.y.z+2330`:
- `x.y.z` matches the new release tag.
- Fixes only bump `z`, a feature bumps `y`, a breaking change bumps `x`
  (checked by `scripts/ci/check-semver-bump.sh`). A new `y` or `x` blocks the
  older installs until they are updated (D61).
- `2330` (the integer after `+`) is managed by CI/CD. Don't touch it.


Then commit **only** the version bump and the CHANGELOG update together in a dedicated commit:

```bash
git add CHANGELOG.md pubspec.yaml
git commit -m "chore: bump version to vx.y.z"
```

### 5. Create and push the tag

Tag format: `vMAJOR.MINOR.PATCH` (stable) or `vMAJOR.MINOR.PATCH-rcNN` (release candidate).

Examples: `v2.21.7`, `v2.21.7-rc01`

```bash
git tag vx.y.z
git push origin main                   # stable
# or: git tag vx.y.z-rcNN              # release candidate
git push origin refs/tags/vx.y.z       # stable
# or: git push origin refs/tags/vx.y.z-rcNN
```

Pushing a tag that matches `v*.*.*` triggers **both** automated workflows (see §6).

### 6. Automated CI/CD workflows triggered by the tag

| Workflow file | Trigger | What it does |
|---|---|---|
| `.github/workflows/release.yaml` | `push: tags: v*.*.*` | Builds signed Android APK + AAB → Play Store internal track; builds iOS IPA → TestFlight; creates GitHub Release with artifacts and SHA256 checksums |

The `release.yaml` job runs mobile builds in parallel (Android on `ubuntu-latest`, iOS on `macos-26`) and creates the GitHub Release only after both succeed.

### 7. Post-release deployment

Once CI is green:

| Platform | Action |
|---|---|
| **TestFlight** | Auto-uploaded by Fastlane in `release.yaml`; promote to App Store via App Store Connect |
| **Play Store** | Uploaded to internal track by Fastlane; promote to alpha/beta/production in Play Console |
| **Docker / GHCR** | Image tagged with `vx.y.z` and `release` is ready; update deployment manifests / Helm values to the new tag |

### 8. Nightly builds

`.github/workflows/nightly.yaml` runs every day around 01:00 UTC (or manually,
on `main`). If `HEAD` has no nightly tag yet, it creates
`vX.Y.Z-nightly.<UTC stamp>` and dispatches `release.yaml` on it: TestFlight
and Play Store internal track only, no GitHub Release, no macOS. `X.Y.Z` is the
highest of: the next patch of each stable tag, and the version of each rc tag
that has no stable tag yet (during an rc period, nightlies carry the rc
version). The version name is `X.Y.Z`.

- Exclude nightly tags from `git describe`: `--exclude '*-nightly*'`.
- If the dispatched release fails, re-run its failed jobs: the next nightly
  skips a commit that is already tagged. If it was accepted but never started,
  run `gh workflow run release.yaml --ref <nightly tag>`. If the dispatch
  itself failed, `nightly.yaml` already deleted the tag: run `Nightly` again.
- `release.yaml` runs one release at a time: a release pushed during a nightly
  starts after it.
- Nightlies share the Play internal track and the TestFlight groups with the
  releases (D50). Before promoting, pick the build of the release tag by its
  version and build number: the latest one may be a nightly.
- A nightly that reached a store gets a release note like any other build (D36),
  started by the schedule or by hand. The `release_note` job of `release.yaml`
  posts it, as a Matrix account made for that room alone (D63).

## Consequences

- Every release has a single source of truth: the git tag.
- CHANGELOG entries are human-readable and ticket-traceable.
- Translations are always included before tagging, eliminating separate "translation release" tags.
- The version bump commit is isolated, making rollbacks and bisect easy.
- No manual upload steps are needed for mobile stores or Docker; CI handles everything after the tag is pushed.
