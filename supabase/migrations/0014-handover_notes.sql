-- 0014-handover_notes.sql
-- Handover notes (R3, feature-flagged off by default)
-- Auto-drafted from day's WIR activity, editable, signed, archived.
-- Links to WIRs and lab tests.

create table if not exists public.handover_notes (
  id                      uuid primary key default gen_random_uuid(),
  date                    date not null default (current_date),
  drafted_by              uuid not null references public.profiles(id),
  drafted_at              timestamptz not null default now(),
  status                  app.handover_status not null default 'DRAFT',

  -- Content
  summary_text            text not null,
  wir_summary             jsonb not null default '[]'::jsonb,  -- [{wir_id, status, summary}]
  lab_test_summary        jsonb not null default '[]'::jsonb,  -- [{lab_test_id, compaction_pass, notes}]
  drift_changes           jsonb not null default '{}'::jsonb, -- table diff summary

  -- Signing & archival
  signed_by               uuid references public.profiles(id),
  signed_at               timestamptz,
  archived                boolean not null default false,
  archived_at             timestamptz,
  archived_by             uuid references public.profiles(id),

  -- Metadata
  source_wir_ids          uuid[] not null default '{}',
  source_lab_test_ids     uuid[] not null default '{}',
  feature_flags           jsonb not null default '{"r3": false}'::jsonb,

  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  constraint handover_notes_date unique (date, drafted_by)
);

-- Indexes
create index if not exists handover_notes_drafted_idx on public.handover_notes(drafted_by) where status = 'DRAFT';
create index if not exists handover_notes_date_idx on public.handover_notes(date);
create index if not exists handover_notes_archived_idx on public.handover_notes(archived);
create index if not exists handover_notes_status_idx on public.handover_notes(status);

-- Handover status enum
do $$ begin
  create type app.handover_status as enum ('DRAFT', 'EDITABLE', 'SIGNED', 'ARCHIVED');
exception when duplicate_object then null; end $$;

-- Updated_at helper
create or replace function app.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;