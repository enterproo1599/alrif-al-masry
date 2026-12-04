-- 0005_lab_and_field_tests.sql
-- Lab registry, sand-cone calibration, field soil tests, sieve correction.

create table if not exists public.lab_tests (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid not null references public.projects(id) on delete cascade,
  layer_id    uuid references public.layers(id),
  company_id  uuid references public.companies(id),
  test_no     text not null,
  mdd_g_cm3   numeric(8,4) not null check (mdd_g_cm3 > 0),
  omc_pct     numeric(6,2) check (omc_pct is null or (omc_pct >= 0 and omc_pct <= 100)),
  test_date   date not null,
  lab_name    text,
  file_path   text,
  is_active   boolean not null default true,
  created_by  uuid not null references public.profiles(id),
  created_at  timestamptz not null default now(),
  unique (project_id, test_no)
);

create index if not exists lab_tests_project_layer_idx on public.lab_tests(project_id, layer_id);

create table if not exists public.sand_cone_calibrations (
  id                  uuid primary key default gen_random_uuid(),
  project_id          uuid not null references public.projects(id) on delete cascade,
  company_id          uuid references public.companies(id),
  calibration_date    date not null,
  sand_mass_g         numeric(12,2) not null check (sand_mass_g > 0),
  container_volume_cm3 numeric(12,2) not null check (container_volume_cm3 > 0),
  cone_sand_mc_g      numeric(12,2) not null check (cone_sand_mc_g >= 0),
  rho_sand_g_cm3      numeric(8,4) not null check (rho_sand_g_cm3 > 0),
  is_active           boolean not null default true,
  created_by          uuid not null references public.profiles(id),
  created_at          timestamptz not null default now()
);

create table if not exists public.soil_tests (
  id                     uuid primary key default gen_random_uuid(),
  wir_id                 uuid not null references public.wirs(id),
  station_m              numeric(12,2) not null check (station_m >= 0),
  layer_id               uuid not null references public.layers(id),
  test_type              text not null default 'SAND_CONE' check (test_type in ('SAND_CONE', 'CORE_CUTTER', 'OTHER')),
  lab_test_id            uuid not null references public.lab_tests(id),
  calibration_id         uuid references public.sand_cone_calibrations(id),
  test_no                text not null,
  m_jar_initial_g        numeric(12,2) check (m_jar_initial_g is null or m_jar_initial_g >= 0),
  m_jar_final_g          numeric(12,2) check (m_jar_final_g is null or m_jar_final_g >= 0),
  m_wet_soil_g           numeric(12,2) check (m_wet_soil_g is null or m_wet_soil_g > 0),
  m_dry_soil_g           numeric(12,2) check (m_dry_soil_g is null or m_dry_soil_g > 0),
  moisture_pct           numeric(6,2) check (moisture_pct is null or (moisture_pct >= 0 and moisture_pct <= 100)),
  volume_hole_cm3        numeric(12,2) check (volume_hole_cm3 is null or volume_hole_cm3 > 0),
  wet_density_g_cm3      numeric(8,4) check (wet_density_g_cm3 is null or wet_density_g_cm3 > 0),
  dry_density_g_cm3      numeric(8,4) check (dry_density_g_cm3 is null or dry_density_g_cm3 > 0),
  compaction_pct         numeric(6,2),
  coarse_fraction_pc     numeric(6,4) check (coarse_fraction_pc is null or (coarse_fraction_pc >= 0 and coarse_fraction_pc < 1)),
  gm_g_cm3               numeric(8,4) check (gm_g_cm3 is null or gm_g_cm3 > 0),
  coarse_moisture_pct    numeric(6,2),
  corrected_mdd_g_cm3   numeric(8,4),
  corrected_omc_pct      numeric(6,2),
  compaction_corrected_pct numeric(6,2),
  passed                 boolean,
  gps_point              geometry(Point, 4326),
  photo_path             text,
  notes                  text,
  tested_by              uuid not null references public.profiles(id),
  client_captured_at     timestamptz,
  client_clock_offset_s  integer,
  server_at              timestamptz not null default now(),
  created_at             timestamptz not null default now(),
  unique (wir_id, test_no)
);

create index if not exists soil_tests_wir_idx on public.soil_tests(wir_id);
create index if not exists soil_tests_layer_idx on public.soil_tests(layer_id);

create table if not exists public.sieve_tests (
  id                uuid primary key default gen_random_uuid(),
  soil_test_id      uuid references public.soil_tests(id) on delete cascade,
  lab_test_id       uuid references public.lab_tests(id) on delete cascade,
  sieve_size_mm     numeric(8,3) not null check (sieve_size_mm > 0),
  percent_passing   numeric(6,2) not null check (percent_passing between 0 and 100),
  correction_sieve_mm numeric(8,3),
  coarse_fraction   numeric(6,4) check (coarse_fraction is null or (coarse_fraction >= 0 and coarse_fraction < 1)),
  gm_g_cm3          numeric(8,4) check (gm_g_cm3 is null or gm_g_cm3 > 0),
  created_at        timestamptz not null default now(),
  constraint sieve_owner check (soil_test_id is not null or lab_test_id is not null)
);

create index if not exists sieve_tests_soil_idx on public.sieve_tests(soil_test_id);
