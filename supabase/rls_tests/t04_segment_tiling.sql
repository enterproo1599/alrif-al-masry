-- t04_segment_tiling.sql — segments must tile the requested range exactly.
begin;

-- X: bad end then fixed.
select tests.act('a0000000-0000-0000-0000-000000000001');
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, status, created_by)
values ('81000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 300, 400, 'CONSULTANT_REVIEW',
        'a0000000-0000-0000-0000-000000000001');

select tests.act('b0000000-0000-0000-0000-000000000002');
insert into wir_segments(wir_id, from_m, to_m, outcome_code, reason, decided_by) values
  ('81000000-0000-0000-0000-000000000001', 300, 350, 'A', null, 'b0000000-0000-0000-0000-000000000002'),
  ('81000000-0000-0000-0000-000000000001', 350, 410, 'A', null, 'b0000000-0000-0000-0000-000000000002');
select tests.expect_error(
  'update wirs set status = ''DECIDED'' where id = ''81000000-0000-0000-0000-000000000001''',
  'do not cover', 'segments beyond the requested end are rejected');

update wir_segments set to_m = 400
where wir_id = '81000000-0000-0000-0000-000000000001' and from_m = 350;
update wirs set status = 'DECIDED' where id = '81000000-0000-0000-0000-000000000001';
select tests.eq((select overall_status from wirs where id = '81000000-0000-0000-0000-000000000001'),
  'APPROVED'::app.overall_status, 'correct tiling is accepted');

-- Y: gap.
select tests.act('a0000000-0000-0000-0000-000000000001');
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, status, created_by)
values ('81000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 500, 600, 'CONSULTANT_REVIEW',
        'a0000000-0000-0000-0000-000000000001');
select tests.act('b0000000-0000-0000-0000-000000000002');
insert into wir_segments(wir_id, from_m, to_m, outcome_code, decided_by) values
  ('81000000-0000-0000-0000-000000000002', 500, 540, 'A', 'b0000000-0000-0000-0000-000000000002'),
  ('81000000-0000-0000-0000-000000000002', 560, 600, 'A', 'b0000000-0000-0000-0000-000000000002');
select tests.expect_error(
  'update wirs set status = ''DECIDED'' where id = ''81000000-0000-0000-0000-000000000002''',
  'gaps', 'gaps are rejected');

-- Z: overlap.
select tests.act('a0000000-0000-0000-0000-000000000001');
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, status, created_by)
values ('81000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 700, 800, 'CONSULTANT_REVIEW',
        'a0000000-0000-0000-0000-000000000001');
select tests.act('b0000000-0000-0000-0000-000000000002');
insert into wir_segments(wir_id, from_m, to_m, outcome_code, decided_by) values
  ('81000000-0000-0000-0000-000000000003', 700, 760, 'A', 'b0000000-0000-0000-0000-000000000002'),
  ('81000000-0000-0000-0000-000000000003', 740, 800, 'A', 'b0000000-0000-0000-0000-000000000002');
select tests.expect_error(
  'update wirs set status = ''DECIDED'' where id = ''81000000-0000-0000-0000-000000000003''',
  'overlap', 'overlapping segments are rejected');

select tests.expect_error(
  'insert into wir_segments(wir_id, from_m, to_m, outcome_code)
   values (''81000000-0000-0000-0000-000000000003'', 800, 800, ''A'')',
  'check constraint', 'zero-length segment is rejected');

-- Non-approval requires a reason.
select tests.expect_error(
  'insert into wir_segments(wir_id, from_m, to_m, outcome_code)
   values (''81000000-0000-0000-0000-000000000003'', 800, 810, ''D'')',
  'require a reason', 'rejection requires a reason');

rollback;
