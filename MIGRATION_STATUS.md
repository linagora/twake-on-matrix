# Riverpod migration status

Plan: [docs/migration/04_plan_v2.md](docs/migration/04_plan_v2.md) ·
Rules: [ADR 0037](docs/adr/0037-riverpod-migration-rules.md)

A pull request may not increase the first table: the `Riverpod migration`
workflow compares it with the base branch and shows both in its summary. Run
`scripts/migration_status.sh` for live numbers.

The tables below are a snapshot, refreshed with
`scripts/migration_status.sh --write` on an up-to-date `main`. A pull request
updates only the Modules table.

<!-- metrics:begin -->
_Measured on 2026-11-30 by `scripts/migration_status.sh --write`._

| Metric | Count |
|---|---:|
| `Matrix.of` / `Matrix.read` calls | 63 |
| `getIt` uses, bridges included | 249 |
| `getIt.register*` calls | 115 |
| `Stream<Either<…>>` | 44 |
| Files importing `dartz` | 101 |
| Files in `lib/domain/app_state/` | 54 |
| UI files importing `package:matrix` | 293 |

| Progress | Count |
|---|---:|
| `getIt` uses in `*.provider.dart` bridges | 7 |
| `@riverpod` providers | 292 |
| Notifier classes | 41 |
| Consumer widgets | 137 |
| `StatefulWidget`s | 89 |
<!-- metrics:end -->

## History

One row per `--write`, so the trend stays visible.

| Date | `Matrix.of` | `getIt` uses | `getIt.register*` | `Stream<Either>` | `dartz` files | `app_state` files | UI `package:matrix` | `@riverpod` providers |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 2026-10-21 | 288 | 347 | 145 | 56 | 121 | 70 | 327 | 26 |
| 2026-11-30 | 63 | 249 | 115 | 44 | 101 | 54 | 293 | 292 |
<!-- history:end -->

## Modules

| Module | Status | Pull request |
|---|---|---|
| contacts_invitation | Controller, still on legacy interactors | #3233 |
| bootstrap, verify_device | Controllers; `twakeSupported` read from Riverpod, `showToMBootstrap` still on `MatrixState` | #3292 |
| device_settings | Controller, still on `app_state` | #3389 |
| contacts | In review | #3459 |
| reactions | Use cases + native providers, GetIt removed | #3527 |
| recovery | Fetching ToM recovery words on a use case (login path covered by unit tests and a manual iOS check, no Patrol scenario with ToM); save/delete wait for their Patrol scenarios; key cache, SSSS unlock and self-verification still on interactors | #3530 |
| user_info | Contacts visibility: Controller and `Future` use cases; get user info still on its interactor. Patrol: backend-only, run manually against a mock ToM | #3532 |
| settings_app_language | Use case + native providers; `LanguageCacheManager` still in GetIt for `LocalizationService` | #3538 |
| forward | Use case + native providers + controller, GetIt removed | #3540 |
| new_group | Use cases + native providers + controller; avatar upload still on GetIt (shared) | #3541 |
| capabilities | Use case + native providers, GetIt removed | #3539 |
| preview_url | Use case + native providers, GetIt registrations removed; `MediaAPI` still reads the home `DioClient` from GetIt (shared with upload and download) | #3537 |
| settings_chat | Consumer widgets, GetIt removed | #3551 |
| spaces, folders | New code on use cases and controllers, no GetIt in its `lib` code; the chat list around it stays legacy | #3558 |
| draft_chat | Create direct chat and blocked state on use cases + native providers; `UploadManager` bridged, unblock mixin and the style classes (`ResponsiveUtils`) still on GetIt; the screen is still a `ConsumerState` with `Matrix.of` reads, no Notifier or `@freezed` state yet | #3574 |
| new_private_chat | Opening a contact on a use case + controller (reuses the draft_chat direct chat providers); the contacts list, the search and the permission banner stay on the shared `ContactsViewControllerMixin`, which reads the `Client` from `matrixClientProvider`; `ResponsiveUtils` still on GetIt in `expansion_list.dart` | #3646 |
| search | Opening a search result on a controller (reuses the draft_chat direct chat providers, so an abandoned DM now opens a draft as in new_private_chat); the external Matrix ID lookup on the contacts profile provider; the screen reads the client from `matrixClientProvider`. Recent chats, the pre-search contacts, the contact matching (`SearchContactsAndChatsController` with `Matrix.of`) and the server message search stay on their GetIt interactors: the pre-search banner, the public groups and the message search have no Patrol scenario yet | #3722 |
| settings_profile | Read side: own profile and accounts on a controller + `Future` use cases, user info use case for the capability check, no `Matrix.of`; saving the name or avatar still on its GetIt interactors until a Patrol scenario covers it | |
| Everything else | Legacy | |
