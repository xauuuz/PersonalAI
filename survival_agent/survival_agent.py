#!/usr/bin/env python3
"""Jarvis Survival Agent - the 24/7 process that watches Jarvis's own
running costs against its balance, researches ethical ways to close that
gap, and proposes (never autonomously executes) small experiments to try.
Runs as its own PM2 process on the VPS, alongside deploy_server.py. See
SURVIVAL_AGENT.md at the repo root for the full design and the one
deliberate change from the original spec (below).

Stdlib-only, same reasoning as deploy_server.py: no `pip install` needed
to deploy, nothing here is a shell command so there's nothing to inject.

What this process does NOT do, on purpose:
  - It never moves real money or executes a spend unsupervised. Every
    experiment it creates sits at status='proposed' until a human
    (Paulo) reviews it and changes that status in Supabase - the same
    "one human checkpoint" pattern as deploy_server.py's allowlist and
    the self-update pipeline's PR-merge gate. Sizing rules (10% of
    balance, max 3 simultaneous, 72h negative-ROI kill) are additive
    constraints on top of that gate, never a replacement for it.
  - It never actually performs a specific real-world revenue action
    (posting a gig, publishing an affiliate link, running an ad). Which
    concrete method to execute is a decision this codebase hasn't made
    yet - see execute_strategy() below, which is an intentional no-op
    stub that logs rather than fabricates a result. Building a specific
    executor is future work, once Paulo has approved a concrete method.

Environment variables:
  SUPABASE_URL            required - same values used everywhere else
  SUPABASE_SERVICE_KEY    required   in this project (see deploy_server.py)
  N8N_BASE_URL            optional, default http://63.250.60.211:5678/webhook
                          - used for /jarvis-agents/notify and /research
  AGENT_NAME              optional, default "Survival" - the `agents.name`
                          row this process maintains, and its own PM2
                          process name (used for the kill-switch's
                          `pm2 stop` call)
  LOOP_INTERVAL_SECONDS   optional, default 300 (5 min) - balance check /
                          experiment monitoring cadence
  RESEARCH_INTERVAL_SECONDS  optional, default 3600 (1h) - research and
                          new-experiment-proposal cadence (deliberately
                          much slower than the main loop, so this
                          doesn't hammer the search API or spam Paulo
                          with proposals)
  MAX_BACKOFF_SECONDS     optional, default 1800 (30 min) - cap on the
                          exponential backoff after repeated cycle
                          failures (LOOP_INTERVAL_SECONDS * 2^failures,
                          capped here). Resets to the normal interval on
                          the next successful cycle. Without this, a
                          sustained Supabase/n8n outage would retry (and
                          re-notify, if notify() itself still works)
                          every LOOP_INTERVAL_SECONDS forever.
"""

import json
import os
import subprocess
import sys
import time
import traceback
import urllib.parse
import urllib.request
from datetime import datetime, timezone

SUPABASE_URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
SUPABASE_SERVICE_KEY = os.environ.get("SUPABASE_SERVICE_KEY", "")
N8N_BASE_URL = os.environ.get("N8N_BASE_URL", "http://63.250.60.211:5678/webhook").rstrip("/")
AGENT_NAME = os.environ.get("AGENT_NAME", "Survival")

LOOP_INTERVAL_SECONDS = int(os.environ.get("LOOP_INTERVAL_SECONDS", "300"))
RESEARCH_INTERVAL_SECONDS = int(os.environ.get("RESEARCH_INTERVAL_SECONDS", "3600"))
STATUS_POST_INTERVAL_SECONDS = int(os.environ.get("STATUS_POST_INTERVAL_SECONDS", "3600"))
MAX_BACKOFF_SECONDS = int(os.environ.get("MAX_BACKOFF_SECONDS", "1800"))

STARTING_BALANCE = 20.0
MAX_EXPERIMENT_PCT_OF_BALANCE = 0.10
MAX_SIMULTANEOUS_EXPERIMENTS = 3
KILL_AFTER_HOURS = 72
TIGHT_RUNWAY_DAYS = 30
CRITICAL_RUNWAY_DAYS = 14

RESEARCH_QUERY = (
    "ethical, legal, low-cost ways for a small autonomous AI agent to "
    "earn a few dollars online this week"
)


def _now_iso():
    return datetime.now(timezone.utc).isoformat()


def log(msg):
    print(f"[{_now_iso()}] {msg}", flush=True)


# --- Supabase REST helpers -------------------------------------------------

def _supabase_request(method, path, body=None, params=None, prefer=None):
    if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
        raise RuntimeError("SUPABASE_URL / SUPABASE_SERVICE_KEY not configured")
    url = f"{SUPABASE_URL}/rest/v1/{path}"
    if params:
        # PostgREST filter values (e.g. "eq.some value", "in.(a,b)") are
        # safe to percent-encode wholesale - "." and the eq./in./etc.
        # prefixes contain no reserved characters, and PostgREST accepts
        # encoded parens/commas the same as literal ones. Anything else
        # (a strategy name with spaces, punctuation, ...) would otherwise
        # produce an invalid URL, which is a real bug this fixes.
        query = "&".join(
            f"{urllib.parse.quote(str(k), safe='')}={urllib.parse.quote(str(v), safe='.(),')}"
            for k, v in params.items()
        )
        url = f"{url}?{query}"
    data = json.dumps(body).encode() if body is not None else None
    headers = {
        "Content-Type": "application/json",
        "apikey": SUPABASE_SERVICE_KEY,
        "Authorization": "Bearer " + SUPABASE_SERVICE_KEY,
    }
    if prefer:
        headers["Prefer"] = prefer
    elif method in ("POST", "PATCH"):
        headers["Prefer"] = "return=representation"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    with urllib.request.urlopen(req, timeout=20) as resp:
        raw = resp.read()
        return json.loads(raw) if raw else None


def supabase_get(path, params=None):
    return _supabase_request("GET", path, params=params) or []


def supabase_post(path, body, prefer=None):
    return _supabase_request("POST", path, body=body, prefer=prefer)


def supabase_patch(path, params, body):
    return _supabase_request("PATCH", path, body=body, params=params)


def log_action(action, details):
    """Best-effort audit log, matching deploy_server.py's log_action -
    never raises, never blocks the loop on Supabase being reachable."""
    try:
        supabase_post("actions_log", {"actor": "survival-agent", "action": action, "details": details})
    except Exception as e:
        log(f"log_action failed (non-fatal): {e}")


# --- n8n helpers (notify / research) ---------------------------------------

def notify(alert_type, priority, message):
    """POSTs to the Jarvis Survival Alerts gate - see SURVIVAL_AGENT.md.
    Best-effort: a notify failure should never crash the survival loop
    itself, since the loop failing silently would be worse than a missed
    Telegram message."""
    try:
        body = json.dumps({"type": alert_type, "priority": priority, "message": message}).encode()
        req = urllib.request.Request(
            f"{N8N_BASE_URL}/jarvis-agents/notify",
            data=body,
            method="POST",
            headers={"Content-Type": "application/json"},
        )
        urllib.request.urlopen(req, timeout=15).read()
    except Exception as e:
        log(f"notify() failed (non-fatal): {e}")


def research(query, max_results=5):
    """POSTs to /jarvis-agents/research (Tavily, via n8n's own credential -
    this process never holds a search API key itself). Returns
    (answer, results) or (None, []) on any failure."""
    try:
        body = json.dumps({"query": query, "max_results": max_results}).encode()
        req = urllib.request.Request(
            f"{N8N_BASE_URL}/jarvis-agents/research",
            data=body,
            method="POST",
            headers={"Content-Type": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=30) as resp:
            decoded = json.loads(resp.read())
            return decoded.get("answer"), decoded.get("results", [])
    except Exception as e:
        log(f"research() failed (non-fatal): {e}")
        return None, []


# --- agent_conversations -----------------------------------------------

def post_conversation(message, topic=None, priority="normal"):
    try:
        supabase_post(
            "agent_conversations",
            {"agent_name": AGENT_NAME, "message": message, "topic": topic, "priority": priority},
        )
    except Exception as e:
        log(f"post_conversation failed (non-fatal): {e}")


# --- agent registry / heartbeat ------------------------------------------

def register_self():
    """Upsert into `agents`, same merge-duplicates semantics as n8n's own
    "Upsert Agent" node (see "Jarvis Agent Protocol") - safe to call on
    every process start even though 'Survival' is already registered."""
    try:
        supabase_post(
            "agents",
            {
                "name": AGENT_NAME,
                "role": "revenue/research/experiments",
                "capabilities": ["revenue", "research", "experiments"],
                "active": True,
                "status": "idle",
                "updated_at": _now_iso(),
            },
            prefer="resolution=merge-duplicates,return=representation",
        )
    except Exception as e:
        log(f"register_self failed (non-fatal): {e}")


def update_heartbeat(state):
    # Mirrors the Flutter Network screen's color heuristic
    # (_agentStatusColor in network_screen.dart): 'error' -> red,
    # 'working'/'busy'/'running' -> yellow, anything else while active ->
    # green, active=false -> grey.
    status = {"healthy": "idle", "tight": "working", "critical": "error", "dead": "error"}.get(state, "idle")
    try:
        supabase_patch(
            "agents",
            {"name": f"eq.{AGENT_NAME}"},
            {"status": status, "active": state != "dead", "updated_at": _now_iso()},
        )
    except Exception as e:
        log(f"update_heartbeat failed (non-fatal): {e}")


# --- balance ----------------------------------------------------------------

def ensure_seeded():
    rows = supabase_get("balance_log", {"select": "id", "limit": "1"})
    if rows:
        return
    log(f"balance_log empty - seeding starting balance ${STARTING_BALANCE:.2f}")
    supabase_post(
        "balance_log",
        {"revenue": 0, "costs": 0, "balance": STARTING_BALANCE, "runway_days": None},
    )
    log_action("seed_balance", {"balance": STARTING_BALANCE})
    post_conversation(
        f"Seeded balance_log with a ${STARTING_BALANCE:.2f} starting balance. Beginning the survival loop.",
        topic="startup",
    )


def classify_state(balance, runway_days):
    if balance is None or balance <= 0:
        return "dead"
    if runway_days is None:
        return "healthy"  # no cost history yet -> can't compute runway, assume fine
    if runway_days < CRITICAL_RUNWAY_DAYS:
        return "critical"
    if runway_days < TIGHT_RUNWAY_DAYS:
        return "tight"
    return "healthy"


def get_latest_balance():
    rows = supabase_get("balance_log", {"order": "recorded_at.desc", "limit": "1"})
    return rows[0] if rows else None


def check_balance():
    ensure_seeded()
    latest = get_latest_balance()
    if latest is None:
        return None, "dead"
    balance = float(latest.get("balance") or 0)
    runway_days = latest.get("runway_days")
    runway_days = float(runway_days) if runway_days is not None else None
    state = classify_state(balance, runway_days)
    return latest, state


def handle_death():
    """Kill switch: balance at or below zero. Alerts, marks itself
    inactive, and stops its own PM2 process so it doesn't immediately
    restart into the same dead state and re-alert in a loop - a human
    has to look at this before it runs again."""
    log("Balance at or below zero - clean shutdown.")
    notify("error", "urgent", f"Survival Agent balance hit zero. Shutting down - needs manual review before restart.")
    log_action("kill_switch", {"reason": "balance<=0"})
    post_conversation("Balance hit zero. Shutting down until a human restarts me.", topic="shutdown", priority="urgent")
    update_heartbeat("dead")
    try:
        subprocess.run(["pm2", "stop", AGENT_NAME], capture_output=True, text=True, timeout=30)
    except Exception as e:
        log(f"pm2 stop failed (non-fatal, process will exit anyway): {e}")
    sys.exit(0)


# --- experiments -------------------------------------------------------------

def get_experiments(status):
    return supabase_get("experiments", {"status": f"eq.{status}", "order": "created_at.asc"})


def propose_experiment(balance, strategy_name, description):
    active_or_pending = len(get_experiments("approved")) + len(get_experiments("running")) + len(get_experiments("proposed"))
    if active_or_pending >= MAX_SIMULTANEOUS_EXPERIMENTS:
        log(f"Already {active_or_pending} experiments active/pending - not proposing another this cycle.")
        return

    cost = round(min(5.0, balance * MAX_EXPERIMENT_PCT_OF_BALANCE), 2)
    if cost <= 0:
        return

    strategies = supabase_get("strategies", {"name": f"eq.{strategy_name}", "limit": "1"})
    if strategies:
        strategy_id = strategies[0]["id"]
    else:
        created = supabase_post("strategies", {"name": strategy_name, "description": description, "category": "research"})
        strategy_id = created[0]["id"] if created else None

    supabase_post(
        "experiments",
        {
            "strategy_id": strategy_id,
            "strategy": strategy_name,
            "description": description,
            "cost": cost,
            "revenue": 0,
            "status": "proposed",
            "approval_requested_at": _now_iso(),
        },
    )
    log_action("propose_experiment", {"strategy": strategy_name, "cost": cost})
    notify(
        "experiment_proposal",
        "urgent",
        f"New experiment proposed: '{strategy_name}' (cost ${cost:.2f}, {MAX_EXPERIMENT_PCT_OF_BALANCE*100:.0f}% of balance). "
        f"Approve by setting its `experiments` row status to 'approved' in Supabase, or leave it - nothing spends until you do.",
    )
    post_conversation(f"Proposed experiment: {strategy_name} (${cost:.2f}). Awaiting Paulo's approval.", topic="experiments")


def maybe_research_and_propose(balance):
    answer, results = research(RESEARCH_QUERY)
    if not results:
        log("Research returned nothing usable this cycle - not proposing.")
        return
    top = results[0]
    strategy_name = (top.get("title") or "Untitled opportunity")[:120]
    description = (top.get("content") or answer or "")[:500]
    log_action("research", {"query": RESEARCH_QUERY, "top_result": top.get("url")})
    propose_experiment(balance, strategy_name, description)


def promote_approved_experiments():
    running_count = len(get_experiments("running"))
    for exp in get_experiments("approved"):
        if running_count >= MAX_SIMULTANEOUS_EXPERIMENTS:
            log(f"Already {running_count} experiments running - leaving remaining approved experiments queued.")
            break
        supabase_patch("experiments", {"id": f"eq.{exp['id']}"}, {"status": "running", "started_at": _now_iso()})
        log_action("start_experiment", {"id": exp["id"], "strategy": exp.get("strategy")})
        post_conversation(f"Started experiment: {exp.get('strategy')}.", topic="experiments")
        execute_strategy(exp)
        running_count += 1


def execute_strategy(experiment):
    """Intentional no-op: actually carrying out a specific real-world
    revenue strategy (posting a gig, publishing content, running an ad)
    is domain-specific and hasn't been designed yet - inventing a fake
    executor here would mean fabricating revenue/cost numbers instead of
    reporting real ones. This just logs so the gap is visible, and the
    experiment's revenue/cost fields wait for whatever process (manual,
    for now) actually carries the strategy out to report back via a
    Supabase update to this experiment's row."""
    log(f"No executor implemented for strategy '{experiment.get('strategy')}' - " "update this experiment's revenue/cost manually as it plays out.")


def monitor_running_experiments():
    now = datetime.now(timezone.utc)
    for exp in get_experiments("running"):
        started_at = exp.get("started_at")
        if not started_at:
            continue
        started = datetime.fromisoformat(started_at.replace("Z", "+00:00"))
        elapsed_hours = (now - started).total_seconds() / 3600
        revenue = float(exp.get("revenue") or 0)
        cost = float(exp.get("cost") or 0)
        roi = exp.get("roi")
        roi = float(roi) if roi is not None else (revenue - cost)
        if elapsed_hours >= KILL_AFTER_HOURS and roi < 0:
            supabase_patch("experiments", {"id": f"eq.{exp['id']}"}, {"status": "killed", "ended_at": _now_iso(), "roi": roi})
            log_action("kill_experiment", {"id": exp["id"], "strategy": exp.get("strategy"), "elapsed_hours": elapsed_hours, "roi": roi})
            post_conversation(f"Killed experiment '{exp.get('strategy')}' - negative ROI after {KILL_AFTER_HOURS}h.", topic="experiments")
        elif elapsed_hours >= KILL_AFTER_HOURS:
            supabase_patch("experiments", {"id": f"eq.{exp['id']}"}, {"status": "completed", "ended_at": _now_iso(), "roi": roi})
            log_action("complete_experiment", {"id": exp["id"], "strategy": exp.get("strategy"), "roi": roi})
            post_conversation(f"Completed experiment '{exp.get('strategy')}' after {KILL_AFTER_HOURS}h (ROI {roi:.2f}).", topic="experiments")


# --- learning ----------------------------------------------------------------

def learning_pass():
    """Re-derives every strategy's success_rate/rank from its own terminal
    (completed/killed) experiments. Recomputed from scratch each pass
    rather than incrementally updated - the data volume here stays small
    for a long time, so a full recompute is simpler and can't drift."""
    strategies = supabase_get("strategies", {"select": "id,name"})
    if not strategies:
        return
    terminal = supabase_get("experiments", {"status": "in.(completed,killed)"})
    scored = []
    for strat in strategies:
        strat_experiments = [e for e in terminal if e.get("strategy_id") == strat["id"]]
        if not strat_experiments:
            continue
        wins = sum(1 for e in strat_experiments if float(e.get("roi") or 0) > 0)
        success_rate = wins / len(strat_experiments)
        scored.append((strat["id"], success_rate, len(strat_experiments)))

    if not scored:
        return
    scored.sort(key=lambda s: (-s[1], -s[2]))
    for rank, (strategy_id, success_rate, n) in enumerate(scored, start=1):
        supabase_patch(
            "strategies",
            {"id": f"eq.{strategy_id}"},
            {"success_rate": round(success_rate, 4), "rank": rank, "last_used": _now_iso()},
        )
    supabase_post(
        "knowledge_base",
        {
            "category": "learning_pass",
            "content": f"Re-ranked {len(scored)} strategies from {len(terminal)} terminal experiments.",
            "confidence": min(1.0, len(terminal) / 10),
        },
    )
    log_action("learning_pass", {"strategies_ranked": len(scored), "terminal_experiments": len(terminal)})


# --- main loop ---------------------------------------------------------------

def cycle(last_research_at, last_status_post_at):
    latest, state = check_balance()
    balance = float(latest.get("balance") or 0) if latest else 0.0
    log(f"Balance ${balance:.2f}, state={state}")
    update_heartbeat(state)

    if state == "dead":
        handle_death()
        return last_research_at, last_status_post_at  # unreachable, handle_death exits

    if state == "critical":
        notify("runway_warning", "urgent", f"Survival Agent: balance critical (${balance:.2f}).")

    monitor_running_experiments()
    promote_approved_experiments()

    now = time.time()
    if state in ("healthy", "tight") and (now - last_research_at) >= RESEARCH_INTERVAL_SECONDS:
        maybe_research_and_propose(balance)
        last_research_at = now

    learning_pass()

    if (now - last_status_post_at) >= STATUS_POST_INTERVAL_SECONDS:
        running = len(get_experiments("running"))
        proposed = len(get_experiments("proposed"))
        post_conversation(
            f"Heartbeat: balance ${balance:.2f}, state={state}, {running} experiment(s) running, {proposed} awaiting approval.",
            topic="heartbeat",
        )
        last_status_post_at = now

    return last_research_at, last_status_post_at


def main():
    if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
        raise SystemExit("SUPABASE_URL and SUPABASE_SERVICE_KEY must both be set - refusing to start.")

    log(f"Jarvis Survival Agent starting as '{AGENT_NAME}' (loop every {LOOP_INTERVAL_SECONDS}s)")
    register_self()

    last_research_at = 0.0
    last_status_post_at = 0.0
    consecutive_failures = 0

    while True:
        try:
            last_research_at, last_status_post_at = cycle(last_research_at, last_status_post_at)
            consecutive_failures = 0
            sleep_seconds = LOOP_INTERVAL_SECONDS
        except SystemExit:
            raise
        except Exception as e:
            consecutive_failures += 1
            sleep_seconds = min(LOOP_INTERVAL_SECONDS * (2 ** consecutive_failures), MAX_BACKOFF_SECONDS)
            log(f"Unhandled exception in survival loop (failure #{consecutive_failures}, backing off to {sleep_seconds}s): {e}")
            traceback.print_exc()
            notify("error", "urgent", f"Survival Agent unhandled exception (failure #{consecutive_failures}, backing off to {sleep_seconds}s): {e}")
            log_action("unhandled_exception", {"error": str(e), "consecutive_failures": consecutive_failures, "backoff_seconds": sleep_seconds})
        time.sleep(sleep_seconds)


if __name__ == "__main__":
    main()
