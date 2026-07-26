-- Run this once in the Supabase SQL editor (or via the Supabase MCP's
-- apply_migration - that's how it was actually applied). Backs the
-- Survival Agent / AGI Network build: agent registry, inter-agent
-- conversation log, experiment tracking, ranked strategy playbook,
-- balance/runway history, a full action audit trail, shared semantic
-- knowledge, and an alert queue for Telegram notifications.
--
-- No ivfflat/hnsw index on knowledge_base.embedding, on purpose - see
-- n8n/memories_table.sql for why (ivfflat's default lists=100 silently
-- returns 0 rows on some queries at low row counts; plain sequential
-- cosine scan is fast enough until this table is in the tens of
-- thousands of rows, which is a long way off).
--
-- Every table has RLS enabled with zero policies, matching every other
-- table in this project (devices, memories, memory_facts, ...) - that's
-- deliberate, not an oversight: it means only the service-role key (used
-- server-side by n8n) can read or write, nothing is reachable with the
-- anon/publishable key.

create table if not exists agents (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  role text not null,
  capabilities jsonb not null default '[]'::jsonb,
  active boolean not null default true,
  status text not null default 'idle',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table agents enable row level security;

create table if not exists agent_conversations (
  id uuid primary key default gen_random_uuid(),
  agent_name text not null,
  message text not null,
  topic text,
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  created_at timestamptz not null default now()
);
alter table agent_conversations enable row level security;
create index if not exists agent_conversations_created_at_idx on agent_conversations (created_at desc);
create index if not exists agent_conversations_agent_name_idx on agent_conversations (agent_name);

create table if not exists strategies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  category text,
  success_rate numeric not null default 0,
  rank integer,
  last_used timestamptz,
  created_at timestamptz not null default now()
);
alter table strategies enable row level security;

-- status: proposed -> approved (Paulo confirmed the spend via Telegram) ->
-- running -> completed, or rejected/killed at any point before completed.
-- Nothing here executes a spend on its own - see AGENT_LOG.md / the
-- Survival Agent design note for why every dollar needs an explicit
-- approval before an experiment's status can move past 'proposed'.
create table if not exists experiments (
  id uuid primary key default gen_random_uuid(),
  strategy_id uuid references strategies(id) on delete set null,
  strategy text not null,
  description text,
  cost numeric not null default 0,
  revenue numeric not null default 0,
  roi numeric,
  status text not null default 'proposed' check (status in ('proposed','approved','rejected','running','completed','killed')),
  approval_requested_at timestamptz,
  approved_by text,
  approved_at timestamptz,
  started_at timestamptz,
  ended_at timestamptz,
  created_at timestamptz not null default now()
);
alter table experiments enable row level security;
create index if not exists experiments_status_idx on experiments (status);

create table if not exists balance_log (
  id uuid primary key default gen_random_uuid(),
  revenue numeric not null default 0,
  costs numeric not null default 0,
  balance numeric not null default 0,
  runway_days numeric,
  recorded_at timestamptz not null default now()
);
alter table balance_log enable row level security;
create index if not exists balance_log_recorded_at_idx on balance_log (recorded_at desc);

create table if not exists actions_log (
  id uuid primary key default gen_random_uuid(),
  actor text not null,
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
alter table actions_log enable row level security;
create index if not exists actions_log_created_at_idx on actions_log (created_at desc);

create table if not exists knowledge_base (
  id uuid primary key default gen_random_uuid(),
  category text not null,
  content text not null,
  confidence numeric not null default 0.5,
  source text,
  embedding vector(1536),
  created_at timestamptz not null default now()
);
alter table knowledge_base enable row level security;

create table if not exists notifications (
  id uuid primary key default gen_random_uuid(),
  type text not null,
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  message text not null,
  delivered boolean not null default false,
  created_at timestamptz not null default now(),
  delivered_at timestamptz
);
alter table notifications enable row level security;
create index if not exists notifications_delivered_idx on notifications (delivered);

-- Cosine-similarity search over knowledge_base, called via Supabase's RPC
-- endpoint (POST /rest/v1/rpc/match_knowledge_base), same pattern as
-- match_memories/match_memory_facts/etc.
create or replace function match_knowledge_base(query_embedding vector(1536), match_count int default 5)
returns table (content text, category text, confidence numeric, similarity float, created_at timestamptz)
language sql stable
as $$
  select content, category, confidence, 1 - (embedding <=> query_embedding) as similarity, created_at
  from knowledge_base
  order by embedding <=> query_embedding
  limit match_count;
$$;
