-- 0004_wir.sql
-- WIR header, segments, reviews, comments, attachments, amendments,
-- station sheets, PDF versions and notifications.

create table if not exists public.wirs (
  id                      uuid primary key default gen_random_uuid(),
  req_no                  text not null,
  project_id              uuid not null references public.projects(id),
  company_id              uuid not null references public.companies(id),
  target_type             app.wir_target_type not null default 'ROAD_SEGMENT',
  road_id                 uuid references public.roads(id),
  basin_id                uuid references public.basins(id),
  element                 app.element_type not null default 'BOTH',
  layer_id                uuid references public.layers(id),
  layer_depth_m           numeric(8,3) check (layer_depth_m is null or layer_depth_m > 0),
  from_station_m          numeric(12,2) check (from_station_m is null or from_station_m >= 0),
  to_station_m            numeric(12,2) check (to_station_m is null or to_station_m >= 0),
  length_m                numeric(12,2) generated always as (to_station_m - from_station_m) stored,
  width_m                 numeric(10,3) check (width_m is null or width_m > 0),
  target_area_m2          numeric(14,3) check (target_area_m2 is null or target_area_m2 > 0),
  inspection_description  text,
  status                  app.wir_status not null default 'DRAFT',
  overall_status          app.overall_status not null default 'PENDING',
  submitted_at            timestamptz,
  decided_at              timestamptz,
  withdrawn_at            timestamptz,
  withdrawal_reason       text,
  client_captured_at      timestamptz,
  client_clock_offset_s   integer,
  survey_comments         text,
  consultant_comments     text,
  attempt_no              integer not null default 1 check (attempt_no > 0),
  supersedes_wir_id       uuid references public.wirs(id),
  qc_name                 text,
  qa_name                 text,
  signatories             jsonb not null default '{}'::jsonb,
  qr_token                uuid not null default gen_random_uuid() unique,
  qr_revoked              boolean not null default false,
  overlap_override_reason text,
  prerequisite_override_reason text,
  created_by              uuid not null references public.profiles(id),
  is_deleted              boolean not null default false,
  version                 integer not null default 1,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  constraint wirs_station_order check (
    from_station_m is null or to_station_m is null or to_station_m > from_station_m
  ),
  constraint wirs_target_shape check (
    (target_type = 'ROAD_SEGMENT' and basin_id is null)
    or (target_type = 'BASIN' and road_id is null)
    or (target_type = 'AREA')
  )
);

create unique index if not exists wirs_req_no_uq on public.wirs(project_id, company_id, req_no);
create index if not exists wirs_project_status_idx on public.wirs(project_id, status) where not is_deleted;
create index if not exists wirs_company_idx on public.wirs(company_id) where not is_deleted;
create index if not exists wirs_road_layer_idx on public.wirs(road_id, layer_id, element, status) where not is_deleted;
create index if not exists wirs_created_by_idx on public.wirs(created_by);
create index if not exists wirs_supersedes_idx on public.wirs(supersedes_wir_id) where supersedes_wir_id is not null;

create table if not exists public.wir_segments (
  id           uuid primary key default gen_random_uuid(),
  wir_id       uuid not null references public.wirs(id) on delete cascade,
  from_m       numeric(12,2) not null check (from_m >= 0),
  to_m         numeric(12,2) not null,
  outcome_code text not null references public.approval_codes(code),
  reason       text,
  decided_by   uuid references public.profiles(id),
  decided_at   timestamptz not null default now(),
  created_at   timestamptz not null default now(),
  constraint wir_segments_range check (to_m > from_m)
);

create index if not exists wir_segments_wir_idx on public.wir_segments(wir_id, from_m);
create index if not exists wir_segments_outcome_idx on public.wir_segments(outcome_code);

create table if not exists public.wir_reviews (
  id          uuid primary key default gen_random_uuid(),
  wir_id      uuid not null references public.wirs(id) on delete cascade,
  reviewer_id uuid not null references public.profiles(id),
  stage       app.review_stage not null,
  action      app.review_action not null,
  comments    text,
  created_at  timestamptz not null default now()
);

create index if not exists wir_reviews_wir_idx on public.wir_reviews(wir_id, created_at);

create table if not exists public.wir_comments (
  id          uuid primary key default gen_random_uuid(),
  wir_id      uuid not null references public.wirs(id) on delete cascade,
  author_id   uuid not null references public.profiles(id),
  body        text not null,
  mentions    uuid[] not null default '{}',
  is_deleted  boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists wir_comments_wir_idx on public.wir_comments(wir_id, created_at);

create table if not exists public.wir_attachments (
  id           uuid primary key default gen_random_uuid(),
  wir_id       uuid not null references public.wirs(id) on delete cascade,
  storage_path text not null,
  file_name    text not null,
  mime_type    text not null,
  size_bytes   bigint not null check (size_bytes > 0),
  kind         text not null default 'PHOTO' check (kind in ('PHOTO', 'DOCUMENT', 'STATION_SHEET', 'SIGNATURE', 'OTHER')),
  uploaded_by  uuid not null references public.profiles(id),
  created_at   timestamptz not null default now()
);

create index if not exists wir_attachments_wir_idx on public.wir_attachments(wir_id);

create table if not exists public.wir_amendments (
  id          uuid primary key default gen_random_uuid(),
  wir_id      uuid not null references public.wirs(id),
  requested_by uuid not null references public.profiles(id),
  approved_by uuid references public.profiles(id),
  reason      text not null,
  before_json jsonb not null,
  after_json  jsonb not null,
  created_at  timestamptz not null default now()
);

create table if not exists public.station_sheet_rows (
  id             uuid primary key default gen_random_uuid(),
  wir_id         uuid not null references public.wirs(id) on delete cascade,
  station_m      numeric(12,2) not null check (station_m >= 0),
  offset_code    text not null check (offset_code in ('L', 'C', 'R')),
  design_level_m numeric(10,3),
  actual_level_m numeric(10,3),
  difference_m   numeric(10,3) generated always as (actual_level_m - design_level_m) stored,
  tolerance_flag boolean not null default false,
  notes          text,
  created_at     timestamptz not null default now()
);

create index if not exists station_sheet_wir_idx on public.station_sheet_rows(wir_id, station_m);

create table if not exists public.pdf_versions (
  id           uuid primary key default gen_random_uuid(),
  wir_id       uuid not null references public.wirs(id),
  version_no   integer not null check (version_no > 0),
  storage_path text not null,
  sha256       text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  is_current   boolean not null default true,
  created_by   uuid not null references public.profiles(id),
  created_at   timestamptz not null default now(),
  unique (wir_id, version_no)
);

create index if not exists pdf_versions_wir_idx on public.pdf_versions(wir_id, version_no desc);

create table if not exists public.notifications (
  id         uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  title_ar   text not null,
  body_ar    text,
  kind       text not null,
  entity     text,
  entity_id  uuid,
  is_read    boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_profile_idx on public.notifications(profile_id, is_read, created_at desc);

drop trigger if exists wirs_touch on public.wirs;
create trigger wirs_touch before update on public.wirs
  for each row execute function app.touch_updated_at();

drop trigger if exists wir_comments_touch on public.wir_comments;
create trigger wir_comments_touch before update on public.wir_comments
  for each row execute function app.touch_updated_at();
