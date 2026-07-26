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
a human in the loop, every time, regardless of amount.

## Phases

1. **Supabase schema** (`n8n/survival_agent_schema.sql`) - done. `agents`,
   `agent_conversations`, `strategies`, `experiments`, `balance_log`,
   `actions_log`, `knowledge_base` (+ `match_knowledge_base` RPC),
   `notifications`. RLS enabled, service-role only, same as every other
   table in this project.
2. **Agent Protocol** (n8n workflow) - coordinator that reads/writes
   `agent_conversations`, routes messages by capability, manages the
   `agents` registry, and handles the Telegram-approval flow for creating
   new agents.
3. **Flutter Network screen** - agent status cards, live conversation
   feed, balance/runway, strategy leaderboard, P&L chart, message
   injection, realtime Supabase subscription, filter by agent.
4. **Telegram critical alerts** - runway < 14 days, first dollar earned,
   break-even, agent-creation approval requests, unrecoverable errors.
   Silent otherwise.
5. **VPS Python survival-agent process** (PM2, Kamatera Frankfurt) -
   **blocked on SSH/VPS credentials**. Balance checker, research engine,
   experiment runner (proposes only - see above), learning layer, kill
   switch (balance hits zero -> clean shutdown).

## Constraints (unchanged from the original spec)

- Max 3 experiments running simultaneously.
- Kill any experiment with negative ROI after 72 hours.
- Only ethical, legal revenue methods.
- Full audit log of every action, every decision, every cent
  (`actions_log`).

## Success condition

Revenue generated ≥ Jarvis's total monthly running costs. At that point
Jarvis is self-funded.
