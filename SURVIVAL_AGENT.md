# Survival Agent / AGI Network

Jarvis's economic foundation: a small network of agents (Survival, Jarvis,
and on-demand specialists) that research revenue opportunities, propose and
run small experiments, learn from the results, and report back - with the
long-term goal of covering Jarvis's own running costs.

Built in phases, each on its own branch/PR rather than direct to `main` -
this is higher-stakes than most of this app (real money, autonomous
processes, self-created agents), so it gets the slower, reviewed path.

## One deliberate change from the original spec

The original design had the experiment runner spend money autonomously up
to "10% of current balance," only looping Paulo in above some threshold or
for irreversible actions. That's not what got built. **Every experiment
that involves spending real money requires an explicit approval before it
can move past `status = 'proposed'`** in the `experiments` table - there is
no threshold below which a spend executes unsupervised.

This mirrors the pattern this app already uses for `trigger_self_update`
and `trigger_coding_agent`: draft the action, send it for review (Telegram,
in this case), never execute the risky part unattended. Research, ranking,
and analysis stay fully autonomous - only the actual movement of money gets
a human in the loop, every time, regardless of amount. Sizing rules (max
10% of current balance per experiment, max 3 running simultaneously, kill
on negative ROI after 72h) apply on top of the approval gate, not instead
of it - see Constraints below.

## Deploying agent code without SSH

n8n's own `Execute Command` node turned out not to be installed on this
instance at all (confirmed: activating a workflow that used it failed
with `Unrecognized node type`), and its `SSH` node needs an SSH
credential added through n8n's own UI - both ruled out. What's actually
running instead: `survival_agent/deploy_server.py`, a stdlib-only Python
HTTP server bound to `127.0.0.1` (never reachable from outside the VPS),
started once under PM2. The live "Jarvis Deploy" n8n workflow
(`POST /jarvis-deploy`) is just a thin pass-through to it - forwards the
request, forwards the response, does no validation or execution of its
own. `deploy_server.py` is the single source of truth for the shared
secret, the allowlist check, and the actual `pm2 start/stop/restart`
call (via `subprocess` with an argv list, never a shell string, so it's
not command-injectable regardless of input).

Same deploy gate as originally designed:

- `stop`/`restart` work on any already-registered `agent_name` freely.
- `start` only works if `script_path` is already listed in
  `n8n/deploy_allowlist.json` - a file that's only ever edited via a
  human-reviewed PR (same as self-update). Merging that PR *is* the
  deploy gate for new code; starting/stopping/restarting something
  already on the allowlist is autonomous after that. `deploy_server.py`
  reads that file from its own local git checkout, not a live GitHub
  call, so `git pull` on the VPS after merging is what actually applies
  a new allowlist entry.

**One step I can't do myself, at all**: I have no SSH, console, or any
other access to the VPS, and n8n's shell-execution options aren't
available either - so the very first `pm2 start` of `deploy_server.py`
has to be run by hand. See `survival_agent/README.md` for the exact
bootstrap command. Everything after that (starting/stopping/restarting
anything already on the allowlist) is autonomous, with zero further
manual steps - that one-time bootstrap is the whole gap, not an ongoing
requirement.

## Phases

1. **Supabase schema** (`n8n/survival_agent_schema.sql`) - done. `agents`,
   `agent_conversations`, `strategies`, `experiments`, `balance_log`,
   `actions_log`, `knowledge_base` (+ `match_knowledge_base` RPC),
   `notifications`. RLS enabled, service-role only, same as every other
   table in this project.
2. **Agent Protocol** (n8n workflow "Jarvis Agent Protocol", live) -
   coordinator reading/writing `agent_conversations` and the `agents`
   registry:
   - `POST /jarvis-agents/register` `{name, role, capabilities, active}` -
     upsert into `agents`.
   - `GET /jarvis-agents/list` - all agents.
   - `POST /jarvis-agents/message` `{agent_name, message, topic,
     priority}` - inserts into `agent_conversations`, and tags which
     other registered agents' declared `capabilities` match the
     message (simple keyword match against `topic`/`message` text) so
     the caller knows who should probably see it. Actually acting on a
     message is each agent's own job, not this workflow's.
   - `GET /jarvis-agents/conversations?agent_name=&limit=` - recent feed,
     what the Flutter Network screen (phase 3) subscribes to.
   - `GET /jarvis-agents/balance?limit=` - recent `balance_log` rows,
     newest first (the Network screen's stat tiles + P&L sparkline).
   - `GET /jarvis-agents/strategies` - `strategies` ranked by
     `rank`/`success_rate` (the Network screen's leaderboard).
   - `POST /jarvis-agents/research { query, max_results? }` - Tavily web
     search via n8n's own existing Tavily credential -> `{ answer,
     results[] }`. Built for Phase 5's research engine specifically, so
     that process never needs its own copy of the Tavily key.
   - Deploying new agent code goes through "Jarvis Deploy" - see above.
   Registered so far: `Jarvis` (chat/coding/planning) and `Survival`
   (revenue/research/experiments).
3. **Flutter Network screen** (`NetworkScreen`, done) - agent status
   cards (tap to filter), conversation feed, balance/runway/revenue-costs
   stat tiles, P&L sparkline, strategy leaderboard, and a text/mic bar to
   inject a message into the network as `'Paulo'`. Reached the same way
   as Plan/Build - a voice/text intent ("agent network", "show me the
   agents", ...), never a manual button. Polls every 6s rather than a
   Supabase realtime subscription - this app never talks to Supabase
   directly from the client anywhere (RLS locks every table to the
   service-role key n8n uses server-side), so polling through the same
   webhook pattern every other screen uses is the closest fit. Balance
   and strategies currently show "no data yet" - both tables are empty
   until Phase 5's process starts recording snapshots/ranking
   strategies, not because the endpoints are missing.
4. **Telegram critical alerts** (n8n workflow "Jarvis Survival Alerts",
   live) - two paths, both delivering through the existing "Telegram
   account" credential to Paulo's chat:
   - `POST /jarvis-agents/notify` `{type, priority, message}` - logs into
     `notifications` always; sends Telegram and marks `delivered` only
     when `priority` is `high`/`urgent` or `type` is one of
     `runway_warning`/`first_dollar`/`break_even`/`agent_approval`/
     `error`. Anything else stays silent, logged only - this is the one
     gate every alert source calls through, Phase 5's process included
     once it exists. Live-tested both branches: an `urgent` alert
     produced a real Telegram `message_id`, a `low`-priority one
     returned `delivered:false` with no send.
   - A 30-minute schedule check reads the latest `balance_log` row and
     raises `runway_warning` itself (through that same insert -> Telegram
     -> mark-delivered shape) if `runway_days < 14` and nothing already
     alerted in the last 24h - the one condition simple enough to detect
     from a single row, so it doesn't need Phase 5 to exist first.
     `first_dollar`, `break_even`, and `agent_approval` are one-time or
     stateful conditions best detected by whatever process first observes
     them (mainly Phase 5, which will already be computing cumulative
     revenue/costs each cycle) - they call the `POST /jarvis-agents/notify`
     gate above rather than n8n re-deriving that history on a timer.
5. **VPS Python survival-agent process** (`survival_agent/survival_agent.py`,
   PM2, done) - the 24/7 loop, bootstrapped by hand the same one-time way
   as `deploy_server.py` (see `survival_agent/README.md`; not through
   "Jarvis Deploy" - that's for restarting/redeploying code already on the
   allowlist, and this is the initial bootstrap). Stdlib-only, same
   command-injection-proof reasoning as `deploy_server.py`.
   - **Balance checker** - reads the latest `balance_log` row, classifies
     healthy (runway >= 30d or no cost history yet) / tight (14-30d) /
     critical (< 14d) / dead (balance <= 0). Seeds `balance_log` with a
     $20 starting balance the first time it runs against an empty table -
     live-tested, this actually happened during development (see below).
   - **Research engine** - calls the new `POST /jarvis-agents/research`
     endpoint on "Jarvis Agent Protocol" (Tavily search, reusing its
     existing credential - this process never holds a search API key of
     its own).
   - **Experiment runner** - proposes experiments at `min($5, 10% of
     balance)`, capped at 3 simultaneous (approved/running/proposed
     combined); nothing moves past `status='proposed'` without a human
     changing that status in Supabase - this process only ever proposes,
     it does not approve itself. Kills anything running for >= 72h with
     non-positive ROI. **What it deliberately does NOT do**: actually
     carry out a specific real-world revenue action (post a gig, publish
     content, run an ad) - `execute_strategy()` is an intentional no-op
     stub that logs rather than fabricates a result. Which concrete
     method to execute is a decision this codebase hasn't made yet; a
     real executor is future work once Paulo approves a specific one.
     Until then, every experiment's revenue stays 0 and gets killed at
     72h for negative ROI, which is the honest (if unglamorous) behavior
     given nothing is executing them yet.
   - **Learning layer** - recomputes every strategy's `success_rate`/`rank`
     from scratch each pass, from its own terminal (completed/killed)
     experiments; writes a summary row to `knowledge_base`.
   - **Talks to Jarvis** - posts to `agent_conversations` directly (same
     trust tier as n8n, not the Flutter client) on startup, experiment
     lifecycle events, and an hourly heartbeat; also PATCHes its own
     `agents` row (status mapped to the Flutter Network screen's color
     heuristic - idle/working/error - so its dot reflects real health).
   - **Notifies** - calls `POST /jarvis-agents/notify` for critical
     runway/error conditions, same gate as Phase 4.
   - **Kill switch** - balance <= 0 sends an urgent alert, marks itself
     inactive, calls `pm2 stop` on itself (so PM2 doesn't immediately
     restart it into the same dead state and re-alert in a loop), then
     exits - a human has to look before it runs again.
   - **Backoff on repeated failures** - a full-project audit (below) found
     the main loop retried a failed cycle every `LOOP_INTERVAL_SECONDS`
     (5 min) forever, no matter how long an outage lasted, and would
     re-notify every time `notify()` itself still worked. Fixed:
     consecutive failures now back off exponentially (`5min -> 10min ->
     20min -> 30min`, capped at `MAX_BACKOFF_SECONDS`), resetting to the
     normal interval on the next successful cycle.
   - Live-tested end to end before shipping: registration, balance
     seeding, the full propose -> approve -> promote -> 72h-kill ->
     learning-pass lifecycle (with a strategy name containing spaces,
     which caught a real query-string-encoding bug - fixed), `notify()`,
     and `research()` all confirmed against the real Supabase project and
     n8n instance, then every test row cleaned up except the genuine $20
     seed and the real `Survival` agent registration.

## Post-ship audit (2026-07-26)

A full-project audit (infrastructure, Supabase, n8n, the Flutter app,
security) turned up several real issues in already-live infrastructure.
Fixed and live-verified:

- **`GET /jarvis-merge-pr` had zero authentication** - anyone who found
  the URL (which was itself sent as a clickable link in the "tap to
  merge" Telegram message) could merge any PR by guessing its number,
  completely bypassing the "one human checkpoint" principle this whole
  project is built around. Fixed the same way `deploy_server.py` gates
  `/deploy`: a shared-secret token, generated once and embedded in the
  "Jarvis Self-Update" workflow's own nodes (same pattern as every other
  Supabase/API credential already hardcoded into node params in this
  project). One deviation from a strict header-only check: a tapped
  Telegram link can't set custom headers, so the check accepts the token
  via `X-Merge-Token` header *or* a `?token=` query param (the Telegram
  link now carries it that way) - either satisfies "no auth = no merge."
  Live-verified: no token -> 401, wrong token -> 401, correct token (via
  both header and query) -> reaches the real merge logic.
- **Capability routing silently ignored the message body whenever a
  topic was set** - a JS operator-precedence bug in "Jarvis Agent
  Protocol"'s `Route By Capability` node (`+` binds tighter than `||`,
  so `topic || (' ' + message)` meant a truthy topic short-circuited the
  whole expression). Live since Phase 2, only masked in earlier testing
  because the test topic happened to match the capability keyword
  itself. Fixed and live-verified with a message whose only matching
  keyword was in the body, not the topic.
- **5 Postgres RPC functions had a mutable `search_path`**
  (`match_memories`, `match_memory_facts`, `match_memory_projects`,
  `match_memory_people`, `match_knowledge_base`) - Supabase's own linter
  flags this as a privilege-escalation vector class. Pinned to
  `search_path = public` rather than the stricter `''`, since every one
  of these functions uses unqualified table/operator references
  (`from memories`, the pgvector `<=>` operator) that `''` would have
  broken outright - verified live afterward that `match_memories` still
  returns rows.
- **`experiments.strategy_id` had no covering index** - added.
- **`deploy_allowlist.json` was still empty** - `survival_agent.py`
  added on its own small PR (`fix/deploy-allowlist-survival-agent`),
  merged separately from `main` rather than pushed directly - this
  file's whole point is that only a human-reviewed PR touches it.
- **The main survival loop had no backoff on repeated failures** -
  fixed (5min -> 10min -> 20min -> 30min, capped, resets on the next
  successful cycle) - see the Phase 5 entry above.
- **The kill switch's `pm2 stop` call couldn't find the process it was
  supposed to stop.** Found the moment the backoff fix needed a real
  restart: `handle_death()` calls `pm2 stop {AGENT_NAME}`, which
  defaults to (and, via the `agents` table, actually is) `"Survival"` -
  but the VPS's actual bootstrap had named the PM2 process
  `jarvis-survival` instead of following `survival_agent/README.md`'s
  documented `--name Survival` exactly. Had this gone unnoticed, a
  balance hitting zero would never have actually stopped: `pm2 stop
  Survival` fails silently (wrapped in try/except), `sys.exit(0)`
  triggers PM2's default auto-restart, and the process lands right back
  in `handle_death()` next cycle - an infinite restart-and-alert loop
  instead of the clean one-time shutdown it's supposed to be. Fixed on
  the VPS: `pm2 delete jarvis-survival`, restarted under the correct
  `--name Survival` (also picking up the backoff fix in the same
  restart), `pm2 save`d. Verified via `pm2 list` (process id 4, name
  `Survival`, `0` restarts, online) and a fresh Supabase heartbeat.
- **Every n8n webhook in the instance (45+, one per operation across
  every workflow) is unauthenticated** - `jarvis-merge-pr` above was the
  single worst instance, but it's a systemic pattern, not an isolated
  bug. Deliberately *not* patched here - see "Phase 7: webhook auth"
  below for the plan.

Also found, not yet acted on: all app<->n8n traffic is plaintext HTTP
(zero HTTPS anywhere - 13 hardcoded `http://63.250.60.211:5678`
references in the Flutter app); the research engine has no
quality/relevance filter on what it proposes (already demonstrated in
production - it proposed an experiment based on a marketing blog's
clickbait title, verbatim); the `notifications_delivered_idx` index has
never been used (informational, fine at current volume); the `vector`
extension lives in `public` rather than its own schema (Supabase
best-practice nit, needs a migration).

## Phase 7: webhook authentication (planned, not built)

Every one of this project's 45+ n8n webhooks - registration, message
injection, notify, research, deploy, self-update/merge, API registry
mutation, all of it - currently has no auth. `jarvis-merge-pr` was bad
enough to fix immediately (see above); the rest is a bigger, structural
job that deserves its own design pass rather than a rushed blanket
patch, for one specific reason: **the right auth mechanism differs by
who's calling.**

**Three caller tiers, three different threat models:**

1. **Server-to-server** (survival_agent.py -> n8n, n8n -> n8n via
   `executeWorkflow`, deploy_server.py -> n8n). A real shared secret
   *can* stay confidential here - it lives in an env var on the VPS or
   hardcoded in a node param the same way every other credential in
   this project already is. This tier gets a real secret check, same
   shape as the `jarvis-merge-pr` fix above.
2. **App-to-backend** (the Flutter app calling `/jarvis-chat`,
   `/jarvis-agents/*`, `/apis`, ...). A secret baked into a shipped APK
   is not actually secret - anyone with a moderately capable decompiler
   gets it out. Pretending otherwise with a hardcoded app-side token
   would be security theater. This tier needs a different answer:
   either accept that these stay effectively open (many are read-only
   anyway - `list`, `conversations`, `balance`, `strategies`, `health`)
   and focus hardening on the ones that mutate state, or move to
   something that isn't a static embedded secret (a per-install token
   issued at first run and tied to a Supabase-backed session, closer to
   how the app already handles credentials elsewhere).
3. **Human-facing capability links** (Telegram's "tap to merge", and
   any future "tap to approve" pattern). Not a login - a bearer-style
   token embedded in the URL itself, scoped to one action, as narrow as
   reasonably possible. `jarvis-merge-pr`'s fix is the template for this
   tier already.

**Proposed mechanism**: one shared sub-workflow, "Jarvis Webhook Auth"
(same `executeWorkflow` pattern "Jarvis Personality" already
establishes in this codebase), that every write/mutate endpoint calls
right after its trigger - takes headers + query, returns
`{authorized: bool}`, branches the same way the `jarvis-merge-pr` fix
does inline today. One place to change the secret or the check logic,
not 45 copies of the same code node pasted into every workflow.

**Rollout order** (highest-risk first, matching this audit's severity
ordering): `/jarvis-deploy` and anything write-capable in "Jarvis Agent
Protocol" and "Jarvis Survival Alerts" first (money/infra-adjacent,
server-to-server tier - straightforward), then "API Registry"'s mutation
endpoints, then reassess the app-to-backend tier as its own decision
once the first two are done - that's the one with no clean answer yet
and shouldn't block fixing the parts that do.

## Constraints

- Max 10% of current balance per experiment - sizing rule, checked when an
  experiment is proposed; doesn't replace the approval gate above.
- Max 3 experiments running simultaneously.
- Kill any experiment with negative ROI after 72 hours.
- Only ethical, legal revenue methods.
- Full audit log of every action, every decision, every cent
  (`actions_log`).

## Success condition

Revenue generated ≥ Jarvis's total monthly running costs. At that point
Jarvis is self-funded.
