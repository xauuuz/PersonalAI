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
5. **VPS Python survival-agent process** (PM2, Kamatera Frankfurt) -
   deployed via "Jarvis Deploy" (see above), no SSH needed. Balance
   checker, research engine, experiment runner (proposes only - see
   above), learning layer, kill switch (balance hits zero -> clean
   shutdown).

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
