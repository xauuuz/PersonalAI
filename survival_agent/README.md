# survival_agent/

Python processes that run on the Kamatera VPS under PM2, outside n8n.
Nothing in this directory needs SSH access *after* the one-time bootstrap
below - n8n calls into `deploy_server.py` over localhost for everything
past that point (see `SURVIVAL_AGENT.md` at the repo root for the full
design).

## deploy_server.py

Stdlib-only (no `pip install` needed) localhost HTTP server that runs
`pm2 start/stop/restart` on n8n's behalf, so n8n never needs shell or SSH
access to manage agent processes. See the module docstring for the full
endpoint/env-var reference.

### One-time bootstrap (needs VPS access - the one step that can't be automated away)

```bash
# On the VPS, wherever the JARVIS repo is checked out:
git pull
export DEPLOY_SECRET='<a long random value - share it with whatever calls /deploy>'
pm2 start survival_agent/deploy_server.py --name jarvis-deploy-server --interpreter python3
pm2 save   # so it survives a VPS reboot
```

Optional: also set `SUPABASE_URL` / `SUPABASE_SERVICE_KEY` before starting
it (same values used everywhere else in this project) to get every
deploy attempt logged to the `actions_log` table.

After that, updating the allowlist is just: merge a PR that adds a path
to `n8n/deploy_allowlist.json`, then `git pull` on the VPS so
`deploy_server.py` picks up the new file - no restart of the deploy
server itself needed, it reads the file fresh on every `start` request.

### Verifying it's up

```bash
curl http://127.0.0.1:8787/health
# {"status": "ok"}
```

## survival_agent.py

Stdlib-only 24/7 loop: checks `balance_log`, classifies state
(healthy/tight/critical/dead), researches revenue ideas and proposes
experiments (never executes a spend itself - see the module docstring and
SURVIVAL_AGENT.md for the approval-gate design), monitors running
experiments for the 72h negative-ROI kill, re-ranks `strategies` from
terminal experiments, and talks to Jarvis via `agent_conversations`. Seeds
`balance_log` with a $20 starting balance the first time it runs against
an empty table.

### Bootstrap (same shape as deploy_server.py - one manual step, then PM2 owns it)

```bash
# On the VPS, wherever the JARVIS repo is checked out:
git pull
export SUPABASE_URL='https://rescisekrafahxjazprz.supabase.co'
export SUPABASE_SERVICE_KEY='<the service-role key - same one every other workflow in this project uses>'
pm2 start survival_agent/survival_agent.py --name Survival --interpreter python3
pm2 save
```

`--name Survival` matters: it's both the PM2 process name (so the kill
switch's own `pm2 stop` call can find and stop it) and, via the
`AGENT_NAME` env var default, the `agents.name` row it maintains - keep
them in sync if you ever rename either.

### Verifying it's running

```bash
pm2 logs Survival --lines 50
# [2026-...] Jarvis Survival Agent starting as 'Survival' (loop every 300s)
# [2026-...] Balance $20.00, state=healthy
```

Also check the Flutter app's Network screen (say "agent network") - the
Survival dot should be green (healthy), and a heartbeat message should
land in the conversation feed within the hour.
