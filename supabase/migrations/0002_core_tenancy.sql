-- 0002_core_tenancy.sql
-- Companies, profiles, projects, memberships, RBAC data, devices, settings.

create table if not exists public.companies (
  id            uuid primary key default gen_random_uuid(),
  name_ar       text not null,
  name_en       text,
  short_code    text not null unique,
  logo_path     text,
  is_contractor boolean not null default true,
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint companies_short_code_format check (short_code ~ '^[A-Z0-9_-]{2,16}$')
);

create table if not exists public.profiles (
  id                uuid primary key references auth.users(id) on delete cascade,
  full_name         text not null,
  phone             text,
  email             citext,
  affiliation       app.affiliation not null default 'company',
  entity_name       text,
  company_id        uuid references public.companies(id),
  role              app.user_role not null default 'contractor',
  activation_status app.activation_status not null default 'pending',
  is_active         boolean not null default true,
  created_by        uuid references public.profiles(id),
  last_login_at     timestamptz,
  signature_path    text,
  stamp_path        text,
  locale            text not null default 'ar' check (locale in ('ar', 'en')),
  digits            text not null default 'western' check (digits in ('western', 'arabic_indic')),
  settings          jsonb not null default '{}'::jsonb,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint profiles_company_required check (affiliation <> 'company' or company_id is not null),
  constraint profiles_guest_rules check (
    (role = 'guest') = (affiliation = 'guest')
  )
);

create index if not exists profiles_company_id_idx on public.profiles(company_id);
create index if not exists profiles_role_idx on public.profiles(role);

create table if not exists public.projects (
  id                     uuid primary key default gen_random_uuid(),
  code                   text not null unique,
  name_ar                text not null,
  name_en                text,
  declared_length_m      numeric(12,2),
  crs_epsg               integer not null default 32636,
  station_interval_m     numeric(8,2) not null default 20,
  timezone               text not null default 'Africa/Cairo',
  review_mode            text not null default 'sequential' check (review_mode in ('sequential', 'parallel')),
  layer_prereq_enabled   boolean not null default true,
  overlap_override_allowed boolean not null default true,
  guest_visibility       boolean not null default false,
  is_active              boolean not null default true,
  settings               jsonb not null default '{}'::jsonb,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  constraint projects_crs_supported check (crs_epsg in (4326, 32635, 32636, 32637, 22992, 22993, 22994)),
  constraint projects_station_interval_positive check (station_interval_m > 0)
);

create table if not exists public.project_members (
  project_id uuid not null references public.projects(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  role       app.user_role not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (project_id, profile_id)
);

create index if not exists project_members_profile_idx on public.project_members(profile_id) where is_active;

create table if not exists public.permissions (
  role     app.user_role not null,
  action   text not null,
  resource text not null,
  allowed  boolean not null default false,
  primary key (role, action, resource)
);

create table if not exists public.devices (
  id           uuid primary key default gen_random_uuid(),
  profile_id   uuid not null references public.profiles(id) on delete cascade,
  device_name  text not null,
  platform     text not null check (platform in ('android', 'ios', 'web', 'unknown')),
  push_token   text,
  last_seen_at timestamptz not null default now(),
  revoked_at   timestamptz,
  created_at   timestamptz not null default now()
);

create index if not exists devices_profile_idx on public.devices(profile_id);

create table if not exists public.app_settings (
  key        text primary key,
  value      jsonb not null,
  updated_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);

create table if not exists public.branding_settings (
  id                 integer primary key default 1 check (id = 1),
  app_name_ar        text not null default 'الريف المصرى',
  app_name_en        text not null default 'Al-Rif Al-Masry',
  logo_path          text,
  splash_duration_ms integer not null default 2000 check (splash_duration_ms between 0 and 5000),
  splash_animated    boolean not null default true,
  office_name_ar     text not null default 'مكتب أ.د/ حسن مهدي للاستشارات الهندسية',
  company_name_ar    text not null default 'شركة تنمية الريف المصري الجديد',
  updated_by         uuid references public.profiles(id),
  updated_at         timestamptz not null default now()
);

create table if not exists public.approval_codes (
  code                 text primary key,
  label_ar             text not null,
  label_en             text not null,
  counts_as_progress   boolean not null,
  requires_resubmission boolean not null,
  sort_order           smallint not null,
  is_active            boolean not null default true
);

-- Request-number counters are per project+company and allocated inside a
-- security-definer function with row locking (see 0007).
create table if not exists public.req_counters (
  project_id uuid not null references public.projects(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  last_seq   integer not null default 0,
  primary key (project_id, company_id)
);

drop trigger if exists companies_touch on public.companies;
create trigger companies_touch before update on public.companies
  for each row execute function app.touch_updated_at();

drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before update on public.profiles
  for each row execute function app.touch_updated_at();

drop trigger if exists projects_touch on public.projects;
create trigger projects_touch before update on public.projects
  for each row execute function app.touch_updated_at();
