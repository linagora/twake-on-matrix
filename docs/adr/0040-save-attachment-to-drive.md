# 40. Save an attachment to Twake Drive

Date: 2026-12-16

## Status

Proposed

## Context

[#4115](https://github.com/linagora/twake-on-matrix/issues/4115): a user saves a
file shared in a chat to their Twake Drive in one action, then may move it to
another folder.

- Chat gets a Drive token by token exchange. The token has the permissions of
  the Chat web app manifest, where `io.cozy.files` is `GET` on the folder
  `Home` only. Chat cannot create or move files with the Drive files API.
- Matrix media needs an authorization header, and in an encrypted room the
  server only holds ciphertext.
- Drive exposes intents that do the write with its own rights:
  [UPLOAD](https://github.com/linagora/twake-drive/blob/master/docs/upload-intent.md)
  and [MOVE](https://github.com/linagora/twake-drive/blob/master/docs/move-intent.md).
- Twake web saves with UPLOAD and organizes with MOVE (linagora/twake-space-chat,
  `src/adapters/drive/TwakeDriveFiles.ts`).
- Twake Mail does the same on Android and iOS with a headless WebView (its ADRs
  0118 and 0119, package `workplace`).

## Decision

- Save with UPLOAD, local files shape:
  `{ folderId: 'io.cozy.apps/chat', files: [File] }`. Drive creates the folder
  when it is absent, and keeps both files when the name is taken.
- Organize with MOVE: `{ fileIds: [<id>], confirmLabel }`.
- UPLOAD has no UI and runs in a headless WebView. MOVE runs in a visible one.
- While MOVE is moving files, the SDK blocks its own close button and the tap
  outside the sheet: Drive sends `hideCross` when it starts and `showCross` when
  it ends. `twake_drive_picker` does not do this yet. Until it does, closing the
  sheet at that moment can leave files moved with no result shown.
- The app downloads and decrypts the attachment on the device. No URL is given
  to Drive.
- The bytes reach the page as base64 chunks of 1 MB, each pushed with
  `evaluateJavascript` and awaited. A script in the page decodes them, builds the
  `File` and dispatches the UPLOAD data with it. Same way on both platforms.
- Android and iOS only.
- Intent creation, handshake, origin check and both WebView hosts live in the
  `twake_drive_picker` SDK, which supports UPLOAD and MOVE next to PICK. The app
  holds the use cases (`lib/domain/drive`), the controller and the UI, in Riverpod.
- Chat sends no `references` with UPLOAD. They only serve "See in Drive", which
  is out of scope.

### Flow

1. "Save to Drive" on a message with an attachment. A sticker has no "Save to
   Drive". Files are saved one at a time, and an album adds all its images. A
   second press while a file waits or is being saved does nothing. Once
   the result of a queue was told, saving the same file again uploads it again,
   and Drive keeps both copies.
2. Download and decrypt the attachment to a local file.
3. Get the Drive session, create the UPLOAD intent, load it in the headless
   WebView.
4. On `intent-<id>:ready`, check the page is still on the intent origin, then
   send the data.
5. On `done`, keep the returned file id and stored name. When the queue is
   empty, one toast tells the result of every file: saved, not saved or
   unconfirmed. If at least one file was saved, it has "Organize" and goes away
   after 8 seconds; the files stay.
6. "Organize" creates one MOVE intent for all the saved files of the toast. On
   `done`, a toast names the file and its new folder, or the number of files and
   the folder. `cancel` shows nothing.

The WebView is closed on every terminal outcome.

### Security

- The intent URL must be `https`.
- A main-frame navigation off the intent origin is cancelled and fails the run.
  Messages are read from the main frame only, on that origin.
- File bytes are never sent to another origin.
- The Drive code never logs intent URLs, `session_code`, tokens or file names.
  The shared attachment download, older than this feature, can still log a file
  name when it fails.
- Logout and account switch cancel every run and close its WebView. A result
  that arrives for a previous account is dropped.

### Timeouts

| Wait | Limit |
| --- | --- |
| `ready`, UPLOAD and MOVE | 120 s |
| UPLOAD after `ready` | 60 s without news, restarted by each chunk, by the send and by each progress message |
| MOVE result | none: the user is choosing a folder |

UPLOAD asks for progress (`progress: true`). For UPLOAD and MOVE these limits
replace the 20 s that PICK keeps and the fixed 120 s of web, which the runs
against staging Drive (below) broke: 200 MB got `done` 150 s after send on iOS
and 215 s on Android, and a first load sent `ready` up to 100 s later on the
Android emulator. On Android the longest silence was 11 s between two progress
messages and 16 s from the last one to `done`. The time from send to the first
progress message was not measured.

### Failures

"Not saved" means Drive cannot hold the file. "Unknown" means it may. For
MOVE, "Unknown" means the files may have moved.

| Cause | Outcome | The user sees |
| --- | --- | --- |
| Download or decryption fails | Not saved | Couldn't get the file |
| File over 100 MiB | Not saved | The file is too large for Twake Drive |
| Sign-in cancelled | Not saved, and the waiting files are dropped | Nothing |
| Token exchange or intent creation fails | Not saved | Couldn't reach Twake Drive |
| No Drive service for the intent | Not saved | Save to Drive isn't available |
| Page load failure, `ready` timeout, renderer lost or 60 s without news, before the data is sent | Not saved | Couldn't reach Twake Drive |
| UPLOAD `error` with status 413 | Not saved | Your Twake Drive is full |
| Any other UPLOAD `error` or `cancel` before the data is sent | Not saved | Couldn't save to Twake Drive |
| Any other UPLOAD `error` after the data is sent that proves no file was stored | Not saved | Couldn't save to Twake Drive |
| Any other UPLOAD `error` after the data is sent | Unknown | Couldn't confirm the save. Check Twake Drive. |
| UPLOAD `cancel` after the data is sent | Unknown | Couldn't confirm the save. Check Twake Drive. |
| `done` without a file id | Unknown | Couldn't confirm the save. Check Twake Drive. |
| Result timeout, page load failure or renderer lost after the data is sent | Unknown | Couldn't confirm the save. Check Twake Drive. |
| MOVE cannot be opened or ends in `error` | File stays | Couldn't organize the file in Twake Drive, with Retry |
| MOVE page lost after the ids are sent | Unknown | Couldn't confirm the move. Check Twake Drive. |
| MOVE `done` with fewer files than asked | All moves done; one file replaced another of the same name | N of M files are in the folder. Files with the same name were replaced. |
| MOVE `cancel` | One file stays; with several, those Drive had already moved stay moved | Nothing |

The app never sends an UPLOAD again by itself: after an unknown outcome a retry
could store a second copy. A retry is the user's action.

The system may freeze or cut the page while the app is in the background. A run
cut after its data was sent is unknown.

## Alternatives rejected

- **UPLOAD from a URL**, as Twake Mail: the stack fetches the URL without the
  caller's credentials. Matrix media needs them, and an encrypted file would be
  stored as ciphertext.
- **Drive files REST API**: the token has no write permission on
  `io.cozy.files`, and asking for one widens what every Chat token can do.

## Byte transfer, measured

Spike of 2026-12-16: a throwaway app with `flutter_inappwebview` 6.1.0 and a
headless WebView on a local page, not Drive. iOS 27.2 simulator and Android 16
emulator (WebView 158) on a Mac. Time from the first chunk until the page holds
the `File`; every run that finished had a matching SHA-256.

| Way | 1 MB | 20 MB | 200 MB |
| --- | --- | --- | --- |
| base64 chunks, iOS | 0.4 s | 0.3 s | 2.9 s |
| base64 chunks, Android | 0.3 s | 0.8 s | 5.9 s |
| `ARRAY_BUFFER` 1 MB chunks, iOS | 0.4 s | 6.5 s | 77 s |
| `ARRAY_BUFFER` 1 MB chunks, Android | 0.1 s | 0.1 s | 1.6 s |
| `ARRAY_BUFFER` whole file, iOS | 0.3 s | 6.7 s | 103 s |
| `ARRAY_BUFFER` whole file, Android | 0.03 s | 0.1 s | app crash, out of memory |

- On iOS the plugin turns an `ARRAY_BUFFER` into a script that lists every byte,
  so base64 is the only fast way there.
- With base64 chunks at 200 MB, the app process stayed about flat. The WebView
  process peaked near 920 MB on iOS and 1.4 GB on Android.

## Against staging Drive, measured

Same day: the app with a throwaway hook, base64 chunks of 1 MB into a headless
WebView, on the iOS simulator (Drive 1.113.0 on staging) and on an Android 16
emulator with 2 GB of RAM and a debug build (Drive 1.114.0).

| File | `done` after send, iOS | `done`, Android | WebView peak, iOS | WebView peak, Android |
| --- | --- | --- | --- | --- |
| 1 MB | 7 to 11 s | 32 to 44 s | not measured | not measured |
| 20 MB | 15 s | 43 to 51 s | 470 MB | not measured |
| 200 MB | 150 s | 215 s | 1.24 GB | 1.5 GB |

- Every upload that finished landed in the Chat folder with a matching MD5.
- `ready` came 4 to 10 s after the intent was created on iOS, and 4 to 14 s on
  Android. The first loads of a freshly installed build were much slower: still
  loading after 30 s on iOS, 53 to 100 s on Android.
- UPLOAD `done` is a list of file documents. With `progress: true`, `result`
  messages give `index`, `loaded` and `total` bytes.
- MOVE opens Drive's folder picker with the confirm label. Its `done` lists the
  moved files with `name`, `dir_id` and `path`. Same on both platforms.

## Limitations

- The app refuses a file over 100 MiB. The 200 MB runs were made before this
  limit.
- Nothing ran on a real device. A phone may kill the WebView process well before
  these sizes; the largest file that saves is **not proven**.
- The Android times come from an emulator with software graphics on a busy Mac.
  They do not stand for a phone.
- MOVE `cancel`, the errors and Drive on production are **not checked**.
- The page holds the whole file in memory.
- UPLOAD local files and MOVE need a recent Drive. An older Drive fails the save.
- A file saved from mobile has no reference, so "See in Drive" on web cannot
  find it from the message.
- The app cannot cancel a write Drive has started.

## Consequences

- Saving works for encrypted rooms, and Drive receives the clear file, outside
  Matrix end-to-end encryption. This is what the user asks for.
- Chat depends on Drive's intent contract instead of the files API.
