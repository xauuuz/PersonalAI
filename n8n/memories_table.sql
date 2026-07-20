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

create index on memories using ivfflat (embedding vector_cosine_ops) with (lists = 100);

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
