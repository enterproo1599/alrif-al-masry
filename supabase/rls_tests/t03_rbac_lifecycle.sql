-- t03_rbac_lifecycle.sql — state machine, server timestamps, immutability.
begin;

select tests.act('c0000000-0000-0000-0000-000000000001'); -- contractor
update wirs set status = 'SUBMITTED' where id = '80000000-0000-0000-0000-000000000001';
select tests.eq((select status from wirs where id = '80000000-0000-0000-0000-000000000001'),
  'SUBMITTED'::app.wir_status, 'contractor submits draft');
select tests.ok((select submitted_at from wirs where id = '80000000-0000-0000-0000-000000000001') is not null,
  'server sets submitted_at');
select tests.expect_error(
  'update wirs set status = ''DECIDED'' where id = ''80000000-0000-0000-0000-000000000001''',
  'transition', 'contractor cannot decide');
select tests.eq((select status from wirs where id = '80000000-0000-0000-0000-000000000001'),
  'SUBMITTED'::app.wir_status, 'contractor decision had no effect');

select tests.act('b0000000-0000-0000-0000-000000000001'); -- survey consultant
update wirs set status = 'SURVEY_REVIEW', survey_comments = 'levels checked'
where id = '80000000-0000-0000-0000-000000000001';
update wirs set status = 'CONSULTANT_REVIEW' where id = '80000000-0000-0000-0000-000000000001';
select tests.eq((select status from wirs where id = '80000000-0000-0000-0000-000000000001'),
  'CONSULTANT_REVIEW'::app.wir_status, 'survey review advances to consultant review');

select tests.act('b0000000-0000-0000-0000-000000000003'); -- owner engineer
select tests.expect_error(
  'update wirs set status = ''DECIDED'' where id = ''80000000-0000-0000-0000-000000000001''',
  'cannot change WIR status', 'owner engineer cannot decide without grant');

select tests.act('b0000000-0000-0000-0000-000000000002'); -- consultant engineer
insert into wir_segments(wir_id, from_m, to_m, outcome_code, decided_by)
values ('80000000-0000-0000-0000-000000000001', 200, 280, 'A', 'b0000000-0000-0000-0000-000000000002');
update wirs set status = 'DECIDED' where id = '80000000-0000-0000-0000-000000000001';
select tests.eq((select overall_status from wirs where id = '80000000-0000-0000-0000-000000000001'),
  'APPROVED'::app.overall_status, 'derived overall status is APPROVED');
select tests.ok((select decided_at from wirs where id = '80000000-0000-0000-0000-000000000001') is not null,
  'decision timestamp is server-side');
select tests.near((select length_m from wirs where id = '80000000-0000-0000-0000-000000000001'),
  80, 0.001, 'length is derived');

with u as (
  update wirs set consultant_comments = 'edit after decision'
  where id = '80000000-0000-0000-0000-000000000001' returning 1
)
select tests.eq((select count(*) from u), 0::bigint, 'decided WIR is immutable');

select tests.expect_error(
  'update wirs set status = ''DECIDED'' where id = ''80000000-0000-0000-0000-000000000006''',
  'no decision segments', 'cannot decide without segments');

select tests.act('c0000000-0000-0000-0000-000000000001');
update wirs set status = 'WITHDRAWN', withdrawal_reason = 'wrong station'
where id = '80000000-0000-0000-0000-000000000002';
select tests.ok((select withdrawn_at from wirs where id = '80000000-0000-0000-0000-000000000002') is not null,
  'withdrawal timestamp recorded');

select tests.act('a0000000-0000-0000-0000-000000000001');
select tests.ok((select count(*) from wir_reviews
                 where wir_id = '80000000-0000-0000-0000-000000000001') >= 4,
  'review chain recorded');

rollback;
