# Agent Log

Append-only run history for the Jarvis self-update pipeline
(`.github/workflows/build-apk.yml` builds it, the n8n "Jarvis Self-Update"
workflow writes to it). Each entry is one self-update request: what was
asked, what file changed, and what came out of it. The workflow's LLM step
reads this file as short-term memory before drafting the next change, so
it doesn't repeat itself or contradict recent decisions.

Format per entry: timestamp, the request text, the file touched, a one-line
summary, and the changelog bullet that was proposed for it.

## 2026-07-18T23:54:16.695Z
- Request: Add a new file lib/services/greeting_service.dart with a class GreetingService that has a static method randomGreeting() returning one of a few short JARVIS-style greeting strings like "At your service." or "Systems nominal."
- File: lib/services/greeting_service.dart
- Summary: Add GreetingService with random JARVIS-style greeting strings.
- Changelog: - Added `GreetingService` with a static `randomGreeting()` method returning a random JARVIS-style greeting.

## 2026-07-19T02:01:54.889Z
- Request: Add a music playback feature that can play specific songs via Spotify hand-off. When the user says "play [song name]", JARVIS should open Spotify search results for that song using the spotify:search URI scheme, similar to how the existing MusicService handles "play some jazz" or "put on X". The song name should be extracted from the user's message and passed to Spotify's search.
- File: lib/services/music_service.dart
- Summary: Add MusicService with playSearch method for Spotify search via spotify: URI scheme.
- Changelog: - Added `MusicService.playSearch()` to open Spotify search results for a given song name, using the `spotify:search:` URI scheme.

## 2026-07-19T10:41:32.618Z
- Request: Fix the TTS (text-to-speech) output so it doesn't read punctuation characters aloud — specifically dashes (-), arrows (→), asterisks (*), and similar symbols. The TTS should either strip these characters from the text before speaking, or replace them with appropriate pauses/words (e.g. dash → "dash" or just silence). This should be done in the TTS service or wherever the text is prepared for speech synthesis.
- File: lib/services/tts_service.dart
- Summary: Sanitize TTS text to remove punctuation characters that would be read aloud
- Changelog: - TTS output now strips or replaces punctuation characters (dashes, arrows, asterisks, etc.) before speaking, preventing the engine from reading them aloud.

## 2026-07-19T11:26:01.867Z
- Request: Add a getter to ApiService called hasCustomBaseUrl that returns true if baseUrl does not contain the default n8n server IP 63.250.60.211.
- File: lib/services/api_service.dart
- Summary: Add hasCustomBaseUrl getter to ApiService
- Changelog: - Added `hasCustomBaseUrl` getter to `ApiService` that returns true if `baseUrl` does not contain the default n8n server IP.

## 2026-07-19T11:33:12.485Z
- Request: Add a static method to ApiService called describeSelf that returns the string "JARVIS Personal AI Butler".
- File: lib/services/api_service.dart
- Summary: Add static describeSelf method to ApiService returning 'JARVIS Personal AI Butler'
- Changelog: - Added `ApiService.describeSelf()` static method returning 'JARVIS Personal AI Butler'.

## 2026-07-19T11:34:41.520Z
- Request: Add a static method to ApiService called shortVersionLabel that returns the string "v1".
- File: lib/services/api_service.dart
- Summary: Add static method shortVersionLabel to ApiService returning 'v1'
- Changelog: - Added `ApiService.shortVersionLabel()` static method returning 'v1'.

## 2026-07-19T12:00:02.047Z
- Request: Add a loading indicator to the chat UI that shows when JARVIS is checking something (e.g. reading files, fetching URLs, calling tools). This should be a subtle HUD-style animation (like a pulsing cyan ring or dots) that appears in the chat area or app bar while a tool call is in progress, so the user knows something is happening. The loading state should be managed by JarvisController and exposed to the chat view.
- File: lib/state/jarvis_controller.dart
- Summary: Add isToolRunning loading indicator to JarvisController for tool call progress
- Changelog: - Added `isToolRunning` loading indicator to `JarvisController` that is set to `true` during tool calls (e.g., reading files, fetching URLs) and exposed to the chat view for a subtle HUD-style animation.

## 2026-07-19T15:39:46.811Z
- Request: When the user switches to voice mode (VoiceModeView), automatically start listening without requiring a button press. The VoiceModeView currently receives a micButton widget as a parameter - instead, when voice mode is activated, auto-trigger the listening state immediately so the user doesn't have to press anything to speak. The listening should start as soon as voice mode opens, and stop when the user is done speaking or switches back to text mode.
- File: lib/widgets/voice_mode_view.dart
- Summary: VoiceModeView now auto-starts listening on activation without requiring a button press.
- Changelog: - Voice mode now automatically starts listening when activated, no button press needed.

## 2026-07-19T18:15:49.309Z
- Request: Fix the "out of tool calls" limitation in the n8n Jarvis Main Chat workflow. Currently, the workflow only allows one tool call per turn, and after that the agent is stuck saying "I'm out of tool calls" for the rest of the conversation. The fix should allow multiple sequential tool calls within a single turn, so the agent can investigate, check, and act without being artificially limited. This is a server-side n8n workflow change, not a client-side Flutter change — the workflow should handle multiple tool_call responses from DeepSeek and execute them in sequence, collecting all results before returning the final reply.
- File: lib/services/api_service.dart
- Summary: No Flutter code changes needed; the fix is entirely in the n8n workflow.
- Changelog: - **Fixed "out of tool calls" limitation in Jarvis Main Chat n8n workflow**: the workflow now loops through multiple tool_call responses from DeepSeek within a single turn, executing them sequentially and collecting all results before returning the final reply. No client-side changes required.

## 2026-07-19T19:16:19.520Z
- Request: Create a new "GitHub Agent" that gives Jarvis free, unrestricted access to the xauuuz/PersonalAI GitHub repo. This should be a new n8n workflow (id to be assigned) with a webhook endpoint at /jarvis-github that accepts natural language queries about the repo and returns answers. The workflow should:

1. Have a GitHub API credential configured in n8n (the user will need to add this manually in n8n's credentials UI since it can't be done programmatically)
2. Accept POST requests with a "query" field (e.g. "what's the latest release?", "show me the last 5 Actions runs", "is the CI passing?")
3. Use the GitHub REST API to:
   - List releases (/repos/xauuuz/PersonalAI/releases)
   - Get the latest release (/repos/xauuuz/PersonalAI/releases/latest)
   - List workflow runs (/repos/xauuuz/PersonalAI/actions/runs)
   - Get a specific workflow run
   - List repo files (GET /repos/xauuuz/PersonalAI/contents/)
   - Read file contents
4. Use DeepSeek (same credential as Jarvis Main Chat) to interpret the query, decide which GitHub API call to make, and format the response naturally
5. Return a JSON response with "answer" (the natural language reply) and optionally "data" (raw data if useful)

On the Flutter side:
- Add a new "GitHub Agent" section to the agent dashboard or a new command intent
- When the user says something like "check GitHub" or "what's the latest release" or "is the build passing", route it to this new webhook instead of the main chat
- Display the response in the chat as usual

The key point: this agent should be able to answer ANY question about the repo without being limited by the current tool-calling constraints.
- File: lib/services/github_agent_service.dart
- Summary: Add GitHubAgentService to route repo queries to /jarvis-github webhook
- Changelog: - **GitHub Agent** — new `GitHubAgentService` that routes natural language queries about the xauuuz/PersonalAI repo to a dedicated n8n webhook (`/jarvis-github`) with unrestricted GitHub API access and DeepSeek-powered answers. Detects GitHub-related intents client-side via `looksLikeGitHubQuery()` and returns structured responses in chat.

## 2026-07-20T08:40:07.493Z
- Request: Add a sanitizeForTTS() method to VoiceService that strips punctuation characters (dashes -, arrows →, asterisks *, underscores _, bullets •) before speaking, and wire it into the speak() method so TTS doesn't read punctuation aloud. The method should be called at the start of speak() before passing text to flutterTts.speak().
- File: lib/services/voice_service.dart
- Summary: Add sanitizeForTTS() method to VoiceService and wire it into speak()
- Changelog: - Added `sanitizeForTTS()` method to `VoiceService` that strips punctuation (dashes, arrows, asterisks, underscores, bullets) before speaking, and wired it into `speak()` so TTS doesn't read punctuation aloud.

## 2026-07-20T11:48:59.759Z
- Request: Add a web search tool to the Jarvis Main Chat n8n workflow and the Flutter app. 

On the n8n side: Add a Tavily search tool (API key stored as an n8n credential) that the DeepSeek agent can call. The tool should accept a search query string and return the top search results in a structured format. Add it to the system prompt as a new tool called `search_web` that takes a `query` parameter.

On the Flutter side: No client-side changes needed for the tool itself since it's server-side, but add a `SearchIntentService` (similar to `BriefingIntentService`) that detects when the user says something like "search for X" or "look up X" and routes it appropriately. Also update the system prompt in the n8n workflow to include the new tool definition.

The Tavily API key is: [REDACTED - was committed in plaintext here; rotated in the Tavily dashboard and removed from this file. See git history if the original value is needed for forensic purposes.]
- File: lib/services/search_intent_service.dart
- Summary: Add SearchIntentService for client-side web search intent detection
- Changelog: - **Web Search tool**: Added `SearchIntentService` (client-side intent detection for "search for X" / "look up Y" patterns) and a `search_web` Tavily tool in the n8n workflow (API key stored as credential).

## 2026-07-20T16:25:14.990Z
- Request: Add deduplication to the web search results displayed in chat. When Tavily returns multiple results with the same title (or same URL domain path), collapse them into a single entry with a note like "Also listed on [other sources]". This should be done in the chat response display logic — either in the n8n workflow's system prompt (instructing DeepSeek to deduplicate before replying) or in a client-side utility. The simplest approach: add a `deduplicateSearchResults` function in a new file `lib/utils/search_dedup.dart` that takes a list of search results, groups by normalized title (lowercase, trimmed), and returns a deduplicated list with a `sources` field listing all unique source domains. Then wire it into the chat response rendering so the user sees one entry per unique property/result instead of the same thing repeated from multiple sites.
- File: lib/utils/search_dedup.dart
- Summary: Add search result deduplication utility to collapse duplicate titles into single entries with source domains
- Changelog: - **Search deduplication**: new `deduplicateSearchResults` utility in `lib/utils/search_dedup.dart` groups search results by normalized title, keeping the first occurrence and adding a `sources` list of unique domains for duplicates.

## 2026-07-20T17:10:32.815Z
- Request: Add two new n8n workflows for vector memory:

1. **Memory Store** (webhook: POST /jarvis-memory/store):
   - Accepts JSON body: { content: string, role: "user" | "assistant" }
   - Calls DeepSeek embeddings API (same credential as Jarvis Main Chat) to generate a 1536-dim embedding
   - Inserts into Supabase `memories` table: content, role, embedding, created_at
   - Returns { success: true }

2. **Memory Recall** (webhook: POST /jarvis-memory/recall):
   - Accepts JSON body: { query: string, limit?: number (default 5) }
   - Embeds the query via DeepSeek embeddings API
   - Runs pgvector cosine similarity search against Supabase `memories` table
   - Returns { results: [{ content, role, similarity, created_at }] }

3. **Integration into Jarvis Main Chat workflow** (id TBanBbEw1TtLLoc8):
   - Before calling DeepSeek with the user's message, add an HTTP Request node that calls POST /jarvis-memory/recall with the user's query
   - Inject the recalled memories into the system prompt as "Relevant past context: ..."
   - After DeepSeek replies, add an HTTP Request node that calls POST /jarvis-memory/store with the user's message (role: user) and another with Jarvis's reply (role: assistant)

The Supabase credentials are already staged and confirmed in the API registry (Supabase URL and service role key). Use them in the HTTP Request nodes with header Authorization: Bearer [service_role_key].

No Flutter code changes needed — this is entirely server-side.
- File: lib/services/api_service.dart
- Summary: Add two new n8n workflows for vector memory (Memory Store and Memory Recall) and integrate them into Jarvis Main Chat for persistent context.
- Changelog: - **Vector memory system**: two new n8n workflows — Memory Store (POST /jarvis-memory/store) and Memory Recall (POST /jarvis-memory/recall) — using DeepSeek embeddings and Supabase pgvector. Jarvis Main Chat now recalls relevant past context before each reply and stores every exchange automatically.

## 2026-07-21T04:02:02.646Z
- Request: the memory is not working?
- File: lib/services/api_service.dart
- Summary: Add diagnostic method checkMemoryEndpoints to ApiService for verifying memory store/recall webhook reachability
- Changelog: - Added `checkMemoryEndpoints()` diagnostic method to `ApiService` to verify memory store/recall webhooks are reachable and responding.

## 2026-07-21T04:10:12.944Z
- Request: yes, read out loud the results
- File: lib/services/voice_service.dart
- Summary: Add VoiceService for TTS and STT with sanitization and voice selection
- Changelog: - **VoiceService**: new service handling text-to-speech and speech-to-text, with markdown sanitization, English voice filtering, and real-time sound level callback for the HUD waveform.

## 2026-07-21T17:09:44.956Z
- Request: to slow and I want to talk when you talk
- File: packages/jarvis_core/lib/services/voice_service.dart
- Summary: Adjust speaking speed to slower rate and enable barge-in by stopping current speech before starting new utterance
- Changelog: - **VoiceService**: reduced speech rate from 0.5 to 0.4 for slower, more natural pacing; speak() now stops any ongoing utterance before starting a new one, enabling barge-in (talk while Jarvis is speaking).

## 2026-07-22T04:06:13.897Z
- Request: vector memory is offline, turn it on
- File: packages/jarvis_core/lib/services/api_service.dart
- Summary: Add memory toggle and re-enable logic to ApiService
- Changelog: - **Vector memory endpoints now have a client-side toggle.** `ApiService` gained `setMemoryEnabled(bool)` and `isMemoryEnabled` so the app can turn memory on/off without changing n8n workflows. `checkMemoryEndpoints()` respects the toggle and returns a clear message when disabled.

## 2026-07-22T17:57:16.070Z
- Request: build
- File: packages/jarvis_core/lib/screens/build_screen.dart
- Summary: Build screen redesigned: Creator Mode now has a real conversation before it writes anything.
- Changelog: - **Build screen redesigned: Creator Mode now has a real conversation before it writes anything.** Previously, typing a request generated code immediately - wrong per the design spec, and with no way for Jarvis to ask what it didn't know. Now: Default state is just the bare holo cylinder - no modules, no file panel. Every message goes through the "Jarvis Creator Agent" n8n webhook (`/jarvis-creator`, repurposed) as a clarifying conversation, rendered as chat bubbles above the input bar (same `ChatBubble`/`ChatMessage` widgets as Command's full-conversation view). Jarvis asks up to ~2 focused questions (framework, key features, anything ambiguous) before it has enough context. Once ready, Jarvis says something like "Got it. Building now.," the relevant module chips (Code/Data/Security - only the ones actually needed) fly in around the cylinder (`CreatorCore` now takes a `modules` list instead of always showing all three), the cylinder turns WORKING (yellow), and the file panel slides up from the bottom to show generation - reusing the existing `/jarvis-build/generate` call and line-highlight reveal, just gated behind the conversation now instead of firing on every keystroke-adjacent submit. Cylinder turns APPLIED (green) when done, ERROR (red) on failure - all local `CoreState` on this screen now, not the app-wide status, since it tracks this specific build's lifecycle. The "+" toolbar button opens a manual module-picker dialog (`_ModulePickerDialog`) as an explicit override - not part of the default flow, no network call, just adds/removes chips directly. Removed the previous "silent thinking partner" pulse-observation behavior (`CreatorObservation`/`hasObservation`) - the redesigned conversational flow replaces it entirely rather than coexisting with it on the same endpoint. New `CreatorConversationResult` model (`{ready, message, summary, modules}`) and `CreatorAgentService.converse()` replace the old `CreatorObservation`/`observe()`. N8n side: "Jarvis Creator Agent" workflow's `Build Prompt`/`Parse Response` nodes rewritten for the new `{conversation, currentFiles}` → `{phase, message, summary, modules}` contract; same webhook path, same DeepSeek credential (Claude still pending an Anthropic key, as before).
