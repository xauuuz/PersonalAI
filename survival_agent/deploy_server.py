#!/usr/bin/env python3
"""Jarvis Deploy - a tiny localhost-only HTTP server that lets n8n manage
PM2-run agent processes on this VPS without SSH.

Runs as its own PM2 process. Binds to 127.0.0.1 only - it is never meant
to be reachable from outside this machine; n8n (which also runs on this
box) is the only intended caller, over localhost.

Endpoints:
  GET  /health            -> {"status": "ok"}, no auth (reveals nothing)
  POST /deploy             { agent_name, script_path, action }
                            action: start | stop | restart
                            header: X-Deploy-Token: <DEPLOY_SECRET>

Deploy gate: stop/restart work on any agent_name matching the allowed
character set. start additionally requires script_path to already be
listed in deploy_allowlist.json - that file lives in the JARVIS repo and
is only ever edited via a human-reviewed PR (same as self-update), so
getting new code onto this VPS always has exactly one human checkpoint:
merging the PR that adds its path to the allowlist. This script reads
that file from its own local checkout, not from a live GitHub call, so a
deploy request never depends on GitHub being reachable - keep the
checkout updated with `git pull` (or your own sync job) when the
allowlist changes.

Environment variables:
  DEPLOY_SECRET          required - shared secret, must match the
                          X-Deploy-Token header on every /deploy request
  DEPLOY_PORT             optional, default 8787
  DEPLOY_ALLOWLIST_PATH   optional, default <repo>/n8n/deploy_allowlist.json
                          (repo root assumed to be this file's grandparent)
  SUPABASE_URL            optional - if set (with SUPABASE_SERVICE_KEY),
  SUPABASE_SERVICE_KEY    every deploy attempt is best-effort logged to
                          the `actions_log` table. Never blocks or fails
                          a deploy if this call errors.
"""

import json
import os
import re
import subprocess
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

DEPLOY_SECRET = os.environ.get("DEPLOY_SECRET", "")
DEPLOY_PORT = int(os.environ.get("DEPLOY_PORT", "8787"))
DEFAULT_ALLOWLIST_PATH = Path(__file__).resolve().parent.parent / "n8n" / "deploy_allowlist.json"
ALLOWLIST_PATH = Path(os.environ.get("DEPLOY_ALLOWLIST_PATH", str(DEFAULT_ALLOWLIST_PATH)))

SUPABASE_URL = os.environ.get("SUPABASE_URL", "")
SUPABASE_SERVICE_KEY = os.environ.get("SUPABASE_SERVICE_KEY", "")

AGENT_NAME_RE = re.compile(r"^[a-zA-Z0-9_-]{1,64}$")
SCRIPT_PATH_RE = re.compile(r"^[a-zA-Z0-9_.\-/]{1,256}$")

ACTIONS = {"start", "stop", "restart"}


def log_action(actor, action, details):
    """Best-effort audit log to Supabase's actions_log - never raises,
    never blocks a deploy on Supabase being reachable."""
    if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
        return
    try:
        body = json.dumps({"actor": actor, "action": action, "details": details}).encode()
        req = urllib.request.Request(
            SUPABASE_URL.rstrip("/") + "/rest/v1/actions_log",
            data=body,
            method="POST",
            headers={
                "Content-Type": "application/json",
                "apikey": SUPABASE_SERVICE_KEY,
                "Authorization": "Bearer " + SUPABASE_SERVICE_KEY,
                "Prefer": "return=minimal",
            },
        )
        urllib.request.urlopen(req, timeout=5).read()
    except Exception:
        pass


def load_allowlist():
    try:
        data = json.loads(ALLOWLIST_PATH.read_text(encoding="utf-8"))
        allowed = data.get("allowed_scripts", [])
        return allowed if isinstance(allowed, list) else []
    except Exception:
        return []


def run_pm2(args):
    """args is a real argv list, never a shell string - subprocess with a
    list bypasses the shell parser entirely, so this can't be command-
    injected regardless of what made it into agent_name/script_path."""
    try:
        result = subprocess.run(
            ["pm2", *args], capture_output=True, text=True, timeout=30
        )
        return result.returncode == 0, (result.stdout or "") + (result.stderr or "")
    except Exception as e:
        return False, str(e)


class Handler(BaseHTTPRequestHandler):
    server_version = "JarvisDeploy/1.0"

    def _send(self, status, payload):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        # PM2 already captures stdout - keep it to one line per request.
        print("%s - %s" % (self.address_string(), fmt % args))

    def do_GET(self):
        if self.path == "/health":
            self._send(200, {"status": "ok"})
        else:
            self._send(404, {"success": False, "error": "not found"})

    def do_POST(self):
        if self.path != "/deploy":
            self._send(404, {"success": False, "error": "not found"})
            return

        token = self.headers.get("X-Deploy-Token", "")
        if not DEPLOY_SECRET or token != DEPLOY_SECRET:
            self._send(401, {"success": False, "error": "unauthorized"})
            return

        length = int(self.headers.get("Content-Length", "0") or "0")
        raw = self.rfile.read(length) if length else b"{}"
        try:
            body = json.loads(raw or b"{}")
        except Exception:
            self._send(400, {"success": False, "error": "invalid JSON body"})
            return

        action = str(body.get("action", "")).lower()
        agent_name = str(body.get("agent_name", ""))
        script_path = str(body.get("script_path", ""))

        if action not in ACTIONS:
            self._send(400, {"success": False, "error": "action must be start, stop, or restart"})
            return
        if not AGENT_NAME_RE.match(agent_name):
            self._send(400, {"success": False, "error": "agent_name must match ^[a-zA-Z0-9_-]{1,64}$"})
            return

        if action == "stop":
            ok, output = run_pm2(["stop", agent_name])
        elif action == "restart":
            ok, output = run_pm2(["restart", agent_name])
        else:  # start
            if not SCRIPT_PATH_RE.match(script_path) or ".." in script_path:
                self._send(400, {"success": False, "error": "script_path invalid or missing"})
                return
            if script_path not in load_allowlist():
                self._send(
                    403,
                    {
                        "success": False,
                        "error": "script_path is not on the deploy allowlist - "
                        "merge a PR adding it to n8n/deploy_allowlist.json first",
                    },
                )
                return
            args = ["start", script_path, "--name", agent_name, "--update-env"]
            if script_path.endswith(".py"):
                args += ["--interpreter", "python3"]
            ok, output = run_pm2(args)

        log_action("jarvis-deploy", action, {"agent_name": agent_name, "script_path": script_path, "ok": ok})
        self._send(200 if ok else 500, {"success": ok, "action": action, "agent_name": agent_name, "output": output})


def main():
    if not DEPLOY_SECRET:
        raise SystemExit("DEPLOY_SECRET must be set - refusing to start with no auth secret configured.")
    server = ThreadingHTTPServer(("127.0.0.1", DEPLOY_PORT), Handler)
    print(f"Jarvis Deploy listening on 127.0.0.1:{DEPLOY_PORT} (allowlist: {ALLOWLIST_PATH})")
    server.serve_forever()


if __name__ == "__main__":
    main()
