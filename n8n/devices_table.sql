-- Run this once in the Supabase SQL editor for the JARVIS project.
-- Matches NetworkDevice.toJson()/fromJson() in
-- packages/jarvis_core/lib/models/network_device.dart and the row shape
-- the "Jarvis Network Intelligence" n8n workflow upserts
-- (n8n/jarvis-network-intelligence.workflow.json).

create table devices (
  id uuid default gen_random_uuid() primary key,
  name text,
  ip text,
  mac text unique,
  manufacturer text,
  protocol text,
  api_endpoint text,
  capabilities jsonb,
  last_seen timestamptz default now(),
  created_at timestamptz default now()
);
