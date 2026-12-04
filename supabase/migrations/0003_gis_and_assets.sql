-- 0003_gis_and_assets.sql
-- Roads, basins, stations, work items, layers, typical sections, BOQ.

create table if not exists public.roads (
  id                uuid primary key default gen_random_uuid(),
  project_id        uuid not null references public.projects(id) on delete cascade,
  axis_code         text not null,
  name_ar           text,
  declared_length_m numeric(12,2) not null check (declared_length_m > 0),
  geometry          geometry(LineString, 4326),
  crs_epsg          integer not null default 32636,
  anchor_station_m  numeric(12,2) not null default 0 check (anchor_station_m >= 0),
  anchor_point      geometry(Point, 4326),
  company_id        uuid references public.companies(id),
  is_deleted        boolean not null default false,
  version           integer not null default 1,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint roads_axis_normalized check (axis_code = upper(trim(axis_code)) and length(axis_code) between 1 and 24)
);

create unique index if not exists roads_project_axis_uq on public.roads(project_id, axis_code) where not is_deleted;
create index if not exists roads_project_idx on public.roads(project_id) where not is_deleted;
create index if not exists roads_company_idx on public.roads(company_id) where not is_deleted;
create index if not exists roads_geometry_gix on public.roads using gist(geometry);

create table if not exists public.work_items (
  id            uuid primary key default gen_random_uuid(),
  project_id    uuid not null references public.projects(id) on delete cascade,
  code          text not null,
  name_ar       text not null,
  unit          text not null check (unit in ('m', 'm2', 'm3', 'ml', 'count')),
  quantity_basis app.quantity_basis not null,
  sort_order    smallint not null default 0,
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  unique (project_id, code)
);

create table if not exists public.layers (
  id                       uuid primary key default gen_random_uuid(),
  project_id               uuid not null references public.projects(id) on delete cascade,
  work_item_id             uuid not null references public.work_items(id),
  code                     text not null,
  name_ar                  text not null,
  sequence_no              integer not null check (sequence_no > 0),
  requires_layer_id        uuid references public.layers(id),
  default_width_m          numeric(10,3) check (default_width_m is null or default_width_m > 0),
  default_thickness_m      numeric(10,3) check (default_thickness_m is null or default_thickness_m > 0),
  compaction_required_pct  numeric(5,2) check (compaction_required_pct is null or compaction_required_pct > 0),
  tolerance_m              numeric(8,4) check (tolerance_m is null or tolerance_m >= 0),
  is_active                boolean not null default true,
  created_at               timestamptz not null default now(),
  unique (project_id, code),
  unique (project_id, work_item_id, sequence_no)
);

create index if not exists layers_project_idx on public.layers(project_id);

create table if not exists public.sectors (
  id             uuid primary key default gen_random_uuid(),
  road_id        uuid not null references public.roads(id) on delete cascade,
  code           text not null,
  name_ar        text,
  from_station_m numeric(12,2) not null check (from_station_m >= 0),
  to_station_m   numeric(12,2) not null,
  company_id     uuid references public.companies(id),
  geometry       geometry(Geometry, 4326),
  is_deleted     boolean not null default false,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint sectors_range check (to_station_m > from_station_m),
  unique (road_id, code)
);

create index if not exists sectors_road_idx on public.sectors(road_id);

create table if not exists public.stations (
  id           uuid primary key default gen_random_uuid(),
  road_id      uuid not null references public.roads(id) on delete cascade,
  project_id   uuid not null references public.projects(id) on delete cascade,
  company_id   uuid references public.companies(id),
  station_m    numeric(12,2) not null check (station_m >= 0),
  offset_m     numeric(10,3) not null default 0,
  point        geometry(Point, 4326),
  created_at   timestamptz not null default now(),
  unique (road_id, station_m, offset_m)
);

create index if not exists stations_project_idx on public.stations(project_id);
create index if not exists stations_road_station_idx on public.stations(road_id, station_m);
create index if not exists stations_point_gix on public.stations using gist(point);

create table if not exists public.typical_sections (
  id          uuid primary key default gen_random_uuid(),
  road_id     uuid not null references public.roads(id) on delete cascade,
  layer_id    uuid not null references public.layers(id),
  element     app.element_type not null default 'BOTH',
  width_m     numeric(10,3) not null check (width_m > 0),
  thickness_m numeric(10,3) check (thickness_m is null or thickness_m > 0),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  unique (road_id, layer_id, element)
);

create table if not exists public.boq_items (
  id               uuid primary key default gen_random_uuid(),
  project_id       uuid not null references public.projects(id) on delete cascade,
  road_id          uuid references public.roads(id) on delete cascade,
  work_item_id     uuid not null references public.work_items(id),
  layer_id         uuid references public.layers(id),
  element          app.element_type not null default 'BOTH',
  design_quantity  numeric(16,3) not null check (design_quantity >= 0),
  unit             text not null check (unit in ('m', 'm2', 'm3', 'ml', 'count')),
  weight_value     numeric(16,2) check (weight_value is null or weight_value >= 0),
  is_active        boolean not null default true,
  created_at       timestamptz not null default now(),
  unique (project_id, road_id, work_item_id, layer_id, element)
);

create index if not exists boq_project_idx on public.boq_items(project_id);
create index if not exists boq_road_idx on public.boq_items(road_id);

create table if not exists public.basins (
  id                uuid primary key default gen_random_uuid(),
  project_id        uuid not null references public.projects(id) on delete cascade,
  code              text not null,
  name_ar           text,
  basin_type        text,
  design_volume_m3  numeric(16,3) not null check (design_volume_m3 > 0),
  geometry          geometry(Polygon, 4326),
  company_id        uuid references public.companies(id),
  is_deleted        boolean not null default false,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (project_id, code)
);

create index if not exists basins_project_idx on public.basins(project_id) where not is_deleted;
create index if not exists basins_geometry_gix on public.basins using gist(geometry);

drop trigger if exists roads_touch on public.roads;
create trigger roads_touch before update on public.roads
  for each row execute function app.touch_updated_at();

drop trigger if exists sectors_touch on public.sectors;
create trigger sectors_touch before update on public.sectors
  for each row execute function app.touch_updated_at();

drop trigger if exists basins_touch on public.basins;
create trigger basins_touch before update on public.basins
  for each row execute function app.touch_updated_at();
