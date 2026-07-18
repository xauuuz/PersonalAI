# JARVIS — Personal AI Butler

A dark, HUD-style Flutter app (Iron Man inspired) that talks to your
self-hosted Jarvis backend. Press-to-talk voice input, a text-free voice
mode, text fallback, holographic chat bubbles, a live status bar, an
approval gate for money-touching commands and self-update requests, a
Spotify hand-off, and an n8n agent dashboard.

## Project layout

```
lib/
  models/          ChatMessage, AgentWorkflow, ApprovalRequest
  services/        ApiService, StorageService, VoiceService,
                    NotificationService, ApprovalService, MusicService,
                    UpdateService, SelfUpdateService
  state/           JarvisController (ChangeNotifier — single source of truth)
  theme/           HUD color tokens, text styles, glow decorations
  widgets/         HudStatusBar, ChatBubble, MicButton, HudListeningRing,
                    ApprovalCard, VoiceModeView, VoicePickerSheet
  screens/         HomeScreen (chat), AgentDashboardScreen (n8n workflows)
  main.dart        App entry, PageView swipe navigation, update checker
android/           Flutter Android platform project
windows/           Flutter Windows desktop platform project
```

## Backend wiring

Already pointed at your live Kamatera server in `lib/services/api_service.dart`:

- Health check: `GET http://63.250.60.211:3000/health`
- Command: `POST http://63.250.60.211:3000/command` `{"message": "..."}` → `{"message": "..."}`
- n8n workflows: `GET http://63.250.60.211:5678/api/v1/workflows` with header `X-N8N-API-KEY`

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
  Tap the speaker icon in the app bar to open the voice picker: it lists
  whatever voices the device's TTS engine exposes and lets you preview and
  pick one. There's no bundled "movie JARVIS" voice — on-device TTS engines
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
- **Firebase Cloud Messaging (remote push)** is intentionally *not* wired
  in right now. `firebase_core`/`firebase_messaging` declare experimental
  Windows plugin support, and building it on this machine's toolchain
  (Visual Studio Build Tools 2026 / MSVC 18.x) fails at link time —
  Firebase's prebuilt Windows C++ SDK (`firebase_app.lib`) was compiled
  against an older MSVC STL and is missing newer vectorized-intrinsic
  symbols (`__std_find_trivial_8` and friends) the current toolchain
  expects. Since FCM was Android-only by design anyway (no official
  FlutterFire Windows support) and local notifications already cover the
  "notify on task completion / approval" requirement on both platforms,
  the dependency was dropped rather than block the Windows build on an
  integration that needs your own Firebase project to do anything.

  To add real Android push later:
  1. `flutter pub add firebase_core firebase_messaging` (Android build is
     unaffected by the Windows linker issue above — only `flutter build
     windows` pulls in the native Windows SDK).
  2. Create a Firebase project, add an Android app with package name
     `com.orsyn.jarvis`, download `google-services.json` into `android/app/`.
  3. In `android/settings.gradle.kts`, add
     `id("com.google.gms.google-services") version "4.4.2" apply false`
     to the `plugins` block.
  4. In `android/app/build.gradle.kts`, add
     `id("com.google.gms.google-services")` to the top `plugins { }` block.
  5. Re-create `lib/services/push_notification_service.dart` (guard
     `Firebase.initializeApp()` in a try/catch, Android-only via
     `Platform.isAndroid`, bridge `FirebaseMessaging.onMessage` into
     `NotificationService.notify`) and call it from `main.dart`.
  6. From then on, build Android and Windows separately, or wait for
     Firebase to ship Windows binaries built against a matching MSVC
     toolset before mixing both targets in one dependency tree again.

## Self-update pipeline

Saying "add a feature", "update the app", etc. is detected client-side
(`SelfUpdateService.looksLikeUpdateRequest`) and gated behind the same
Approve/Deny card as money-touching commands, since it's a standing,
higher-stakes action.

**Built and in this repo:**
- `SelfUpdateService.requestChange()` — on approval, POSTs
  `{"request": "<what you asked for>"}` to a webhook URL and shows
  whatever comes back as a Jarvis reply.
- `UpdateService` — checks a GitHub Releases API URL, compares the release
  tag against the running app's version (`package_info_plus`), and if
  newer, downloads the `.apk` asset and opens Android's install prompt
  (`open_filex`, with the `FileProvider`/`REQUEST_INSTALL_PACKAGES`
  manifest config it needs already in place). Tap the update icon in the
  app bar to check on demand.
- `.github/workflows/build-apk.yml` — builds and `flutter analyze`s on every
  push/PR, and on a `v*` tag push also creates a GitHub Release with the
  APK attached (this is what `UpdateService` polls). Add the n8n key as a
  repo secret named `N8N_API_KEY` (Settings → Secrets and variables →
  Actions) or the built APKs won't authenticate against n8n.

**Not built — needs setting up on your end (needs your GitHub account and
n8n admin access, neither of which this session has):**
1. Push this repo to GitHub (private) and add the `N8N_API_KEY` secret
   above.
2. An n8n workflow with a Webhook trigger that: takes the `request` text,
   calls an LLM (DeepSeek is already on your server) with enough repo
   context to draft a code change, pushes it to a branch and opens a PR
   (recommend *not* auto-merging to main — the `pull_request` trigger in
   `build-apk.yml` already builds every PR, so you can review before it
   becomes the update everyone's phone offers to install — tag a release
   only once you've merged), then replies with a status message. Point the
   LLM step at `CHANGELOG.md` first — it's written for exactly this: a
   fast way to learn what already exists without re-reading the whole
   codebase — and have it append an entry for whatever it changes.
3. Set `SelfUpdateService.webhookUrl` to that n8n workflow's URL and
   `UpdateService.versionCheckUrl` to
   `https://api.github.com/repos/xauuuz/PersonalAI/releases/latest`,
   rebuild.

Until steps 2–3 exist, both services fail safely with an explanatory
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
