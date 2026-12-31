# Decisions

The product and design decisions of Twake Chat, the large ones, newest last.
A decision changes only by a new entry that says what it replaces.
Architecture and purely technical choices, the fundamental changes, are
records of `docs/adr/`, not entries here.

Status: **decided** (given by the product owner), **proposed** (to confirm),
**open**.

Every heading, `##` and `###`, carries the date of its decision, and of each
update, in its parentheses: `grep -nE '^#{2,3} .*2026-10-16' DECISION.md`
lists what one day decided or changed, for a review day by day. The workflow
`decisions.yaml` fails on a heading without a date.

---

## D1. A dated decision log (decided by Clément, 2026-10-16)

Decisions are written in this file, one `## Dnn` entry each, with the date in
the title: `(decided by <who>, YYYY-MM-DD; updates Dxx, YYYY-MM-DD)`. A
section found later, under an entry, is a `###` heading with its own date.

This file holds the large product and design decisions; `docs/adr/` keeps
architecture and purely technical choices, the fundamental changes.

## D2. Android navigation bar: one bottom inset for every page (proposed by Johann, 2026-10-20)

On Android with 3-button navigation, every page keeps its bottom content above
the system navigation bar, through one bottom inset at the app root (#3435).
The strip under the content is always the `surface` color, whatever the page
draws.

Accepted trade-offs:

- full-bleed dark screens (media viewer, image viewer) show a light strip at
  the bottom in the light theme;
- the barrier of a dialog or a bottom sheet stops above the strip instead of
  covering it.

The alternative, an inset on each page with bottom actions, renders these
screens right but has to be repeated on every new page; missing it is what
caused #3435.

Unchanged: iOS, web, desktop and Android gesture navigation. Only the bottom is
handled, since the app is locked to portrait.

## D3. Video call links: the room must be on the configured Meet host (proposed by Johann, 2026-10-23)

A video call link is always `<livekit_base_url>/<slug>`, `livekit_base_url`
being the well-known value every client checks a received call link against.
When ToM creates the room on another host, Chat sends nothing and shows that
the call could not be started: a link on that host would not show as a call
in any client, and a link on the configured host would open a room that does
not exist.

## D4. Video call room creation: 422 falls back to a local link, like 404 (proposed by Johann, 2026-10-23)

When ToM answers 404 (no room creation on this server) or 422 (no room for
this user, who has no usable email), Chat sends a link it generates itself, as
before room creation existed. The call works, but its first participant may
not be able to open it without logging in to Meet. Any other failure sends
nothing and shows that the call could not be started.

## D5. Browse public groups on mobile (proposed by Johann, 2026-11-02)

A planet inside the search field of the chat list, at its right, opens a full
screen page of the public directory of the user's homeserver, as
twake-space-chat does. Shown only when the well-known enables public groups
(`app.twake.chat.public_groups.enabled`).

- The directory of the homeserver alone, read page after page up to 1,000
  rooms, minus the rooms the user has joined or is invited to, and the rooms
  nobody can join (`invite` or `private` rules). Groups and feeds only: no
  spaces.
  Each page shows as soon as it arrives, with a thin progress bar until the
  last one, where twake-space-chat waits for the whole directory.
- Each row: avatar, name, « Join · N members » or « Ask to join · N
  members » for a room on approval (`knock`), and the topic. A search field
  on top filters by name, ignoring case and accents.
- A tap joins and opens the room. On a room on approval it sends the request
  and says an administrator has to approve it; the page stays open. A failed
  join says so. Both messages are snackbars, where twake-space-chat shows an
  inline alert in its dialog.
- A room where the user's request is pending shows « Request sent · N
  members » and a tap does nothing, where twake-space-chat lets the user ask
  again. The row switches right after the request. The pending state is read
  through room_summary (MSC3266), because the SDK ignores the rooms in knock.
- The avatar carries the badge of the room kind, as the Figma « Avatar
  icon » component: a megaphone for a feed, a globe for a public room,
  people for any other room, none for a direct chat. A room whose join rule
  is unknown counts as not public.
- The room-kind badge is shown on every room avatar in the chat list, not
  behind the public-groups flag, read from each room's join rule (hence
  `m.room.join_rules` in the important state events), as twake-space-chat
  does.

## D6. Who can join a group, and the directory, are set from Edit (proposed by Johann, 2026-11-02)

The Edit screen of a group has a « Who can join » section, as in
twake-space-chat: « Invite only », « On request » or « Public », then « In
directory ». It is saved with the rest of Edit, the rule first, then the
listing, and Edit stays open after the save, as it does today.

- Choosing « Public » turns « In directory » on; it can still be turned off
  before saving. Otherwise the two are independent.
- Shown only when the well-known enables public groups, to someone allowed to
  change the join rule, never in a direct chat. A refusal of the server shows
  an error.
- An encrypted room is never offered « Public » nor the listing, unless it
  already has them, so it can be taken out.
- A room restricted to a space says so and offers no rule; the listing stays.
- While the public web page is on (`app.twake.chat.public_page`), only
  « Public » is offered and the listing is locked; the save refuses the rest.
- A group made « Public » from Edit stays on its server when it was created
  with `m.federate: false`, or when it is a room created on this server and
  the server applies the server ACL (see D8). On a server without the ACL, a
  group created private and then made « Public » from Edit can be joined from
  other servers. Edit offers « Public » either way.
- A public room cannot be encrypted: the encryption switch of Edit is greyed
  out, with the reason, while the room is public, readable by anyone, or
  « Public » is chosen.

## D7. Group creation: public and encryption exclude each other (proposed by Johann, 2026-11-03)

When the server enables public groups, the group creation screen always shows
"Enable end-to-end encryption" then "Make chat public", both off. While one is
on, the other is greyed out and its subtitle says why, so a group can never be
created both public and encrypted. Turning it off makes the other available
again. There is no "Limit to users of <server>" toggle under "Make chat
public" (see D8).

When the server does not enable public groups, only the encryption toggle is
shown, as before.

## D8. A public group stays on its server through a server ACL when the server says so (proposed by Johann, 2026-11-03)

A homeserver that keeps public rooms on itself sets an
[`m.room.server_acl`](https://spec.matrix.org/v1.16/client-server-api/#mroomserver_acl)
that allows only itself on a room whose join rule becomes public, and opens it
again when the room stops being public. If a room admin changes that ACL from
another client, the server module puts it back. The module acts only on rooms
created on its own server, and only when a local member has the power level to
send the ACL; otherwise it logs an error and the room stays public and open to
other servers. Such a server announces it in its well-known with
`app.twake.chat.public_groups.server_acl: true`.

When it does, the client creates a public group without `m.federate`. When the
key is false or missing, the client sets `m.federate: false` in the
`creation_content` of
[`createRoom`](https://spec.matrix.org/v1.16/client-server-api/#post_matrixclientv3createroom),
as before. That value of
[`m.room.create`](https://spec.matrix.org/v1.16/client-server-api/#mroomcreate)
is fixed forever, so the room can never be opened to other servers later. In
both cases the group creation screen offers no "Limit to users of <server>"
toggle.

A server whose well-known set `default_server_limited: false` used to create
public groups that federate by default. It now gets `m.federate: false` too,
unless it announces `server_acl: true`.

## D9. Public groups in the search of the chat list (proposed by Johann, 2026-11-05)

From two typed letters (spaces around them ignored), the search also asks the
directory of the user's homeserver for the text, as twake-space-chat does:
one request, filtered by the server (`generic_search_term`), at most 20
rooms. Shown only when the well-known enables public groups.

- The rooms come under « Groups you can join », after the chats and contacts
  and before the messages (decided by Johann, 2026-11-06). Here the messages
  page in endlessly as the list scrolls, unlike twake-space-chat where they
  stop at 20 and the public rooms come last. The same rooms as D5: groups and
  feeds the user has neither joined nor been invited to, with the same rows
  and badges.
- The request leaves 300 ms after the typing stops, like the other searches.
  Nothing shows while it runs, when it fails or when it finds nothing.
- A tap behaves as on the page of D5: joins and opens the room, or sends the
  request and says so, or says the join failed.

## D10. A room address opens a preview of the room (proposed by Johann, 2026-11-05)

A link to a room address (`https://matrix.to/#/#name:server`) or ID that the
user has neither joined nor been invited to opens a preview, as Twake Space
Chat does (D491 and D581 there):

- The room's name, topic and avatar, with « Join · n members », or « Ask to
  join · n members » when it needs an approval. Once asked, the button gives
  way to « Request sent ».
- A user banned from the room is told so, with no button.
- A room nobody can preview (unknown, or invite only) says the group is
  unavailable and offers « Try to join ».
- A failed join or request is said in the preview, under the button.
- A room the user is already in under another address opens directly.

The preview reads the room summary (MSC3266) only, with no search of a public
directory, as Twake Space Chat does since its D581: it also says whether the
user is banned or has already asked, and it describes a room that no directory
lists. A failure of the summary shows the group as unavailable, with « Try to
join », as there, unless the app already knows the user is banned from it: the
preview then says so, with no button. The `via` servers of the link route the
summary, the join and the request. A joined room still opens directly, at the
linked message; one this device has not synced yet opens once it arrives, or
shows « Try to join » after 30 seconds.

Hand-typed addresses becoming links is left to a later change.

## D11. Copying several selected messages follows Twake Space Chat (proposed by Johann, 2026-11-06)

Copy, with several messages selected, puts them on the clipboard in timeline
order, as Twake Space Chat does (its D183): each message under a line
`Author, day time`, an empty line between two messages. The day and the time
are those of the conversation: "Today", "Yesterday" or the date of the day
separator, then `HH:mm`. A file, an image or a video with a caption is copied
with its caption, without one with its file name. Other messages (stickers,
locations, polls, encrypted, deleted) are left out.

With one message selected, Copy is unchanged: its text alone, or the image
itself on the web.

## D12. Call events in the timeline and the chat list follow Twake Space Chat (proposed by Johann, 2026-11-04)

Twake Chat reads call events as Twake Space Chat does, so that both clients
of the same room tell the same story:

- A MatrixRTC call shows only while it goes on. Its membership, its ring and
  the old call signalling (hangup, answer, candidates) never show in the
  timeline or the chat list, whatever the setting for unknown events.
- The message that opens the chat of a call (marked
  `app.twake.chat.call_thread`) reads « Meeting started at 14:32 », at the
  time of its event on the reader's clock, in the bubble and in the chat
  list. The body sent carries the caller's time, for the other clients.
- A legacy `m.call.invite` (the one-to-one call of Element) shows one line,
  « Call from an app Twake Chat does not support », with no answer button.
  It is not the chat-list preview, does not make the room unread on this
  device, and on Android its push shows no notification.

Known limits: the unread badge counts what the server counts. Synapse's
default rule for `m.call.invite` still adds 1 to the badge until the room is
read. On iOS the notification extension still shows its generic notification
for that push. The ring push rules, and the iOS extension, will be settled
with the in-app and the system ring.

## D13. A message reached by a jump is tinted until the next touch, as in Twake Space Chat (proposed by Johann, 2026-11-06)

A tap on the quote of a reply, a pinned message, a search result or a link
scrolls the chat to its message and highlights it (#3281). The highlight
follows Twake Space Chat (its D138 and D263): the whole row of the message,
with a soft tint of the design system warning colour at 12 %, after a short
stronger flash when the message is reached. It stays until the next touch in
the conversation, scrolling included, instead of a strong blue block that
went away after three seconds. A selected message shows its selection colour
instead.

## D14. In-app calls use the MatrixRTC format of Twake Space Chat, not the voip of the Dart SDK (proposed by Johann, 2026-11-05)

A call in a room is a MatrixRTC session with a LiveKit focus, written exactly
as Twake Space Chat (matrix-js-sdk 43) writes it, so that both apps meet in
the same call:

- one `org.matrix.msc3401.call.member` state event per device, state key
  `_<user>_<device>_m.call` (no leading `_` on the MSC3757/MSC3779 room
  versions), `membershipID` `<user>:<device>`, `focus_active` LiveKit
  `oldest_membership`, `foci_preferred` the token service of the well-known;
- the token comes from `POST <token service>/sfu/get` (MSC4195) with an
  OpenID token; the token service is `livekit_service_url` of the
  `org.matrix.msc4143.rtc_foci` LiveKit focus (D15), over https only
  (http on this machine, for local servers);
- the membership lasts 4 hours (`expires`) and grows by 4 hours before it
  lapses; a delayed leave (MSC4140) of 8 seconds, restarted every 5, ends it
  on the server when the app vanishes;
- at join, a membership this device left from an earlier run is ended first;
- a call is encrypted when its room is;
- a call in a direct chat ends when the other person leaves it.

The calls of `package:matrix` (`GroupCallSession`, `LiveKitBackend`) are not
used: they write `com.famedly.call.member`, which Twake Space Chat and Element
Call do not read (still so in matrix 15.0.0).

In an encrypted call each device encrypts its media with its own random key
and sends it to the other devices of the call over Olm
(`io.element.call.encryption_keys`). When a device leaves, the key changes;
a device that joins gets the current key while it is under 10 seconds old,
else everyone gets a new one. LiveKit only sees ciphertext.
A call that started in the clear ends if encryption is turned on in its room
during the call, as its media would stay in the clear.

## D15. The call button of a chat: in-app call or Meet link (proposed, 2026-11-05)

The call button in the header of a chat starts an in-app call (D14) when the
`org.matrix.msc4143.rtc_foci` LiveKit focus of the well-known has a
`livekit_service_url`. Without one, it keeps sending the Meet link of
`livekit_base_url`, as before. A base url alone is not taken as a token
service: on `meet.twake.app` (the production well-known on 2026-11-05) it is
Meet, and `POST /sfu/get` answers 405.

The first call screen is audio only, as the calls of Twake Space Chat start
with the camera off:

- the button opens the screen before the call; « Start Call » joins it;
- in the call: one tile per device, with its avatar, its name, « Microphone
  off » and a ring while it speaks; a microphone button and « Leave the call »;
- leaving the screen minimizes the call (D47).

Not yet: the camera and the videos, the speaker and device choice, the number
of people already in a call on the button.

Joining a call writes the state event `org.matrix.msc3401.call.member`
(decided by Johann, 2026-11-10):

- a group created by Twake Chat gives it to every member (level 0), as Twake
  Space Chat does;
- in an older room, a member who may not write it sees no in-app call button,
  only the Meet link when the well-known has one;
- the join still checks this right before anything goes out.

On web an encrypted room keeps the Meet link: the web build does not ship the
LiveKit E2EE worker, and the Flutter web client is retired.

## D16. Reactions under a message: most used first, then oldest first (proposed by Johann, 2026-11-09)

The row shows up to three reactions, the most used first; among equal
counts, the user's own reaction comes first, then the others in the order of
their first reaction, oldest first. Reactions beyond three are summed up in
`+N`; in a group it opens the full list (a direct chat shows no counts and no
list, as before). A later reaction from someone else does not push out one
already shown at the same count; the user's own one does, so their tap shows.

## D17. Copying an image or video copies the file itself (proposed by Johann, 2026-11-10)

Copy on an image or a video message puts the file itself on the clipboard,
on mobile, ready to paste in another app or in the composer (#962). An
encrypted file is downloaded and decrypted first. A format the clipboard
cannot hold (WebM, BMP…) copies the text, as before. This replaces, for one
selected message, the "image itself on the web" of D11.

## D18. Add members closes at once and invites in the background (proposed by Johann, 2026-11-10)

Inviting a user from another server waits for that server, which can take
minutes (#3262). The Add members screen now closes as soon as the selection is
sent, and the invite goes on in the background. The result comes later on the
page underneath: the usual « Contact has been invited to the chat » snackbar,
or the « couldn't be added » dialog when it fails.

There is no « Inviting… » feedback while an invite is pending, for now. There
is no client-side timeout either: the server keeps going after the client
gives up, so a timeout could report a failure for an invite that still lands.

## D19. On one column, the title, search and filters of the chat list scroll away with the list (decided by Clément, 2026-11-16)

On one column (a window narrower than 905 px: a phone, and a narrow web or
desktop window too), scrolling the chat list down hides the whole top block:
the title bar, the search field and the filter chips (All, Unread, Broadcast,
Direct…). Scrolling back up, even a little, brings it back at once; it is
always shown at the top of the list. The block is the first sliver of the list
(floating, snap), so the viewport keeps its size: an app bar that changed
height would move the scroll position and could flip the block back and forth.

The block stays pinned while a selection is active, so its actions never
disappear. Wide layouts, an empty list and the loading skeleton keep the fixed
app bar as before.

On one column the app bar of the block no longer takes the lavender
"scrolled under" tint when the list scrolls (it is the same fill at the top, after
a scroll and in selection); wide layouts keep it.

With the block hidden, a fixed strip as tall as the status bar, in the fill of
the block, covers the top of the screen: no room row shows behind the clock and
the battery.

Choices made without Clément: the audio mini-player and the connection status
bar are part of the block, so they hide with it. A message playing keeps
playing: its state lives in `MatrixState` (`audioPlayer`), the widget only shows
it, and the player comes back on the next scroll up.

Not checked on a device: the snap gesture, the real iOS rendering, and the
audio player appearing while the block is hidden. The layout was checked with
widget renders at 390 x 844 and a 47 px status bar inset, compared with the
fixed app bar of before.

## D20. iOS notifications: a preview for clear rooms, a label for encrypted ones (decided by Clément, 2026-11-20)

On iOS the notification of a message shows what the room allows:

- a clear room: the sender, the room, the text and the avatar;
- an encrypted room: always « You have a new encrypted message », never the
  content, even when the device could decrypt it. A clear event sent into an
  encrypted room (a bot, a bridge) counts as encrypted;
- a room whose encryption cannot be read, or a push the notification
  extension cannot handle (phone locked since a reboot, offline, app not
  reopened after an update): the neutral « You have a new message ». This
  trade-off is accepted.

A room set to notify without sound stays silent; a mention of the user
always rings.

The dedicated notification device, the second SSO sign-in that gave the
decrypted previews, is removed by the app on its own at startup, and its
setting is gone.

This replaces the generic text by default (2026-10-29) for clear rooms, and
the decrypted preview of encrypted rooms (2026-10-24), both decided before
this file. Android is unchanged.

## D21. Who a call rings, and how it rings in the app (proposed by Clément, 2026-11-23; who rings decided by Johann, 2026-11-23)

When someone joins a call that nobody else is in, Twake Chat sends a MatrixRTC
ring (MSC4075) in the room. Another device of the same account in the call
counts as someone: only the first to join rings.

- The whole room rings, direct chats and groups alike, as Twake Space Chat
  rings it: `notification_type: ring`, a lifetime of 60 s (decided by Johann,
  2026-11-23: mobile behaves as the web).
- Unlike matrix-js-sdk 43, the ring mentions nobody (`m.mentions: {}`, D29).
  A ring that names other people only does not ring.
- The ring is sent in the clear, also in an encrypted room: the push gateway
  and the other devices read it without the keys of the room. It holds no
  message content.
- The sound of a call push comes from four underride push rules of the
  account, added only when absent, once the account has synced its push
  rules, at each start of the app. An override would sound over the mute of a
  room:
  - `app.twake.chat.call_ring` (`notification_type: ring`) and
    `app.twake.chat.call_ring_legacy` (legacy `call.notify`,
    `notify_type: ring`) play the ring sound;
  - `app.twake.chat.call_quiet` (`notification_type: notification`) and
    `app.twake.chat.call_quiet_legacy` (`notify_type: notify`) play the
    default sound (#4051).
- A call started without ringing (`notification_type: notification`, sent by
  Twake Space Chat, its D921) notifies like a message: « Pierre started a
  call » for a direct chat, « Clément started a call in General » for a
  group, with the message sound, never the ring screen. A tap opens the room.
  It never counts as a missed call. Like a ring, one that names other people
  only does not notify; iOS still shows a silent generic notification for its
  push in the background (#4051).
- With the app open, a ring shows over the app: « Pierre is calling you » for
  a direct chat, « Clément · is calling you in General » for a group, with
  « Decline » and « Answer » (the words of Twake Space Chat, its D134). It
  rings, in a loop, two rising triplets every two seconds (the notes of Twake
  Space Chat), until it is answered, declined, its ring lapses (60 s, at most
  120 s for other clients) or another device of the account joins or
  declines. During another call it shows without its sound; « Answer » leaves
  that call.
- « Answer » joins at once, audio only, and opens the call. « Decline » sends
  the decline of MSC4310 in the clear; in a direct chat the caller leaves the
  call and reads « Call declined ». A group call goes on.
- Calls start audio only (decided by Johann, 2026-11-23).

Not yet: a ring with the app in the background or closed, the system call
screen (CallKit), the missed calls and the call history.

Completes D12, which left the ring push rules for later.

## D22. Threads are on for everyone on mobile (decided by Clément, 2026-11-20)

The threads of Twake Space Chat (#993, P1) ship on, for every user, when
#3606 reaches main: `threadsEnabled` is `true`. They cover sending to a
thread, the thread screen and its card in the chat, Start a thread, thread
counts in the badges, the chat list and the room list, threads opened from
notifications, links and search, per-thread unread and threaded read
receipts, the Activity tab (unread rooms and followed threads), and the iOS
icon badge.

Known limit, still open: while the app is killed, the iOS icon badge counts
the replies of threads the user does not follow (#3635).

## D23. A chat with unread messages opens on the first unread one, without scrolling (proposed by Johann, 2026-11-19)

Opening a chat with unread messages shows the "Unread messages" divider at the
top of the screen, with the first unread message right under it, from the first
frame: no scroll animation (#2720, as the designer asked in
https://github.com/linagora/twake-on-matrix/issues/2720#issuecomment-3579815019).
When all the unread messages fit on the screen, the chat opens at the bottom,
as before.

When the read marker is older than the loaded messages, the chat loads more
history first (up to three pages of 100 events), behind the loading skeleton.
If the marker is still not found, the chat opens at the bottom.

Opening the chat only marks as read the messages shown on the screen. The
unread count drops to the messages below, and the room is read once the user
reaches the bottom, as before.

## D25. A presence dot on people, and their presence under their name (decided by Johann, 2026-11-20, following Twake Space Chat D466, D468 and D54)

A person's avatar carries a dot at its bottom right: green when online
(Matrix presence `online`, or `currently_active`), amber when away (presence
`unavailable`), none when offline or unknown (Matrix presence:
https://spec.matrix.org/v1.16/client-server-api/#presence)
(`LinagoraPresenceBadge` of the design system: 10 up to a 40 avatar, 12
above, a 2 ring in the colour behind the avatar). The dot sits on the circle
at 45°, so it stays on the edge of large avatars; Twake Space Chat pins it to
the corner of the avatar box, which only differs on large avatars.

This change shows the dot in the header of a direct chat, on the avatar of
its details and on a member's profile (on the round avatar, not on the
enlarged picture). The text under the name is `status · presence`, the
presence alone without a status: « Online », « online 5m ago » up to « a
while ago », or « Offline » when no activity is known. Only the online state
says « Online »; an away person shows when they were last active.

Opening a screen shows the cached presence at once, then asks the server once
(`GET /presence/{userId}/status`); after that the `/sync` the app already
runs keeps it current (no polling, unlike Twake Space Chat, whose sliding sync
carries none).

Lists show the same dot, without the text: the direct chats of the chat list
(not the groups), the members of a group, and the contacts on Twake (the
contacts tab, the search and the pickers of a new chat or group, which share
its row). A list shows the presence the `/sync` keeps, without asking the
server for the presence of each row (an away person costs reads of the Do
not disturb field, see D63).

In a group, the avatar beside a message carries the dot of its author, from
the same `/sync` presence (Twake Space Chat D468). Never in a direct chat,
whose header already says it: its messages have no avatar. Never on one's own
messages either, where a wide screen draws an avatar that Twake Space Chat
does not.

## D26. Calls start audio-only; the camera and the speaker are buttons (decided by Johann, 2026-11-23)

A call on mobile starts with the camera off, as D15 decided. Twake Space
Chat no longer does: since its D778 (2026-11-21) its calls start with the
camera on, so the « as the calls of Twake Space Chat » of D15 is out of date,
not its rule. The call screen has a camera button and a speaker button, next
to the microphone.

- The camera shows the own video in the own tile, and the others see it in
  theirs. A tile without a video keeps the avatar.
- An audio call plays on the earpiece, or on the headset (wired or Bluetooth)
  when one is connected.
- Until the user taps the speaker button, the speaker follows the camera: on
  with the camera, off without it. A headset still takes the audio then.
- The speaker button turns the speaker on even over a headset. Off, the audio
  goes back to the headset, else to the earpiece.

Not yet: a list of the audio outputs to pick a Bluetooth device by name, and
the switch between the front and the back camera.

Completes D15, which left the camera and the speaker for later.

## D27. Chat list: floating bottom bar, pen capsule and pill chips ahead of the design system (decided by Johann, 2026-11-24)

On a phone (and a tablet, which shares the bottom bar), the tab bar is a
near-white capsule floating above the content: it hugs its four tabs (Contacts,
Chats, Activity, Settings, in that order), every tab has the width of the
widest label, and the selected tab sits in a light grey pill, its icon and label
in the primary colour. The unread badges of Chats and Activity are unchanged.
The capsule ignores the system text size, like the old bar; a label that does
not fit shrinks instead of being cut. Lists behind the bar end with a spacer as
tall as the bar, so their last row can be reached.

The header keeps the centred title. The new chat pen moves into a small
floating capsule of the same style, outside the app bar so its shadow is not
clipped; it is hidden in selection. The title bar, search and filters share one
white background from the status bar down, with no divider, at rest and
scrolled.

The filter chips become pills on one row: the selected one filled in the
primary colour without a check mark, the others light grey without a border.
They scroll sideways under an edge fade instead of the arrow buttons, and a
long press opens the menu of a folder (the ⋮ button of the selected chip is
gone on a phone). Wide layouts keep the design system chips and the arrows.

These three components are local to the app, built from the design system
tokens: the design runs ahead of the design system, and they are specific to
Chat. They move to linagora-design-flutter once the designers adopt them.

## D28. The folder screens follow one layout (proposed by Johann, 2026-11-18)

Status: proposed, pending the designer's review.

The Folders settings and the folder form share one edge: 16 dp on both sides,
for every row, header and field. Each section opens with the design system's
section header, in upper case, and its help text is small and tertiary.

In the folder form, the kinds of chats are ticked with checkboxes, not
switches: nothing applies before Save. A kind row is 56 dp high and a chat row
64 dp, with the checkbox on the same right edge. Save stays pinned at the
bottom, whatever the number of chats. The emoji is picked from the start of
the name field. It opens a sheet with a handle, a title, 16 dp margins and a
Clear action once an emoji is set. The colours are one row of nine swatches:
the first one, crossed, means no colour.

In the Folders list, a folder's colour shows as a tint behind its emoji, under
a « Your folders » header. Each folder keeps its own delete button.

## D29. Rings carry no mention (decided by Johann, 2026-11-26)

A ring of Twake Chat (MSC4075) sends `m.mentions: {}`, where matrix-js-sdk 43,
and so Twake Space Chat, sends `room: true`.

With `room: true`, Synapse's default override `.m.rule.is_room_mention` takes
the push of any caller allowed to mention the room (power level 50 or more)
before the ring rule of D21, an underride: the push is highlighted but plays no
ring sound, and a room set to « mentions only » is still notified. With no
mention, the ring rule takes every ring: the push plays the ring sound whoever
calls, and a room set to « mentions only » stays silent. Seen on Synapse 1.162,
2026-11-25. Twake Space Chat rings without reading the mentions of a ring.

Trade-off, accepted: a client that rings only when a ring mentions it or the
room does not ring for these calls. Twake Chat builds before this one do so,
through `shouldNotifyUser` of the Dart SDK; the review of #3760 reports the same
for Element X.

## D30. Voice messages play one after the other (proposed by Johann, 2026-11-24)

When a voice message plays to its end, the next message of the chat plays at
once if it is a voice message too (#2796). The run stops:

- at the first message that is not a voice message: a text, an image, or an
  audio file that was not recorded as a voice message;
- after the last message the chat has loaded on screen; a message no longer
  on screen goes on with the messages stored on the device, up to the last one;
- when the user closes the player, or starts another audio;
- when the user leaves the chat or covers it (a thread, a dialog, a bottom
  sheet): the next one does not start. On mobile the voice message that is playing goes on to its end,
  as before; on desktop, leaving the chat stops it, as before.

Events the chat does not show (reactions, edits) do not stop the run. On the
thread screen, the run plays the replies of that thread only, from its root
too; in the chat, it skips the thread replies, as the chat does.

## D31. Every call leaves one line in the chat, written by its caller (proposed, 2026-11-26; the event of Twake Space Chat adopted as is: decided by Johann, 2026-11-23)

The device that rang a call (D21) writes one `app.twake.chat.call` event when
it leaves it, exactly as Twake Space Chat writes it (its D682): `intent`
(`audio` or `video`), `started_ts`, `answered_ts` when another user joined,
`ended_ts`, and an `m.reference` to its ring. It goes out in the clear, like
the ring. The other devices never write it. Every client of the room reads
the same line:

- one bubble per call, with nothing to act on: a phone or camera icon,
  « Incoming call » or « Outgoing call » (« … video call »), then the outcome
  and the time; own calls on the right, received ones on the left;
- the caller reads its duration in green when someone answered, else
  « Canceled » in red; the others read the duration, or « Missed » in red;
- in the chat list: « Missed call » (« Missed video call »), else the title of
  the bubble.

The duration is the time the caller stayed after the answer, as on the web,
shown `mm:ss` (`h:mm:ss` past an hour) like a voice message, where the web
writes « 1 min 5 s ».

Deviations from Twake Space Chat, to keep this first version small:

- A group call that someone else answered reads as answered, with its
  duration, for a member who never joined it; the web reads it « Missed » for
  them. The web also hides an unanswered line for a member who declined or
  was not rung; mobile shows « Missed ».
- The line counts whatever ring it names: the web ignores a line whose ring is
  not in the room or has another sender (forged lines).
- A ring with no line (an older call, or a caller whose app was killed) shows
  nothing; the web shows it as a missed call. A missed call does not make the
  room unread, nor show in a notification of its own: the ring already
  notified.
- The card of a call thread root (the web's D806) is not drawn.

Completes D12, which showed a call only while it went on.

## D32. Settings opens from the account avatar of Chats (proposed by Johann, 2026-11-26)

Status: proposed.

On a phone and a tablet, Settings leaves the floating bar, which keeps three
tabs: Contacts, Chats, Activity (Contacts, Chats without the threads). The
avatar of the active account, 36 pt with its presence dot, sits at the top left
of the Chats header, left of the centred title; the new chat capsule stays at
the top right. A tap opens Settings. Screen readers read it as « Settings ».

Settings keeps the bar, with no tab selected. The avatar is on Chats only:
from Contacts or Activity, Settings is one tap away through Chats. Desktop
keeps Settings in the side rail and shows no avatar in the header.

Updates D37: the capsule of the Chats bar holds these three tabs, plus the
search button.

## D33. « @room » notifies the whole group (proposed by Johann, 2026-11-27)

Typing « @ » in a group offers « @room », next to the members, as Twake Space
Chat does (#995): a group icon, « @room », and « Notify everyone in the
conversation ». Picking it writes « @room », which the message sends as a room
mention (`m.mentions.room`).

- It is offered only to whoever the power levels let notify the room
  (`notifications.room`, 50 by default), and never in a direct chat.
- It is offered after a bare « @ » when at least one member is listed too, or
  while the text after « @ » is the start of « room », « all » or « everyone »
  (« @r », « @al »).
- It always comes after the members that match, so that Enter never notifies
  everyone by mistake: typing « @a » then Enter for Alice mentions Alice.

## D34. A reply shows its quote above the message bubble (decided by Clément, 2026-11-27)

The quoted message moves out of the message bubble. From top to bottom, a reply
shows:

- a caption, "Reply to {name}", naming the author of the quoted message;
- the quoted message in a pale bubble;
- the message bubble, which overlaps the quoted bubble by 12, with a 2px gap
  cut out of the quoted bubble around it.

While the quoted message is looked up, nothing shows above the bubble. When it
cannot be found, the caption is "Reply", with no name.

The gap shows what is behind the message: the chat background, or the colour of
a selected or highlighted row.

## D35. Cached files are deleted after 7 days (decided by Johann, 2026-11-27)

At each launch, the app deletes the downloaded and decrypted files it cached
more than 7 days ago (#885). The age is the file's date on the device: the time
it was downloaded, decrypted or kept as the sender's copy, not the last time it
was opened. A file older than 7 days goes at the next launch, not while the app
stays open. Files saved on purpose (Downloads/Twake, gallery) are never
touched; the logout cleanup (#3746) and Settings → Data and storage → Clear
cache stay as they are.

## D36. Every store build gets a release note, and a built tag never moves (decided by Clément, 2026-11-25)

Every build that reaches a store (TestFlight for iOS or macOS, Play Store
internal) is announced in `#twake-chat-mobile-release-notes:linagora.com`,
including a macOS build started by hand from `macos-testflight.yaml` and a
rebuild. The rule lives in `AGENTS.md`, so that every agent reads it, not only
the one asked for a release note.

A release tag that already built is never moved: the next build is a new
version. On 2026-11-24 and 25, `v2.28.0` was moved six times while the macOS
TestFlight lane was being set up; five builds reached TestFlight under 2.28.0
with code its note did not cover, and none was announced.

## D37. Phone: the chat list is searched from the bottom bar (decided by Clément, 2026-11-26)

On one column (narrower than 905 px), the Chats tab shows a round search button
at the end of the floating bottom bar. A tap expands it into a search field in
place of the tabs, with a round close button; close or Android back brings the
tabs back and clears the query. The results replace the rooms under the title
bar, without the filter pills. Wide layouts keep the search field of the header.

On those layouts, this replaces:

- D5: the planet that opens the public directory sits at the end of the bottom
  search field while it is empty, not inside a field of the header.
- D19: the top block that scrolls away is the title bar and the filters; it has
  no search field any more.
- D27: the Chats bar is the capsule of four tabs plus the search button, and the
  white background of the header covers the title bar and the filters only.

A second style, `ChatListSearchStyle.collapsing`, is kept in the code but not
wired: a thin search field at the top of the list that scrolls away, the bottom
button showing once it has. A follow-up personalization pull request is to wire
it.

## D38. A thread offers the quote reply (decided by Clément, 2026-11-26)

A message of the thread screen offers « Reply » as a message of a chat does:
in the long-press menu, the web context and hover menus, the selection bar
and the swipe, to a member allowed to send messages. What is sent while
replying stays in the thread (`rel_type: m.thread`, the root as `event_id`)
and quotes the chosen message (`m.in_reply_to`, `is_falling_back: false`).
Files and Drive links sent while replying quote too. Without a quote, the
message still follows the last event of the thread.

Twake Space Chat does the same since its D801 (2026-11-25). Replaces the
earlier rule « a thread has no quote reply » (THR-M-04, written in the tests
of #3606); no earlier entry of this file said it.

## D39. Personalization: display options in Settings, kept on the device (proposed by Clément, 2026-11-27)

Settings › Personalization holds the display options of Twake Space Chat: chat
list density and room order. The choices are stored on this device only, not in
the account. The defaults do not change: until the user picks another, density
and order stay as they are today.

The bubble side is a choice on every screen, phones included. Its default is
own messages on the right, on wide screens too, where main put every message
on the left. The old wide-screen switch is dropped without migration. On a
phone, « all on the left » shows the name and the avatar of the user's own
messages, like the others'.

The read receipts style is a third option: ticks (the default), avatars or
names under the last message a reader has read, one line if useful.

On wide screens only (905 px and more), the message field is a fourth option:
tools under the text, or around it as before (the default). A phone keeps its
own message field.

At launch, once the first sync is done, the app opens a full-screen flow with
every option this device has not seen yet, one step at a time. The user picks a
choice or closes the flow: closing it at any step marks every step of that flow
as seen, including the steps not reached, and they do not come back. A step
added later shows up once, at the next launch. When the feature ships, every
user goes through every step once. Seen steps are stored on the device only.

The flow never opens over a chat. On a phone, after a start from a notification
or a share, it waits until the chat list is the top route, then opens once. On
a wide screen the list stays visible beside the chat, so it opens at once.

On a phone only, the search of the chat list is one more option, asked after the
room order: the round button in the bottom bar (the default, today's search, D37)
or the thin field at the top of the list, which scrolls away and leaves the
button in the bar (`ChatListSearchStyle.collapsing`, D37). A wide screen keeps
its header search and is not asked.

With the compact density, only the tiles of the Settings root menu (the left
column on a wide screen) become compact. Security and every other Settings
sub-page keep the comfortable tiles. Decided by Clément, 2026-12-02.

Text size is an option of Settings › Personalization on every screen: Small,
Medium (the default) or Large, 0.9, 1 and 1.15 times the text of the whole app,
on top of the system text size, as Twake Space Chat does (its D261). It is kept
on the device and not asked at launch.

Out of scope: dark mode (a later step, id `theme` kept).

## D40. A banner reminds the user to turn notifications on (decided by Johann, 2026-11-30)

The mobile app asks for the notification permission once, at the first start.
After a refusal nothing told the user that messages would no longer reach
them (#2081). The chat list now shows a banner at the top of the list, under
the header:

- it shows while the system permission of the app is not granted, on iOS and
  Android only. The permission is read again each time the app comes back to
  the front, so the banner goes as soon as notifications are allowed in the
  system settings;
- « Turn on » asks for the permission when the system can still show its
  dialog; when it can no longer (iOS after a first refusal, Android after
  « Don't allow » twice), it opens the settings of the app;
- « Not now » hides it for 7 days on this device, for every account. It comes
  back after that while the permission is still off.

On iOS the banner already shows at the first start, behind the system dialog
that asks for the permission. Its text: « Notifications are turned off »,
« Turn them on so you don't miss any message. », with « Not now » and
« Turn on ».

## D41. Android: a call rings full screen from its push (proposed by Johann, 2026-11-30)

With the app in the background or closed, the push of a ring (D21) rings the
phone like a call. The push carries the ids of the event only
(`event_id_only`); the app fetches the event, which the ring sends in the
clear, so it knows a ring without the keys of the room. The ring push rules of
D21 give it a high priority. No server change.

- The ring follows the rules of the in-app ring (D21): someone else's, not
  lapsed, not naming other people only, for a room this device is not in the
  call of. In the foreground the app rings it itself, as before.
- A call notification (category « call », channel « Incoming calls ») with
  « Pierre is calling you » or « Clément · is calling you in General », the
  ringtone of D21 in a loop, « Decline » and « Answer ». It stops when the
  ring lapses (60 s, at most 120 s).
- Locked or screen off, the phone opens a full-screen ring: who calls,
  « Decline », « Answer ». Unlocked, Android shows the notification at the top
  of the screen; a tap opens the same full-screen ring.
- Only this ring shows over the lock screen. « Answer » asks to unlock first,
  then joins audio only (D15) and opens the call. « Decline » needs no unlock
  and sends the decline of D21 without opening the app. Back does not leave
  the ring.
- The full-screen ring closes when the ring lapses. When the app was open in
  the background it also closes once the ring is answered on another device or
  the caller leaves; a closed app rings to the end of the ring.
- Android 14 gives the full screen only to the apps the user allows; without
  it the call still rings as a notification with its buttons. After a call
  rang from a push, the app asks once to allow it (« Show calls on the lock
  screen »). Google Play also reviews the declaration of the permission.

Not yet: stopping the notification as soon as the caller leaves or another
device answers (no push tells it), the system call screen (ConnectionService,
CallKit), iOS.

Completes D21.

## D42. Every page has the same header (decided by Johann, 2026-11-30; extends D27)

The phone screens did not share a header: Chats was white with the pen in a
capsule, Contacts a tinted strip with a bare blue icon, Activity a large title
with a text button, the settings a tinted bar with a line under it. On a phone
(one column, narrower than 905 px), every page now has one header, the one D27
gave the chat list:

- **Background**: white, the same white as the list under it. A page with a
  grey body (a profile, the QR code) keeps a white header.
- **Height**: 56 pt, the height of the bar of the chat list in selection.
- **Title**: centred, 17 pt semi-bold, on the tabs too: no large title.
  A count may follow it (Activity).
- **No divider** under the header, at rest or scrolled.
- **Icon actions**: each in the small floating capsule of the new chat pen
  (D27), 16 pt from the edge, whatever the icon: the pen of Chats, adding a
  contact, marking all of Activity as read (a double check icon, its name read
  by screen readers), and any search or menu icon left in a header.
- **Text actions** of a page opened from another (« Edit », « Save ») stay
  text buttons.
- **Search**: under the title on Contacts and Activity, in the bottom bar on
  Chats (D37). The pickers (new chat, members, forward, share) keep their
  search icon, now in a capsule: a tap still turns the title into the field.

Wide layouts keep their headers.

Choices made without the design team: the Figma files could not be read when
this was decided; the rules follow D27 and the web client (Twake Space Chat),
except its large title on the left, which Johann declined on 2026-11-24.

## D43. Loading and error states speak one language (decided by Johann, 2026-11-30)

Source: audit of the loading, error and empty states of the mobile app
(2026-11-30), approved as recommended.

- A spinner follows the platform (iOS activity indicator, Material ring),
  in one size scale (16, 24, 32) and one colour: `TwakeProgressIndicator`.
  A content whose layout is known loads as a skeleton (`TwakeSkeleton`),
  never as a spinner.
- Every reversible action is optimistic: it shows at once and comes back
  with a toast offering Retry if the server refuses it. The blocking veil
  stays only for logout, encryption reset and account deletion.
- No pull-to-refresh on Chats, where sync is continuous; Contacts keeps it,
  where it restarts a real synchronisation.
- Losing the server or the network shows a banner under the header of Chats
  and of a room, from one source (sync and connectivity together).
- One toast: a dark surface, an icon coloured by kind (info, success,
  error), an optional action and a close button (`TwakeToast`, shown by
  `TwakeSnackBar.show`). An error toast that offers an action stays until
  closed; the others close after 6 s.
- Empty states and load errors use one card, with an error tone for a
  failure and Retry. The mascot illustrates them for now; three dedicated
  illustrations are asked of design (empty media, offline, error).
- These are generic components of the app (`lib/widgets/`), not of the
  design system: the spinner, skeleton, toast, busy button, empty and error
  card, media placeholder and offline banner. No other app shares them
  today (decided by Johann, 2026-12-02).

## D44. The phone tab bar keeps one length on every tab (proposed by Johann, 2026-12-02)

Switching tabs never makes the tab capsule longer or shorter: its tabs have the
same width on every tab, even on a narrow phone. Only the selected tab changes.
The tabs always leave room for the round search button of D37, which only the
Chats tab shows, so they are as wide on Contacts, Activity and Settings as on
Chats, whether the button is shown or not.

## D49. iOS: a call rings as a notification from its push (proposed by Johann, 2026-12-02; the roadmap decided by Johann, 2026-11-23: mobile behaves as the web, step by step towards CallKit)

With the app in the background or closed, the push of a ring (D21) shows as a
call notification. The push carries the ids of the event only
(`event_id_only`); the notification extension reads the event with the app
token, which works in an encrypted room too since the ring is sent in the
clear. No server change.

- The ring follows the rules of the in-app ring (D21): someone else's, not
  lapsed (60 s, at most 120 s, from the server time of the event), not naming
  other people only. Its call must still ring when the push arrives: the
  caller did not leave an empty call, and no other device of the account
  joined it or declined the ring. The extension reads the call without
  decrypting it: a decline sent encrypted (by another client) does not stop
  the ring; Twake sends its declines in the clear. Any other ring event
  shows the default push, with no sound: hiding it needs the notification
  filtering entitlement (#4009).
- « Pierre » / « is calling you » for a direct chat, « Clément » / « is calling
  you in General » for a group, « is calling you » for a group with no name,
  with the avatar of a message notification.
- It rings with the ringtone of D21, 28 s once: iOS plays a notification sound
  of less than 30 s, and does not loop it.
  The call is checked once, when the push arrives: a hang-up or an answer
  elsewhere after that does not stop the sound. A known limit until CallKit.
- No « Answer » or « Decline » on the notification: a tap opens the room, where
  the ring of D21 takes over while it still rings. In the foreground the app
  rings it itself, as before.

Not yet: removing the notification once the ring lapses or another device
answers, the Time Sensitive level (an entitlement of the app), CallKit.

Completes D21.

## D45. A direct chat the other person left turns into a read-only discussion (proposed by Johann, 2026-12-02)

When the other person of a direct chat has left it (#3913), as on the web:

- the chat list and the header show a grey ghost in place of their avatar,
  with no presence dot and no presence line, and name the chat « Discussion
  with {name} », {name} being the last name the room knew;
- the history stays readable. « This user is no longer available. Messaging
  and interactions are disabled. » takes the place of the composer: no
  message, reaction, reply, thread or call in that chat, and it is no longer
  offered as a target to forward or share to;
- « Reopen chat » and the « Leave » button under the history are gone: the
  first left the old room to open a new one with someone who may no longer
  exist. Leaving stays possible from the usual menus of the chat.

A chat counts as left when the room is marked direct, the other member's last
known state is `leave` and nobody else is in it. A member whose state is not
loaded yet is not gone. Matrix gives a client no way to tell a deactivated
account from someone who left: both get the same treatment, and nothing says
« deactivated ». Calls are blocked as #3913 asks; the web has no such guard.

### Lists, pickers and reopening (decided by Johann, 2026-12-03)

The person of such a chat is left out of Contacts, the recent suggestions, New
chat, New group and Add members, search results and a typed Matrix ID
included, even when the address book returns them. A live direct chat with the
same person keeps them in every list.

An entry point that opens a chat with them (a contact, a search result, a
matrix.to link) first reads their profile. A 404 opens the old chat,
read-only, and nobody is invited: Synapse accepts an invite to a deactivated
account, which would make the chat look live again. Otherwise they are invited
back into the old chat, which opens; if the server refuses, a draft starts as
before. Any other failure of the profile is no proof and changes nothing.

## D51. A call answered over the app lock skips the app PIN (decided by Johann, 2026-12-03; updates D41)

With the app lock on, a call rings above the app's PIN screen, like the
phone's own call app over the phone's lock. « Answer » opens the call without
the app PIN: the call screen shows no chat. When the call ends, the PIN screen
is back. « Answer » from a locked phone still asks to unlock the phone first
(D41).

## D50. Nightlies use the current tester groups, and a bot posts their notes (decided by Clément, 2026-12-03)

A nightly of `main` goes to the same Play internal track and TestFlight groups as
the releases: no track or group of its own.

Trade-off: the nightly after a release tag replaces the candidate on
the internal track, and a promotion from that track can pick the nightly. Who
promotes picks the build of the release tag by its version and build number.

Every nightly that reaches a store gets its release note (D36).
`@cguyon-bot:linagora.com` posts it from Clément's Mac, without a review of each
note.

## D52. New chat finds people before they are typed in full (decided by Johann, 2026-12-03)

- With an empty search, New chat lists the 8 most recent direct chats under
  « Recent », as the group picker already did.
- A search matches the people already met: members of the joined rooms,
  direct chat partners and the phone contacts found on the server. A person
  with an existing direct chat reads « Existing chat » instead of a Matrix ID.
- From 2 characters, it also asks the homeserver user directory and lists the
  other matches under « On this server ». This works without ToM; what the
  directory returns is the server's setting.
- A typed Matrix ID shows its profile name and avatar.
- The create entries (new group, feed, space, contact) hide while the user
  types. « New contact » stays in the list.
- Opening a direct chat with someone new keeps the draft room: nothing is
  created on the server before the first message.

## D53. The contacts permission is asked without a pre-dialog (decided by Johann, 2026-12-03)

The app no longer shows its own explanation before the system prompt: the
system prompt carries the explanation. After a refusal, a one-line banner
offers « Allow », which opens the system settings once the system will not ask
again. A refusal never opens the settings without a tap.

## D54. Creating a group (decided by Johann, 2026-12-03)

- The people picked show as chips under the search bar, with their count and
  « Clear all ».
- « Next » stays visible at the bottom, disabled until someone is picked.
- The group needs a name: « Create » stays disabled, and a line under the field
  says why.
- End-to-end encryption is off by default, as before.

## D55. The owner can delete a group (decided by Johann, 2026-12-04)

Matrix cannot delete a room: deleting a group empties and closes it. Neither a
ticket nor the web client (Twake Space Chat) offers it; Johann chose the rules.

- **Who**: in a group, not a direct chat or a space, a member at the Owner level
  or above (the creator included) who may remove members and outranks every
  other joined or invited member. A co-owner at the same level hides the action,
  since Matrix forbids removing an equal.
- **Where**: Group info › Edit › Danger zone, a red « Delete group » row under
  « Leave group ».
- **Confirmation**: « Delete this group? », « Everyone is removed from <name>
  and the group disappears from your chats. This cannot be undone. », Cancel or
  Delete.
- **Steps**: the group turns invite-only and leaves the public directory; every
  joined member is removed and every pending invitation revoked, without a
  reason; the owner leaves and forgets it, and lands on the chat list.
- **Members** see the owner remove them, as for any removal.
- **A removal that fails** does not stop the others; the owner then stays in
  the closed group with those left, and a toast says « Some members could not be
  removed. » with a Retry button that removes the rest without asking again.

## D57. A session the server ended says so (proposed by Johann, 2026-12-04)

When the server ends the session (its access token is refused and cannot be
refreshed), the app no longer goes back to the welcome screen without a word.

- Last account: the welcome screen shows an error toast « Your session has
  ended on the server. Sign in again to continue. » with « Sign in ». It
  stays until closed (D43). The text is the web client's (Twake Space Chat,
  `login.sessionEnded`).
- One of several accounts: the logout toast names the account: « Your
  session for @user:server has ended on the server. Sign in again to
  continue. »
- A logout by the user is unchanged.

Keeping unsent messages and downloads before the wipe needs its own product
decision and is not part of this one.

## D58. A reply moves to the thread of the message it quotes (proposed by Huy, 2026-12-05)

The author of a reply sent in the main chat can move it to the thread of the
message it quotes (#3928): long-press → More → Move to thread, after a
confirmation. Matrix has no way to move an event, so the move is a copy and a
deletion:

1. a copy of the text or media is sent into the thread, without the reply
   quote and without mentions;
2. the original is redacted, with the reason "Moved to a thread".

What is lost with the original: its reactions, read receipts, pin and save,
and edit history (the copy is the last version, unedited). Anyone who quoted
the original now sees a deleted message. The confirmation says the message is
deleted and its reactions are not kept.

Only the author's own sent reply qualifies; not a reply inside a thread, not a
message that starts a thread, not a reply to a deleted message, not a notice,
and nothing when threads are off. If the copy fails, the original stays. If
the deletion fails, the copy stays and the user is told the original was kept.

## D59. No link previews in encrypted chats (proposed by Johann, 2026-12-07)

A link in an end-to-end encrypted chat shows no preview card, in the chat and in
the chat details' Links tab, which keeps the link as its title. Asking the
homeserver for a preview would send the link in clear and undo the encryption
for it (#3974). Unencrypted chats keep their previews.

## D48. The call screen shows the call before joining it (proposed by Johann, 2026-12-03; completes D15 and D26)

Before the user is in the call of a room, the call screen shows the room,
not a bare button.

- The room's avatar and name are in the middle of the screen; the header
  keeps only the close button.
- When a call already runs in the room, the line under the name says how
  many people are in it, their avatars follow (five at most, then a count),
  and the button says « Join the call (n people) ». The count leaves out
  this device, not the other devices of the same account.
- When no call runs, the line says the call starts with the microphone on
  and the camera off (D26), and the button stays « Start call ».
- Joining a running call is audio-only too, like starting one.

## D46. Message Markdown is read line by line, as on the web (decided by Johann, 2026-12-02)

The composer turned `text` followed by a `---` or `===` line into a heading,
and a line typed under a `> quote` joined the quote (#3296). The mobile app
now reads the Markdown of a message as the web client does:

- a line of `-` or `=` under a line of text stays text; after a blank line,
  `---` is still a divider;
- a line that does not start with `>` ends the quote above it;
- headings are only the lines that start with `#`;
- code and maths blocks are kept as written, and the other marks (bold,
  italic, strike, lists, code, links, mentions) are unchanged.

## D47. A call goes on in a band while the user leaves its screen (decided by Johann, 2026-12-03; replaces « leaving the screen leaves the call » of D15)

Testers could not reduce a call: leaving its screen left it. Johann decided on
2026-12-03 that a running call can be minimized, as the band of Twake Space
Chat on a phone (its D571).

- **Minimize**: the arrow at the top left of a connected call, system Back,
  or the screen closed by a navigation. The call goes on: its audio, its
  camera and its connection.
- **Band**: above the app, which it pushes down, on every screen: the name of
  the chat, the number of people in the call (people, not devices, you
  included) and « Hang up ». A press brings the call screen back. Opening the
  call of that chat from its header does too. The band stays above the app
  lock and reopens the call there, as « Answer » does (D51).
- **A minimized call that fails** (connection or media lost, declined) leaves
  the band and says why in a toast, with the text of the call screen.
- **Before the call is connected**, leaving the screen still leaves it: a
  joining call has nothing to show in the band.
- **Another call**: « Start Call » in another chat leaves the minimized call
  first, as « Answer » does (D21).
- **Not done**: picture-in-picture outside the app, and a call that goes on
  when the app is in the background on Android (a foreground service), as
  before this change. The band shows no duration, and keeps the name the
  chat had when the call was minimized.

## D60. Usage measurement, asked once (proposed by Clément, 2026-12-10)

The app measures how it is used, to improve it, and only after a yes. It is the measurement of Twake Chat on the web, with the same consent.

What is sent, and nothing else:

- `settings_snapshot`: once per ISO week and per device (`2026-W50`, the year
  of the Thursday; the week is kept on the device and claimed before the event
  is queued), the display choices of D39 (density,
  room order, search style, seen style, composer style, bubble side, text
  size), the system (`os`: ios, android, macos, windows, linux or web) and the
  language of the app.
- `display_setting_changed`: the setting (snake_case) and its new value, when
  the user changes a choice of Settings › Personalization.
- `analytics_consent_given`: once, when the user says yes.

What is never sent: message text, names, Matrix ids, room ids, contacts. The
events carry choices only. The side service knows the user by the token, and
publishes the events without them, with the name of the server: the app does
not call the measurement anonymous, and says what is left out, as on the web.

The consent is the account data `app.twake.chat.analytics_consent`
(`{"granted": bool, "at": ISO date}`), the one the web client writes: the
answer follows the user across devices, and a change made on another device
applies at once (a no drops what waits).

Once per run, after the first sync, a bottom sheet asks when the user has not
answered: two buttons of the same weight, « Allow » and « No thanks », one tap
each. Settings › Personalization has a switch « Usage measurement » on the same
consent. Closing the sheet without a button stores nothing: it asks again at
the next launch.

A no that cannot be saved still applies on this device: the measurement stops
and what waits is dropped, the user is offered Retry, and an older yes read
back from the sync does not resume it. Until a Retry succeeds the server keeps
the yes, so the other devices and the next launch still measure. A yes that
cannot be saved changes nothing: the stored consent stays.

An answer given for an account that is no longer the active one (a Retry
tapped after a switch) is dropped without a message, and that account is not
asked again during this run: it is asked at the next launch.

The chain: the app posts batches (every 5 s, and when it goes to the
background) to `POST /analytics/events` of the side service, with a Matrix
OpenID token, then the side service publishes to twake-user-activity, which
records in PostHog. The side service is the `app.twake.chat.side_service` of
the well-known (or the former `assistants`), over https only: a plain http
address is refused, as the token would travel in the clear. Without one,
nothing is asked and nothing is sent. The body is `app` (`twake-chat`),
`version`, `visit`, `platform` and `events`. The visit is a random UUID v4 kept
on the device, renewed after 30 minutes without an event and forgotten by a
no; it ties the events of one sitting together and nothing else. After a no
(here, or on another device once this one has synced it) nothing new is
queued or posted, and a batch not yet posting is dropped; a request already in
flight cannot be recalled. The body names the platform `mobile` (ios, android), `desktop`
(macos, windows, linux) or `web`, the only values the bridge accepts. A failed
batch is dropped, never sent again, and the app never waits on it.

## D61. A new minor or major version in the store blocks the app (decided by Clément, 2026-12-11; numbering 2026-12-14)

On iOS and Android, when the public store (App Store, Play Store) has a version
whose `major.minor` is higher than the installed one, the app is replaced by a
full screen « Update required » whose one button opens the store
(`ForceUpdateGate`, `isUpdateForced`). It is checked at start and each time the
app comes back to the foreground, and the store is asked at most once an hour.
A patch (`3.1.0` → `3.1.1`) never blocks; neither does a store that cannot be
reached, nor web and desktop. Nor is the app blocked when the OS of the device
is too old for the store build (iOS only, from the `minimumOsVersion` of the
App Store lookup: the Play page gives no minimum, so an Android device below a
raised minSdk stays blocked until its server turns the switch off), or
when the app did not come from the store (the APK of a GitHub release, a
TestFlight build). Nothing rings over that screen, but a call already open stays
on it until it ends, so that the user can hang up, and the band of a minimized
call (D47) still opens it. A call answered from its
notification while the app is blocked is not joined.

The homeserver turns the block off for its users with
`"app.twake.chat": { "enable_forced_update": false }` in its
`/.well-known/matrix/client`, read again before each block (cached 5 minutes):
for a store version that must not be installed, or for an organisation whose
MDM decides when the app is updated. Absent, or a server that never answered,
means on.

A patch release holds fixes only: a `feat` bumps the middle number, and
`scripts/ci/check-semver-bump.sh` refuses a smaller bump. So each release with a
feature blocks the older installs until they are updated. That is the aim: all
the devices of the users must handle what a feature sends. With threads, a
device still on the older version would have had problems. Publish such a version
at 100 %: a staged or phased rollout announces it to users the store does not
offer it to yet.

## D62. A call started without ringing reads « <name> started a call » (proposed by Johann, 2026-12-14; follows Twake Space Chat D921, completes D12 and D31)

Twake Space Chat can start a call without ringing: it sends the MatrixRTC
notification with `notification_type: "notification"` (the legacy
`org.matrix.msc4075.call.notify` with `notify_type: "notify"`) instead of a
ring. Twake Chat reads it as the web does:

- **In the chat**: a call bubble « Bob started a call » (« You started a
  call » for its caller). While someone is in the call it reads « Ongoing »
  in green with a green « Join », which opens the call screen before the call
  (D48); once nobody is in it, « Call ended » in grey. Only the newest call
  notification of the chat can still go on.
- **In the chat list**: the same words are the preview, and the room is
  unread as after a message. It never counts as a missed call.
- **A ring** still never shows (D12): it is told apart by its content, so it
  is neither the preview nor makes the room unread; an unread message before
  it keeps the room unread. With threads off, the app keeps no newest
  message of its own: a ring as last event reads as no new message.

Deviations from Twake Space Chat: in a channel the web keeps the root of the
call thread (« Meeting started at 14:32 ») as the only card of the call;
Twake Chat shows both. A ring now moves its chat to the top of the list, as
the SDK picks the last event of a room by its type.

## D56. « Saved messages »: a conversation with yourself (decided by Johann, 2026-12-04)

- **What**: a private, end-to-end encrypted room where the user is the only
  member, to write notes and forward messages to, as Telegram's Saved Messages
  (ORG-14 « Note à soi-même »). The same room as « My notes » of the web
  client (#4046).
- **Created on first use**: opening it from « New chat › Saved messages », or
  forwarding to it, creates it the first time, named « Saved messages » in the
  language of that device, with the user's picture as its avatar. Nothing is
  created at login.
- **Found again**: the room type `app.twake.chat.notes` in its `m.room.create`,
  and the account data `app.twake.chat.notes_room`, `{ "room_id": "!…" }`, both
  shared with the web client. A stored room is used only if it has that type
  and the user is joined. Without one, the oldest joined room of that type is
  reused and stored. Not the `m.bookmarks` room type of MSC4482: that room
  holds pointers to other messages, this one holds real messages, and a room
  type cannot change once the room exists.
- **No duplicate**: the stored id is read from the server before creating and
  again before and after storing; a room another device stored meanwhile wins.
  The one just created is left and forgotten only when another stored room is
  read; after a failed read or sync it is kept, as another device may already
  use it. Account data has no
  compare-and-swap, so two devices creating it within the same second can still
  end with two rooms; at the next opening, the other ones are left while the
  server shows no message back to their creation, and kept once they hold
  one. A room created less than 10 minutes ago is never left: another device
  may not have stored it yet.
- **Left or deleted**: a stored room the user is no longer joined to is
  replaced by a new one on the next opening.
- **In the chat list**: its own title « Saved messages » and a bookmark avatar,
  sorted by its last message like any chat, not pinned. In the forward picker
  it is always the first row.
- No call button in Saved messages (decided by Johann, 2026-12-14).
- **« Save » on a message (D59 of the web, #3878)**: it stays a bookmark.
  « Save » keeps the message in Activity › Saved, synced with the web;
  forwarding to Saved messages copies it into the room. The two stay apart.
- **Name**: « Saved messages » for now. It is close to Activity's « Saved »
  filter, which means something else; a better name is still open.

## D63. Do not disturb is a moon in the presence badge (proposed 2026-12-14, following Twake Space Chat D650 and D792; completes D25)

A person who muted all their notifications is shown with a moon instead of
the amber away dot, on every avatar that carries the presence dot. The state
is the profile field `app.twake.chat.do_not_disturb` (MSC4133, read with
[`GET /profile/{userId}/{keyName}`](https://spec.matrix.org/v1.16/client-server-api/#get_matrixclientv3profileuseridkeyname)),
read only for a person whose presence is `unavailable`. An absent field
(`M_NOT_FOUND`) or a server without profile fields (`M_UNRECOGNIZED`) shows
plain away.

- The moon is red, like the web client (`palette.error.main`), so the same
  person has the same colour on both clients. It has the size and the ring of
  the dot.
- An away person costs one read when a presence arrives, then up to ten
  rechecks while the person stays away (also when the field is set, so a
  cleared field shows away again), because a profile field change is not
  pushed by `/sync` and the web client writes the field after the presence.
  The rechecks start 30 seconds apart and double up to 5 minutes, with jitter.
  Each presence change from `/sync` forces a new read past the cache and
  restarts the rechecks. A row that is gone stops reading.
- A read that fails (rate limit, unknown token, timeout, network) keeps the
  last known answer, so a shown moon stays. A rate limit
  ([`M_LIMIT_EXCEEDED`](https://spec.matrix.org/v1.16/client-server-api/#rate-limiting))
  holds back every read of the field for its `retry_after_ms`, or 30 seconds
  without it. The `Retry-After` header is not read: Matrix Dart SDK 13.0.0
  builds the error from the response body only.
- A read is shared by every row of the same person and its answer kept for
  10 seconds, so rows that show up together cost one request per away person;
  the rechecks and the forced reads come on top of it.
- Muting all notifications on the phone publishes the state for each
  account, not only from the settings switch: once the stored account data is
  loaded and at each change of the push rules, the app reads its own field
  and, when it differs from the rule, writes it
  ([`PUT /profile/{userId}/{keyName}`](https://spec.matrix.org/v1.16/client-server-api/#put_matrixclientv3profileuseridkeyname))
  or deletes it
  ([`DELETE /profile/{userId}/{keyName}`](https://spec.matrix.org/v1.16/client-server-api/#delete_matrixclientv3profileuseridkeyname)),
  then sets the presence to `unavailable` or `online` with the status message
  kept
  ([`PUT /presence/{userId}/status`](https://spec.matrix.org/v1.16/client-server-api/#put_matrixclientv3presenceuseridstatus)),
  so readers find the field. An account muted before this update, or from
  another client, so gets its moon.
- While muted, each `/sync` asks for `unavailable`
  ([`set_presence`](https://spec.matrix.org/v1.16/client-server-api/#get_matrixclientv3sync)), unless the app asks for
  `offline`.
- When the own field cannot be read (rate limit, unknown token, timeout,
  network), nothing is written. A server without profile fields
  (`M_UNRECOGNIZED`) only gets the `unavailable` presence, and only when muted.
  A failed field write is repaired at the next publish; a failed presence
  write is tried up to three times with backoff (or after its
  `retry_after_ms`), then again at the next publish while the app keeps
  running (an owed write is lost at a restart). The writes of one
  account, with the status message the app sends at launch, run one after the
  other, so a publish cannot put an older status back.
- A presence write refused with `M_UNKNOWN_TOKEN`, with or without
  `soft_logout`, is not retried
  ([soft logout](https://spec.matrix.org/v1.16/client-server-api/#soft-logout)).
  One refused with `M_LIMIT_EXCEEDED` waits the server delay
  ([rate limiting](https://spec.matrix.org/v1.16/client-server-api/#rate-limiting)).
  The Matrix SDK 13.0.0 drops the `Retry-After` header on its generated
  calls and gives only the deprecated `retry_after_ms` body field
  (`MatrixException.retryAfterMs`), so the app reads that field and the
  header is waived. As a client policy, the app waits at most 30 seconds,
  whatever the server asks, so one rate limit does not hold the other writes
  of the account. These expected failures, and a lost connection, are logged
  as warnings; any other first failure is logged as an error.

## D64. A long press on the call button starts a call without ringing (proposed by Johann, 2026-12-16; follows Twake Space Chat D921, completes D21 and D62)

- A tap on the call button of a chat opens the call screen and rings, as
  before (D21).
- A long press offers « Start Call » (rings) and « Start without ringing ».
  The second opens the call screen with « Start without ringing » as its
  button.
- Without ringing, joining a call that nobody else is in sends the MatrixRTC
  notification with `notification_type: "notification"` and the other fields
  of a ring (slot, lifetime, no mention, intent, reference to the
  membership), in the clear like the ring, as Twake Space Chat sends it. The
  others read « <name> started a call » (D62) with the message sound.
- No ring was sent, so the caller writes no call line (D31): no missed call,
  no « Call declined ».
- Joining a call someone is already in sends nothing, rung or not.

## D66. A job of `release.yaml` posts the nightly notes (decided by Clément, 2026-12-16; replaces the poster of D50)

The `release_note` job of `release.yaml` posts the note of a nightly as soon as
its store jobs end, without a review of each note, in place of `@cguyon-bot`
on Clément's Mac. From the Mac, a note could come twelve hours after its build:
the Mac was asleep or offline.

It posts as a Matrix account made for this room alone, never a person's: its
token and the Anthropic key are secrets of the `prod` environment, which only
tags reach. The rest of D50 stands.

## D67. The own presence follows the chosen status (proposed 2026-12-22; changes D63)

D63 set the presence to `unavailable` when the account is muted and to
`online` otherwise. The user can now choose a status, so the presence follows
that choice:

- Available is sent as `online`, Away and On holiday as `unavailable`, Offline
  as `offline`.
- A muted account (Do not disturb) is always sent as `unavailable`, whatever
  the chosen status. When another client turns Do not disturb off, a status
  still set to Do not disturb counts as Available.
- Each `/sync` asks for the same presence
  ([`set_presence`](https://spec.matrix.org/v1.16/client-server-api/#get_matrixclientv3sync)),
  unless the app asks for `offline`.
- The chosen status is stored on the device, per account, because the presence
  has no field for it. It stays there after a logout, so a new login of the
  same account keeps it. It is one of five values and holds no personal data.
- When the presence of a contact cannot be read, for example because the server
  hides it, the header of the direct chat shows no second line. It said
  "Offline" before, which the app did not know.

## D69. A link to a Twake Tasks task shows a card under its message (proposed by Johann, 2026-12-21; follows Twake Space Chat D923 and D932)

- A message with a link `<Tasks>/boards/<board>?task=<key>` shows, under it, a
  read-only card: key, title, section, « Completed » when done, assignees, due
  date, and « Open task ». Three cards at most per message, each task once.
- `<Tasks>` is `app.twake.chat.twake_tasks_url` of the homeserver well-known,
  https only. Without it nothing changes. Only a link on that exact origin
  counts, and the token of Tasks goes to that origin alone.
- The reader's own Twake SSO session reads the task on the regular API of
  Tasks, with a token exchanged for the audience `twaketasks`. No access, no
  session, offline or any error: no card and never a sign-in.
- Encrypted rooms too: the homeserver sees nothing. A link with the shape of a
  task link is never sent to `/preview_url`, whatever its host, because the
  address of Tasks may not be known yet when a message shows.
- The cards of a board share one read. A card shown again after a minute reads
  the board again, and keeps the known one meanwhile.
- Changing a task from its card (D932 of the web) is out of scope.

## D72. A notification and the chat list say the caption of a picture, a video or a file (proposed, to be reviewed by the team, 2026-12-31; completes D11 and D20)

- A picture, a video or a file sent with a caption says its caption in its
  notification, where it said « sent a picture », « sent a video » or « sent a
  file » (« Image », « Video » or « File » on iOS), on Android, iOS, macOS and
  Linux. Without a caption the text does not change.
- A message has a caption only when it carries a `filename` and its `body`
  differs from it (Matrix 1.10). A client that does not know captions puts the
  file name in `body` and sends no `filename`: that is never a caption. An
  empty text is none either: a file sent without a caption, a reply with no
  text of its own, an edit that removes the caption.
- The caption goes the way of the body of a text message. Android, macOS and
  Linux read it as plain text with the markdown removed, the quote of a reply
  cut and the lines kept. iOS shows it as written, as it does a text. On macOS
  and Linux a group names the sender before it, as for a text.
- An edit is read from its new content alone: the file name and the caption
  are those written there.
- What hides a text hides its caption. An event that cannot be read keeps the
  generic text on every platform. In an encrypted room, iOS and macOS never
  show the text of a message, so never a caption; Android and Linux show both
  once the message is decrypted. macOS shows neither while previews are off,
  which they are until the app offers the setting.
- In the chat list, a picture or a video with a caption shows the caption on
  one line, after its thumbnail, where it said « Photo » or « Video ». A file
  already showed its caption.
- A voice message and an audio are left out for now.
