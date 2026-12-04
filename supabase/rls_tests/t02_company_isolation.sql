-- t02_company_isolation.sql — cross-company reads/writes must fail.
begin;

select tests.act('c0000000-0000-0000-0000-000000000001'); -- ALFATH
select tests.eq((select count(*) from wirs where id = '80000000-0000-0000-0000-000000000005'), 0::bigint,
  'ALFATH cannot read NILE WIR');
with u as (
  update wirs set inspection_description = 'hack' where id = '80000000-0000-0000-0000-000000000005' returning 1
)
select tests.eq((select count(*) from u), 0::bigint, 'ALFATH cannot update NILE WIR');

-- Company is forced from the profile, never trusted from the client.
insert into wirs(project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, inspection_description, created_by, req_no)
values ('10000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
        'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001', 'RIGHT',
        '30000000-0000-0000-0000-000000000001', 0.2, 600, 660, 'test isolation',
        'c0000000-0000-0000-0000-000000000001', 'HACK-1');
select tests.eq((select company_id from wirs where from_station_m = 600 and to_station_m = 660),
  '11111111-1111-1111-1111-111111111111'::uuid, 'server forces contractor company');
select tests.ok((select req_no from wirs where from_station_m = 600 and to_station_m = 660) like 'P1-ALFATH-%',
  'server generates request number');

select tests.expect_error(
  'update wirs set company_id = ''22222222-2222-2222-2222-222222222222''
   where id = ''80000000-0000-0000-0000-000000000001''',
  'Company isolation', 'contractor cannot move a WIR to another company');

-- NILE lab test is invisible to ALFATH (created by admin).
select tests.act('a0000000-0000-0000-0000-000000000001');
insert into lab_tests(id, project_id, layer_id, company_id, test_no, mdd_g_cm3, omc_pct, test_date, created_by)
values ('60000000-0000-0000-0000-000000000099', '10000000-0000-0000-0000-000000000001',
        '30000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
        'LAB-NILE-001', 2.05, 13.0, '2026-11-02', 'b0000000-0000-0000-0000-000000000002');
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.eq((select count(*) from lab_tests where id = '60000000-0000-0000-0000-000000000099'), 0::bigint,
  'ALFATH cannot read NILE lab test');

select tests.act('c0000000-0000-0000-0000-000000000002'); -- NILE
select tests.eq((select count(*) from wirs where id = '80000000-0000-0000-0000-000000000005'), 1::bigint,
  'NILE reads its own WIR');
select tests.eq((select count(*) from lab_tests where id = '60000000-0000-0000-0000-000000000099'), 1::bigint,
  'NILE reads its own lab test');
select tests.eq((select count(*) from roads where id = '40000000-0000-0000-0000-000000000001'), 0::bigint,
  'NILE cannot read ALFATH road');

rollback;
