# Agent Log

Append-only run history for the Jarvis self-update pipeline
(`.github/workflows/build-apk.yml` builds it, the n8n "Jarvis Self-Update"
workflow writes to it). Each entry is one self-update request: what was
asked, what file changed, and what came out of it. The workflow's LLM step
reads this file as short-term memory before drafting the next change, so
it doesn't repeat itself or contradict recent decisions.

Format per entry: timestamp, the request text, the file touched, a one-line
summary, and the changelog bullet that was proposed for it.
