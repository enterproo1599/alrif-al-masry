-- t05_overlap_prerequisite.sql — overlap, active WIRs, layer prerequisites, road assignment.
begin;

select tests.act('c0000000-0000-0000-0000-000000000001');

-- Overlap with already approved work (0-100 on SR1 layer 1 is approved).
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, created_by)
values ('82000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 0, 100,
        'c0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  'update wirs set status = ''SUBMITTED'' where id = ''82000000-0000-0000-0000-000000000001''',
  'overlaps approved work', 'cannot submit over approved work');

-- Free range is accepted.
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, created_by)
values ('82000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 1200, 1260,
        'c0000000-0000-0000-0000-000000000001');
update wirs set status = 'SUBMITTED' where id = '82000000-0000-0000-0000-000000000002';
select tests.eq((select status from wirs where id = '82000000-0000-0000-0000-000000000002'),
  'SUBMITTED'::app.wir_status, 'free range submits');

-- Second active WIR on the same range is blocked.
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, created_by)
values ('82000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 1210, 1250,
        'c0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  'update wirs set status = ''SUBMITTED'' where id = ''82000000-0000-0000-0000-000000000003''',
  'overlaps active WIR', 'duplicate active WIR is blocked');

-- Approve 1200-1260 layer 1, then layer 2 succeeds.
select tests.act('b0000000-0000-0000-0000-000000000001');
update wirs set status = 'SURVEY_REVIEW' where id = '82000000-0000-0000-0000-000000000002';
update wirs set status = 'CONSULTANT_REVIEW' where id = '82000000-0000-0000-0000-000000000002';
select tests.act('b0000000-0000-0000-0000-000000000002');
insert into wir_segments(wir_id, from_m, to_m, outcome_code, decided_by)
values ('82000000-0000-0000-0000-000000000002', 1200, 1260, 'A', 'b0000000-0000-0000-0000-000000000002');
update wirs set status = 'DECIDED' where id = '82000000-0000-0000-0000-000000000002';

select tests.act('c0000000-0000-0000-0000-000000000001');
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, created_by)
values ('82000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000002', 0.2, 1200, 1260,
        'c0000000-0000-0000-0000-000000000001');
update wirs set status = 'SUBMITTED' where id = '82000000-0000-0000-0000-000000000004';
select tests.eq((select status from wirs where id = '82000000-0000-0000-0000-000000000004'),
  'SUBMITTED'::app.wir_status, 'layer 2 submits when layer 1 is approved');

-- Layer 2 without layer 1 coverage is blocked.
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, created_by)
values ('82000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
        'RIGHT', '30000000-0000-0000-0000-000000000002', 0.2, 1300, 1360,
        'c0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  'update wirs set status = ''SUBMITTED'' where id = ''82000000-0000-0000-0000-000000000005''',
  'Previous layer', 'layer prerequisite is enforced');

-- A contractor cannot open a WIR on another company's road.
select tests.act('c0000000-0000-0000-0000-000000000002');
select tests.expect_error(
  'insert into wirs(project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                    from_station_m, to_station_m, created_by)
   values (''10000000-0000-0000-0000-000000000001'', ''22222222-2222-2222-2222-222222222222'',
           ''ROAD_SEGMENT'', ''40000000-0000-0000-0000-000000000001'', ''RIGHT'',
           ''30000000-0000-0000-0000-000000000001'', 0.2, 1400, 1460,
           ''c0000000-0000-0000-0000-000000000002'')',
  'not assigned to your company', 'road ownership is enforced');

rollback;
