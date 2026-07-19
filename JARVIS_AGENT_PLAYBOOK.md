# Jarvis Coding Agent — Playbook

This is the operating guide for the autonomous coding agent wired up in
`.github/workflows/jarvis-agent.yml` (`anthropics/claude-code-action`). It
is a second, standing instance of Claude Code that acts on this repo on
its own — this file has no real credential values in it on purpose (see
"Credentials" below).

## How to invoke it

- **New task**: open a GitHub issue describing what you want, then add the
  `jarvis-task` label. It picks up the issue body as its brief and works
  it end-to-end — plans, writes the code, runs `flutter analyze`, opens a
  PR — without needing anyone to approve each step along the way.
- **Follow-up / review**: comment `@claude ...` on any issue or PR for
  interactive back-and-forth (code review, "also handle X", questions).

## Scope

This agent works on **this repo only** — the Flutter app, its CI, and its
docs. It does not have credentials for n8n, Firebase, DeepSeek, or
Telegram, and shouldn't be given any — those systems are Jarvis's *own*
backend, driven by the n8n "Jarvis Main Chat" and "API Registry" workflows
(see `README.md`), not by this GitHub-side agent. If a task genuinely
needs a change on that side, it should say so in the PR description
rather than attempt it — a human wires up n8n changes via
`http://63.250.60.211:5678`.

## What it does NOT do

- **Never pushes directly to `main` or merges its own PRs.** This matches
  the existing self-update pipeline's rule (see README's "Self-update
  pipeline" section): the safety boundary here has never been "ask before
  each step," it's "nothing ships without a PR getting reviewed." Since a
  merge to `main` auto-releases a signed APK that installs as a trusted
  *update* over the real app on your phone, that review step stays a hard
  line, not a style preference.
- Doesn't touch `android/key.properties`, `android/app/*.jks`,
  `android/app/google-services.json`, or anything else covered by
  `.gitignore` for being credential-shaped.
- Doesn't modify `.github/workflows/*.yml` secrets, repo settings, or its
  own permissions.
- Doesn't force-push, delete branches other than its own working
  branches, or touch tags/releases directly (that's `auto-release`'s job).

## Conventions to follow (match the rest of the repo)

- Read `CHANGELOG.md` and `AGENT_LOG.md` first — same reason the
  self-update pipeline does: don't repeat work or contradict recent
  decisions.
- One logical change per PR, small and reviewable — not a sweeping
  refactor bolted onto a feature request.
- Add a `CHANGELOG.md` entry under "Unreleased" for anything
  user-visible.
- Match existing style: HUD dark theme (`lib/theme/hud_theme.dart`),
  no comments unless the *why* is non-obvious, Provider for state.
- `flutter analyze` clean before opening the PR.

## Credentials

- **`ANTHROPIC_API_KEY`** (repo secret) — a dedicated Anthropic API key
  for this agent only. Not shared with anything else in this project.
  Set it at Settings → Secrets and variables → Actions.
- **GitHub access** — comes from the Actions-native `GITHUB_TOKEN`,
  automatically scoped to this one repo by GitHub itself (not a
  hand-issued PAT). The workflow's `permissions:` block further narrows
  it to `contents: write`, `pull-requests: write`, `issues: write` —
  nothing broader.
- No other secret lives in this file, the workflow, or anywhere this
  agent can read. If a task needs an n8n/Firebase/DeepSeek/Telegram
  credential, that's a sign the task is out of this agent's scope (see
  "Scope" above) — flag it in the issue instead of trying to source the
  credential.

## Setup checklist (one-time, human-only)

1. Install the Claude GitHub App: <https://github.com/apps/claude>
   (repo admin required).
2. Add the `ANTHROPIC_API_KEY` repo secret (Settings → Secrets and
   variables → Actions → New repository secret).
3. Create the `jarvis-task` label (Issues → Labels → New label) if it
   doesn't already exist.
4. Open a test issue, add the label, confirm the agent responds.
