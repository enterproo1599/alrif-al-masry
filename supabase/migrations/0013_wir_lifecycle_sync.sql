-- 0013_wir_lifecycle_sync.sql
-- Phase 3 lifecycle sync: idempotent create/submit/decide RPCs built on the
-- same dedupe table and optimistic-concurrency contract as apply_wir_patch
-- (0012). These functions run as the caller so RLS still applies, and every
-- business rule stays in the existing WIR triggers (wir_before_insert,
-- wir_before_update, wir_segment_guard, tiling/overlap/prerequisite checks).
-- A version mismatch is reported as status='conflict', never raised.

-- ---------------------------------------------------------------------------
-- apply_wir_create: DRAFT WIR creation from the outbox.
-- ---------------------------------------------------------------------------
create or replace function public.apply_wir_create(
  p_idempotency_key text,
  p_wir jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := app.auth_uid();
  v_existing public.sync_operations;
  v_operation_id uuid;
  v_wir_id uuid;
  v_new_version integer;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;
  if not app.is_active_user() then
    raise exception 'Account is not active';
  end if;
  if p_idempotency_key is null
     or length(btrim(p_idempotency_key)) < 8
     or length(p_idempotency_key) > 128 then
    raise exception 'Idempotency key must be 8..128 characters';
  end if;
  if p_wir is null or jsonb_typeof(p_wir) <> 'object' then
    raise exception 'WIR payload must be a JSON object';
  end if;
  if exists (
    select 1 from jsonb_object_keys(p_wir) as k
    where k not in (
      'id', 'project_id', 'company_id', 'target_type', 'road_id', 'basin_id',
      'element', 'layer_id', 'layer_depth_m', 'from_station_m', 'to_station_m',
      'width_m', 'target_area_m2', 'inspection_description',
      'client_captured_at', 'client_clock_offset_s', 'survey_comments',
      'consultant_comments', 'supersedes_wir_id', 'qc_name', 'qa_name'
    )
  ) then
    raise exception 'Unsupported WIR create field';
  end if;
  if nullif(btrim(coalesce(p_wir ->> 'project_id', '')), '') is null then
    raise exception 'WIR create requires project_id';
  end if;

  -- Serialize the same key even when two devices race, then replay the stored
  -- result before touching any business state.
  perform pg_advisory_xact_lock(hashtextextended(p_idempotency_key, 0));

  select * into v_existing
  from public.sync_operations
  where idempotency_key = p_idempotency_key;

  if found then
    if v_existing.profile_id <> v_uid then
      raise exception 'Idempotency key belongs to another user';
    end if;
    if v_existing.operation <> 'create_wir' then
      raise exception 'Idempotency key reused for another operation';
    end if;
    if v_existing.applied_at is null then
      raise exception 'Operation is still in flight';
    end if;
    return v_existing.result;
  end if;

  insert into public.sync_operations
    (profile_id, idempotency_key, operation, entity, payload)
  values
    (v_uid, p_idempotency_key, 'create_wir', 'wirs', p_wir)
  returning id into v_operation_id;

  -- Generate the id first: INSERT ... RETURNING would require a SELECT policy
  -- for the brand-new row, which can_view_wir cannot satisfy yet. A follow-up
  -- SELECT is RLS-visible to the creator.
  v_wir_id := coalesce(nullif(p_wir ->> 'id', '')::uuid, gen_random_uuid());

  -- Insert as the caller: RLS and wir_before_insert enforce access, company
  -- assignment, request numbering and DRAFT-only creation.
  insert into public.wirs (
    id, project_id, company_id, target_type, road_id, basin_id, element,
    layer_id, layer_depth_m, from_station_m, to_station_m, width_m,
    target_area_m2, inspection_description, client_captured_at,
    client_clock_offset_s, survey_comments, consultant_comments,
    supersedes_wir_id, qc_name, qa_name
  )
  values (
    v_wir_id,
    (p_wir ->> 'project_id')::uuid,
    nullif(p_wir ->> 'company_id', '')::uuid,
    coalesce(nullif(p_wir ->> 'target_type', '')::app.wir_target_type,
             'ROAD_SEGMENT'::app.wir_target_type),
    nullif(p_wir ->> 'road_id', '')::uuid,
    nullif(p_wir ->> 'basin_id', '')::uuid,
    coalesce(nullif(p_wir ->> 'element', '')::app.element_type,
             'BOTH'::app.element_type),
    nullif(p_wir ->> 'layer_id', '')::uuid,
    nullif(p_wir ->> 'layer_depth_m', '')::numeric,
    nullif(p_wir ->> 'from_station_m', '')::numeric,
    nullif(p_wir ->> 'to_station_m', '')::numeric,
    nullif(p_wir ->> 'width_m', '')::numeric,
    nullif(p_wir ->> 'target_area_m2', '')::numeric,
    nullif(p_wir ->> 'inspection_description', ''),
    nullif(p_wir ->> 'client_captured_at', '')::timestamptz,
    nullif(p_wir ->> 'client_clock_offset_s', '')::integer,
    nullif(p_wir ->> 'survey_comments', ''),
    nullif(p_wir ->> 'consultant_comments', ''),
    nullif(p_wir ->> 'supersedes_wir_id', '')::uuid,
    nullif(p_wir ->> 'qc_name', ''),
    nullif(p_wir ->> 'qa_name', '')
  );

  select w.version into v_new_version
  from public.wirs w
  where w.id = v_wir_id;

  v_result := jsonb_build_object(
    'status', 'applied',
    'server_version', v_new_version,
    'wir_id', v_wir_id
  );

  update public.sync_operations
  set entity_id = v_wir_id::text, result = v_result, applied_at = now()
  where id = v_operation_id;

  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- apply_wir_submit: DRAFT -> SUBMITTED with optional final field edits.
-- ---------------------------------------------------------------------------
create or replace function public.apply_wir_submit(
  p_idempotency_key text,
  p_wir_id uuid,
  p_expected_version integer,
  p_payload jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := app.auth_uid();
  v_existing public.sync_operations;
  v_operation_id uuid;
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_server_version integer;
  v_new_version integer;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;
  if not app.is_active_user() then
    raise exception 'Account is not active';
  end if;
  if p_idempotency_key is null
     or length(btrim(p_idempotency_key)) < 8
     or length(p_idempotency_key) > 128 then
    raise exception 'Idempotency key must be 8..128 characters';
  end if;
  if p_wir_id is null then
    raise exception 'WIR id is required';
  end if;
  if p_expected_version is null or p_expected_version < 1 then
    raise exception 'A positive expected version is required';
  end if;
  if jsonb_typeof(v_payload) <> 'object' then
    raise exception 'Submit payload must be a JSON object';
  end if;
  if exists (
    select 1 from jsonb_object_keys(v_payload) as k
    where k not in (
      'inspection_description', 'width_m', 'client_captured_at',
      'client_clock_offset_s', 'survey_comments', 'consultant_comments',
      'qc_name', 'qa_name'
    )
  ) then
    raise exception 'Unsupported submit payload field';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_idempotency_key, 0));

  select * into v_existing
  from public.sync_operations
  where idempotency_key = p_idempotency_key;

  if found then
    if v_existing.profile_id <> v_uid then
      raise exception 'Idempotency key belongs to another user';
    end if;
    if v_existing.entity_id is distinct from p_wir_id::text then
      raise exception 'Idempotency key reused for another entity';
    end if;
    if v_existing.applied_at is null then
      raise exception 'Operation is still in flight';
    end if;
    return v_existing.result;
  end if;

  if not app.can_edit_wir(p_wir_id) then
    raise exception 'Not allowed to modify this WIR';
  end if;

  insert into public.sync_operations
    (profile_id, idempotency_key, operation, entity, entity_id, payload)
  values
    (v_uid, p_idempotency_key, 'submit_wir', 'wirs', p_wir_id::text, v_payload)
  returning id into v_operation_id;

  -- Lock the header so version comparison and transition are atomic, but
  -- report a stale version as a conflict instead of raising.
  select w.version into v_server_version
  from public.wirs w
  where w.id = p_wir_id and not w.is_deleted
  for update;

  if v_server_version is null then
    raise exception 'WIR not found';
  end if;
  if v_server_version <> p_expected_version then
    v_result := jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'expected_version', p_expected_version
    );
    update public.sync_operations
    set result = v_result, applied_at = now()
    where id = v_operation_id;
    return v_result;
  end if;

  -- Status change + optional final edits. The BEFORE UPDATE trigger owns
  -- role checks, overlap/prerequisite validation and server timestamps.
  update public.wirs w
  set
    status = 'SUBMITTED',
    inspection_description = case when v_payload ? 'inspection_description'
      then nullif(v_payload ->> 'inspection_description', '') else w.inspection_description end,
    width_m = case when v_payload ? 'width_m'
      then (v_payload ->> 'width_m')::numeric else w.width_m end,
    client_captured_at = case when v_payload ? 'client_captured_at'
      then (v_payload ->> 'client_captured_at')::timestamptz else w.client_captured_at end,
    client_clock_offset_s = case when v_payload ? 'client_clock_offset_s'
      then (v_payload ->> 'client_clock_offset_s')::integer else w.client_clock_offset_s end,
    survey_comments = case when v_payload ? 'survey_comments'
      then nullif(v_payload ->> 'survey_comments', '') else w.survey_comments end,
    consultant_comments = case when v_payload ? 'consultant_comments'
      then nullif(v_payload ->> 'consultant_comments', '') else w.consultant_comments end,
    qc_name = case when v_payload ? 'qc_name'
      then nullif(v_payload ->> 'qc_name', '') else w.qc_name end,
    qa_name = case when v_payload ? 'qa_name'
      then nullif(v_payload ->> 'qa_name', '') else w.qa_name end
  where w.id = p_wir_id
    and w.version = p_expected_version
    and not w.is_deleted
  returning w.version into v_new_version;

  if v_new_version is null then
    select w.version into v_server_version
    from public.wirs w
    where w.id = p_wir_id and not w.is_deleted;
    v_result := jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'expected_version', p_expected_version
    );
  else
    v_result := jsonb_build_object(
      'status', 'applied',
      'server_version', v_new_version,
      'wir_id', p_wir_id,
      'wir_status', 'SUBMITTED'
    );
  end if;

  update public.sync_operations
  set result = v_result, applied_at = now()
  where id = v_operation_id;

  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- apply_wir_decide: CONSULTANT_REVIEW -> DECIDED with per-segment decisions.
-- ---------------------------------------------------------------------------
create or replace function public.apply_wir_decide(
  p_idempotency_key text,
  p_wir_id uuid,
  p_expected_version integer,
  p_segments jsonb,
  p_payload jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := app.auth_uid();
  v_existing public.sync_operations;
  v_operation_id uuid;
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_segment jsonb;
  v_from numeric;
  v_to numeric;
  v_code text;
  v_reason text;
  v_server_version integer;
  v_new_version integer;
  v_overall app.overall_status;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;
  if not app.is_active_user() then
    raise exception 'Account is not active';
  end if;
  if p_idempotency_key is null
     or length(btrim(p_idempotency_key)) < 8
     or length(p_idempotency_key) > 128 then
    raise exception 'Idempotency key must be 8..128 characters';
  end if;
  if p_wir_id is null then
    raise exception 'WIR id is required';
  end if;
  if p_expected_version is null or p_expected_version < 1 then
    raise exception 'A positive expected version is required';
  end if;
  if p_segments is null
     or jsonb_typeof(p_segments) <> 'array'
     or jsonb_array_length(p_segments) = 0 then
    raise exception 'At least one decision segment is required';
  end if;
  if jsonb_typeof(v_payload) <> 'object' then
    raise exception 'Decision payload must be a JSON object';
  end if;
  if exists (
    select 1 from jsonb_object_keys(v_payload) as k
    where k not in ('survey_comments', 'consultant_comments')
  ) then
    raise exception 'Unsupported decision payload field';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_idempotency_key, 0));

  select * into v_existing
  from public.sync_operations
  where idempotency_key = p_idempotency_key;

  if found then
    if v_existing.profile_id <> v_uid then
      raise exception 'Idempotency key belongs to another user';
    end if;
    if v_existing.entity_id is distinct from p_wir_id::text then
      raise exception 'Idempotency key reused for another entity';
    end if;
    if v_existing.applied_at is null then
      raise exception 'Operation is still in flight';
    end if;
    return v_existing.result;
  end if;

  if not app.can_edit_wir(p_wir_id) then
    raise exception 'Not allowed to modify this WIR';
  end if;

  insert into public.sync_operations
    (profile_id, idempotency_key, operation, entity, entity_id, payload)
  values
    (v_uid, p_idempotency_key, 'decide_wir', 'wirs', p_wir_id::text,
     jsonb_build_object('segments', p_segments, 'payload', v_payload))
  returning id into v_operation_id;

  select w.version into v_server_version
  from public.wirs w
  where w.id = p_wir_id and not w.is_deleted
  for update;

  if v_server_version is null then
    raise exception 'WIR not found';
  end if;
  if v_server_version <> p_expected_version then
    v_result := jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'expected_version', p_expected_version
    );
    update public.sync_operations
    set result = v_result, applied_at = now()
    where id = v_operation_id;
    return v_result;
  end if;

  -- Insert decisions first so wir_before_update's tiling validation sees the
  -- complete set. wir_segment_guard enforces role, immutability and reasons.
  for v_segment in select value from jsonb_array_elements(p_segments)
  loop
    if jsonb_typeof(v_segment) <> 'object' then
      raise exception 'Each decision segment must be a JSON object';
    end if;
    v_from := nullif(v_segment ->> 'from_m', '')::numeric;
    v_to := nullif(v_segment ->> 'to_m', '')::numeric;
    v_code := nullif(btrim(coalesce(v_segment ->> 'outcome_code', '')), '');
    v_reason := nullif(v_segment ->> 'reason', '');
    if v_from is null or v_to is null or v_to <= v_from then
      raise exception 'Decision segment requires from_m < to_m';
    end if;
    if v_code is null then
      raise exception 'Decision segment requires an outcome_code';
    end if;
    if not exists (
      select 1 from public.approval_codes ac
      where ac.code = v_code and ac.is_active
    ) then
      raise exception 'Unknown approval code %', v_code;
    end if;
    insert into public.wir_segments
      (wir_id, from_m, to_m, outcome_code, reason, decided_by)
    values
      (p_wir_id, v_from, v_to, v_code, v_reason, v_uid);
  end loop;

  update public.wirs w
  set
    status = 'DECIDED',
    survey_comments = case when v_payload ? 'survey_comments'
      then nullif(v_payload ->> 'survey_comments', '') else w.survey_comments end,
    consultant_comments = case when v_payload ? 'consultant_comments'
      then nullif(v_payload ->> 'consultant_comments', '') else w.consultant_comments end
  where w.id = p_wir_id
    and w.version = p_expected_version
    and not w.is_deleted
  returning w.version, w.overall_status into v_new_version, v_overall;

  if v_new_version is null then
    select w.version into v_server_version
    from public.wirs w
    where w.id = p_wir_id and not w.is_deleted;
    v_result := jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'expected_version', p_expected_version
    );
  else
    v_result := jsonb_build_object(
      'status', 'applied',
      'server_version', v_new_version,
      'wir_id', p_wir_id,
      'overall_status', v_overall
    );
  end if;

  update public.sync_operations
  set result = v_result, applied_at = now()
  where id = v_operation_id;

  return v_result;
end;
$$;

revoke all on function public.apply_wir_create(text, jsonb) from public;
revoke all on function public.apply_wir_submit(text, uuid, integer, jsonb) from public;
revoke all on function public.apply_wir_decide(text, uuid, integer, jsonb, jsonb) from public;
grant execute on function public.apply_wir_create(text, jsonb) to authenticated;
grant execute on function public.apply_wir_submit(text, uuid, integer, jsonb) to authenticated;
grant execute on function public.apply_wir_decide(text, uuid, integer, jsonb, jsonb) to authenticated;
