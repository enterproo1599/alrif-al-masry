-- 0007_functions_triggers.sql
-- Authoritative server-side business rules. SECURITY DEFINER helpers bypass RLS
-- deliberately and are the only place where cross-tenant checks may run.

-- ---------------------------------------------------------------------------
-- Identity / RBAC helpers
-- ---------------------------------------------------------------------------
create or replace function app.uid()
returns uuid
language sql
stable
as $$
  select (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid
$$;

-- auth.uid() exists on Supabase; this wrapper keeps local tests identical.
create or replace function app.auth_uid()
returns uuid
language sql
stable
as $$
  select coalesce(auth.uid(), app.uid())
$$;

create or replace function app.is_service()
returns boolean
language sql
stable
as $$
  select session_user in ('postgres', 'service_role', 'supabase_admin')
      or coalesce((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'), '') = 'service_role'
$$;

create or replace function app.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = app.auth_uid()
      and p.role = 'super_admin'
      and p.is_active
      and p.activation_status = 'active'
  )
$$;

create or replace function app.current_role()
returns app.user_role
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.role from public.profiles p
  where p.id = app.auth_uid() and p.is_active and p.activation_status = 'active'
$$;

create or replace function app.current_company_id()
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.company_id from public.profiles p
  where p.id = app.auth_uid() and p.is_active and p.activation_status = 'active'
$$;

create or replace function app.current_affiliation()
returns app.affiliation
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.affiliation from public.profiles p
  where p.id = app.auth_uid() and p.is_active and p.activation_status = 'active'
$$;

create or replace function app.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = app.auth_uid() and p.is_active and p.activation_status = 'active'
  )
$$;

create or replace function app.is_staff()
returns boolean
language sql
stable
as $$
  select app.current_role() in ('survey_consultant', 'consultant_engineer', 'owner_engineer', 'project_supervisor')
$$;

create or replace function app.has_project(p_project_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    app.is_active_user()
    and (
    app.is_super_admin()
    or exists (
      select 1 from public.project_members pm
      where pm.project_id = p_project_id
        and pm.profile_id = app.auth_uid()
        and pm.is_active
    )
    or exists (
      select 1 from public.projects pr
      where pr.id = p_project_id
        and pr.guest_visibility
        and app.current_role() = 'guest'
        and pr.is_active
    )
    )
$$;

create or replace function app.accessible_project_ids()
returns setof uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select pm.project_id
  from public.project_members pm
  where pm.profile_id = app.auth_uid() and pm.is_active and app.is_active_user()
  union
  select pr.id from public.projects pr
  where pr.guest_visibility and app.current_role() = 'guest' and pr.is_active
  union
  select pr.id from public.projects pr where app.is_super_admin() and pr.is_active
$$;

create or replace function app.stations_fill_scope()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  select r.project_id, r.company_id into new.project_id, new.company_id
  from public.roads r where r.id = new.road_id;
  if new.project_id is null then
    raise exception 'Road % not found', new.road_id;
  end if;
  return new;
end;
$$;

drop trigger if exists stations_fill_scope_trg on public.stations;
create trigger stations_fill_scope_trg before insert or update of road_id on public.stations
  for each row execute function app.stations_fill_scope();

create or replace function app.can_view_wir(p_wir_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.wirs w
    where w.id = p_wir_id
      and not w.is_deleted
      and (
        app.is_super_admin()
        or (app.current_role() = 'contractor' and w.company_id = app.current_company_id())
        or (app.is_staff() and app.has_project(w.project_id))
      )
  )
$$;

create or replace function app.can_edit_wir(p_wir_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.wirs w
    where w.id = p_wir_id
      and not w.is_deleted
      and (
        app.is_super_admin()
        or (app.current_role() = 'contractor'
            and w.company_id = app.current_company_id()
            and w.created_by = app.auth_uid()
            and w.status in ('DRAFT', 'SUBMITTED'))
        or (app.is_staff() and app.has_project(w.project_id) and w.status in ('SUBMITTED', 'SURVEY_REVIEW', 'CONSULTANT_REVIEW'))
      )
  )
$$;

-- ---------------------------------------------------------------------------
-- Request numbers
-- ---------------------------------------------------------------------------
create or replace function app.next_req_no(p_project_id uuid, p_company_id uuid)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_seq integer;
  v_pattern text;
  v_project_code text;
  v_company_code text;
begin
  insert into public.req_counters(project_id, company_id, last_seq)
  values (p_project_id, p_company_id, 1)
  on conflict (project_id, company_id)
  do update set last_seq = public.req_counters.last_seq + 1
  returning last_seq into v_seq;

  select coalesce(settings->>'req_no_pattern', '{PROJECT}-{COMPANY}-{SEQ:4}'), code
    into v_pattern, v_project_code
  from public.projects where id = p_project_id;

  select short_code into v_company_code from public.companies where id = p_company_id;

  v_pattern := replace(v_pattern, '{PROJECT}', coalesce(v_project_code, 'PRJ'));
  v_pattern := replace(v_pattern, '{COMPANY}', coalesce(v_company_code, 'CO'));
  v_pattern := replace(v_pattern, '{SEQ:4}', lpad(v_seq::text, 4, '0'));
  v_pattern := replace(v_pattern, '{SEQ}', v_seq::text);
  return v_pattern;
end;
$$;

-- ---------------------------------------------------------------------------
-- Coverage of approved work (used by prerequisites and progress)
-- ---------------------------------------------------------------------------
create or replace function app.is_approved_segment_effective(p_wir_id uuid, p_from numeric, p_to numeric)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select not exists (
    select 1
    from public.wirs later
    join public.wirs base on base.id = p_wir_id
    join public.wir_segments ls on ls.wir_id = later.id
    join public.approval_codes lc on lc.code = ls.outcome_code and lc.counts_as_progress
    where later.supersedes_wir_id = base.id
      and later.status = 'DECIDED'
      and not later.is_deleted
      and ls.from_m < p_to
      and ls.to_m > p_from
  )
$$;

create or replace function app.range_approved(
  p_road_id uuid, p_layer_id uuid, p_element app.element_type,
  p_from numeric, p_to numeric
) returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  r record;
  cur numeric := p_from;
begin
  if p_to <= p_from then return false; end if;
  for r in
    select s.from_m, s.to_m
    from public.wirs w
    join public.wir_segments s on s.wir_id = w.id
    join public.approval_codes ac on ac.code = s.outcome_code and ac.counts_as_progress
    where w.status = 'DECIDED'
      and not w.is_deleted
      and w.road_id = p_road_id
      and w.layer_id = p_layer_id
      and w.element in (p_element, 'BOTH')
      and s.to_m > p_from
      and s.from_m < p_to
      and app.is_approved_segment_effective(w.id, s.from_m, s.to_m)
    order by s.from_m, s.to_m
  loop
    if r.to_m <= cur then
      continue;
    end if;
    if r.from_m > cur then
      return false;
    end if;
    cur := greatest(cur, r.to_m);
    if cur >= p_to then
      return true;
    end if;
  end loop;
  return cur >= p_to;
end;
$$;

-- ---------------------------------------------------------------------------
-- WIR overlap and prerequisites
-- ---------------------------------------------------------------------------
create or replace function app.wir_overlap_conflict(p_w public.wirs)
returns text
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  r record;
begin
  if p_w.target_type <> 'ROAD_SEGMENT' or p_w.road_id is null then
    return null;
  end if;

  for r in
    select w.id, w.req_no, w.status,
           exists (
             select 1 from public.wir_segments s
             join public.approval_codes ac on ac.code = s.outcome_code and ac.counts_as_progress
             where s.wir_id = w.id
               and s.from_m < p_w.to_station_m
               and s.to_m > p_w.from_station_m
           ) as has_approved_overlap
    from public.wirs w
    where w.id <> p_w.id
      and not w.is_deleted
      and w.project_id = p_w.project_id
      and w.road_id = p_w.road_id
      and w.layer_id = p_w.layer_id
      and w.element = p_w.element
      and w.status in ('SUBMITTED', 'SURVEY_REVIEW', 'CONSULTANT_REVIEW', 'DECIDED')
      and w.from_station_m < p_w.to_station_m
      and w.to_station_m > p_w.from_station_m
  loop
    if r.status <> 'DECIDED' then
      return format('Range overlaps active WIR %s (%s)', r.req_no, r.status);
    end if;
    if r.has_approved_overlap then
      return format('Range overlaps approved work in WIR %s', r.req_no);
    end if;
    -- Rejected/partial ranges may only be resubmitted through a direct supersede link.
    if p_w.supersedes_wir_id is distinct from r.id then
      return format('Range overlaps rejected WIR %s; resubmission must supersede it', r.req_no);
    end if;
  end loop;
  return null;
end;
$$;

create or replace function app.wir_prerequisite_conflict(p_w public.wirs)
returns text
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_enabled boolean;
  v_prev uuid;
  v_seq integer;
  v_work_item uuid;
begin
  if p_w.target_type <> 'ROAD_SEGMENT' or p_w.layer_id is null then
    return null;
  end if;

  select layer_prereq_enabled into v_enabled from public.projects where id = p_w.project_id;
  if not coalesce(v_enabled, true) then return null; end if;

  select requires_layer_id, sequence_no, work_item_id
    into v_prev, v_seq, v_work_item
  from public.layers where id = p_w.layer_id;

  if v_prev is null then
    select id into v_prev
    from public.layers
    where project_id = p_w.project_id and work_item_id = v_work_item
      and sequence_no = v_seq - 1
      and is_active
    limit 1;
  end if;

  if v_prev is null then return null; end if;

  if not app.range_approved(p_w.road_id, v_prev, p_w.element, p_w.from_station_m, p_w.to_station_m) then
    return 'Previous layer has no approved coverage for this range';
  end if;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- Segment tiling
-- ---------------------------------------------------------------------------
create or replace function app.validate_segment_tiling(p_wir_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  w public.wirs;
  v_min numeric;
  v_max numeric;
  v_sum numeric;
  v_count integer;
begin
  select * into w from public.wirs where id = p_wir_id;
  if not found then raise exception 'WIR % not found', p_wir_id; end if;

  select min(from_m), max(to_m), sum(to_m - from_m), count(*)
    into v_min, v_max, v_sum, v_count
  from public.wir_segments where wir_id = p_wir_id;

  if v_count = 0 then
    raise exception 'WIR % has no decision segments', w.req_no;
  end if;
  if w.from_station_m is null or w.to_station_m is null then
    raise exception 'WIR % has no station range', w.req_no;
  end if;
  if v_min <> w.from_station_m or v_max <> w.to_station_m then
    raise exception 'Segments do not cover the full requested range for % (got %..%, expected %..%)',
      w.req_no, v_min, v_max, w.from_station_m, w.to_station_m;
  end if;
  if abs(v_sum - (w.to_station_m - w.from_station_m)) > 0.001 then
    raise exception 'Segments overlap or leave gaps for % (sum %, expected %)',
      w.req_no, v_sum, w.to_station_m - w.from_station_m;
  end if;
  if exists (
    select 1 from public.wir_segments a
    join public.wir_segments b on b.wir_id = a.wir_id and b.id <> a.id
    where a.wir_id = p_wir_id and a.from_m < b.to_m and b.from_m < a.to_m
  ) then
    raise exception 'Segments overlap for WIR %', w.req_no;
  end if;
end;
$$;

create or replace function app.derive_wir_overall_status(p_wir_id uuid)
returns app.overall_status
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_total integer;
  v_pass integer;
begin
  select count(*), count(*) filter (where ac.counts_as_progress)
    into v_total, v_pass
  from public.wir_segments s
  join public.approval_codes ac on ac.code = s.outcome_code
  where s.wir_id = p_wir_id;

  if v_total = 0 then return 'PENDING'; end if;
  if v_pass = v_total then return 'APPROVED'; end if;
  if v_pass = 0 then return 'NOT_APPROVED'; end if;
  return 'PARTIALLY_APPROVED';
end;
$$;

-- ---------------------------------------------------------------------------
-- WIR lifecycle trigger
-- ---------------------------------------------------------------------------
create or replace function app.wir_before_insert()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prev public.wirs;
begin
  if app.is_service() then
    if new.req_no is null then
      new.req_no := app.next_req_no(new.project_id, new.company_id);
    end if;
    return new;
  end if;

  if not app.is_active_user() then
    raise exception 'Account is not active';
  end if;
  if new.created_by is null then new.created_by := app.auth_uid(); end if;
  if new.created_by <> app.auth_uid() and not app.is_super_admin() then
    raise exception 'Cannot create a WIR on behalf of another user';
  end if;
  if not app.has_project(new.project_id) then
    raise exception 'No access to project %', new.project_id;
  end if;

  if app.current_role() = 'contractor' then
    new.company_id := app.current_company_id();
    if new.road_id is not null then
      if exists (select 1 from public.roads r
                 where r.id = new.road_id and r.company_id is not null
                   and r.company_id <> app.current_company_id()) then
        raise exception 'Road is not assigned to your company';
      end if;
    end if;
    if new.basin_id is not null then
      if exists (select 1 from public.basins b
                 where b.id = new.basin_id and b.company_id is not null
                   and b.company_id <> app.current_company_id()) then
        raise exception 'Basin is not assigned to your company';
      end if;
    end if;
    new.overlap_override_reason := null;
    new.prerequisite_override_reason := null;
  end if;

  if new.status <> 'DRAFT' and not app.is_super_admin() then
    raise exception 'New WIR must be created as DRAFT';
  end if;

  if new.req_no is null or new.req_no = '' then
    new.req_no := app.next_req_no(new.project_id, new.company_id);
  elsif not app.is_super_admin() then
    -- Contractors cannot choose request numbers.
    new.req_no := app.next_req_no(new.project_id, new.company_id);
  end if;

  if new.supersedes_wir_id is not null then
    select * into v_prev from public.wirs where id = new.supersedes_wir_id;
    if not found then raise exception 'Superseded WIR not found'; end if;
    if v_prev.company_id <> new.company_id or v_prev.project_id <> new.project_id then
      raise exception 'Superseded WIR belongs to another company/project';
    end if;
    if v_prev.status <> 'DECIDED' then
      raise exception 'Only a decided WIR can be superseded';
    end if;
    new.attempt_no := v_prev.attempt_no + 1;
  end if;

  return new;
end;
$$;

create or replace function app.wir_before_update()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_role app.user_role := app.current_role();
  v_conflict text;
  v_tx text;
begin
  if app.is_service() then
    return new;
  end if;

  if old.status = 'DECIDED' then
    if app.is_super_admin() and new.is_deleted <> old.is_deleted then
      return new; -- soft delete is the only allowed mutation
    end if;
    if new.qr_revoked is distinct from old.qr_revoked or new.is_deleted <> old.is_deleted then
      return new;
    end if;
    raise exception 'Decided WIRs are immutable; use an amendment';
  end if;

  if not app.can_edit_wir(old.id) then
    raise exception 'Not allowed to modify WIR %', old.req_no;
  end if;

  -- Submitted content is frozen; later changes require an amendment.
  if old.status <> 'DRAFT' and (
       new.road_id is distinct from old.road_id
    or new.basin_id is distinct from old.basin_id
    or new.layer_id is distinct from old.layer_id
    or new.element is distinct from old.element
    or new.from_station_m is distinct from old.from_station_m
    or new.to_station_m is distinct from old.to_station_m
    or new.project_id is distinct from old.project_id
    or new.company_id is distinct from old.company_id
    or new.layer_depth_m is distinct from old.layer_depth_m
  ) then
    raise exception 'WIR geometry/identity is frozen after submission';
  end if;

  if v_role = 'contractor' and new.company_id <> app.current_company_id() then
    raise exception 'Company isolation violation';
  end if;
  if (new.overlap_override_reason is distinct from old.overlap_override_reason
      or new.prerequisite_override_reason is distinct from old.prerequisite_override_reason)
     and not (app.is_staff() or app.is_super_admin()) then
    raise exception 'Only consultants can record override reasons';
  end if;

  if new.status = old.status then
    if v_role = 'contractor' and old.status <> 'DRAFT' then
      raise exception 'Contractors may only edit draft WIRs';
    end if;
    new.version := old.version + 1;
    return new;
  end if;

  -- Allowed transitions
  v_tx := old.status::text || '->' || new.status::text;
  if v_tx not in (
    'DRAFT->SUBMITTED', 'DRAFT->WITHDRAWN',
    'SUBMITTED->SURVEY_REVIEW', 'SUBMITTED->WITHDRAWN',
    'SURVEY_REVIEW->CONSULTANT_REVIEW', 'SURVEY_REVIEW->WITHDRAWN',
    'CONSULTANT_REVIEW->DECIDED', 'CONSULTANT_REVIEW->WITHDRAWN'
  ) then
    raise exception 'Illegal WIR transition %', v_tx;
  end if;

  if v_role = 'contractor' and v_tx not in ('DRAFT->SUBMITTED', 'DRAFT->WITHDRAWN', 'SUBMITTED->WITHDRAWN') then
    raise exception 'Contractors cannot perform transition %', v_tx;
  end if;
  if v_role = 'survey_consultant' and v_tx not in ('SUBMITTED->SURVEY_REVIEW', 'SURVEY_REVIEW->CONSULTANT_REVIEW') then
    raise exception 'Survey consultant cannot perform transition %', v_tx;
  end if;
  if v_role = 'consultant_engineer' and v_tx <> 'CONSULTANT_REVIEW->DECIDED' then
    raise exception 'Consultant engineer cannot perform transition %', v_tx;
  end if;
  if v_role in ('owner_engineer', 'project_supervisor', 'guest') and not app.is_super_admin() then
    raise exception 'Role % cannot change WIR status', v_role;
  end if;

  if new.status = 'SUBMITTED' then
    if new.target_type = 'ROAD_SEGMENT' then
      if new.road_id is null or new.layer_id is null
         or new.from_station_m is null or new.to_station_m is null
         or new.to_station_m <= new.from_station_m then
        raise exception 'Road segment WIR requires road, layer and a valid station range';
      end if;
      if new.from_station_m < 0 or new.to_station_m > (
        select declared_length_m from public.roads where id = new.road_id
      ) then
        raise exception 'Station range is outside the road length';
      end if;
    elsif new.target_type = 'BASIN' and new.basin_id is null then
      raise exception 'Basin WIR requires a basin';
    end if;

    v_conflict := app.wir_overlap_conflict(new);
    if v_conflict is not null then
      if new.overlap_override_reason is null or not app.is_staff() then
        raise exception '%', v_conflict;
      end if;
    end if;

    v_conflict := app.wir_prerequisite_conflict(new);
    if v_conflict is not null then
      if new.prerequisite_override_reason is null or not app.is_staff() then
        raise exception '%', v_conflict;
      end if;
    end if;

    new.submitted_at := now(); -- official time = server receive time
  elsif new.status = 'DECIDED' then
    perform app.validate_segment_tiling(new.id);
    new.decided_at := now();
    new.overall_status := app.derive_wir_overall_status(new.id);
  elsif new.status = 'WITHDRAWN' then
    if new.withdrawal_reason is null or btrim(new.withdrawal_reason) = '' then
      raise exception 'Withdrawal requires a reason';
    end if;
    new.withdrawn_at := now();
  end if;

  new.version := old.version + 1;
  return new;
end;
$$;

create or replace function app.wir_after_update()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.status is distinct from old.status then
    insert into public.wir_reviews(wir_id, reviewer_id, stage, action, comments)
    values (
      new.id, coalesce(app.auth_uid(), new.created_by),
      case
        when new.status = 'SURVEY_REVIEW' or (old.status = 'SUBMITTED' and new.status = 'SURVEY_REVIEW') then 'SURVEY'::app.review_stage
        else 'CONSULTANT'::app.review_stage
      end,
      case
        when new.status = 'DECIDED' then 'DECIDED'::app.review_action
        when new.status = 'WITHDRAWN' then 'RETURNED'::app.review_action
        else 'REVIEWED'::app.review_action
      end,
      coalesce(new.withdrawal_reason, new.survey_comments, new.consultant_comments)
    );
  end if;
  return new;
end;
$$;

create or replace function app.wir_segment_guard()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_w public.wirs;
begin
  select * into v_w from public.wirs where id = coalesce(new.wir_id, old.wir_id);
  if v_w.status in ('DECIDED', 'WITHDRAWN') and not app.is_super_admin() then
    raise exception 'Cannot change segments of a % WIR', v_w.status;
  end if;
  if not (app.current_role() = 'consultant_engineer' or app.is_super_admin() or app.is_service()) then
    raise exception 'Only the consultant engineer can record segment decisions';
  end if;
  if tg_op <> 'DELETE' and (new.outcome_code in ('C', 'D') and (new.reason is null or btrim(new.reason) = '')) then
    raise exception 'Non-approval segments require a reason';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists wir_before_insert_trg on public.wirs;
create trigger wir_before_insert_trg before insert on public.wirs
  for each row execute function app.wir_before_insert();

drop trigger if exists wir_before_update_trg on public.wirs;
create trigger wir_before_update_trg before update on public.wirs
  for each row execute function app.wir_before_update();

drop trigger if exists wir_after_update_trg on public.wirs;
create trigger wir_after_update_trg after update on public.wirs
  for each row execute function app.wir_after_update();

drop trigger if exists wir_segment_guard_trg on public.wir_segments;
create trigger wir_segment_guard_trg before insert or update or delete on public.wir_segments
  for each row execute function app.wir_segment_guard();

-- ---------------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------------
create or replace function app.notify_wir_event()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.status is distinct from old.status then
    if new.status = 'SUBMITTED' then
      insert into public.notifications(profile_id, title_ar, body_ar, kind, entity, entity_id)
      select pm.profile_id,
             'طلب فحص جديد',
             'تم إرسال طلب ' || new.req_no || ' للمراجعة',
             'WIR_SUBMITTED', 'wirs', new.id
      from public.project_members pm
      join public.profiles p on p.id = pm.profile_id and p.is_active
      where pm.project_id = new.project_id
        and pm.is_active
        and p.role in ('survey_consultant', 'consultant_engineer', 'super_admin');
    elsif new.status = 'DECIDED' then
      insert into public.notifications(profile_id, title_ar, body_ar, kind, entity, entity_id)
      values (new.created_by, 'تم البت في الطلب',
              'طلب ' || new.req_no || ' أصبح ' || new.overall_status::text,
              'WIR_DECIDED', 'wirs', new.id);
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists wir_notify_trg on public.wirs;
create trigger wir_notify_trg after update on public.wirs
  for each row execute function app.notify_wir_event();

-- ---------------------------------------------------------------------------
-- Sand cone / soil test calculations (server authoritative)
-- ---------------------------------------------------------------------------
create or replace function app.sand_cone_calibration_calc()
returns trigger
language plpgsql
as $$
begin
  new.rho_sand_g_cm3 := round(new.sand_mass_g / new.container_volume_cm3, 4);
  return new;
end;
$$;

drop trigger if exists sand_cone_calc_trg on public.sand_cone_calibrations;
create trigger sand_cone_calc_trg before insert or update on public.sand_cone_calibrations
  for each row execute function app.sand_cone_calibration_calc();

create or replace function app.soil_test_calc()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_rho numeric;
  v_mc numeric;
  v_mdd numeric;
  v_omc numeric;
  v_req numeric;
  v_pf numeric;
  v_wet numeric;
  v_dry numeric;
  v_w numeric;
begin
  select l.mdd_g_cm3, l.omc_pct into v_mdd, v_omc
  from public.lab_tests l where l.id = new.lab_test_id;
  if v_mdd is null then raise exception 'Lab test with MDD is required'; end if;

  if new.test_type = 'SAND_CONE' and new.calibration_id is null then
    raise exception 'Sand cone calibration is required';
  end if;

  if new.calibration_id is not null then
    select rho_sand_g_cm3, cone_sand_mc_g into v_rho, v_mc
    from public.sand_cone_calibrations where id = new.calibration_id;
  end if;

  if new.m_jar_initial_g is not null and new.m_jar_final_g is not null
     and new.m_jar_initial_g < new.m_jar_final_g then
    raise exception 'Initial jar mass must be greater than final jar mass';
  end if;

  if v_rho is not null and new.m_jar_initial_g is not null and new.m_jar_final_g is not null then
    new.volume_hole_cm3 := round((new.m_jar_initial_g - new.m_jar_final_g - coalesce(v_mc, 0)) / v_rho, 2);
    if new.volume_hole_cm3 <= 0 then
      raise exception 'Computed hole volume must be positive';
    end if;
  end if;

  if new.volume_hole_cm3 is not null and new.m_wet_soil_g is not null then
    new.wet_density_g_cm3 := round(new.m_wet_soil_g / new.volume_hole_cm3, 4);
  end if;

  if new.moisture_pct is null and new.m_wet_soil_g is not null and new.m_dry_soil_g is not null then
    if new.m_dry_soil_g <= 0 then raise exception 'Dry soil mass must be positive'; end if;
    new.moisture_pct := round((new.m_wet_soil_g - new.m_dry_soil_g) / new.m_dry_soil_g * 100, 2);
  end if;

  if new.wet_density_g_cm3 is not null and new.moisture_pct is not null then
    new.dry_density_g_cm3 := round(new.wet_density_g_cm3 / (1 + new.moisture_pct / 100), 4);
  end if;

  if new.dry_density_g_cm3 is not null then
    new.compaction_pct := round(new.dry_density_g_cm3 / v_mdd * 100, 2);
  end if;

  -- Oversize correction (ASTM D4718 principle), optional.
  if new.coarse_fraction_pc is not null and new.gm_g_cm3 is not null then
    v_pf := 1 - new.coarse_fraction_pc;
    new.corrected_mdd_g_cm3 := round(1 / (v_pf / v_mdd + new.coarse_fraction_pc / (new.gm_g_cm3 * 1.0)), 4);
    if v_omc is not null and new.coarse_moisture_pct is not null then
      new.corrected_omc_pct := round(v_pf * v_omc + new.coarse_fraction_pc * new.coarse_moisture_pct, 2);
    end if;
    if new.dry_density_g_cm3 is not null then
      new.compaction_corrected_pct := round(new.dry_density_g_cm3 / new.corrected_mdd_g_cm3 * 100, 2);
    end if;
  end if;

  select l.compaction_required_pct into v_req from public.layers l where l.id = new.layer_id;
  if v_req is not null then
    new.passed := coalesce(new.compaction_corrected_pct, new.compaction_pct) >= v_req;
  end if;

  return new;
end;
$$;

drop trigger if exists soil_test_calc_trg on public.soil_tests;
create trigger soil_test_calc_trg before insert or update on public.soil_tests
  for each row execute function app.soil_test_calc();

-- ---------------------------------------------------------------------------
-- Audit + sync change feed
-- ---------------------------------------------------------------------------
create or replace function app.audit_row()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_before jsonb;
  v_after jsonb;
  v_entity_id text;
  v_project uuid;
  v_company uuid;
  v_op text;
  v_actor uuid := app.auth_uid();
  v_role app.user_role;
  v_aff app.affiliation;
begin
  if tg_table_name in ('audit_log', 'sync_changes', 'sync_cursors', 'notifications', 'sync_operations') then
    return coalesce(new, old);
  end if;
  v_op := case tg_op when 'INSERT' then 'INSERT' when 'UPDATE' then 'UPDATE' else 'DELETE' end;
  v_before := case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end;
  v_after := case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end;
  v_entity_id := coalesce(v_after ->> 'id', v_before ->> 'id');
  v_project := coalesce((v_after ->> 'project_id')::uuid, (v_before ->> 'project_id')::uuid);
  if v_project is null and tg_table_name in ('sectors', 'stations', 'typical_sections', 'boq_items') then
    select r.project_id into v_project
    from public.roads r
    where r.id = coalesce((v_after ->> 'road_id')::uuid, (v_before ->> 'road_id')::uuid);
  end if;
  v_company := coalesce((v_after ->> 'company_id')::uuid, (v_before ->> 'company_id')::uuid);

  select role, affiliation into v_role, v_aff from public.profiles where id = v_actor;

  insert into public.audit_log(entity, entity_id, action, actor_id, actor_affiliation, actor_role, before_json, after_json)
  values (tg_table_name, v_entity_id, v_op, v_actor, v_aff, v_role, v_before, v_after);

  insert into public.sync_changes(project_id, company_id, entity, entity_id, op, payload)
  values (v_project, v_company, tg_table_name, coalesce(v_entity_id, ''), v_op, v_after);

  return coalesce(new, old);
end;
$$;

-- Attach audit to all business tables that have an id column.
do $$
declare
  t record;
begin
  for t in
    select c.oid::regclass as rel
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind = 'r'
      and c.relname not in ('audit_log', 'sync_changes', 'sync_cursors', 'notifications', 'sync_operations')
      and exists (
        select 1 from pg_attribute a
        where a.attrelid = c.oid and a.attname = 'id' and not a.attisdropped
      )
  loop
    execute format('drop trigger if exists %I on %s', 'audit_' || split_part(t.rel::text, '.', 2), t.rel);
    execute format('create trigger %I after insert or update or delete on %s for each row execute function app.audit_row()',
      'audit_' || split_part(t.rel::text, '.', 2), t.rel);
  end loop;
end $$;
