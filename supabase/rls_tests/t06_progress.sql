-- t06_progress.sql — partial approval, resubmission, effective quantity, over-100 exception.
begin;

select tests.act('a0000000-0000-0000-0000-000000000001');
-- Controlled road SR5, layer 1.
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, status, created_by)
values ('83000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000008',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 100, 200, 'CONSULTANT_REVIEW',
        'a0000000-0000-0000-0000-000000000001');

select tests.act('b0000000-0000-0000-0000-000000000002');
insert into wir_segments(wir_id, from_m, to_m, outcome_code, reason, decided_by) values
  ('83000000-0000-0000-0000-000000000001', 100, 140, 'A', null, 'b0000000-0000-0000-0000-000000000002'),
  ('83000000-0000-0000-0000-000000000001', 140, 200, 'C', 'density low', 'b0000000-0000-0000-0000-000000000002');
update wirs set status = 'DECIDED' where id = '83000000-0000-0000-0000-000000000001';
select tests.eq((select overall_status from wirs where id = '83000000-0000-0000-0000-000000000001'),
  'PARTIALLY_APPROVED'::app.overall_status, 'partial decision derived');

select tests.act('a0000000-0000-0000-0000-000000000001');
select tests.near((select coalesce(sum(length_m), 0) from v_effective_approved_segments
                   where road_id = '40000000-0000-0000-0000-000000000008' and layer_id = '30000000-0000-0000-0000-000000000001'),
  40, 0.001, 'only approved length counts');
select tests.near((select approved_quantity from v_item_progress
                   where road_id = '40000000-0000-0000-0000-000000000008'
                     and layer_id = '30000000-0000-0000-0000-000000000001'),
  56, 0.01, 'partial volume = 40m * 7m * 0.2m');

-- Resubmit the rejected range (attempt 2).
insert into wirs(id, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                 from_station_m, to_station_m, status, supersedes_wir_id, created_by)
values ('83000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000008',
        'RIGHT', '30000000-0000-0000-0000-000000000001', 0.2, 140, 200, 'CONSULTANT_REVIEW',
        '83000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001');
select tests.eq((select attempt_no from wirs where id = '83000000-0000-0000-0000-000000000002'),
  2, 'resubmission attempt increments');

select tests.act('b0000000-0000-0000-0000-000000000002');
insert into wir_segments(wir_id, from_m, to_m, outcome_code, decided_by)
values ('83000000-0000-0000-0000-000000000002', 140, 200, 'A', 'b0000000-0000-0000-0000-000000000002');
update wirs set status = 'DECIDED' where id = '83000000-0000-0000-0000-000000000002';

select tests.act('a0000000-0000-0000-0000-000000000001');
select tests.near((select approved_quantity from v_item_progress
                   where road_id = '40000000-0000-0000-0000-000000000008'
                     and layer_id = '30000000-0000-0000-0000-000000000001'),
  140, 0.01, 'resubmitted range becomes effective');
select tests.near((select progress_pct_display from v_item_progress
                   where road_id = '40000000-0000-0000-0000-000000000008'
                     and layer_id = '30000000-0000-0000-0000-000000000001'),
  0.63, 0.01, 'item progress percentage');
select tests.ok(not (select is_exception from v_item_progress
                     where road_id = '40000000-0000-0000-0000-000000000008'
                       and layer_id = '30000000-0000-0000-0000-000000000001'),
  'normal progress is not an exception');

-- Over-100 detection.
update boq_items set design_quantity = 100
where road_id = '40000000-0000-0000-0000-000000000008'
  and layer_id = '30000000-0000-0000-0000-000000000001';
select tests.near((select progress_pct_raw from v_item_progress
                   where road_id = '40000000-0000-0000-0000-000000000008'
                     and layer_id = '30000000-0000-0000-0000-000000000001'),
  140, 0.01, 'raw progress may exceed 100');
select tests.ok((select is_exception from v_item_progress
                 where road_id = '40000000-0000-0000-0000-000000000008'
                   and layer_id = '30000000-0000-0000-0000-000000000001'),
  'over-100 is flagged');

rollback;
