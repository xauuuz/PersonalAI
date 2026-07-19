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
