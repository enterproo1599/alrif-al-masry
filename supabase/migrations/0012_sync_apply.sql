-- 0012_sync_apply.sql
-- Phase 2 sync spike: idempotent, expected-version WIR patching and a
-- cursor-based delta feed. Business validation still runs in the WIR triggers;
-- this layer only adds deduplication and optimistic concurrency.

create or replace function public.apply_wir_patch(
  p_idempotency_key text,
  p_wir_id uuid,
  p_expected_version integer,
  p_patch jsonb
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
  v_new_version integer;
  v_server_version integer;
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
  if p_expected_version is null or p_expected_version < 1 then
    raise exception 'A positive expected version is required';
  end if;
  if p_patch is null or jsonb_typeof(p_patch) <> 'object' then
    raise exception 'Patch must be a JSON object';
  end if;
  if exists (
    select 1 from jsonb_object_keys(p_patch) as k
    where k not in (
      'inspection_description', 'width_m', 'client_captured_at',
      'client_clock_offset_s', 'survey_comments', 'consultant_comments',
      'qc_name', 'qa_name'
    )
  ) then
    raise exception 'Unsupported patch field';
  end if;

  if not app.can_edit_wir(p_wir_id) then
    raise exception 'Not allowed to modify this WIR';
  end if;

  -- Serialize the same key even when two devices race. The unique index is the
  -- final guard; the lock gives deterministic replay semantics.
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

  insert into public.sync_operations
    (profile_id, idempotency_key, operation, entity, entity_id, payload)
  values
    (v_uid, p_idempotency_key, 'patch_wir', 'wirs', p_wir_id::text, p_patch)
  returning id into v_operation_id;

  update public.wirs w
  set
    inspection_description = case when p_patch ? 'inspection_description'
      then nullif(p_patch ->> 'inspection_description', '') else w.inspection_description end,
    width_m = case when p_patch ? 'width_m'
      then (p_patch ->> 'width_m')::numeric else w.width_m end,
    client_captured_at = case when p_patch ? 'client_captured_at'
      then (p_patch ->> 'client_captured_at')::timestamptz else w.client_captured_at end,
    client_clock_offset_s = case when p_patch ? 'client_clock_offset_s'
      then (p_patch ->> 'client_clock_offset_s')::integer else w.client_clock_offset_s end,
    survey_comments = case when p_patch ? 'survey_comments'
      then nullif(p_patch ->> 'survey_comments', '') else w.survey_comments end,
    consultant_comments = case when p_patch ? 'consultant_comments'
      then nullif(p_patch ->> 'consultant_comments', '') else w.consultant_comments end,
    qc_name = case when p_patch ? 'qc_name'
      then nullif(p_patch ->> 'qc_name', '') else w.qc_name end,
    qa_name = case when p_patch ? 'qa_name'
      then nullif(p_patch ->> 'qa_name', '') else w.qa_name end
  where w.id = p_wir_id
    and w.version = p_expected_version
    and not w.is_deleted
  returning w.version into v_new_version;

  if v_new_version is null then
    select w.version into v_server_version
    from public.wirs w
    where w.id = p_wir_id and not w.is_deleted;
    if v_server_version is null then
      raise exception 'WIR not found';
    end if;
    v_result := jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'expected_version', p_expected_version
    );
  else
    v_result := jsonb_build_object(
      'status', 'applied',
      'server_version', v_new_version
    );
  end if;

  update public.sync_operations
  set result = v_result, applied_at = now()
  where id = v_operation_id;

  return v_result;
end;
$$;

create or replace function public.sync_delta(
  p_project_id uuid,
  p_since_seq bigint default 0,
  p_limit integer default 500
)
returns table (
  seq bigint,
  entity text,
  entity_id text,
  op text,
  payload jsonb,
  changed_at timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select c.seq, c.entity, c.entity_id, c.op, c.payload, c.changed_at
  from public.sync_changes c
  where c.project_id = p_project_id
    and c.seq > greatest(coalesce(p_since_seq, 0), 0)
  order by c.seq
  limit least(greatest(coalesce(p_limit, 500), 1), 1000)
$$;

-- Cursors can never move backwards, even if devices race.
create or replace function public.sync_advance_cursor(
  p_project_id uuid,
  p_last_seq bigint
)
returns bigint
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := app.auth_uid();
  v_seq bigint;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;
  if p_last_seq is null or p_last_seq < 0 then
    raise exception 'Cursor must be non-negative';
  end if;
  insert into public.sync_cursors(profile_id, project_id, last_seq)
  values (v_uid, p_project_id, p_last_seq)
  on conflict (profile_id, project_id) do update
    set last_seq = greatest(public.sync_cursors.last_seq, excluded.last_seq)
  returning last_seq into v_seq;
  return v_seq;
end;
$$;

revoke all on function public.apply_wir_patch(text, uuid, integer, jsonb) from public;
revoke all on function public.sync_delta(uuid, bigint, integer) from public;
revoke all on function public.sync_advance_cursor(uuid, bigint) from public;
grant execute on function public.apply_wir_patch(text, uuid, integer, jsonb) to authenticated;
grant execute on function public.sync_delta(uuid, bigint, integer) to authenticated;
grant execute on function public.sync_advance_cursor(uuid, bigint) to authenticated;
