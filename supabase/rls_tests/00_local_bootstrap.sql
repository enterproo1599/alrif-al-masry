-- 00_local_bootstrap.sql — LOCAL POSTGRES ONLY (mirrors Supabase auth enough to test RLS).
-- Supabase already provides auth.users and auth.uid(); do not run this there.

create extension if not exists pgcrypto;
create extension if not exists postgis;

create schema if not exists auth;

create table if not exists auth.users (
  id uuid primary key,
  email text unique,
  created_at timestamptz not null default now(),
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  is_anonymous boolean not null default false,
  email_confirmed_at timestamptz
);
alter table auth.users add column if not exists raw_user_meta_data jsonb not null default '{}'::jsonb;
alter table auth.users add column if not exists is_anonymous boolean not null default false;
alter table auth.users add column if not exists email_confirmed_at timestamptz;

create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid
$$;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated login password 'auth';
  else
    alter role authenticated login password 'auth';
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin bypassrls;
  end if;
end $$;

grant usage on schema auth to authenticated, anon;
grant execute on function auth.uid() to authenticated, anon;

create schema if not exists tests;
grant usage on schema tests to authenticated;

create or replace function tests.ok(p_cond boolean, p_msg text)
returns void language plpgsql as $$
begin
  if p_cond is not true then
    raise exception 'ASSERT FAILED: %', p_msg;
  end if;
end;
$$;

create or replace function tests.eq(p_actual anyelement, p_expected anyelement, p_msg text)
returns void language plpgsql as $$
begin
  if p_actual is distinct from p_expected then
    raise exception 'ASSERT FAILED: % (actual=%, expected=%)', p_msg, p_actual, p_expected;
  end if;
end;
$$;

create or replace function tests.near(p_actual numeric, p_expected numeric, p_tolerance numeric, p_msg text)
returns void language plpgsql as $$
begin
  if p_actual is null or abs(p_actual - p_expected) > p_tolerance then
    raise exception 'ASSERT FAILED: % (actual=%, expected=% +/- %)', p_msg, p_actual, p_expected, p_tolerance;
  end if;
end;
$$;

create or replace function tests.expect_error(p_sql text, p_fragment text, p_msg text)
returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if position(lower(p_fragment) in lower(sqlerrm)) > 0 then
      return;
    end if;
    raise exception 'ASSERT FAILED: % (got error "%", expected "%")', p_msg, sqlerrm, p_fragment;
  end;
  raise exception 'ASSERT FAILED: % (expected error "%" but statement succeeded)', p_msg, p_fragment;
end;
$$;

grant execute on function tests.ok(boolean, text) to authenticated;
grant execute on function tests.eq(anyelement, anyelement, text) to authenticated;
grant execute on function tests.near(numeric, numeric, numeric, text) to authenticated;
grant execute on function tests.expect_error(text, text, text) to authenticated;

-- Convenience: set the acting user for RLS tests.
create or replace function tests.act(p_id uuid)
returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_id)::text, false)
$$;
grant execute on function tests.act(uuid) to authenticated;

-- LOCAL ONLY: simulate GoTrue creating an auth user so the profile trigger runs.
create or replace function tests.create_auth_user(
  p_id uuid, p_email text, p_meta jsonb default '{}'::jsonb, p_anonymous boolean default false)
returns void
language sql
security definer
set search_path = public, auth, pg_temp
as $$
  insert into auth.users(id, email, raw_user_meta_data, is_anonymous, email_confirmed_at)
  values (p_id, p_email, coalesce(p_meta, '{}'::jsonb), coalesce(p_anonymous,false),
          case when coalesce(p_anonymous,false) then now() else null end)
  on conflict (id) do nothing
$$;
grant execute on function tests.create_auth_user(uuid, text, jsonb, boolean) to authenticated;
