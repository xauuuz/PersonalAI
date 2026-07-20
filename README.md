# JARVIS — Personal AI Butler

A dark, HUD-style Flutter app (Iron Man inspired) that talks to your
self-hosted Jarvis backend. Press-to-talk voice input, a text-free voice
mode, text fallback, holographic chat bubbles, a live status bar, an
approval gate for money-touching commands and self-update requests, a
Spotify hand-off, and an n8n agent dashboard.

## Project layout

Two app shells, one shared codebase — "J. Mark 1" (Android) and "J. Mark 2"
(Windows) are the same app talking to the same n8n backend, differing only
in platform-specific plumbing:

```
packages/jarvis_core/    Shared code both app shells depend on (path dep)
  lib/
    models/          ChatMessage, AgentWorkflow, ApprovalRequest, ...
    services/        ApiService, StorageService, VoiceService,
                      NotificationService, ApprovalService, MusicService,
                      SelfUpdateService, PushNotificationHandler (interface)
    state/           JarvisController (ChangeNotifier — single source of truth)
    theme/           HUD color tokens, text styles, glow decorations
    widgets/         HudStatusBar, ChatBubble, MicButton, HudListeningRing,
                      TextFocusView, ApprovalCard, VoiceModeView, ...
    screens/         HomeScreen (chat), AgentDashboardScreen (n8n workflows)
    jarvis_core.dart Barrel export - app shells import this one file

lib/                      Android app shell ("J. Mark 1")
  main.dart               Entry point, wires FirebasePushNotificationService
  services/
    push_notification_service.dart   Firebase FCM (Android-only, see below)
    update_service.dart              APK release checking/self-install
  widgets/version_history_sheet.dart Android-only rollback UI
android/                  Flutter Android platform project

windows_app/               Windows app shell ("J. Mark 2")
  lib/main.dart            Entry point - no push param, gets the no-op
                            PushNotificationHandler default
  windows/                 Flutter Windows platform project
```

**Why the split:** Firebase's Windows C++ SDK doesn't link against this
toolchain's MSVC STL (long-standing, unresolved upstream issue - see
[flutterfire#11212](https://github.com/firebase/flutterfire/issues/11212)),
so `firebase_core`/`firebase_messaging` can never be a dependency of
anything the Windows build also depends on. `jarvis_core` has zero Firebase
dependency by construction; only the Android app shell (`lib/`) adds it.
`JarvisController` takes an optional `PushNotificationHandler` — the
Android shell injects a real Firebase-backed one, Windows gets a no-op.

**Building Windows locally:** `flutter_local_notifications`'s Windows
plugin needs the "C++ ATL for latest v143 build tools" component in your
Visual Studio Build Tools (Visual Studio Installer → Modify → Individual
components). Also needed, for an unrelated CMake version issue in
Firebase's bundled build files upstream (moot for `windows_app` since it
has no Firebase, but relevant if you ever build the *old* root-level
`windows/` project): set
`CMAKE_POLICY_VERSION_MINIMUM=3.5` in the environment before
`flutter build windows --release`.

## Main chat backend

The chat screen no longer talks to the original Node.js server on port
3000 (there's a leftover copy at `/root/jarvis/index.js` on the VPS - not
reachable from a coding session, no SSH access here, needs manual cleanup)
- that server has no tool-calling and no visibility into anything the
self-update pipeline does, which was the actual complaint that prompted
this change ("the agent can't access GitHub, can't go online, active
agents aren't connected to the main chat, and after an update the main
chat doesn't know what changed").

The app still calls the same `/jarvis-chat` webhook it always has, but
that path is now owned by **"Core Jarvis"** (workflow id
`0ucvGms1cZJyAgRR`) - a router that classifies each message's intent via
DeepSeek and delegates: `task` → Jarvis Self-Update, `search` → Tavily,
everything else (`chat`, `create_agent`, ambiguous) → Jarvis Main Chat at
`/jarvis-chat-internal`. No Flutter code changed for this cutover; the app
was already pointed at the right path, Core Jarvis just took it over.

Jarvis's personality (calm, precise, dry) lives in a separate "Jarvis
Personality" n8n workflow, fetched via an Execute Workflow node rather
than n8n's Variables feature (not included in this instance's license) -
edit the text there and it applies wherever it's wired in. Currently only
Jarvis Main Chat's real conversational replies use it; Self-Update's
code-gen calls and Core Jarvis's own classifier deliberately don't, since
personality text risks breaking their structured-output parsing.

It talks to **"Jarvis Main Chat"**, an n8n workflow (id
`TBanBbEw1TtLLoc8`) that's a real tool-using DeepSeek agent:

- Every turn, it's given `CHANGELOG.md` and `AGENT_LOG.md` as context, so
  "what changed recently" questions get answered from the real project
  history instead of "I don't know."
- **`read_repo_file(path)`** / **`list_repo_files()`** — reads the app's
  GitHub repo directly.
- **`trigger_self_update(request)`** — the same self-update pipeline from
  the "Self-update pipeline" section below, now callable from ordinary
  conversation, not just the approval-gated flow. This *is* the "connect
  active agents to the main chat" fix: the main chat agent can invoke the
  self-update agent as a tool and get its result back in the same turn.
- **`fetch_url(url)`** — fetches a specific URL's text. This is *not* a
  search engine — no web-search API key exists for this project, so it
  can only "go online" for a URL it's already been given, not browse the
  open web. Say the word if you want to wire up a real search API later
  (Tavily/SerpAPI/Bing all need their own key).

**Vector memory** (recalling/storing conversation context across turns) is
built but not yet wired into this workflow — see
`n8n/jarvis-vector-memory.workflow.json` and `n8n/memories_table.sql`.
Import/run those, then add the `/jarvis-memory/recall` and
`/jarvis-memory/store` calls into "Jarvis Main Chat" per that workflow's
Setup Notes sticky note. (PR #24's `AGENT_LOG.md` entry documented this
plan back when it was first attempted, but the n8n workflows it described
were never actually built — and it assumed a "DeepSeek embeddings API"
that doesn't exist; this build uses OpenAI's `text-embedding-3-small`
instead.)

It's a single-hop design (at most one tool call per user turn, chosen
deliberately for reliability over a full agent loop — same reasoning as
the self-update pipeline's single-file-per-request constraint). If a
question needs two lookups, ask it as two messages.

**A safety note on the approval gate:** the app's client-side keyword
matcher (`SelfUpdateService.looksLikeUpdateRequest`) still intercepts
obviously-phrased self-update requests before they reach the chat and
shows the Approve/Deny card. But now that the main chat agent has its own
`trigger_self_update` tool, a differently-phrased request that slips past
the keyword matcher could reach the agent, which might decide on its own
to call the tool — without that approval card. This is an intentional
tradeoff: the actual safety boundary was always "self-update only ever
opens a PR, never merges" (nothing ships without you reviewing it), not
the approval card itself, so the blast radius stays the same either way.
You'll still see it happen in the chat transcript either way.

Endpoints, unchanged in shape (same request/response contract as before):

- Health check: `GET http://63.250.60.211:5678/webhook/health`
- Command: `POST http://63.250.60.211:5678/webhook/command` `{"message": "..."}` → `{"message": "..."}`
- n8n workflows (agent dashboard): `GET http://63.250.60.211:5678/api/v1/workflows` with header `X-N8N-API-KEY`

The old port-3000 backend still exists and still works if you want to
point `ApiService.baseUrl` back at it — nothing there was touched.

**Security note:** the n8n API key is bundled in the app binary so the agent
dashboard can call n8n directly. Anyone with the APK/EXE can extract it via
reverse engineering — that's unavoidable for a client-embedded secret. What
*is* avoidable is it leaking via git history: the key is **not** hardcoded
in source, it's read at build time via `--dart-define`:

```
flutter build apk --release --dart-define=N8N_API_KEY=your-key-here
flutter build windows --release --dart-define=N8N_API_KEY=your-key-here
```

Without `--dart-define`, `ApiService.n8nApiKey` is empty and the agent
dashboard's n8n calls will 401 — chat still works fine.

**If this repo is ever public, or you're not sure:** don't rely on
`--dart-define` alone — for real protection, proxy the workflow list
through your own backend instead of shipping the n8n key client-side at
all.

The DeepSeek API key, Telegram bot token, and Telegram chat ID from your
brief are backend-side secrets (already configured on the Kamatera server)
and were intentionally **not** embedded in the app — the app only ever talks
to your own `/command` and `/health` endpoints and to n8n's workflow list.

## Approval gate

There's no dedicated "pending approval" endpoint on the backend today, so
the gate runs client-side: before a typed or spoken command is sent,
`ApprovalService.classify()` checks it against keyword heuristics for money
(charges, payments, subscriptions, Stripe...), paid APIs, and account
creation. A match blocks the send and shows an Approve/Deny card first —
only "Approve" actually calls `/command`. Tune the keyword lists in
`lib/services/approval_service.dart`. For stronger guarantees, move this
classification server-side and have the backend hold the action until the
app POSTs an approval.

## HUD interface

"The circle is Jarvis" — `HudCircle` (`packages/jarvis_core/lib/widgets/hud_circle.dart`)
is the one animated element everything else revolves around, driven by a
`HudMode` (idle/working/listening/speaking/error) that's separate from the
blue/yellow/red/green status color:

- **Idle**: two rings ticking in opposite directions, slow breathing glow.
- **Working**: faster spin, more arc segments, denser orbital dots -
  triggers on any in-flight task (chat dispatch, network scan, briefing
  fetch), not just "thinking."
- **Listening**: the circle expands and its waveform bars react to your
  actual mic input level in real time (`VoiceService.startListening`'s
  `onSoundLevelChange`).
- **Speaking**: a waveform radiates outward on a simulated rhythm -
  `flutter_tts` exposes no real amplitude callback, so this isn't real
  audio, same honest-simulation approach as the word-by-word reply reveal.
- **Error**: slow red warning pulse, sticks until the next successful
  action clears it.

Long-press the circle to open the **HUD Node Map** (`hud_node_map.dart`):
JARVIS CORE at the center, DeepSeek/Claude API/n8n on the inner ring, the
API registry on the middle ring, active n8n workflows on the outer ring.
Pan/zoom/rotate with a custom `ScaleGestureRecognizer` transform
(`InteractiveViewer` doesn't support rotation), tap a node for a status
sheet — API nodes get a working "test connection" button.

At launch, `BootSequenceView` types out five intro lines 400ms apart, then
waits for the real health check — it only shows actual error text after a
full 15 seconds of no connection, and always hands off into the app either
way rather than hard-gating on a successful connection.

The top bar (`HudAppBar`) is deliberately minimal: title (tap it for the
"more" menu) on the left, connection dot + agent count + a live clock on
the right. Everything the old app bar icons did — voice picker, morning
briefing, job matches, API registry, the chat/dashboard toggle, plus
Android's update-checker and version history — lives in
`HudMoreMenuSheet`, a bottom sheet, instead.

Haptics: a light tap when listening starts, a medium pulse on every Jarvis
reply, a heavy pulse on errors and new approval requests.

## Voice input / output

- **Speech-to-text**: `speech_to_text` — solid on Android; Windows support
  is upstream-beta (works, but less polished than mobile). Tap and hold
  the mic button to record; release to send.
  - On Android 11+, `speech_to_text` needs explicit `<queries>` entries in
    `AndroidManifest.xml` for `android.speech.RecognitionService` and
    `android.speech.action.RECOGNIZE_SPEECH` — without them the recognizer
    silently reports "unavailable" even with the RECORD_AUDIO permission
    granted. Already added; if the mic still won't light up, check
    `adb logcat` for `speech_to_text` lines (`VoiceService` logs
    `onError`/`onStatus` via `debugPrint`).
  - Mic permission is requested *before* `SpeechToText.initialize()` now
    (previously it was requested lazily on first press, which made Android
    permanently mark the recognizer unavailable if permission wasn't
    already granted at boot). If a user denies the permission once and
    later grants it from system settings, pressing the mic retries
    initialization automatically (`VoiceService.retryInit`).
- **Text-to-speech**: `flutter_tts` — spoken replies on both platforms.
  Tap the title (top bar) → "Jarvis Voice" to open the voice picker: it
  lists whatever voices the device's TTS engine exposes and lets you
  preview and pick one. There's no bundled "movie JARVIS" voice — on-device
  TTS engines
  don't ship one — so the app auto-suggests an en-GB voice as the closest
  free approximation. For an actual JARVIS-like synthetic voice, the real
  option is a hosted neural TTS with voice design/cloning (e.g. ElevenLabs);
  that needs its own API key and isn't wired in.
- Text field at the bottom always works as a fallback.
- **Voice-only mode**: the waveform icon in the app bar switches the chat
  screen to a fullscreen HUD ring with no text — it just reacts to
  listening/speaking/thinking state (`VoiceModeView`). Tap it again to go
  back to bubbles + text.

## Music (Spotify)

No Spotify Web API integration (that needs your own Spotify developer app
+ OAuth) — instead, `MusicService` hands off to the Spotify app already on
the phone via its `spotify:` URI scheme:

- Saying/typing "play some jazz", "put on Daft Punk", etc. opens Spotify's
  search results for that query immediately (`spotify:search:...`), while
  the message still goes to Jarvis normally in case the backend has its
  own music handling.
- If a Jarvis reply contains a `spotify:` URI or `open.spotify.com` link,
  the chat bubble shows an "OPEN IN SPOTIFY" chip that launches it.

This gets you "ask for a song, tap play in Spotify" today. True
autoplay/queue control needs the Spotify Web API (Authorization Code
flow) or the Android App Remote SDK, both of which require registering a
Spotify developer app and are out of scope until you want to set that up.

## Notifications

- **Local notifications** (`flutter_local_notifications`, v19+) fire on
  both Android and Windows the moment a reply or approval request arrives
  while the app is running/backgrounded.
- **Firebase Cloud Messaging (remote push)**, Android only, is wired in via
  `lib/services/push_notification_service.dart` — subscribes the device to
  the `jarvis-paulo` topic and bridges incoming messages into
  `NotificationService.notify` (foreground) or the OS tray + tap-to-open-
  briefing (background). It's inert everywhere until
  `android/app/google-services.json` exists: `android/app/build.gradle.kts`
  only applies the `com.google.gms.google-services` Gradle plugin when that
  file is present (`hasFirebaseConfig`, same treatment as `key.properties`
  for signing), and `PushNotificationService.init()` catches the
  `Firebase.initializeApp()` failure and no-ops instead of crashing.
  CI only builds the APK (see `build-apk.yml`), so this doesn't affect it
  either way.

  **Sending a push**: the legacy FCM server-key API is deprecated — you
  need the HTTP v1 API instead, authenticated with a Firebase **service
  account JSON** (Project Settings → Service Accounts → Generate new
  private key), not a server key. POST to
  `https://fcm.googleapis.com/v1/projects/{project-id}/messages:send` with
  `{"message": {"topic": "jarvis-paulo", "notification": {...}, "data":
  {"type": "briefing"}}}`. n8n needs that service account JSON (as a Google
  credential, or minted into a short-lived OAuth token via a Code node) to
  call it — this is what the Morning Briefing and Job Scout workflows use.

  **Known regression risk**: `firebase_core`/`firebase_messaging` declare
  experimental Windows plugin support that fails to link on this machine's
  toolchain (Visual Studio Build Tools 2026 / MSVC 18.x — Firebase's
  prebuilt Windows C++ SDK was compiled against an older MSVC STL). Adding
  them back to `pubspec.yaml` for Android push may break a local `flutter
  build windows` run. If that happens, comment out the two Firebase lines
  in `pubspec.yaml`, run `flutter pub get`, build Windows, then revert —
  Android and Windows aren't safe to build from the same `pub get` state
  until Firebase ships Windows binaries matching this MSVC toolset.

## Local network intelligence

Voice/text commands: "scan my network", "what devices do I have", "turn
on/off [device]", "set [device] to [value]", "full control".

- **Scanning** (`packages/jarvis_core/lib/services/network_scanner_service.dart`)
  sweeps the phone/PC's current WiFi /24 with a concurrent TCP connect probe
  plus one SSDP broadcast, fingerprinting each live host against a fixed
  port list (Hue 80, Kasa 9999, Cast 8008, Samsung 8001/8002, LG webOS 3000,
  MQTT 1883, UPnP via SSDP). MAC address lookup is best-effort — Android
  10+ blocks apps from reading the full ARP table, so some devices come
  back with `mac: null` and get identified from protocol fingerprint alone.
- **Identification** — scanned devices are POSTed to the n8n workflow in
  `n8n/jarvis-network-intelligence.workflow.json` (import it manually; see
  its Setup Notes sticky note for the two things you need to fill in —
  your Supabase project URL and an existing Header Auth credential). It
  looks up MAC vendors via `api.maclookup.app`, and for any device it can't
  fingerprint a protocol for, asks DeepSeek to research whether that
  manufacturer publishes a control API. Storage is a Supabase `devices`
  table (`n8n/devices_table.sql`, run once in the Supabase SQL editor).
- **Control never goes through n8n** — n8n runs on a remote VPS that can't
  reach `192.168.x.x` addresses, so `DeviceControlService` sends commands
  directly from whichever device (phone/PC) is on the LAN. Real,
  working control: Philips Hue (bridge pairing via the physical link
  button, then group 0 on/off/brightness/color), TP-Link Kasa (the
  legacy XOR-"encrypted" local protocol on port 9999), and generic HTTP
  REST (best-effort convention, only as good as whatever API a device's
  `api_endpoint`/`capabilities` were researched to be). Chromecast
  (CastV2 is TLS+protobuf), Samsung Tizen and LG webOS (each with a
  proprietary pairing handshake), UPnP, and MQTT are detected and tracked
  but throw `UnimplementedProtocolException` — each is a substantial
  standalone protocol implementation, not yet built.
- **"FULL CONTROL"** toggles `JarvisController.networkFullControlEnabled`.
  Off (default): unrecognized devices get MAC-vendor-identified, DeepSeek
  researches their API as a read-only lookup, and you get a local
  notification either way. On: if that research finds a viable API, the
  workflow also POSTs to the existing `/jarvis-self-update` webhook to
  draft real control code for it — still gated by the same in-app approval
  tap every other self-update goes through, so nothing merges without you.
- **Device name matching** (`JarvisController._findDevice`) is best-effort
  until devices get a friendly name: exact/partial match on `name`, then
  manufacturer, then a protocol-family guess from words like "lights",
  "tv", "plug". A rename flow is a natural follow-up, not built yet.

## Self-update pipeline

Saying "add a feature", "update the app", etc. is detected client-side
(`SelfUpdateService.looksLikeUpdateRequest`) and gated behind the same
Approve/Deny card as money-touching commands, since it's a standing,
higher-stakes action.

**Six pieces, mapped to what's built:**

| Piece | Status |
|---|---|
| Trigger mechanism | ✅ n8n Webhook node, workflow id `hcNq4YJZFF81cYR9` ("Jarvis Self-Update") |
| Memory layer | ✅ `CHANGELOG.md` + `AGENT_LOG.md`, read as context and appended to every run |
| Version control access | ⏳ Workflow calls GitHub's REST API; needs a credential (see below) |
| File system read/write | ✅ Via GitHub's Contents API — no local filesystem needed, GitHub Actions does the real build |
| External communication | ✅ n8n → DeepSeek (code-gen) → GitHub → Telegram (status ping) → reply to the app |
| Rollback | ✅ App-side: hold the update icon for version history / reinstall a past release. See caveat below. |

**How a request flows, end to end:**
1. You say/type "add a feature" — `SelfUpdateService.looksLikeUpdateRequest`
   catches it, shows the Approve/Deny card.
2. On approve, the app POSTs `{"request": "..."}` to the n8n webhook.
3. n8n fetches `CHANGELOG.md` and `AGENT_LOG.md` from GitHub for context,
   asks DeepSeek to draft **one** file's full new content (a deliberate v1
   constraint — multi-file diffs from a single LLM call are unreliable;
   bigger asks need multiple requests), creates a branch, commits that file
   plus an `AGENT_LOG.md` entry, opens a PR, pings your Telegram, and
   replies to the app with the PR link.
4. `build-apk.yml`'s `pull_request` trigger builds that PR automatically —
   download the artifact and test it before merging.
5. You merge the PR yourself (no auto-merge — see "Merge safety" below),
   then push a `v*` tag when you're ready to actually ship it; that's what
   cuts the GitHub Release `UpdateService` polls.

**The one manual step — a GitHub credential in n8n** (I can't do this part
myself; entering API tokens into anything isn't something I do, even when
asked):
1. GitHub → your account → Settings → Developer settings → Personal access
   tokens → Fine-grained tokens → generate one scoped to **just this repo**
   with **Contents: Read and write** + **Pull requests: Read and write**
   permissions.
2. n8n (`http://63.250.60.211:5678`) → Credentials → New → **GitHub API** →
   paste the token, set `user` to `xauuuz`, save.
3. Open the "Jarvis Self-Update" workflow → for each HTTP Request node
   using GitHub (Get CHANGELOG, Get AGENT_LOG, Get Main Ref, Create Branch,
   Get Target File SHA, Commit File, Commit AGENT_LOG, Create PR) → open it
   → under Authentication, select the credential you just created → save.
4. Toggle the workflow **Active**.

A "DeepSeek API" header-auth credential is already created and wired into
the workflow's DeepSeek node (reusing the key from your original setup —
that's a server-side credential, unlike the GitHub one, which has to be
freshly scoped to a specific repo). The Telegram status ping reuses your
existing "Telegram account" credential too.

**Rollback caveat:** Android refuses to install an APK with a lower
version code than what's currently running, so "reinstall an older
release" from the version-history sheet only works after uninstalling the
app first. A real rollback means CI cutting a *new*, higher-numbered
release containing the old code (revert the bad commit, tag again) —
that's a workflow you'd trigger the same way (a chat request like "revert
the last update"), not a separate mechanism.

Until the credential is wired and the workflow is activated, both
`SelfUpdateService` and `UpdateService` fail safely with an explanatory
message instead of erroring.

## Building

### Prerequisites

- Flutter SDK (stable channel)
- For Android: Android SDK platform-tools, a platform (e.g. android-35),
  build-tools, and a JDK 17 (`JAVA_HOME` set)
- For Windows: Visual Studio Build Tools with the "Desktop development
  with C++" workload, and **Developer Mode enabled**
  (`start ms-settings:developers`) — required for Flutter's Windows build
  to create the symlinks it needs when plugins are present

### Install dependencies

```
flutter pub get
```

### Android APK

```
flutter build apk --release --dart-define=N8N_API_KEY=your-key-here
```

(`--dart-define` is optional — omit it and everything works except the
agent dashboard, which needs the n8n key. See "Backend wiring" above.)

Output: `build/app/outputs/flutter-apk/app-release.apk`

(Signed with the debug keystore for now — see the `TODO` in
`android/app/build.gradle.kts` to add your own release signing config
before distributing.)

### Windows EXE

```
flutter build windows --release
```

Output: `build/windows/x64/runner/Release/jarvis.exe` (plus the DLLs and
`data/` folder next to it — ship the whole `Release` folder, not just the
.exe).

### Run in dev mode

```
flutter run -d windows
flutter run -d <android-device-id>   # flutter devices to list
```

## Jarvis Coding Agent (GitHub)

A second, standing Claude Code instance wired into this repo via
`.github/workflows/jarvis-agent.yml` (`anthropics/claude-code-action`).
Open a GitHub issue and label it `jarvis-task` and it works the request
end-to-end — plans, codes, tests, opens a PR — with no human approval
needed mid-task. It never merges its own PRs or pushes to `main` directly
(same rule as the self-update pipeline above, for the same reason: a
merge to `main` ships as a trusted update to your phone). Full setup and
scope in `JARVIS_AGENT_PLAYBOOK.md`.

## Known limitations

- Voice input on Windows depends on `speech_to_text`'s beta Windows
  backend; if it misbehaves on your machine, use the text field.
- The approval gate is a keyword heuristic, not a semantic classifier —
  it will have false positives/negatives. Treat it as a UX nudge, not a
  security boundary, until the backend enforces it too.
- Chat history is stored locally per-device via `shared_preferences`
  (JSON blob) — it does not sync across devices.
- The self-update pipeline's code-generation step (an LLM editing a whole
  Flutter codebase from a one-line request) is inherently unreliable —
  expect it to need human review via PRs rather than blind auto-merge.
- Spotify hand-off opens search results, it doesn't start playback — see
  "Music (Spotify)" above for what full playback control would need.
