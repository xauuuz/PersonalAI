# Changelog

All notable changes to JARVIS are documented here, in
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format.

This file exists as much for the self-update pipeline (see README's
"Self-update pipeline" section) as for humans — when the n8n workflow asks
an LLM to draft a code change, this history is the fastest way for it to
understand what already exists and why, without re-reading the whole
codebase. **Whatever adds a change to this app — human or agent — should
add an entry here in the same pass.**

## Unreleased

### Changed

- **Command's agent dots dropped their labels; tap one for details
  instead.** `ReactorCore`'s agent nodes no longer draw a name (or the old
  chip/border) - just a glowing dot in the agent's status color (green/
  yellow/red/grey), matching "more agents = more dots, color = status."
  Tapping a dot (hit-tested against the same per-frame orbit position the
  painter uses, via new `kReactorOrbitRadiusFactor`/`kReactorAgentTapRadius`
  shared constants) opens a new `AgentDetailSheet` bottom sheet with the
  agent's name, status, last-updated time, and workflow ID - wired into
  both `TextFocusView` and `VoiceModeView`, the two places `ReactorCore`
  is embedded.

- **No more bottom nav - Command/Plan/Build now switch by what you say.**
  Removed `MainNavShell` and the persistent Command/Plan/Build tabs
  entirely, along with the one-way `creatorModeUnlocked` unlock they
  gated. New `ScreenIntentService` detects three kinds of phrasing -
  "let's build something"/"build me a..." → Build, "show my plan"/"plan a
  workflow" → Plan, "go back"/bare "command" → back to Command - checked
  as a short-circuiting navigation action (skips that screen's own chat/
  generate/decompose call for that submission) at the top of Command's
  `submitMessage` and of Plan/Build's own submit handlers, so it works
  from voice or text on any of the three screens. A screen's own keyword
  matching while already there (e.g. "build me a login screen" typed on
  Build) is treated as real content, not a redundant navigation, via a
  `target != own surface` check. New `AppSurfaceShell` replaces the
  PageView/nav-bar shell with an `AnimatedSwitcher` that dissolves the
  outgoing screen into the incoming one (fade + slight scale) - no
  swipe gesture, no buttons. `JarvisController.currentSurface` always
  starts on `AppSurface.command` and nothing here is persisted, per spec.

- **New Network screen - Survival Agent phase 3.** Fourth `AppSurface`,
  reached the same way as Plan/Build: voice/text intent only ("agent
  network", "show me the agents", "survival agent", ...) via new
  `ScreenIntentService.looksLikeNetworkRequest`, deliberately never a bare
  "network" substring since that word already belongs to
  `NetworkIntentService`'s LAN-device commands. New `NetworkScreen` shows
  balance/runway/revenue-costs stat tiles, a P&L sparkline from
  `balance_log` history, agent status cards (tap to filter the feed below
  by that agent), a strategy leaderboard, and the inter-agent conversation
  feed - plus a text/mic input bar to inject a message into the network as
  `'Paulo'`. New `SurvivalAgentService` talks to the "Jarvis Agent
  Protocol" n8n workflow's `/jarvis-agents/*` endpoints; polls every 6s
  rather than a Supabase realtime subscription, since this app never talks
  to Supabase directly from the client anywhere (every table is
  RLS-locked to the service-role key n8n uses server-side) - polling
  through the same webhook pattern every other screen already uses is the
  closest fit, not a new architecture. New models: `SurvivalAgent` (named
  to avoid colliding with the existing n8n-workflow `AgentWorkflow`),
  `AgentConversationEntry`, `BalanceSnapshot`, `Strategy`. Two new reads
  on "Jarvis Agent Protocol" back the balance/strategy sections -
  `/jarvis-agents/balance` (recent `balance_log` rows) and
  `/jarvis-agents/strategies` (ranked `strategies`), same shape as the
  existing `Fetch Conversations` node; both tables are still empty until
  Phase 5 starts recording data, so those sections show "no data yet"
  rather than an error until then.

- **New Agent Chat screen - Survival Agent phase 6.** Fifth `AppSurface`,
  reached the same voice/text-only way as every other surface ("agent
  chat", "what are the agents saying", ...) via new
  `ScreenIntentService.looksLikeAgentChatRequest` - phrased to stay
  distinct from the existing network keywords (both mention "agent" but
  the phrase sets don't overlap). Unlike Network's conversation feed
  (one panel among several, refreshed every 6s), `AgentChatScreen` is
  just the raw `agent_conversations` feed - polls every 3s, auto-scrolls
  to the latest message, and is meant to be left open and watched. Color
  coded per agent (`colorForAgent`: Jarvis blue, Survival green, any
  other registered agent gets a deterministic pick from the rest of the
  palette keyed by name, not list index, so it doesn't shift color as
  other agents register/unregister) with a horizontal filter bar (All +
  one chip per currently-registered agent, built from `listAgents()` so
  new agents get a filter automatically). Read-only except for the same
  text/mic input bar pattern as every other screen, which posts as
  `'Paulo'`. Reuses `SurvivalAgentService`/`AgentConversationEntry`/
  `SurvivalAgent` from phase 3 rather than duplicating a second client
  for the same endpoints.

### Fixed

- **"Core Jarvis" was silently skipping the Jarvis Personality voice for
  two of its three routes.** The router classifies every message as
  chat/task/search; only "chat" ever reached "Jarvis Main Chat" (the only
  place DeepSeek + Personality were wired in). "task" (self-update) and
  "search" (Tavily) responded directly with raw/templated text - a flat
  "Title: url" list for search results, an unvoiced pass-through for
  self-update - bypassing personality entirely whenever the classifier
  picked either of those. Added a shared personality-voicing pass (`Get
  Personality` → `Voice Response` → `Call DeepSeek (Voice)` → `Extract
  Voiced Reply`) that both bypass branches now flow through before
  responding, so every reply is in character regardless of which branch
  handled it. "chat" is untouched - it already gets personality internally
  via its own `Get Personality` call, so it isn't re-voiced. Verified live:
  a search-classified message ("what's the latest on Artemis right now")
  now comes back in Jarvis's voice instead of a bare link list.

### Changed

- **Closer-to-the-movie JARVIS voice.** The old auto-suggest heuristic
  only matched a voice literally named "male," which real TTS engines
  almost never do (they use a person's name instead) - so it silently
  never fired on real devices. Broadened `JarvisController`'s name-matching
  to common male voice names across Android/Windows/iOS engines (George,
  Ryan, Daniel, David, Mark, etc.), and widened the fallback cascade: GB
  male → any GB → US male → any male → any English → system default
  (previously it fell straight from "GB male" to "any GB," which could
  land on a female GB voice, and had no story at all for devices with no
  British voices installed). Default pitch nudged from 1.0 to 0.9 for a
  calmer, more authoritative read. `VoicePickerSheet` now badges voices
  matching the new `JarvisController.looksJarvisLike()` with a star and
  sorts them to the top, so there's still no bundled "movie JARVIS" voice,
  but the closest available one is now both auto-selected and easy to find
  by hand.

- **Build screen redesigned: Creator Mode now has a real conversation
  before it writes anything.** Previously, typing a request generated code
  immediately - wrong per the design spec, and with no way for Jarvis to
  ask what it didn't know. Now:
  - Default state is just the bare holo cylinder - no modules, no file
    panel.
  - Every message goes through the "Jarvis Creator Agent" n8n webhook
    (`/jarvis-creator`, repurposed - see below) as a clarifying
    conversation, rendered as chat bubbles above the input bar (same
    `ChatBubble`/`ChatMessage` widgets as Command's full-conversation
    view). Jarvis asks up to ~2 focused questions (framework, key
    features, anything ambiguous) before it has enough context.
  - Once ready, Jarvis says something like "Got it. Building now.," the
    relevant module chips (Code/Data/Security - only the ones actually
    needed) fly in around the cylinder (`CreatorCore` now takes a
    `modules` list instead of always showing all three), the cylinder
    turns WORKING (yellow), and the file panel slides up from the bottom
    to show generation - reusing the existing `/jarvis-build/generate`
    call and line-highlight reveal, just gated behind the conversation
    now instead of firing on every keystroke-adjacent submit. Cylinder
    turns APPLIED (green) when done, ERROR (red) on failure - all local
    `CoreState` on this screen now, not the app-wide status, since it
    tracks this specific build's lifecycle.
  - The "+" toolbar button opens a manual module-picker dialog
    (`_ModulePickerDialog`) as an explicit override - not part of the
    default flow, no network call, just adds/removes chips directly.
  - Removed the previous "silent thinking partner" pulse-observation
    behavior (`CreatorObservation`/`hasObservation`) - the redesigned
    conversational flow replaces it entirely rather than coexisting with
    it on the same endpoint. New `CreatorConversationResult` model
    (`{ready, message, summary, modules}`) and
    `CreatorAgentService.converse()` replace the old
    `CreatorObservation`/`observe()`.
  - N8n side: "Jarvis Creator Agent" workflow's `Build Prompt`/`Parse
    Response` nodes rewritten for the new `{conversation, currentFiles}`
    → `{phase, message, summary, modules}` contract; same webhook path,
    same DeepSeek credential (Claude still pending an Anthropic key, as
    before).

### Fixed

- **The previous push's CI build was silently failing, so no new release
  ever got cut and the app correctly (if confusingly) reported "up to
  date."** `flutter analyze` on CI (which floats to whatever is current
  on the stable channel, no version pin) had moved to Flutter 3.44.7,
  where `ReorderableListView`'s `onReorder` is deprecated in favor of
  `onReorderItem` (which pre-adjusts `newIndex` for the removed item,
  so the old manual `if (newIndex > oldIndex) newIndex--` is no longer
  needed) - `plan_screen.dart` still used `onReorder`. My local SDK was
  3.35.5, old enough to predate the deprecation entirely, so this never
  showed up locally; upgraded local Flutter to match CI's 3.44.7 to
  close that gap going forward.

### Changed

- **Long-term memory now classifies what it remembers, not just logs it.**
  New Supabase tables `memory_facts`, `memory_projects`, `memory_people`
  (each `content text` + `embedding vector(1536)`, RLS enabled/service-role
  only, matching `memories`) plus `match_memory_facts`/`match_memory_projects`/
  `match_memory_people` pgvector cosine-similarity RPCs alongside the
  existing `match_memories`. New n8n workflow "Jarvis Memory Index"
  replaces "Jarvis Vector Memory" (now deactivated, kept for reference):
  - `POST /jarvis-memory-store` `{role, content}` - embeds and inserts into
    `memories` as before (responds immediately), then in the background
    asks DeepSeek to extract 0+ durable facts from the message and
    classify each as fact/preference (→ `memory_facts`, with a `kind`
    column) / project (→ `memory_projects`) / person (→ `memory_people`),
    embedding and storing each.
  - `POST /jarvis-memory-recall` `{query, limit}` - embeds the query,
    searches all four tables, merges and returns the global top `limit`
    (default 5) by similarity, same `{results: [{role, content,
    similarity, created_at}]}` shape the old system used.
  - Embeddings use Gemini `gemini-embedding-2` (1536-dim), not DeepSeek -
    DeepSeek has no embeddings endpoint (only chat/completions), so a
    literal DeepSeek-embeddings call as originally specified would 404;
    this matches the substitution the old (now-retired) workflow already
    made.
  - "Jarvis Main Chat"'s `Recall Memory`/`Store User Message`/`Store
    Jarvis Reply` nodes now point at the new endpoints instead of the old
    `/jarvis-memory/recall` and `/jarvis-memory/store`; the recalled-context
    label injected into the system prompt now reads `[MEMORY CONTEXT]` per
    spec. No other change to `Build Tools & Context`'s anti-hallucination
    prompt logic (live-signal-overrides-recalled-claim, etc.) - it already
    consumed this exact `{role, content}` shape.
- **Creator Mode has a silent thinking partner watching what's built.**
  New n8n workflow "Jarvis Creator Agent" (`POST /jarvis-creator`) takes
  `{userMessage, projectContext, currentFiles}`, asks an LLM (system
  prompt: silent observer, one sentence max, notices better approaches/
  bugs/simplifications/conflicts/patterns) and returns `{hasObservation,
  observation, type}`. Runs on DeepSeek's existing credential rather than
  Claude as originally specified - no Anthropic credential existed yet in
  n8n or the API registry, and Paulo chose to ship now rather than block
  on a new key; swapping to Claude later is a one-node change (new
  credential + point `Call Model` at the Messages API + adjust the
  request/response shape, which differs from OpenAI-style
  chat/completions). See `CreatorAgentService`/`CreatorCore` above for the
  client side, built in the same pass before this workflow existed.
- **Build's Creator Mode now has a silent thinking partner.** New
  `CreatorAgentService.observe()` posts `{userMessage, projectContext,
  currentFiles}` to a new "Jarvis Creator Agent" n8n webhook
  (`/jarvis-creator`) alongside every generate request in `BuildScreen`
  (fire-and-forget, never blocks or surfaces its own failures - it's
  commentary, not part of the build flow). When the response has
  `hasObservation: true`, `CreatorCore` shows it as a soft pulse ring
  around the holo cylinder plus one line of text underneath the state
  label, auto-clearing after 9 seconds - no dialog, no badge. New
  `CreatorObservation` model carries the one-sentence text and a
  `CreatorObservationType` (architecture/bug/simplification/conflict/
  pattern) that colors the pulse (bug=danger, conflict=warning,
  architecture=violet, else accent).
- **Plan and Build stay hidden until you ask for them.** The bottom nav
  bar (and swiping past Command) doesn't exist at all until the user asks
  Jarvis to build or plan something, in any phrasing - new
  `CreatorModeIntentService.looksLikeBuildOrPlanRequest` (a generous
  substring matcher: "build me", "create a", "let's build", "plan a
  workflow", "automate", "new feature", etc., not an exact-phrase gate),
  checked as a side effect in `JarvisController.submitMessage` on every
  message. Once true it's persisted (`StorageService.
  setCreatorModeUnlocked`) and stays unlocked permanently - it never
  re-hides. Before that, `MainNavShell` renders only `HomeScreen`
  (`NeverScrollableScrollPhysics` so there's no swipe-past-Command either)
  and skips the nav bar entirely, rather than showing a nav bar with
  greyed-out items.
- **Plan and Build are real now, not scaffolds.** Built against a design
  reference deck (`J__MARK_1.pptx`) that included precise mockup images for
  both surfaces, plus explicit functional specs from Paulo.
  - **Plan** (`screens/plan_screen.dart`): type or speak a request, a new
    "Jarvis Plan Builder" n8n workflow (`/jarvis-plan/decompose`) asks
    DeepSeek to break it into typed `PlanNode`s (trigger/agent/action/
    output), rendered as colored cards. Tap a card to edit title/
    description, long-press to delete, drag to reorder
    (`ReorderableListView`). RUN button posts the node list to
    `/jarvis-plan/run`, which logs and acknowledges it - honest scope
    note: this does not yet translate the abstract nodes into a real,
    wired n8n workflow graph, that's separate future work. Node colors
    follow the mockup image (trigger=cyan, agent=green, action=amber,
    output=violet - a new `HudColors.violet` token), which disagreed
    with an accompanying text spec (trigger=blue, agent=cyan,
    output=green) - the image was treated as the more precise reference.
    Skipped: the mockup's multi-tab workflow switcher ("Network Agent" /
    "Idea Board" / "App Plan") - not confirmed by the text spec, and
    real persistence for multiple named workflows is a substantial
    feature on its own, not something to fake with non-functional tabs.
  - **Build** (`screens/build_screen.dart`): new `CreatorCore` widget
    (`widgets/creator_core.dart`) - the existing `HoloCylinder` plus three
    fixed, dotted-line-connected modules (Code/Data/Security) and the
    core state spelled out in text below (this screen shows text AND
    color together per the reference; Command's reactor relies on color
    alone). New "Jarvis Build Creator" n8n workflow: `/jarvis-build/
    generate` asks DeepSeek to write/update file content from a request;
    the file panel (tabs + line-numbered content) highlights newly-
    changed lines cyan for ~2s, fading via `AnimatedContainer`/
    `AnimatedDefaultTextStyle`. Tap a line to edit it (a dialog, not a
    true inline editor - "inline" here means editing that line without
    leaving the screen, not a custom rich-text-editing surface). Layout
    is responsive: side-by-side in landscape/wide, stacked +
    scrollable in portrait, via `LayoutBuilder`. DONE calls `/jarvis-
    build/deploy`, which mirrors Jarvis Self-Update's proven GitHub
    branch->commit->PR flow (same credentials, same Telegram tap-to-
    merge notification) - honest scope note: only the FIRST generated
    file is committed; true multi-file commits need GitHub's git-trees
    API (blob+tree+commit in one call), not built yet, and the opened PR
    says so explicitly if extra files were generated.
  - Both screens gained real press-to-talk voice input via a new
    `JarvisController.listenOnce()` - deliberately separate from the
    existing `startListening()`, which is wired to auto-submit into Main
    Chat specifically; `listenOnce()` just returns the transcript so
    Plan/Build can send it to their own endpoints instead.

- **HUD screen rebuilt from scratch as a reactor + three-surface shell**,
  replacing the earlier radar-circle redesign entirely per an explicit
  design spec. New `ReactorCore` widget (`widgets/reactor_core.dart`) -
  built fresh with `CustomPainter`, no reuse of the old `HudCircle` inside
  it - draws an Iron-Man-style arc reactor: ambient glow, two counter-
  rotating tick rings, a fast radar-style scan-line sweep with a fading
  trail, a pulsing inner glow core, three small dots tightly orbiting the
  core itself, and 8-12 agent nodes (capped - a real registry can hold
  more than that) drifting on independent elliptical orbits (`OrbitalAgent`
  - varied radius/eccentricity/tilt/speed/direction per agent, deterministic
  from index so orbits are stable across rebuilds), each a labeled circle
  (name + green/yellow/red/grey status dot - AgentWorkflow only carries a
  live/dead bool today, so only green/grey are actually reachable yet)
  connected to the core by a cyan line with a bright pulse traveling
  outward. The core's own color IS the app's status - `CoreState`
  (cyan/READY, yellow/WORKING, green/APPLIED, red/ERROR), mapped 1:1 from
  the existing `AppStatus` - no separate status badge anywhere on the
  widget. `TextFocusView`/`VoiceModeView` now render `ReactorCore` instead
  of `HudCircle` (which stays in place for `BootSequenceView`'s startup
  animation only - out of scope for this rebuild). Known regression:
  `HudCircle`'s real-time mic-volume-reactive listening waveform has no
  equivalent on the reactor - the spec calls for state-driven color, not
  volume-driven shape, so that capability was dropped rather than grafted
  on unasked.
  Three surfaces, swipe or bottom nav (`MainNavShell`,
  `widgets/main_nav_shell.dart`): **Command** (the reactor + existing
  chat/voice, unchanged functionally), **Plan** (workflow node builder)
  and **Build** (creator mode, holo cylinder) are honest scaffolds -
  the spec named them in a handful of words each without describing what
  building a workflow or creating something actually involves, so rather
  than invent a feature from a five-word description, each shows a real
  visual (Build gets `HoloCylinder`, a wireframe rotating-ring cylinder
  with a shimmer sweep, same from-scratch CustomPainter approach as the
  reactor) with plain text asking what the real feature should do.
  `AgentDashboardScreen` (previously the second PageView page) moved to
  the "more" menu as a regular pushed screen, since Plan/Build now occupy
  those two slots.
  Verification note: `flutter analyze` is clean on all three targets and
  the dev server compiled and ran with zero console errors, but I could
  not get an actual screenshot this pass - the Browser pane's screenshot
  capture hung consistently (fresh tabs, full pane restart, long waits,
  nothing resolved it), so this is verified by code review and a clean
  compile/boot, not by looking at it.

### Fixed

- **Self-update pipeline was creating orphaned duplicate files instead of
  editing the real shared code.** Two recent self-update runs (see
  AGENT_LOG.md's last two entries) targeted `lib/services/voice_service
  .dart` and `lib/services/api_service.dart` at the app root - these
  aren't the real files (the actual app imports `package:jarvis_core`,
  whose services live in `packages/jarvis_core/lib/services/`), so both
  were 100% dead code, never imported anywhere. Worse, the voice_service
  duplicate didn't even compile (`Target of URI doesn't exist`, `Undefined
  class 'ChatMessage'`, four `Expected an identifier` syntax errors) -
  `flutter analyze` on the root app was failing because of it, which would
  have blocked CI's `flutter analyze` step (and therefore the build) on
  the next push regardless of what else changed. Deleted both orphans;
  `flutter analyze` is clean again.
- **Root cause of the above, actually fixed (n8n-side, no Flutter
  changes)**: "Jarvis Self-Update"'s `Build Target Selection Request` node
  filtered the repo's file tree with `f.path.startsWith('lib/')` before
  showing DeepSeek the "existing files" list it's told to prefer over
  creating a new one. That filter only matches root-level `lib/...` -
  every file under `packages/jarvis_core/lib/` (where almost all real
  functionality actually lives) and `windows_app/lib/` was silently
  excluded from the list DeepSeek was shown, so its own "target the
  existing file" instruction was unfollowable for anything in either of
  those two trees; it wasn't ignoring the file, it was never told the
  file existed. Changed the filter to `/(^|\/)lib\//.test(path) &&
  path.endsWith('.dart')`, which matches all three lib/ roots (verified
  directly against a handful of representative repo paths). Also added an
  explicit paragraph to the system prompt explaining the monorepo layout -
  which of the three lib/ roots is the shared package, which are shells,
  and which to prefer by default - since a longer flat file list alone
  doesn't explain the *why* behind picking one root over another. Not
  live-tested end to end (that would mean triggering a real self-update
  request and opening an actual PR on the repo, which needs a green light
  first) - verified via direct code read of the live workflow plus a
  standalone regex check against representative paths from all three
  roots.

- **Header buttons and dot layer corrected against the actual design
  reference.** Two things were wrong after the first HUD redesign pass:
  (1) the two header icon buttons had been removed as "redundant" with
  HomeScreen's own plain-icon row, but the design called for them
  specifically as styled circular ghost-buttons, not bare icons - fixed
  by making the header the single implementation (moved
  `showFullConversation` up from HomeScreen's local widget state onto
  `JarvisController` so the header, a sibling widget tree, can drive it;
  deleted HomeScreen's now-redundant plain-icon row entirely rather than
  keeping both). (2) the radiating dots were agents-only; the reference
  image also has a second, smaller tier of blue blips scattered *inside*
  the ring (no radiating line, no green/red coding) - added
  `HudCircle._paintApiBlips`, one per registered API
  (`JarvisController.apiNodeCount`), capped at 6, using a different angle/
  distance seed so they don't visually align with the agent dots.

### Fixed (n8n-side, no Flutter changes)

- **Jarvis claimed vector memory "was never built" and 404s, while actually
  recalling real memories in the same reply.** Root cause: "Jarvis Main
  Chat"'s `Build Tools & Context` code node dumps the full text of
  `CHANGELOG.md`/`AGENT_LOG.md` into the system prompt every turn (so it
  can answer "what changed" questions), but nothing told the model that
  text is a development LOG, not a live status feed - an old entry written
  *before* the vector memory workflows existed ("both `/jarvis-memory/
  store` and `/jarvis-memory/recall` 404'd when tested") got read as
  current truth. Compounded by memory itself: once Jarvis gave that wrong
  answer once, the wrong answer got stored and recalled as "relevant past
  context" on the next similar question, reinforcing the mistake. Fixed in
  three steps, each verified live against the real webhook:
  1. `Recall Memory`'s result now also produces a `memoryStatusNote` -
     computed fresh from this turn's actual recall call (`Array.isArray`
     on the response, not just truthiness, so a real failure reads
     differently from "call succeeded, nothing relevant found") - and
     states plainly that finding real results proves the full
     embed+Supabase+search pipeline works, not just that the webhook
     responds.
  2. The CHANGELOG/AGENT_LOG dump is now explicitly framed as historical -
     told to never let it override a live signal (the status note above,
     or the connected-APIs list) for "is X currently working" questions.
  3. Recalled memory is now explicitly framed the same way (an old reply
     can predate a fix) - the live signal always wins on conflict.
  Also told the model not to try independently re-verifying vector memory
  status with `fetch_url` - it did, against the recall endpoint, which
  only accepts POST, and got back a confusing "not registered for GET"
  error that made things worse rather than better. Retested end to end
  after each step; final reply is now accurate and doesn't touch a tool:
  "Yes. The vector memory system is online... I just recalled 5 relevant
  memories from this conversation to confirm it." This is the first real
  slice of the open "anti-hallucination fixes" work - the same stale-
  context mechanism likely affects other "is X working" questions beyond
  memory, not just this one instance.

### Changed

- **HUD circle now doubles as a permanent mini agent map.** Radiating
  lines to small dot markers - one per agent, green = active, red = not -
  sit around the circle at all times, capped at 10 dots so a large fleet
  doesn't turn into visual noise (long-press still opens the full
  `HudNodeMapScreen` for the real count). First pass wired this to a
  combined agents+API-registry count with accent-colored (not red) offline
  dots; corrected to agents only with true green/red after the fact.
  Header (`HudAppBar`) redesigned to match: a
  larger inline title+version ("J. MARK 1" + ".4.18", the version string
  now drops its leading "v" and major-version digit so it reads as a
  continuation of the title's trailing "1" - kept as the full "v1.4.18" on
  the Windows build, since "J. MARK 2" doesn't end the same way and the
  same trick there would misleadingly read as "2.4.18"). An earlier pass
  of this same change also added a second header row of quick-access
  icon buttons mirroring a design mockup literally; removed after
  visually verifying it against a temporary web build and finding it
  duplicated HomeScreen's own existing icon row one-for-one (the voice
  toggle button, specifically, appeared twice with identical behavior).
  Chat error messages (anything matching "Exception"/"Error"/"failed")
  now render with their trailing detail - e.g. Dart's own
  "(at character 1) ^" position marker - highlighted in the warning color
  instead of the whole message reading as an ordinary reply, in both
  `ChatBubble` and `TextFocusView` (which also skips the word-by-word
  reveal animation for errors - they're reported plainly, not "spoken").

### Fixed

- **TTS was reading raw URLs, PR links, and webhook links aloud.** Root
  cause: "Jarvis Self-Update" (n8n workflow `hcNq4YJZFF81cYR9`)'s "Respond
  Success" node built its reply via plain string concatenation -
  `'Opened PR for review: ' + html_url + ' — ' + summary + '\n\nTap to
  merge: ' + webhookUrl` - raw log-style text, not personality-driven
  prose, and self-update replies never go through Main Chat/DeepSeek at
  all (`JarvisController.submitMessage` calls `SelfUpdateService
  .requestChange` directly and speaks the raw response - see
  jarvis_controller.dart's self-update branch), so there was no
  personality layer to catch this even in principle. Rewrote the node to
  a natural sentence ("I've opened a pull request. {summary} Tap to merge
  when ready.") with both URLs moved to their own trailing lines instead
  of inline - `SelfUpdateService.findMergeLink`'s regex still finds the
  merge link there for the tap-to-merge chip. `VoiceService
  .sanitizeForTTS` also gained: full URL removal already existed, now
  additionally strips bare `pull/26`/`PR #26`/`pr=26` fragments and
  cleans up any dangling `Label:` left behind once its target was
  stripped - so even text a future workflow accidentally builds the same
  way won't reach speech unsanitized.

### Added

- **Core Jarvis is now the app's real entry point** (n8n-side only, no
  Flutter code changed). It now owns the `/jarvis-chat` webhook path the
  app already calls - "Jarvis Main Chat" moved to `/jarvis-chat-internal`
  and is only reachable as Core Jarvis's delegate for the `chat` intent.
  Fixed a classifier misfire caught during testing: ambiguous/greeting
  messages like "good evening, status report" were being misrouted to
  `search` instead of `chat`, giving a generic web-definition answer
  instead of Main Chat's real, personality-infused reply - the classifier
  prompt now defaults to `chat` whenever genuinely unsure.
- **Jarvis has a real personality now**: a system prompt (calm, dry,
  precise, dark humor deployed sparingly, "you are not an assistant, you
  are the reason things actually get done") is prepended to Jarvis Main
  Chat's system prompt, ahead of the existing tool-calling/context
  instructions (which are unchanged). Stored in a new, tiny shared
  "Jarvis Personality" n8n workflow, fetched via an Execute Workflow node
  rather than n8n's Variables feature (this instance's license doesn't
  include Variables - confirmed via a 403 from the API) - edit the text
  in one place, any workflow that calls it picks up the change. Deliberately
  NOT wired into Jarvis Self-Update's DeepSeek calls (expects clean JSON/
  file-selection output) or Core Jarvis's own intent classifier (needs
  strict JSON) - personality risks breaking either's parsing.
- **Jarvis talks less now.** Added a strict response-brevity block to the
  shared "Jarvis Personality" system prompt: no reading URLs/links/raw
  data aloud, no listing everything found (lead with the single most
  important point), 2-3 sentences max for routine replies, one line per
  item for status reports, no "here is"/"I found"/"let me" throat-clearing,
  multiple results get summarized rather than listed. `VoiceService
  .sanitizeForTTS` (already the single choke point every `speak()` call
  runs through) now also strips full URLs, markdown links/headers/code
  fences/emphasis, bullet and numbered-list markers, and collapses runs of
  repeated punctuation (`!!!` -> `!`) - previously it only stripped
  emphasis markers, bullet dots, and box-drawing arrows.
- **Known gap**: a legacy Node.js server at `/root/jarvis/index.js` on the
  VPS reportedly still has personality-related code of its own. It's not
  something this session can reach - no SSH/filesystem access exists here,
  only n8n's REST API and its webhooks. Per README's "Main chat backend"
  section this server was already documented as unused by the app (chat
  moved to n8n's Jarvis Main Chat a while back), so this is stale-code
  cleanup, not a live behavior conflict - but it still needs a human with
  shell access to actually remove it.

- **Major HUD/UX overhaul — "the circle IS the interface."**
  - `HudCircle` (replaces `HudListeningRing`) - five distinct animation
    characters driven by a new `HudMode` (idle/working/listening/speaking/
    error), not just one "active" bool: opposite-rotating tick rings +
    orbital dots (idle), faster spin + more arc segments (working), a
    real-time mic-volume-reactive waveform (listening - see
    `VoiceService.startListening`'s new `onSoundLevelChange` param), a
    simulated speech-rhythm waveform (speaking - flutter_tts exposes no
    real amplitude callback, so this is a timed envelope, not real audio),
    and a slow red warning pulse (error). Status color transitions
    (blue/yellow/red/green) now cross-fade via `TweenAnimationBuilder`
    instead of snapping instantly.
  - `BootSequenceView` - types out the intro lines 400ms apart at launch,
    then waits for the real health check; only shows actual error text
    after a full 15s of no connection, never before.
  - `HudNodeMapScreen` - full-screen interactive map (long-press the HUD
    circle to open it): JARVIS CORE at center, DeepSeek/Claude API/n8n on
    the inner ring, the API registry on the middle ring, active n8n
    workflows on the outer ring. Custom pan/zoom/rotate via
    `ScaleGestureRecognizer` (not `InteractiveViewer` - it doesn't support
    rotation), pulsing connection lines, tap a node for a status sheet
    (API nodes get a real "test connection" button wired to the existing
    registry test endpoint).
  - Top bar cleanup: `HudAppBar` now shows only the title (tap it for the
    "more" menu) on the left and status dot + agent count + a live clock
    on the right - everything else (voice picker, briefing, job matches,
    API registry, dashboard/chat toggle, + Android's update-checker and
    version history) moved into `HudMoreMenuSheet`, a bottom sheet, so
    nothing became unreachable.
  - Haptics: light tap on listen start, medium pulse on every Jarvis
    reply, heavy pulse on errors and new approval requests.
  - `ApiService.sendCommand` retries 3x with a 2s delay before throwing.
    `StorageService` caches the last 10 request/reply pairs locally so an
    identical repeat (e.g. a hands-free voice retrigger) resolves
    instantly instead of round-tripping to n8n again.
  - Voice mode's always-listening hands-free loop was already built (see
    the previous entry below) - this pass added the real-time volume
    plumbing and folded its status label into "ALWAYS LISTENING".
  - **Not built**: true background Spotify playback. Opening any
    app-handled URI via `url_launcher` foregrounds that app - that's
    Android's task-switching model, not something a deep link can route
    around. Documented clearly in `music_service.dart` rather than faking
    it; real background control needs Spotify's App Remote SDK (a separate
    native integration + developer app registration).
- **Vector memory workflows, actually built this time**
  (`n8n/jarvis-vector-memory.workflow.json`, `n8n/memories_table.sql` -
  import/run manually, see the workflow's Setup Notes). PR #24 documented
  this plan in `AGENT_LOG.md` but the n8n workflows were never actually
  created - both `/jarvis-memory/store` and `/jarvis-memory/recall`
  404'd when tested directly. That plan also assumed a "DeepSeek
  embeddings API", which doesn't exist (verified against
  api-docs.deepseek.com - DeepSeek only documents chat/completions); this
  build uses Google's `gemini-embedding-2` (1536-dim) instead, the same
  vector size the original plan already assumed (OpenAI needs a paid
  account with no meaningful free tier; DeepSeek has no embeddings
  endpoint at all - verified against api-docs.deepseek.com). Similarity
  search uses a Postgres `match_memories` RPC function against pgvector,
  since plain PostgREST can't express the `<=>` cosine-distance operator.
  Wired directly into "Jarvis Main Chat" (recall before the reply,
  store after) with `onError: continueRegularOutput` on every memory call
  so a memory-layer failure never breaks the actual chat reply.
- **Vector memory, actually working end-to-end**: two separate bugs kept
  recall silently returning nothing even after the above was wired in.
  (1) Neither pre-existing Supabase credential actually supplied the
  literal `apikey` header Supabase's Kong gateway requires (n8n never
  exposes stored credential values, so this was undiagnosable without a
  fresh key) - fixed by sending `apikey` + `Authorization: Bearer` as
  literal headers built from a service_role key, on both `Insert Memory`
  and `Search Memories`. (2) `memories_table.sql` created an `ivfflat`
  approximate-search index with `lists = 100` - with a personal-memory
  table that stays in the single/low-double digits of rows for a long
  time, most of those 100 clusters are empty, so a query's nearest
  cluster is frequently empty and `match_memories` silently returns zero
  rows even though relevant memories exist (confirmed live: the identical
  RPC call returned 5 rows for one query embedding and 0 for another).
  Removed the index from the source file - a plain sequential scan with
  exact cosine distance is fast enough up to tens of thousands of rows,
  which this table won't reach for a long time. Anyone who already ran
  the old `memories_table.sql` needs to drop the existing index manually
  (one-time `DROP INDEX` in the Supabase SQL editor - see the file's
  updated comment for the exact statement).
- **Local network intelligence layer**: "scan my network" sweeps the
  current WiFi /24 for live hosts and fingerprints each against a fixed set
  of smart-home protocol ports (Hue, Kasa, Chromecast, Samsung Tizen, LG
  webOS, UPnP/SSDP, MQTT, generic HTTP), then hands the results to a new
  n8n workflow (`n8n/jarvis-network-intelligence.workflow.json` - import it
  manually, see its Setup Notes sticky note) which looks up MAC vendors via
  api.maclookup.app and upserts into a new Supabase `devices` table
  (`n8n/devices_table.sql`). "what devices do I have", "turn on/off
  [device]", and "set [device] to [value]" are now real voice/text
  commands (`NetworkIntentService`, wired into `JarvisController`). Control
  commands run directly from the phone/PC over the LAN, never through
  n8n - n8n's VPS can't reach local subnet addresses. Real working control:
  Hue (bridge pairing + group on/off/brightness/color), Kasa (legacy XOR
  TCP protocol), generic HTTP REST. Cast/Samsung/LG webOS/UPnP/MQTT are
  detected and tracked but control isn't implemented yet - each is its own
  substantial proprietary-protocol project. "FULL CONTROL" arms immediate
  self-update-pipeline escalation (still gated by your normal in-app
  approval) when DeepSeek's research on an unrecognized manufacturer finds
  a viable API; off by default, unknown devices just get researched and
  you get notified either way. MAC address discovery is best-effort -
  Android 10+ restricts ARP table access for privacy, so some devices will
  have `mac: null` and fall back to protocol/port fingerprinting alone.
- **"J. Mark 2" — Windows desktop build**, sharing the exact same
  backend/n8n brain, conversation memory, and nearly all code with J. Mark 1
  (Android). Required splitting the codebase into `packages/jarvis_core`
  (shared) plus two thin app shells (`lib/` for Android, `windows_app/` for
  Windows), because Firebase's Windows C++ SDK doesn't link against this
  toolchain's MSVC STL - a long-standing, unresolved upstream issue, not
  something fixable in this app's code. `JarvisController` now takes an
  optional `PushNotificationHandler`; Android injects a real Firebase one,
  Windows gets a no-op. See README's "Project layout" for the full
  breakdown and local Windows build notes (an ATL Visual Studio component
  is needed for local notifications - tracked as a follow-up, temporarily
  stubbed for the first build).
- **Renamed to "J. Mark 1"** — app label (AndroidManifest, MaterialApp
  title, app bar) and version now shown next to it in the app bar.
- **Text chat now defaults to a focus view**: HUD ring + only the latest
  exchange, Jarvis's reply revealed word-by-word (simulated - the backend
  doesn't stream tokens, so this is a client-side timed reveal) instead of
  a full scrolling transcript. History toggle button switches back to the
  classic full-conversation list.
- **Voice mode is now hands-free by default**: entering it starts
  listening immediately, and after each reply is spoken it automatically
  starts listening again — no mic press required to keep a conversation
  going. The mic button still works as a manual override (tap to end a
  turn early). Also fixed: an empty/no-speech result no longer strands the
  session — it silently re-arms listening instead of requiring a manual
  restart.
- **Status color system**: the HUD ring and app-bar dot now reflect
  Jarvis's actual state — blue idle, yellow while busy (sending, listening,
  speaking, or running a tool), red after an error (stays red until the
  next successful action, not just a flash), green when a self-update
  merge is waiting on you.
- **Tap-to-merge now takes over the center of the ring** in focus view
  (green) instead of being a small chip buried in the chat transcript.
- **Jarvis Coding Agent**: a standing Claude Code GitHub Action
  (`.github/workflows/jarvis-agent.yml`) that works GitHub issues labeled
  `jarvis-task` end-to-end — no per-step approval needed — and opens a PR
  when done. Never merges its own PRs or pushes to `main`, matching the
  self-update pipeline's existing rule. Scope, conventions, and setup in
  `JARVIS_AGENT_PLAYBOOK.md`.
- **Morning Briefing suite** — calendar, job scout upgrade, morning
  briefing agent, and social/events discovery, per the four-part spec.
  Fully wired end-to-end and live-tested against real data. Only Google
  Calendar OAuth remains (needs your own Cloud Console setup + browser
  consent - see README); the Firebase side is done.
  - **Real push notifications are live.** Firebase service account
    credential ("Firebase FCM (Jarvis)", n8n credential id
    `U8Zd5jqEW4kT5a58`) wired into n8n's `googleApi` credential type with
    the `firebase.messaging` scope, verified with a real accepted-message
    response from Google before being wired into production. Morning
    Briefing sends a push (topic `jarvis-paulo`, `data.type: 'briefing'`)
    only on the 07:30 cron run, not the on-demand "what's my day" path -
    an `Is Cron Run?` node checks `$('Schedule Trigger').isExecuted`
    since both paths share the same downstream chain and a push on an
    already-open-app on-demand request would just be noise. Job Scout
    sends a push (`data.type: 'jobs'`) after every 07:00 run. Tapping
    either routes to the right screen in-app
    (`JarvisController._handlePushTap`, same transient-flag pattern as
    `requestedBriefing` now also covers `requestedJobMatches`).
  - New models: `CalendarEvent`, `JobMatch`, `RadarEvent`, `BriefingData`/
    `WeatherSummary`. New `BriefingService` talking to four n8n webhooks
    (`jarvis-calendar`, `jarvis-jobs`, `jarvis-radar`,
    `jarvis-briefing[/now]`) under the same webhook base as the rest of
    the app.
  - New `BriefingScreen` (Schedule/Jobs/Radar/Weather/Pending sections -
    Pending merges the client-local approval queue in directly, since n8n
    has no visibility into it and always reports an empty list),
    `JobMatchesScreen` (swipe right to save, left to dismiss - decisions
    persisted locally via `StorageService`, not synced back to n8n), and a
    `CalendarTimelineNode` HUD widget on the agent dashboard showing
    today's events (shows "not connected yet" until Google Calendar OAuth
    is wired up - expected, not a bug, since that step needs your own
    Google login).
  - "What's my day?" / "plan my day" / "brief me" is detected client-side
    (`BriefingIntentService`, same pattern as `MusicService`'s play-intent
    detection) and routed straight to an on-demand briefing instead of the
    general chat backend.
  - Firebase Cloud Messaging (Android-only, topic-based: `jarvis-paulo`)
    is wired in via `PushNotificationService` - inert until
    `android/app/google-services.json` exists (`hasFirebaseConfig` guard
    in `build.gradle.kts`, mirroring how `key.properties` gates release
    signing). Tapping a briefing push reuses the same `requestedBriefing`
    flow as the voice command. See README's "Notifications" section for
    the FCM HTTP v1 / service-account requirement (the legacy server-key
    API is deprecated) and the known Windows-build regression risk.
  - **n8n side** (all live, active workflows on the same instance as the
    rest of the backend):
    - **Job Scout** (id `r8329leVQIa77DKh`, renamed from the pre-existing
      "javisj" 3-node Remotive-only scout it replaces) - now Remotive +
      jobup.ch (scoped via `canton=ZH`, extracting nested
      `ItemList.itemListElement[].item` JobPosting entries from a single
      JSON-LD block - the flat top-level-array assumption from initial
      research was wrong) + best-effort Indeed/LinkedIn fetches, dedup'd
      by title+company, cached in `workflowStaticData` and served via
      `GET /webhook/jarvis-jobs`. 07:00 daily cron. Live-verified: 19 real
      matches (8 Remotive + 11 jobup.ch) on the first production run.
      Indeed returns 0 bytes from n8n's server network (connection
      refused, not just this sandbox); LinkedIn returns a full page with
      no JSON-LD (login wall) - both wired and harmless
      (`continueOnFail`), just currently zero-yield.
    - **Events Discovery** (id `ezhwUwqrlTNv1kF1`, new) - Meetup +
      Eventbrite + best-effort Facebook, same JSON-LD extraction approach,
      filtered to tech/founder/Portuguese-community/climbing keywords and
      flagged "recommended" for founder/climbing/Portuguese matches.
      06:30 daily cron, served via `GET /webhook/jarvis-radar`.
      Live-verified: 6 real Zürich events from Meetup, 2 flagged
      recommended. Eventbrite is 0 bytes from n8n's network (same
      connection-refused pattern as Indeed); Facebook returns a page with
      no usable structured data (expected - see the security discussion
      that scoped this to public-page-only, no login).
    - **Morning Briefing** (id `oBBHfQHGtuucHxMX`, new) - aggregates all
      three sources above plus Open-Meteo weather (Dällikon coords, no
      key needed) and calls DeepSeek (same credential as Jarvis Main
      Chat) for the one-line dry-Jarvis greeting. 07:30 daily cron *and* a
      `POST /webhook/jarvis-briefing/now` on-demand path (same node chain,
      both entry points converge on "Fetch Calendar") for the "what's my
      day" trigger. `GET /webhook/jarvis-briefing` serves the last cached
      run. Live-tested greeting: *"07:30. Zero events, nineteen jobs, six
      radar flags, and rain. A quiet canvas for your ambition."*
    - **Jarvis Calendar** (id `JY2UFycGLQMXTacz`, new) - currently a stub
      (`GET /webhook/jarvis-calendar` → `{events: [], notConfigured:
      true}`) since Google Calendar OAuth needs your own Cloud Console
      project and one-time browser consent. Swapping in a real Google
      Calendar node once that's done is the only remaining piece of this
      whole feature.
  - A regex bug (`<script type="application/ld+json">` assumed no other
    attributes) silently zeroed out Meetup entirely (it adds
    `data-next-head=""`) until caught via live debug-output round-trips
    rather than assumed working from a 200 status.
- **API Registry** — a "connected services" system so Jarvis knows what
  it has access to and can guide you through adding more.
  - Two new n8n workflows: **API Registry** (id `WAB1JZBAxbuPplj6`,
    `GET/POST /apis`, `DELETE /apis-delete`, `GET /apis/test`,
    `POST /apis/stage` + `GET /apis/confirm`, `POST /apis/status`) and
    **API Registry Sync** (id `pdtdfYHFIAqezIUp`, hourly, pings any
    configured test endpoints and Telegram-alerts on newly-offline
    services).
  - Real secret values are never stored in a plain file. Every credential
    lives in n8n's own encrypted credential store (created via n8n's
    REST API); the registry itself only ever holds non-secret metadata
    (name, category, status, which credential ID backs it). There is
    deliberately no unmasked "raw" endpoint — nothing sensitive is ever
    in the registry to unmask in the first place.
  - `GET /apis` self-reconciles against n8n's real credential list on
    every call, so anything added directly in n8n (not just through this
    registry) shows up automatically.
  - In chat, Jarvis can stage a new credential you give it
    (`stage_api_credential` tool) but never saves it directly — it
    returns a tap-to-confirm link, the same pattern as self-update's
    merge chip. The in-app "Add" form skips that extra step since
    tapping Add there already is your confirmation.
  - New Flutter screen `ApiManagerScreen` (gear icon in the app bar):
    list with status dots, add/delete, per-service test button,
    category grouping.
  - **Known limitation**: n8n doesn't support selecting a stored
    credential dynamically at runtime (only statically, at design time),
    and its API won't return a raw credential value back out once
    stored — so "test connection" can only check that the endpoint URL
    is reachable, not that the stored key is actually valid against it.
    Discovered by testing live, not assumed.
  - **Known limitation**: in a single very long chat conversation, the
    "what's connected" summary can occasionally include a service
    mentioned earlier that was since deleted — a memory-blending issue
    in the underlying model that two rounds of stronger prompting
    reduced but didn't fully eliminate. The registry's own endpoints
    (and the Flutter screen) are unaffected and always accurate; this
    only affects Jarvis's own chat summaries.
- Fixed two bugs surfaced while building the above: an internal
  `[fact: ...]` memory annotation (meant only for Jarvis's own use) could
  leak into a visible reply verbatim — now stripped deterministically
  before responding, not just requested via prompt; and the anti-
  hallucination wording for "don't claim self-update is done" was
  over-applying to the *unrelated* API-registry list, making Jarvis
  doubt entries that were already genuinely connected.

### Fixed
- **Self-update downloads were silently broken since the repo went
  private** — `UpdateService._downloadApk` fetched the release asset's
  `browser_download_url` directly (`github.com/.../releases/download/...`)
  with a plain unauthenticated `http.get`. That URL 404s without a signed-
  in session (confirmed: same request from a plain `curl` returns a
  9-byte "Not Found" body), so every automatic update download was saving
  that error page instead of the APK, and `OpenFilex.open()` on it failed
  or no-opped — the update *check* worked (it already went through the
  n8n proxy), only the actual download silently didn't, which is why it
  looked fine right up until "install." Fixed the same way the version
  check was: added a `GET /jarvis-release-asset?assetId=N` route to the
  "Jarvis Releases Proxy" n8n workflow (authenticated `githubApi`
  credential, `Accept: application/octet-stream`, binary response mode),
  and `_parseGithubRelease` now builds the download URL from the asset's
  numeric `id` through that proxy instead of using `browser_download_url`.
  Verified byte-for-byte: proxied download matches the GitHub asset's
  exact size (52,749,000 bytes) and is a valid zip/APK. **One-time cost**:
  since this fix is itself inside the app, the release containing it still
  has to be installed manually one last time — every release after that
  should update in place automatically.
- **Fixed a broken self-update PR that had already merged to `main`**
  (`GitHubAgentService`, from PR #16): called a `ChatMessage` constructor
  shape (`isUser`, `metadata`) and an `ApiService.post()` method that
  don't exist — didn't compile. Fixed to use the real `ChatMessage(id,
  text, sender, timestamp)` API and a direct `http.post` (matching how
  every other service in this app talks to n8n) instead of a
  never-defined generic method. Left unwired from the chat UI and the
  `/jarvis-github` webhook it targets doesn't exist in n8n yet (confirmed
  404) — this fix only makes it compile, not function; wiring it up is
  separate follow-up work. Concrete example of the README's stated
  limitation: self-update code changes need review before being trusted,
  not blind faith that a merged PR compiles.
- **"Can't install app" / "There's a problem with the app file."** Release
  builds were signed with the debug keystore
  (`signingConfig = signingConfigs.getByName("debug")`), and GitHub
  Actions runners generate a fresh, random debug keystore on every single
  job — so every CI-built APK so far had a different signing key. Android
  refuses to install an "update" whose signature doesn't match the
  currently-installed app, which is exactly what this error means. Added
  a real, stable release keystore wired in via GitHub Actions secrets
  (`KEYSTORE_BASE64`/`KEYSTORE_PASSWORD`/`KEY_ALIAS`/`KEY_PASSWORD`,
  decoded to `android/key.properties` + the `.jks` file before each
  build — see `RELEASE_SIGNING.md`); falls back to debug signing when
  those secrets aren't set, so a fresh clone still builds. **One-time
  cost**: since this key differs from every previous build's random
  debug key, the very first release built with it still can't install
  as an update — the currently-installed app needs one manual
  uninstall. Every release after that shares this same key and updates
  install cleanly.
- **Follow-up to the above**: activating the real key took five build
  attempts to actually work. `KEYSTORE_BASE64` was corrupted on the first
  try (copied from PowerShell's console display, which visually wraps
  long lines — fixed by piping to `Set-Clipboard` instead of eyeballing
  console output). Verified byte-for-byte correct after that (checksum
  matched the local file exactly), yet signing kept failing with a
  Java `KeytoolException: Given final block not properly padded` —
  the textbook wrong-password symptom — even after re-setting
  `KEYSTORE_PASSWORD`/`KEY_ALIAS`/`KEY_PASSWORD` twice. Both the
  password and the keystore were independently verified correct with a
  real local `jarsigner` signing test before concluding the values
  themselves weren't the problem. Root cause: an invisible trailing
  newline in how a secret value reached GitHub silently split it onto a
  second line once written into `android/key.properties`, truncating
  it — invisible in the base64 case (`base64 -d` ignores embedded
  whitespace) but fatal for a plain password value. Fixed by stripping
  all whitespace from these three secrets in the "Set up release
  signing" CI step before writing them, regardless of how they got
  there.

### Added
- `auto-release` CI job (`.github/workflows/build-apk.yml`): every push to
  `main` now auto-bumps the patch+build version in `pubspec.yaml` and
  pushes a matching tag, which triggers a real release build+publish.
  Previously only a manual `git tag` push cut a release, so self-update
  PRs merged via the in-app tap-to-merge chip landed silently — the code
  shipped to the repo, but `UpdateService` had nothing new to detect,
  which is what made "You're up to date" look wrong even right after a
  merge. Guards against looping on its own bump commit via a
  `[skip release]` marker in the commit message.

## [1.4.1] - 2026-07-19

### Changed
- `ApiService.sendCommand()` now posts to `$baseUrl/jarvis-chat` instead of
  `$baseUrl/command`. Purely a rename for a clearer, more descriptive
  webhook path — the "Jarvis Main Chat" n8n workflow (id
  `TBanBbEw1TtLLoc8`) and everything it does (memory, tool-calling,
  self-update triggering) is unchanged. The old `/command` path is no
  longer registered; only the app needed updating since nothing else
  called it directly.

## [1.4.0] - 2026-07-19

### Added
- **One-tap merge, right in the chat.** Self-update replies now carry a
  "TAP TO MERGE UPDATE" chip (same pattern as the Spotify chip) whenever
  the reply contains a merge link. Tapping it opens the new
  `jarvis-merge-pr` n8n webhook, which calls GitHub's merge API for that
  specific PR and shows a plain confirmation page — no more leaving the
  app to find the PR on GitHub. The same link is also sent via Telegram
  as a fallback.
- This is deliberately still human-triggered, not automatic: a real tap
  is required, every time. Full autonomous auto-merge (self-update
  waiting for CI, then merging with no human interaction at all) was
  attempted and abandoned — see README/CHANGELOG discussion; genuinely
  autonomous merging turned out to be a boundary worth keeping.

### Fixed
- The self-update webhook's response only carried the plain PR review
  URL; the merge link only reached Telegram. Now both channels get it.
- When self-update runs through the main chat's tool-calling path (not
  the direct webhook), DeepSeek's round-2 summary was paraphrasing the
  tool result and sometimes dropping the merge URL entirely — or worse,
  repeating a stale infrastructure-status claim from earlier in the
  conversation (a "workflows are inactive" report that was already
  resolved) as if it were still true. Fixed with an explicit instruction
  to copy URLs verbatim and not restate old status claims as current
  fact, plus a conversation-memory reset to clear what was already
  poisoned.
- **Removed dead client-side `autoMode`/`autoMerge` toggle** from
  `SelfUpdateService` — it never had a server-side effect once the
  design moved to tap-to-merge instead of automatic merging, and kept
  around it would only have implied a capability that doesn't exist.

## [1.3.3] - 2026-07-19

### Fixed
- **PR #7 ("Sanitize TTS text...") broke the build again — 4th time a
  self-update PR has done this (after #2, #5, #6).** It added a brand
  new `lib/services/tts_service.dart` with two type errors
  (`FlutterTts.getVoices`/`isLanguageAvailable` return `Future<dynamic>`,
  not the declared `Future<List<dynamic>>`/`Future<bool>`), and — same
  shape as PR #5's orphaned `VoiceModeView` — nothing imported this new
  class, so even a correct version would never have actually run; real
  TTS output goes through `VoiceService.speak()`. Deleted the dead
  duplicate and ported the actual sanitization logic (strip arrows,
  asterisks, underscores, bullets before speaking) into `VoiceService`
  where it's genuinely wired in.
- This is a pattern, not a one-off: every broken self-update PR so far
  drafted its change from `CHANGELOG.md`/`AGENT_LOG.md` context alone,
  with no read of the actual file it was creating/rewriting or of what
  already calls into related code. Worth fixing at the source (make the
  self-update workflow read the current file / list existing services
  before drafting) rather than continuing to catch each break after the
  fact.

## [1.3.2] - 2026-07-19

### Fixed
- **v1.3.1's tag build failed at the last step.** `flutter analyze` and
  `flutter build apk` both succeeded (proof the 1.3.1 fixes were correct),
  but `softprops/action-gh-release` failed with 403 "Resource not
  accessible by integration" — this repo's default `GITHUB_TOKEN` grants
  read-only permissions, and creating a release needs write access.
  `build-apk.yml` now declares `permissions: contents: write` explicitly.
  Confirmed via the actual Actions log, not guessed.

### Added
- Main chat agent gained three real tools, tested live against the
  running n8n instance: `get_weather` (wttr.in, no key needed),
  `convert_currency` (frankfurter.app, no key needed), and
  `send_telegram_message` (uses the existing Telegram credential —
  verified by reading the raw Telegram API response, not just trusting
  the model's own claim of success). System prompt also no longer implies
  the agent is limited to a fixed tool list; it leads with "capable
  general-purpose assistant first, tools are for real-world actions."

## [1.3.1] - 2026-07-19

### Fixed
- **Update checks always found nothing, independent of the build being
  broken.** `UpdateService` called `api.github.com` directly with no auth
  header. `xauuuz/PersonalAI` is a private repo, so that request always
  404'd — even a perfectly good release would never have been seen.
  `versionCheckUrl` now points at the new "Jarvis Releases Proxy" n8n
  workflow (id `wkVPoVd2xzDrpGTU`), which holds the real GitHub credential
  server-side and mirrors the same `releases/latest` /
  `releases?per_page=N` response shapes this class already expected —
  same pattern as self-update and the main chat brokering GitHub access
  through n8n instead of embedding another token in the client.
- **The build had been silently broken since PR #2.** Three self-update
  PRs (#2 "Add MusicService...", #5 "Add always-listening voice mode...",
  #6 "Add auto-merge mode...") got merged without anyone running
  `flutter analyze` on the result — this is the actual root cause behind
  "the agent can't do nothing" and "can't pull updates": every CI build
  since has been failing at the `flutter analyze` step, before it ever
  reaches `flutter build apk`, so no release has been cuttable at all.
  Specifically:
  - `MusicService` (PR #2) was rewritten from scratch with a different,
    incompatible API (`playSearch`/`openUri`), losing the
    `extractPlayIntent`/`searchAndOpen`/`findSpotifyLink`/`openLink`
    methods that `JarvisController` and `ChatBubble` actually call.
    Restored the original API, keeping the newer version's
    installed-app-not-found fallback to a web search as an enhancement.
  - `SelfUpdateService` (PR #6) was rewritten to a static-only class
    referencing a `../models/approval_kind.dart` file and an
    `ApiService.apiKey` getter that don't exist, and dropped the
    `looksLikeUpdateRequest`/`requestChange` methods `JarvisController`
    calls. Restored the original API; kept the new auto-merge *toggle*
    (`SelfUpdateService.autoMode`/`setAutoMode`, persisted, default
    **off**) as a real but currently inert flag — the n8n workflow
    doesn't act on it yet, so turning it on today does nothing except
    flag the request. Deliberately not wiring an actual auto-merge path
    without your sign-off, since that removes the PR-review safety gate
    you originally asked for.
  - `lib/views/voice_mode_view.dart` (PR #5) created a second,
    parallel `VoiceModeView` in the wrong directory, importing
    `chat_service.dart` / `tts_service.dart` / `listening_ring.dart` —
    none of which exist under those names. It was never wired into the
    app (the real one, `lib/widgets/voice_mode_view.dart`, was
    untouched); deleted the orphaned duplicate.

  Root cause of the pattern: the self-update workflow drafts each file
  from `CHANGELOG.md`/`AGENT_LOG.md` context alone, never reading the
  actual current content of the file it's about to overwrite or the
  files that call into it — so a plausible-looking full-file rewrite can
  silently break every caller. Worth hardening before relying on
  self-update again (see AGENT_LOG.md / a future changelog entry for
  that fix).
- **Notifications no longer fire while the app is open.** `JarvisController`
  now tracks foreground/background via `WidgetsBindingObserver`, and every
  local notification is skipped whenever the app is in the foreground —
  they're only useful for alerting you to a reply while you're away.

## [1.3.0] - 2026-07-19

### Added
- "Jarvis Main Chat" n8n workflow (id `TBanBbEw1TtLLoc8`) — the chat
  screen's new backend, replacing the port-3000 Node.js server. A
  tool-using DeepSeek agent with `read_repo_file`, `list_repo_files`,
  `trigger_self_update`, and `fetch_url` tools; `CHANGELOG.md`/
  `AGENT_LOG.md` are injected as context on every turn.
- "Jarvis Health" n8n workflow (id `FGKMllVkO9bGbcMY`) — a trivial GET
  webhook returning 200, since `ApiService.checkHealth()` needed
  something to poll at the new base URL.

### Changed
- `ApiService.baseUrl` now points at `http://63.250.60.211:5678/webhook`
  instead of the port-3000 server. Request/response shapes are unchanged,
  so no other app code needed to change.

### Fixed
- The main chat backend had no GitHub/internet tool access and no
  awareness of what the self-update pipeline had done — this is the
  actual reason for this release. See README's "Main chat backend"
  section for the full story and the safety tradeoff it introduces
  (the approval-gate card can now be bypassed by phrasing that reaches
  the agent's own `trigger_self_update` tool instead of the client-side
  keyword matcher — the PR-review gate remains the real safety boundary
  either way).
- DeepSeek can issue parallel tool_calls even with `parallel_tool_calls:
  false` requested; the workflow only executes the first and now stubs
  tool responses for any extras so the API call doesn't get rejected as
  malformed.
- When told it can't make another tool call, DeepSeek sometimes leaked a
  raw special-token tool-call attempt into the reply text instead of
  answering — the workflow now tells it explicitly it's out of tool
  calls, and strips any leaked tokens as a fallback either way.

### Fixed (same day, n8n-only — no app version bump, no code in this repo changed)
Initial testing of the 1.3.0 backend surfaced three more real bugs, found
and fixed by actually exercising the workflow rather than assuming it
worked:
- **No conversation memory.** Every message was a brand-new conversation —
  the model had no idea what was said a turn ago, making any back-and-forth
  (e.g. a clarifying question followed by "yes, go ahead") impossible.
  Fixed with `$getWorkflowStaticData('global')`: a rolling window of the
  last ~15 exchanges is now injected into every call and appended to after
  every reply. Verified live — told it a fact in one message, asked for it
  back in a separate request, got the right answer.
- **Self-update over-investigating instead of acting.** Given a clear
  build request, the model would sometimes call `list_repo_files` "to
  check first" instead of `trigger_self_update` — and since only one tool
  call happens per turn, investigating first meant the actual update never
  fired. Fixed with an explicit instruction to call `trigger_self_update`
  immediately for clear requests, plus lowering that call's temperature
  (0.4 → 0.15) for more consistent tool-choice behavior.
- **False "already done" claims.** After a turn where the model said
  "I'll submit the PR now" without actually calling the tool (the bug
  above), a later turn would read that back from memory and claim the
  update was already shipped — pure hallucination, no PR existed. Fixed by
  annotating the *stored* copy of any tool-free reply (never shown to the
  user) with an explicit fact-check note, so the model's own history can't
  be misread as a completed action it only ever talked about.

All three verified against real GitHub state, not just plausible-looking
replies: a genuine PR (#4, `lib/utils/wittiness_score.dart`) was opened
end-to-end from a single natural-language chat message after these fixes
landed.

## [1.2.1] - 2026-07-19

### Fixed
- The v1.1.0 and v1.2.0 release APKs were built with plain
  `flutter build apk --release`, without `--dart-define=N8N_API_KEY=...`
  — since the key moved out of hardcoded source in 1.1.0, those two builds
  shipped with an empty key, so the agent dashboard silently couldn't
  authenticate against n8n. This build passes the key at build time
  correctly. No code changed, just the build command.

## [1.2.0] - 2026-07-19

### Added
- `AGENT_LOG.md` — append-only self-update run history, read as short-term
  memory by the n8n workflow before drafting each change, appended to
  after every run.
- The "Jarvis Self-Update" n8n workflow (id `hcNq4YJZFF81cYR9`): Webhook →
  fetch `CHANGELOG.md`/`AGENT_LOG.md` from GitHub → DeepSeek drafts a
  single-file change as strict JSON → create branch → commit the file +
  an `AGENT_LOG.md` entry → open a PR (no auto-merge) → Telegram status
  ping → reply to the app. GitHub API calls need a credential added
  manually in n8n (can't be done by an agent — see README).
- `UpdateService.listReleases()` and `VersionHistorySheet` — a rollback
  view (hold the update icon) listing past GitHub releases with a
  reinstall option, plus an honest note that Android blocks installing a
  lower version number over a newer one.
- A "DeepSeek API" n8n credential (header auth), reusing the key already
  configured for this project.

### Changed
- `SelfUpdateService.webhookUrl` and `UpdateService.versionCheckUrl` now
  point at the real n8n webhook and `xauuuz/PersonalAI`'s releases feed
  instead of being blank placeholders. Both still fail safely (clear error
  message) until the GitHub credential is wired and the workflow is
  activated.

## [1.1.0] - 2026-07-19

### Added
- Voice-only chat mode (`VoiceModeView`): fullscreen HUD ring with no text,
  reacting to listening/speaking/thinking state. Toggled via the waveform
  icon in the app bar.
- TTS voice picker (`VoicePickerSheet`): lists on-device voices, lets the
  user preview and select one, persists the choice. Auto-suggests an en-GB
  voice by default as the closest free approximation to the movie JARVIS
  (no bundled "Iron Man voice" exists on-device; a true match needs a
  hosted neural TTS with voice cloning, e.g. ElevenLabs, which needs its
  own API key and isn't wired in).
- Spotify hand-off (`MusicService`): "play some jazz" / "put on X" opens
  Spotify's search results via the `spotify:` URI scheme; Jarvis replies
  containing a `spotify:` or `open.spotify.com` link get an "OPEN IN
  SPOTIFY" chip in the chat bubble. No Spotify Web API/OAuth — this only
  hands off to the Spotify app already installed on the phone.
- Self-update pipeline scaffolding:
  - `SelfUpdateService` — detects "update the app" / "add a feature"
    style requests, gates them behind the approval card
    (`ApprovalKind.selfUpdate`), and POSTs approved requests to an n8n
    webhook (URL left blank until that workflow exists — see README).
  - `UpdateService` — checks a GitHub Releases API URL, compares against
    the running app's version, downloads and prompts install of a newer
    APK (`open_filex`, with `FileProvider`/`REQUEST_INSTALL_PACKAGES`
    manifest config).
  - `.github/workflows/build-apk.yml` — CI: `flutter analyze` + build on
    every push/PR; tags matching `v*` also cut a GitHub Release with the
    APK attached, which `UpdateService` polls.
- `CHANGELOG.md` (this file).

### Changed
- n8n API key moved out of source (`lib/services/api_service.dart`) into
  a build-time `--dart-define=N8N_API_KEY=...` value, so it can't leak via
  git history. Builds still work without it; the agent dashboard just
  won't authenticate against n8n.
- TTS voice picker only lists English-locale voices (`en-*`) instead of
  every language installed on the device — the point was more English
  accent choices, not a language switcher. Falls back to the full list if
  the device somehow has zero English voices.
- Mic button now registers on tap-down/tap-up instead of long-press, so
  short taps start listening immediately instead of needing to clear the
  platform's ~500ms long-press threshold first.

### Fixed
- **Android microphone not working.** Root cause: mic permission was
  requested lazily on first mic-button press, but `SpeechToText.initialize()`
  ran at app boot *before* that — on Android, calling `initialize()`
  without permission already granted permanently marks the recognizer
  unavailable for the rest of the app session. Fixed by requesting
  permission before `initialize()`, plus a `retryInit()` path if the user
  grants permission later from system settings.
- Missing Android 11+ package-visibility `<queries>` entries for
  `android.speech.RecognitionService` / `RECOGNIZE_SPEECH` — without
  these, `initialize()` silently reports no recognizer available even
  with `RECORD_AUDIO` granted.

### Removed
- Firebase Cloud Messaging (`firebase_core`/`firebase_messaging`).
  `firebase_core` declares experimental Windows plugin support, and its
  prebuilt Windows C++ SDK (`firebase_app.lib`) is binary-incompatible
  with newer MSVC toolchains (missing STL vectorized-intrinsic symbols at
  link time). Since FCM was Android-only by design anyway (no official
  FlutterFire Windows support) and local notifications already cover
  task-completion/approval alerts on both platforms, the dependency was
  dropped rather than block the Windows build. See README for how to add
  it back for an Android-only build.

## [1.0.0] - 2026-07-18

### Added
- Initial release: dark HUD-style UI (deep navy background, glowing cyan
  accents, animated circular listening ring, arc-reactor chat avatars).
- Press-to-talk voice input (`speech_to_text`) and spoken replies
  (`flutter_tts`), with a text field fallback.
- Chat history persisted locally via `shared_preferences`.
- Status bar: server health (polled every 15s), active n8n agent count,
  last-action timestamp.
- Client-side approval gate (`ApprovalService`) for commands that look
  like they'd spend money, hit a paid API, or create an account.
- Agent dashboard (swipe/tap to switch): lists n8n workflows from
  `GET /api/v1/workflows`.
- Local notifications (`flutter_local_notifications`) on task completion.
- Android and Windows build targets.
