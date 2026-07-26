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
