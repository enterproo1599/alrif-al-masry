-- 0011_auth_profiles_admin.sql
-- Phase 2: auth bootstrap, pending activation and admin account management.
-- The identity provider remains Supabase Auth. This migration only mirrors the
-- minimum identity data needed for RLS and never stores passwords.

-- A signup may exist before an administrator assigns its company. Company
-- affiliation still requires a company before the account can be activated.
alter table public.profiles drop constraint if exists profiles_company_required;
alter table public.profiles add constraint profiles_company_required check (
  affiliation <> 'company'
  or company_id is not null
  or activation_status = 'pending'
);

-- ---------------------------------------------------------------------------
-- New auth user -> pending profile
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_meta         jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_affiliation  app.affiliation;
  v_role         app.user_role;
  v_name         text;
  v_email        text;
  v_phone        text;
  v_company      uuid;
  v_entity       text;
  v_is_guest     boolean := coalesce(new.is_anonymous, false);
begin
  if v_is_guest then
    insert into public.profiles
      (id, full_name, email, affiliation, role, activation_status, is_active, locale)
    values
      (new.id, 'ضيف', new.email, 'guest', 'guest', 'active', true, 'ar')
    on conflict (id) do nothing;
    return new;
  end if;

  v_affiliation := case v_meta ->> 'affiliation'
    when 'consultant_office' then 'consultant_office'::app.affiliation
    when 'owner' then 'owner'::app.affiliation
    when 'guest' then 'guest'::app.affiliation
    else 'company'::app.affiliation
  end;

  v_role := case v_affiliation
    when 'consultant_office' then 'survey_consultant'::app.user_role
    when 'owner' then 'owner_engineer'::app.user_role
    when 'guest' then 'guest'::app.user_role
    else 'contractor'::app.user_role
  end;

  v_name := nullif(btrim(coalesce(v_meta ->> 'full_name', '')), '');
  v_email := nullif(btrim(coalesce(new.email, '')), '');
  v_phone := nullif(btrim(coalesce(v_meta ->> 'phone', '')), '');
  v_entity := nullif(btrim(coalesce(v_meta ->> 'entity_name', '')), '');
  begin
    v_company := nullif(v_meta ->> 'company_id', '')::uuid;
  exception when others then
    v_company := null;
  end;

  if v_name is null then
    v_name := split_part(coalesce(v_email, 'مستخدم'), '@', 1);
  end if;

  insert into public.profiles
    (id, full_name, email, phone, affiliation, entity_name, company_id,
     role, activation_status, is_active, locale)
  values
    (new.id, v_name, v_email, v_phone, v_affiliation, v_entity, v_company,
     v_role, 'pending', false, 'ar')
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Admin account management (audited by the generic audit trigger)
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_account(
  p_profile_id uuid,
  p_full_name  text,
  p_role       app.user_role,
  p_company_id uuid,
  p_entity_name text
)
returns public.profiles
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_profile public.profiles;
  v_affiliation app.affiliation;
begin
  if not app.is_super_admin() then
    raise exception 'Only a Super Admin can manage accounts';
  end if;

  select * into v_profile from public.profiles where id = p_profile_id for update;
  if not found then
    raise exception 'Account not found';
  end if;

  v_affiliation := case p_role
    when 'guest' then 'guest'::app.affiliation
    when 'survey_consultant' then 'consultant_office'::app.affiliation
    when 'consultant_engineer' then 'consultant_office'::app.affiliation
    when 'owner_engineer' then 'owner'::app.affiliation
    when 'project_supervisor' then 'owner'::app.affiliation
    when 'super_admin' then 'owner'::app.affiliation
    else 'company'::app.affiliation
  end;

  update public.profiles
  set full_name = coalesce(nullif(btrim(p_full_name), ''), full_name),
      role = p_role,
      affiliation = v_affiliation,
      company_id = case when v_affiliation = 'company' then p_company_id else null end,
      entity_name = p_entity_name
  where id = p_profile_id
  returning * into v_profile;

  if v_profile.affiliation = 'company' and v_profile.company_id is null
     and v_profile.activation_status = 'active' then
    raise exception 'An active contractor must belong to a company';
  end if;

  return v_profile;
end;
$$;

create or replace function public.admin_set_activation(
  p_profile_id uuid,
  p_status     app.activation_status
)
returns public.profiles
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_profile public.profiles;
begin
  if not app.is_super_admin() then
    raise exception 'Only a Super Admin can activate or suspend accounts';
  end if;
  if p_profile_id = app.auth_uid() and p_status <> 'active' then
    raise exception 'A Super Admin cannot suspend their own account';
  end if;

  select * into v_profile from public.profiles where id = p_profile_id for update;
  if not found then
    raise exception 'Account not found';
  end if;
  if v_profile.role = 'guest' and p_status <> 'active' then
    raise exception 'Guest access is controlled by project visibility, not activation';
  end if;
  if p_status = 'active' and v_profile.affiliation = 'company'
     and v_profile.company_id is null then
    raise exception 'Assign a company before activating this contractor';
  end if;

  update public.profiles
  set activation_status = p_status,
      is_active = (p_status = 'active')
  where id = p_profile_id
  returning * into v_profile;

  return v_profile;
end;
$$;

-- An administrator must never lock every Super Admin out.
create or replace function app.protect_admin_continuity()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if old.role = 'super_admin' and old.activation_status = 'active'
     and (new.role <> 'super_admin' or new.activation_status <> 'active') then
    if not exists (
      select 1 from public.profiles
      where role = 'super_admin' and activation_status = 'active' and id <> old.id
    ) then
      raise exception 'At least one active Super Admin account must remain';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_admin_continuity_trg on public.profiles;
create trigger protect_admin_continuity_trg
  before update on public.profiles
  for each row execute function app.protect_admin_continuity();

-- Only the auth trigger runs as definer; the RPCs are explicit API.
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function app.protect_admin_continuity() from public, anon, authenticated;
grant execute on function public.admin_update_account(uuid, text, app.user_role, uuid, text) to authenticated;
grant execute on function public.admin_set_activation(uuid, app.activation_status) to authenticated;
