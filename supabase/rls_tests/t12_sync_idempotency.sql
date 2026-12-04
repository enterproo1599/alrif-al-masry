-- t12_sync_idempotency.sql — outbox retries, optimistic concurrency, delta isolation.
begin;

-- Contractor 1 owns draft WIR ...0001 at version 1.
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.eq((select version from public.wirs where id = '80000000-0000-0000-0000-000000000001'),
  1, 'draft starts at version 1');

select tests.eq(
  public.apply_wir_patch(
    'dev1_wir1_00000001',
    '80000000-0000-0000-0000-000000000001',
    1,
    '{"inspection_description":"طبقة أساس - فحص أولي","width_m":3.5}'::jsonb
  ) ->> 'status',
  'applied', 'first patch applies');

select tests.eq(
  (select version from public.wirs where id = '80000000-0000-0000-0000-000000000001'),
  2, 'version increments exactly once');
select tests.eq(
  (select inspection_description from public.wirs where id = '80000000-0000-0000-0000-000000000001'),
  'طبقة أساس - فحص أولي', 'patch persisted');

-- Replaying the same key must not apply twice or bump the version again.
select tests.eq(
  public.apply_wir_patch(
    'dev1_wir1_00000001',
    '80000000-0000-0000-0000-000000000001',
    1,
    '{"inspection_description":"طبقة أساس - فحص أولي","width_m":3.5}'::jsonb
  ) ->> 'server_version',
  '2', 'replay returns the original result');
select tests.eq(
  (select version from public.wirs where id = '80000000-0000-0000-0000-000000000001'),
  2, 'replay does not change the row');
select tests.eq(
  (select count(*) from public.sync_operations
   where idempotency_key = 'dev1_wir1_00000001'),
  1::bigint, 'only one operation row exists');

-- A stale edit is reported as a conflict, never silently overwritten.
select tests.eq(
  public.apply_wir_patch(
    'dev1_wir1_00000002',
    '80000000-0000-0000-0000-000000000001',
    1,
    '{"inspection_description":"تعديل قديم"}'::jsonb
  ) ->> 'status',
  'conflict', 'stale version conflicts');
select tests.eq(
  public.apply_wir_patch(
    'dev1_wir1_00000003',
    '80000000-0000-0000-0000-000000000001',
    1,
    '{"inspection_description":"تعديل قديم"}'::jsonb
  ) ->> 'server_version',
  '2', 'conflict returns the current server version');
select tests.eq(
  (select inspection_description from public.wirs where id = '80000000-0000-0000-0000-000000000001'),
  'طبقة أساس - فحص أولي', 'conflict did not overwrite the row');

-- After the user refreshes, a new key with the current version succeeds.
select tests.eq(
  public.apply_wir_patch(
    'dev1_wir1_00000004',
    '80000000-0000-0000-0000-000000000001',
    2,
    '{"consultant_comments":"يحتاج إعادة دمك"}'::jsonb
  ) ->> 'status',
  'applied', 'edit against current version applies');
select tests.eq(
  (select version from public.wirs where id = '80000000-0000-0000-0000-000000000001'),
  3, 'second applied edit bumps to version 3');

-- Another contractor cannot patch this company's WIR.
select tests.act('c0000000-0000-0000-0000-000000000002');
select tests.expect_error(
  $$select public.apply_wir_patch(
      'dev2_wir1_00000001',
      '80000000-0000-0000-0000-000000000001',
      3,
      '{"inspection_description":"تعديل من شركة أخرى"}'::jsonb
    )$$,
  'Not allowed to modify this WIR', 'cross-company patch is denied');

-- A guest is read-only.
select tests.act('d0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  $$select public.apply_wir_patch(
      'guest_wir1_00000001',
      '80000000-0000-0000-0000-000000000001',
      3,
      '{"inspection_description":"تعديل ضيف"}'::jsonb
    )$$,
  'Not allowed to modify this WIR', 'guest cannot patch');

-- Delta feed: contractor sees own company only; staff sees the project.
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.ok(
  (select count(*) from public.sync_delta(
     '10000000-0000-0000-0000-000000000001', 0, 1000
   ) where entity = 'wirs' and entity_id = '80000000-0000-0000-0000-000000000001') >= 1,
  'contractor delta contains its own WIR');
select tests.eq(
  (select count(*) from public.sync_delta(
     '10000000-0000-0000-0000-000000000001', 0, 1000
   ) where entity = 'wirs' and entity_id = '80000000-0000-0000-0000-000000000005'),
  0::bigint, 'contractor delta excludes another company WIR');

select tests.act('b0000000-0000-0000-0000-000000000001');
select tests.ok(
  (select count(*) from public.sync_delta(
     '10000000-0000-0000-0000-000000000001', 0, 1000
   ) where entity = 'wirs' and entity_id = '80000000-0000-0000-0000-000000000005') >= 1,
  'staff delta sees both companies');

-- Cursor is per profile, monotonic and invisible to other users.
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.eq(
  public.sync_advance_cursor('10000000-0000-0000-0000-000000000001', 50),
  50::bigint, 'cursor advances');
select tests.eq(
  public.sync_advance_cursor('10000000-0000-0000-0000-000000000001', 25),
  50::bigint, 'cursor never moves backwards');
select tests.act('c0000000-0000-0000-0000-000000000002');
select tests.eq(
  (select count(*) from public.sync_cursors
   where profile_id = 'c0000000-0000-0000-0000-000000000001'),
  0::bigint, 'cursor is not visible to another contractor');

rollback;
