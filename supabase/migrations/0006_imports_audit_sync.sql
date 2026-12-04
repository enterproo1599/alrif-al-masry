-- 0006_imports_audit_sync.sql
-- Ingestion, survey files, geometry, append-only audit, sync, admin approvals.

create table if not exists public.survey_files (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references public.projects(id) on delete cascade,
  company_id   uuid references public.companies(id),
  uploaded_by  uuid not null references public.profiles(id),
  file_name    text not null,
  storage_path text not null,
  kind         text not null check (kind in ('KMZ', 'KML', 'DXF', 'CSV', 'TXT', 'XLSX', 'PDF', 'IMAGE')),
  crs_epsg     integer,
  status       app.import_status not null default 'UPLOADED',
  parsed_count integer not null default 0,
  error_text   text,
  created_at   timestamptz not null default now()
);

create index if not exists survey_files_project_idx on public.survey_files(project_id, created_at desc);

create table if not exists public.geometry_features (
  id             uuid primary key default gen_random_uuid(),
  project_id     uuid not null references public.projects(id) on delete cascade,
  road_id        uuid references public.roads(id) on delete set null,
  feature_type   text not null check (feature_type in ('POINT', 'LINE', 'POLYGON', 'TEXT')),
  geometry       geometry(Geometry, 4326) not null,
  attributes     jsonb not null default '{}'::jsonb,
  source_file_id uuid references public.survey_files(id) on delete set null,
  created_by     uuid not null references public.profiles(id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create index if not exists geometry_features_project_idx on public.geometry_features(project_id);
create index if not exists geometry_features_gix on public.geometry_features using gist(geometry);

create table if not exists public.imports (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references public.projects(id) on delete cascade,
  company_id   uuid references public.companies(id),
  kind         text not null check (kind in ('KMZ', 'KML', 'EXCEL', 'CSV', 'PDF', 'WHATSAPP_TXT', 'STATUS_SHEET')),
  file_name    text not null,
  file_hash    text not null,
  storage_path text,
  status       app.import_status not null default 'UPLOADED',
  row_count    integer not null default 0,
  error_count  integer not null default 0,
  summary      jsonb not null default '{}'::jsonb,
  created_by   uuid not null references public.profiles(id),
  created_at   timestamptz not null default now(),
  committed_at timestamptz,
  rolled_back_at timestamptz
);

create index if not exists imports_project_idx on public.imports(project_id, created_at desc);

create table if not exists public.import_conflicts (
  id         uuid primary key default gen_random_uuid(),
  import_id  uuid not null references public.imports(id) on delete cascade,
  row_no     integer not null,
  raw        jsonb not null,
  error      text not null,
  resolved   boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.audit_log (
  id               bigint generated always as identity primary key,
  entity           text not null,
  entity_id        text,
  action           text not null,
  actor_id         uuid,
  actor_affiliation app.affiliation,
  actor_role       app.user_role,
  occurred_at      timestamptz not null default now(),
  before_json      jsonb,
  after_json       jsonb,
  device           text,
  ip               inet
);

create index if not exists audit_log_entity_idx on public.audit_log(entity, entity_id);
create index if not exists audit_log_occurred_idx on public.audit_log(occurred_at desc);
create index if not exists audit_log_actor_idx on public.audit_log(actor_id);

-- Delta-sync feed: one row per committed change. Client cursors read by seq.
create table if not exists public.sync_changes (
  seq        bigint generated always as identity primary key,
  project_id uuid references public.projects(id) on delete cascade,
  company_id uuid references public.companies(id) on delete cascade,
  entity     text not null,
  entity_id  text not null,
  op         text not null check (op in ('INSERT', 'UPDATE', 'DELETE')),
  payload    jsonb,
  changed_at timestamptz not null default now()
);

create index if not exists sync_changes_project_seq_idx on public.sync_changes(project_id, seq);
create index if not exists sync_changes_company_seq_idx on public.sync_changes(company_id, seq);

create table if not exists public.sync_cursors (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete cascade,
  last_seq   bigint not null default 0,
  updated_at timestamptz not null default now(),
  primary key (profile_id, project_id)
);

create table if not exists public.sync_operations (
  id              uuid primary key default gen_random_uuid(),
  profile_id      uuid not null references public.profiles(id),
  idempotency_key text not null unique,
  operation       text not null,
  entity          text not null,
  entity_id       text,
  payload         jsonb not null,
  result          jsonb,
  applied_at      timestamptz,
  created_at      timestamptz not null default now()
);

create table if not exists public.admin_approvals (
  id           uuid primary key default gen_random_uuid(),
  requested_by uuid not null references public.profiles(id),
  action       text not null,
  payload      jsonb not null,
  status       app.approval_request_status not null default 'PENDING',
  approved_by  uuid references public.profiles(id),
  note         text,
  created_at   timestamptz not null default now(),
  decided_at   timestamptz
);

drop trigger if exists geometry_features_touch on public.geometry_features;
create trigger geometry_features_touch before update on public.geometry_features
  for each row execute function app.touch_updated_at();

drop trigger if exists sync_cursors_touch on public.sync_cursors;
create trigger sync_cursors_touch before update on public.sync_cursors
  for each row execute function app.touch_updated_at();
