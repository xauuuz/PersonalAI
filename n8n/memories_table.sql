-- Run this once in the Supabase SQL editor. Backs the "Jarvis Vector
-- Memory" n8n workflow (n8n/jarvis-vector-memory.workflow.json).
--
-- Note: PR #24 / AGENT_LOG.md's 2026-07-20T17:10:32.815Z entry described
-- this system using "DeepSeek embeddings" - DeepSeek's API only documents
-- chat/completions (verified against api-docs.deepseek.com), it has no
-- embeddings endpoint. OpenAI's embeddings API needs a paid account with
-- no meaningful free tier, so this schema instead uses Google's
-- gemini-embedding-2 (free tier, output_dimensionality:1536 - matching
-- what that entry already assumed for the vector size), which is what the
-- accompanying workflow actually calls.

create extension if not exists vector;

create table memories (
  id uuid default gen_random_uuid() primary key,
  content text not null,
  role text not null check (role in ('user', 'assistant')),
  embedding vector(1536),
  created_at timestamptz default now()
);

-- No approximate-search index (ivfflat/hnsw) here on purpose. IVFFlat
-- partitions rows into `lists` clusters and, by default, only probes the
-- single nearest cluster - with `lists = 100` and a personal-memory table
-- that stays in the low thousands of rows for a long time, most clusters
-- are empty or near-empty, so a query's nearest cluster is very often
-- empty and match_memories silently returns zero rows even though
-- relevant memories exist (confirmed live: same call returned 5 rows for
-- one query embedding and 0 for another). A plain sequential scan with
-- exact cosine distance is fast enough up to tens of thousands of rows,
-- which this table won't reach for a long time. Revisit only if the table
-- grows large enough that seq-scan latency actually becomes a problem -
-- then re-add ivfflat/hnsw with `lists` sized to the real row count
-- (roughly rows/1000, never a fixed 100) and set `probes` > 1 at query time.

-- Cosine-similarity search, called via Supabase's RPC endpoint
-- (POST /rest/v1/rpc/match_memories) since plain PostgREST can't express
-- pgvector's <=> operator directly.
create or replace function match_memories(query_embedding vector(1536), match_count int default 5)
returns table (content text, role text, similarity float, created_at timestamptz)
language sql stable
as $$
  select content, role, 1 - (embedding <=> query_embedding) as similarity, created_at
  from memories
  order by embedding <=> query_embedding
  limit match_count;
$$;
