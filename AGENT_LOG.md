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

## 2026-07-19T02:03:05.871Z
- Request: Add a new file lib/utils/uptime_formatter.dart with a function formatUptime(Duration d) that returns a human readable string like "2h 15m". It should format the duration to show hours and minutes (e.g. "2h 15m"), omitting hours if zero (e.g. "45m"), and omitting minutes if zero (e.g. "3h"). If the duration is zero, return "0m".
- File: lib/utils/uptime_formatter.dart
- Summary: Add formatUptime utility function for human-readable duration strings.
- Changelog: - Added `formatUptime(Duration)` in `lib/utils/uptime_formatter.dart` for human-readable uptime strings (e.g. "2h 15m").

## 2026-07-19T02:09:38.953Z
- Request: Add a new file lib/utils/wittiness_score.dart with a function wittinessScore(String text) that returns an int from 0-100 based on text length as a simple placeholder heuristic. For example, very short text scores low, medium text scores medium, long text scores high — just a placeholder that can be refined later.
- File: lib/utils/wittiness_score.dart
- Summary: Add wittinessScore placeholder heuristic based on text length.
- Changelog: - Added `wittinessScore(String)` in `lib/utils/wittiness_score.dart` as a simple placeholder heuristic (text length → 0-100).

## 2026-07-19T02:20:27.575Z
- Request: Add an always-listening voice mode toggle to the voice chat. The user should not need to push a button to speak. When always-listening mode is enabled, the voice mode view should continuously listen for speech — when silence is detected, process what was said and send it as a message, then immediately start listening again. Add a toggle to switch between always-listening and push-to-talk modes. The existing push-to-talk functionality must not be broken. The voice mode view should show a persistent listening indicator when in always-listen mode, and the mic button should be hidden or replaced with the toggle.
- File: lib/views/voice_mode_view.dart
- Summary: Add always-listening voice mode toggle to voice mode view
- Changelog: - Added always-listening voice mode toggle to `VoiceModeView`: when enabled, continuously listens for speech and processes on silence, with persistent indicator; push-to-talk remains functional.

## 2026-07-19T02:23:00.556Z
- Request: Change the self-update pipeline so that when the user confirms an update via the approval card (ApprovalKind.selfUpdate), the app doesn't just POST to the n8n webhook — it should also automatically merge the PR and trigger the build. Currently the n8n workflow only opens a PR for human review. Instead, after the PR is opened, the workflow should auto-merge it (if the user confirmed via the app), and the CI build-apk workflow should run and cut a release automatically. The app's UpdateService should then detect the new release and prompt the user to install it. The user wants a single "confirm" tap in the app to go from request to installed update, without manually visiting GitHub. Do not remove the PR review gate entirely — keep it as an option, but add an "auto" mode where confirmed updates skip the manual review step and go straight to merge + build + install.
- File: lib/services/self_update_service.dart
- Summary: Add auto-merge mode to SelfUpdateService: when enabled, confirmed updates skip manual PR review and go straight to merge + build + install.
- Changelog: - Added auto-merge mode to `SelfUpdateService`: when enabled via a toggle, confirmed updates skip manual PR review and the n8n workflow auto-merges the PR, triggers CI build, and cuts a release for automatic install.
