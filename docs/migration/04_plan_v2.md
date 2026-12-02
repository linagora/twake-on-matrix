# Migration plan v2 — finishing the migration

> **Status**: Draft
> **Last updated**: 2026-10-20
> **Rules**: [ADR 0037](../adr/0037-riverpod-migration-rules.md)
> **Progress**: [MIGRATION_STATUS.md](../../MIGRATION_STATUS.md)

This plan replaces the phases and the timeline of
[01_migration_plan.md](./01_migration_plan.md). Its conventions (§6) still
apply where ADR 0037 does not change them.

## What changes

v1 rewrote each module through every layer, in a fixed order, by one part-time
developer: 6 to 10 months. v2 splits the work:

- **Mechanical rewrites** (one pattern over many files) are done by agents in
  bulk: `Matrix.of(context).client`.
- **Module migrations** (use cases, controllers, states, and the module's
  `getIt` lookups) stay one module per pull request, behind Patrol scenarios
  written first.
- **A CI ratchet** stops legacy code from growing, so the remaining work only
  shrinks.

Every pull request is written by an agent, reviewed by the `zeus` and
`migration-reviewer` agents, and approved by one person.

## Step 0 — Rules and guardrails

- [x] ADR 0037 accepted
- [x] `scripts/migration_status.sh` and the `Riverpod migration` workflow
- [x] `MIGRATION_STATUS.md`
- [x] `migration-reviewer` agent and `migrate-module` skill in `.claude/`
- [x] Riverpod 3.4 and `riverpod_lint` 3.1, which checks the rules of
      [Riverpod's DO/DON'T][do-dont], in their own pull request (#3490)
- [x] Fix its findings on existing code (on Riverpod 3.0: public notifier
      getters, a scoped override without dependencies), then run it in CI
      (#3493)

## Step 1 — The Matrix client in Riverpod

- [x] Contacts migration (#3459) merged; it brings `activeMatrixClientProvider`
- [x] The app's `ProviderContainer`, created in `main` with automatic retry
      off ([Automatic retry][retry]) and given to the tree with
      `UncontrolledProviderScope`
- [x] `matrixClientProvider`: the active, non-null `Client` for screens
      behind login, read from `activeMatrixClientProvider`, which
      `MatrixState` feeds until the account state moves to Riverpod
      (#3466–#3476). Step 1 does not wait for those pull requests
      (ADR 0037 §3, §4 Q1)
- [x] Patrol scenario: log in, add a second account, switch, log out

## Step 2 — Mechanical sweep

One pull request per area, one pattern each, areas that nobody is changing.
The sweep covers `lib/pages`, `lib/widgets` and `lib/presentation`, where a
`ref` is at hand:

| Area | `Matrix.of` / `Matrix.read` |
|---|---:|
| `pages/settings_dashboard` | 53 |
| `pages/chat` | 37 |
| `pages/chat_list` | 24 |
| `presentation/mixins` | 13 |
| Other `pages/`, `widgets/`, `presentation/` | 155 |

The 6 `Matrix.of` / `Matrix.read` calls in `lib/utils` and `lib/config` move
with their module in Step 3. `getIt` is not swept: it goes module by module
(ADR 0037 §3).

- `Matrix.of(context).client` → `ref.watch(matrixClientProvider)` in
  `build()`, `ref.read(matrixClientProvider)` in callbacks and `initState`
- A `MatrixState` member that one screen sets and reads → local to that
  screen
- Rename the existing `ViewModel`s to `Controller`s

Measured on 2026-10-20 with `scripts/migration_status.sh`'s patterns; the
totals are in `MIGRATION_STATUS.md`.

## Step 3 — Module migrations

For each module:

1. Patrol scenarios (mobile) for its flows, merged first.
2. Interactors → `Future<T>` use cases with typed exceptions, in
   `lib/domain/<feature>/usecases/`.
3. Its dependencies get native providers; its `getIt` lookups go. A bridge
   only for a singleton whose state legacy code shares (ADR 0037 §3).
4. Controller + `@freezed` state; the screen becomes a Consumer widget.
5. Delete its `app_state/` files, mixins and GetIt registrations.
6. The `MatrixState` members it produces (`authUrl` and `loginType` with
   login, `showToMBootstrap` with bootstrap, `shareContent` with share…) move
   with it: its controller computes them, or a provider derives them. No
   new push from `MatrixState` into a provider (ADR 0037 §3).

| Wave | Modules |
|---|---|
| 1 | app_grid, capabilities, preview_url, settings, reactions |
| 2 | invitation, recovery, user_info, search, device_settings |
| 3 | chat_draft (#3392), new_group, new_private_chat, forward |
| 4 | room (messages, members, media, settings), chat, chat_list |

## Step 4 — Removing the legacy

- [ ] Client creation, the choice of the active account and login move to
      `keepAlive` providers; `matrixClientProvider` reads the active account
      directly and `activeMatrixClientProvider` goes, so no widget
      initializes a provider any more
      ([DO/DON'T: avoid initializing providers in a widget][do-dont])
- [ ] The `Matrix` widget is deleted
- [ ] The `getIt` lookups outside any module (shared widgets, `lib/utils`)
      get native providers
- [ ] `get_it`, `dartz` and `lib/domain/app_state/` are deleted
- [ ] Full Patrol run (mobile) before the next release

## Risks

- **Flaky end-to-end tests**: a red suite nobody trusts is no safety net. The
  unread scenarios and the Android nightly are fixed during Step 0–1.
- **Conflicts with feature work**: the sweep skips areas with open pull
  requests and announces each area before it starts.
- **Room and chat**: smaller pull requests there, even if slower.
- **Paused listeners**: Riverpod 3 pauses the listeners of hidden widgets
  ([Listeners inside widgets that are not visible are now paused][pause]).
  Unread badges and the chat list are checked with the screen hidden.
- **Review throughput**: about 40 pull requests; one approval a day keeps the
  pace.

## References

- [What's new in Riverpod 3.0](https://riverpod.dev/docs/whats_new)
- [Riverpod — DO/DON'T][do-dont]
- [Riverpod — About code generation](https://riverpod.dev/docs/concepts/about_code_generation)

[do-dont]: https://riverpod.dev/docs/root/do_dont
[retry]: https://riverpod.dev/docs/whats_new#automatic-retry
[pause]: https://riverpod.dev/docs/whats_new#listeners-inside-widgets-that-are-not-visible-are-now-paused
