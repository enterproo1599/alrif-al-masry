-- t13_lifecycle_sync.sql — idempotent create/submit/decide, optimistic
-- conflicts, role denial, and DB triggers still enforced through the RPCs.
begin;

-- ---------------------------------------------------------------------------
-- 1) Create: applies, is replay-safe, and lets wir_before_insert assign scope.
-- ---------------------------------------------------------------------------
select tests.act('c0000000-0000-0000-0000-000000000001'); -- contractor (ALFATH)

select tests.eq(
  public.apply_wir_create(
    't13_create_00000001',
    '{
       "id":"81000000-0000-0000-0000-000000000001",
       "project_id":"10000000-0000-0000-0000-000000000001",
       "target_type":"ROAD_SEGMENT",
       "road_id":"40000000-0000-0000-0000-000000000007",
       "element":"RIGHT",
       "layer_id":"30000000-0000-0000-0000-000000000001",
       "layer_depth_m":0.2,
       "from_station_m":500,
       "to_station_m":560,
       "inspection_description":"طبقة أساس - إنشاء عبر المزامنة"
     }'::jsonb
  ) ->> 'status',
  'applied', 'create applies');

select tests.eq(
  public.apply_wir_create(
    't13_create_00000001',
    '{
       "id":"81000000-0000-0000-0000-000000000001",
       "project_id":"10000000-0000-0000-0000-000000000001",
       "target_type":"ROAD_SEGMENT",
       "road_id":"40000000-0000-0000-0000-000000000007",
       "element":"RIGHT",
       "layer_id":"30000000-0000-0000-0000-000000000001",
       "layer_depth_m":0.2,
       "from_station_m":500,
       "to_station_m":560,
       "inspection_description":"طبقة أساس - إنشاء عبر المزامنة"
     }'::jsonb
  ) ->> 'server_version',
  '1', 'create replay returns the original version');
select tests.eq(
  (select count(*) from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  1::bigint, 'create replay does not insert a second WIR');
select tests.eq(
  (select count(*) from public.sync_operations
   where idempotency_key = 't13_create_00000001'),
  1::bigint, 'create leaves exactly one operation row');
select tests.eq(
  (select status from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  'DRAFT'::app.wir_status, 'created WIR is a DRAFT');
select tests.eq(
  (select company_id from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  '11111111-1111-1111-1111-111111111111'::uuid,
  'trigger assigned the contractor company');
select tests.ok(
  (select req_no from public.wirs
   where id = '81000000-0000-0000-0000-000000000001') is not null,
  'trigger generated the request number');

-- ---------------------------------------------------------------------------
-- 2) Submit: DRAFT -> SUBMITTED, replay-safe, server timestamp.
-- ---------------------------------------------------------------------------
select tests.eq(
  public.apply_wir_submit(
    't13_submit_00000001',
    '81000000-0000-0000-0000-000000000001',
    1,
    '{"inspection_description":"الطبقة جاهزة للفحص"}'::jsonb
  ) ->> 'status',
  'applied', 'submit applies at the current version');
select tests.eq(
  (select version from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  2, 'submit bumps the version exactly once');
select tests.eq(
  (select status from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  'SUBMITTED'::app.wir_status, 'submit transition persisted');
select tests.eq(
  (select inspection_description from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  'الطبقة جاهزة للفحص', 'submit payload was applied');
select tests.ok(
  (select submitted_at from public.wirs
   where id = '81000000-0000-0000-0000-000000000001') is not null,
  'server set submitted_at at sync time');

select tests.eq(
  public.apply_wir_submit(
    't13_submit_00000001',
    '81000000-0000-0000-0000-000000000001',
    1,
    '{"inspection_description":"الطبقة جاهزة للفحص"}'::jsonb
  ) ->> 'server_version',
  '2', 'submit replay returns the stored result');
select tests.eq(
  (select version from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  2, 'submit replay does not bump the version again');
select tests.eq(
  (select count(*) from public.sync_operations
   where idempotency_key = 't13_submit_00000001'),
  1::bigint, 'submit leaves exactly one operation row');

-- A stale submit is a conflict with the real server version, not an exception.
select tests.eq(
  public.apply_wir_submit(
    't13_submit_00000002',
    '81000000-0000-0000-0000-000000000001',
    1,
    '{}'::jsonb
  ) ->> 'status',
  'conflict', 'stale submit reports a conflict');
select tests.eq(
  public.apply_wir_submit(
    't13_submit_00000003',
    '81000000-0000-0000-0000-000000000001',
    1,
    '{}'::jsonb
  ) ->> 'server_version',
  '2', 'submit conflict returns the current server version');
select tests.eq(
  (select version from public.wirs
   where id = '81000000-0000-0000-0000-000000000001'),
  2, 'submit conflict did not change the row');

-- ---------------------------------------------------------------------------
-- 3) Decide: optimistic conflict, then per-segment decision + replay.
-- ---------------------------------------------------------------------------
-- A same-status comment edit bumps W6 to version 2 without deciding it.
select tests.act('b0000000-0000-0000-0000-000000000002'); -- consultant engineer
update public.wirs set consultant_comments = 'مراجعة أولية'
where id = '80000000-0000-0000-0000-000000000006';
select tests.eq(
  (select version from public.wirs
   where id = '80000000-0000-0000-0000-000000000006'),
  2, 'pre-decision edit bumped the WIR to version 2');

select tests.eq(
  public.apply_wir_decide(
    't13_decide_stale_01',
    '80000000-0000-0000-0000-000000000006',
    1,
    '[{"from_m":40,"to_m":100,"outcome_code":"A"}]'::jsonb,
    '{}'::jsonb
  ) ->> 'status',
  'conflict', 'stale decision reports a conflict');
select tests.eq(
  public.apply_wir_decide(
    't13_decide_stale_02',
    '80000000-0000-0000-0000-000000000006',
    1,
    '[{"from_m":40,"to_m":100,"outcome_code":"A"}]'::jsonb,
    '{}'::jsonb
  ) ->> 'server_version',
  '2', 'decision conflict returns the current server version');
select tests.eq(
  (select count(*) from public.wir_segments
   where wir_id = '80000000-0000-0000-0000-000000000006'),
  0::bigint, 'conflicted decision did not insert segments');
select tests.eq(
  (select status from public.wirs
   where id = '80000000-0000-0000-0000-000000000006'),
  'CONSULTANT_REVIEW'::app.wir_status,
  'conflicted decision left the status unchanged');

-- Survey consultants cannot record segment decisions.
select tests.act('b0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  $$select public.apply_wir_decide(
      't13_decide_survey_01',
      '80000000-0000-0000-0000-000000000006',
      2,
      '[{"from_m":40,"to_m":100,"outcome_code":"A"}]'::jsonb,
      '{}'::jsonb
    )$$,
  'Only the consultant engineer',
  'survey consultant cannot record a decision');

select tests.act('b0000000-0000-0000-0000-000000000002');
select tests.eq(
  public.apply_wir_decide(
    't13_decide_00000001',
    '80000000-0000-0000-0000-000000000006',
    2,
    '[{"from_m":40,"to_m":100,"outcome_code":"A"}]'::jsonb,
    '{"consultant_comments":"اعتماد كامل"}'::jsonb
  ) ->> 'status',
  'applied', 'decision applies at the current version');
select tests.eq(
  (select version from public.wirs
   where id = '80000000-0000-0000-0000-000000000006'),
  3, 'decision bumps the version exactly once');
select tests.eq(
  (select overall_status from public.wirs
   where id = '80000000-0000-0000-0000-000000000006'),
  'APPROVED'::app.overall_status, 'trigger derived overall status');
select tests.eq(
  (select count(*) from public.wir_segments
   where wir_id = '80000000-0000-0000-0000-000000000006'),
  1::bigint, 'decision inserted exactly one segment');

select tests.eq(
  public.apply_wir_decide(
    't13_decide_00000001',
    '80000000-0000-0000-0000-000000000006',
    2,
    '[{"from_m":40,"to_m":100,"outcome_code":"A"}]'::jsonb,
    '{"consultant_comments":"اعتماد كامل"}'::jsonb
  ) ->> 'server_version',
  '3', 'decision replay returns the stored result');
select tests.eq(
  (select count(*) from public.wir_segments
   where wir_id = '80000000-0000-0000-0000-000000000006'),
  1::bigint, 'decision replay does not duplicate segments');
select tests.eq(
  (select count(*) from public.sync_operations
   where idempotency_key = 't13_decide_00000001'),
  1::bigint, 'decision leaves exactly one operation row');

-- ---------------------------------------------------------------------------
-- 4) Role denial: cross-company submit and guest create.
-- ---------------------------------------------------------------------------
select tests.act('c0000000-0000-0000-0000-000000000002'); -- contractor (NILE)
select tests.expect_error(
  $$select public.apply_wir_submit(
      't13_submit_denied_01',
      '80000000-0000-0000-0000-000000000001',
      2,
      '{}'::jsonb
    )$$,
  'Not allowed to modify this WIR',
  'cross-company submit is denied');

select tests.act('d0000000-0000-0000-0000-000000000001'); -- guest
select tests.expect_error(
  $$select public.apply_wir_create(
      't13_create_guest_01',
      '{
         "project_id":"10000000-0000-0000-0000-000000000001",
         "company_id":"11111111-1111-1111-1111-111111111111",
         "target_type":"AREA",
         "element":"BOTH",
         "target_area_m2":500
       }'::jsonb
    )$$,
  'row-level security',
  'guest cannot create a WIR');

-- ---------------------------------------------------------------------------
-- 5) DB triggers still fire through the RPCs.
-- ---------------------------------------------------------------------------
-- Overlap with approved work on SR1 layer 1.
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.eq(
  public.apply_wir_create(
    't13_create_overlap_01',
    '{
       "id":"81000000-0000-0000-0000-000000000002",
       "project_id":"10000000-0000-0000-0000-000000000001",
       "target_type":"ROAD_SEGMENT",
       "road_id":"40000000-0000-0000-0000-000000000001",
       "element":"RIGHT",
       "layer_id":"30000000-0000-0000-0000-000000000001",
       "layer_depth_m":0.2,
       "from_station_m":20,
       "to_station_m":60
     }'::jsonb
  ) ->> 'status',
  'applied', 'overlap fixture draft created');
select tests.expect_error(
  $$select public.apply_wir_submit(
      't13_submit_overlap_01',
      '81000000-0000-0000-0000-000000000002',
      1,
      '{}'::jsonb
    )$$,
  'overlaps approved work',
  'overlap trigger still fires on submit');

-- Layer 2 without approved layer 1 coverage.
select tests.eq(
  public.apply_wir_create(
    't13_create_prereq_01',
    '{
       "id":"81000000-0000-0000-0000-000000000003",
       "project_id":"10000000-0000-0000-0000-000000000001",
       "target_type":"ROAD_SEGMENT",
       "road_id":"40000000-0000-0000-0000-000000000001",
       "element":"RIGHT",
       "layer_id":"30000000-0000-0000-0000-000000000002",
       "layer_depth_m":0.2,
       "from_station_m":900,
       "to_station_m":960
     }'::jsonb
  ) ->> 'status',
  'applied', 'prerequisite fixture draft created');
select tests.expect_error(
  $$select public.apply_wir_submit(
      't13_submit_prereq_01',
      '81000000-0000-0000-0000-000000000003',
      1,
      '{}'::jsonb
    )$$,
  'Previous layer',
  'prerequisite trigger still fires on submit');

-- Tiling: a decision with a gap is rejected and fully rolled back.
select tests.act('b0000000-0000-0000-0000-000000000001');
update public.wirs set status = 'SURVEY_REVIEW'
where id = '80000000-0000-0000-0000-000000000002';
update public.wirs set status = 'CONSULTANT_REVIEW'
where id = '80000000-0000-0000-0000-000000000002';
select tests.act('b0000000-0000-0000-0000-000000000002');
select tests.expect_error(
  $$select public.apply_wir_decide(
      't13_decide_gap_01',
      '80000000-0000-0000-0000-000000000002',
      3,
      '[{"from_m":0,"to_m":40,"outcome_code":"A"}]'::jsonb,
      '{}'::jsonb
    )$$,
  'do not cover',
  'tiling trigger still fires on decide');
select tests.eq(
  (select count(*) from public.wir_segments
   where wir_id = '80000000-0000-0000-0000-000000000002'),
  0::bigint, 'failed tiling rolled back the inserted segments');
select tests.eq(
  (select status from public.wirs
   where id = '80000000-0000-0000-0000-000000000002'),
  'CONSULTANT_REVIEW'::app.wir_status,
  'failed tiling left the status unchanged');

rollback;
