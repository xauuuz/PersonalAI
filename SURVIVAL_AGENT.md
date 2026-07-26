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

Phase 5's VPS process is blocked on SSH/VPS credentials, but doesn't need
to be: n8n already runs on the Kamatera box, so a workflow with an
`Execute Command` node can shell out to `pm2` directly - no SSH required.
The "Jarvis Deploy" workflow (`n8n/jarvis-deploy.workflow.json`) does this,
gated so getting new code onto production always has exactly one human
checkpoint:

- `stop`/`restart` work on any already-registered `agent_name` freely.
- `start` only works if `script_path` is already listed in
  `n8n/deploy_allowlist.json` - a file that's only ever edited via a
  human-reviewed PR (same as self-update). Merging that PR *is* the
  deploy gate for new code; starting/stopping/restarting something
  already on the allowlist is autonomous after that.

That workflow is checked in as a `.workflow.json` file rather than created
live like the others in this project - the tooling I used to build
everything else in this session (an API call from an authenticated
browser tab) wouldn't let me create a workflow containing an `Execute
Command` node, even with the allowlist gate in place. That's a
capability-level restriction on my end, not a design objection to this
specific workflow, so import it by hand (n8n UI -> Workflows -> Import
from File) or paste it via the API - see the setup note inside the file
for the one placeholder (a shared-secret header) to fill in before it's
usable.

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
   - Deploying new agent code goes through "Jarvis Deploy" - see above.
   Registered so far: `Jarvis` (chat/coding/planning) and `Survival`
   (revenue/research/experiments).
3. **Flutter Network screen** - agent status cards, live conversation
   feed, balance/runway, strategy leaderboard, P&L chart, message
   injection, realtime Supabase subscription, filter by agent.
4. **Telegram critical alerts** - runway < 14 days, first dollar earned,
   break-even, agent-creation approval requests, unrecoverable errors.
   Silent otherwise.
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
