-- t08_guest_activation.sql — guest aggregation only, activation gate, no self-escalation.
begin;

select tests.act('d0000000-0000-0000-0000-000000000001'); -- guest
select tests.eq((select count(*) from projects), 1::bigint, 'guest sees public project');
select tests.eq((select count(*) from roads), 9::bigint, 'guest sees public map roads');
select tests.eq((select count(*) from wirs), 0::bigint, 'guest cannot read WIRs');
select tests.eq((select count(*) from boq_items), 0::bigint, 'guest cannot read BOQ');
select tests.eq((select count(*) from companies), 0::bigint, 'guest cannot read companies');
select tests.expect_error(
  'insert into wir_comments(wir_id, author_id, body)
   values (''80000000-0000-0000-0000-000000000003'', ''d0000000-0000-0000-0000-000000000001'', ''hi'')',
  'row-level security', 'guest cannot write WIR comments');

select tests.act('c0000000-0000-0000-0000-000000000099'); -- pending contractor
select tests.eq((select count(*) from projects), 0::bigint, 'pending account sees no projects');
select tests.eq((select count(*) from wirs), 0::bigint, 'pending account sees no WIRs');
select tests.expect_error(
  'insert into wirs(project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
                    from_station_m, to_station_m, created_by)
   values (''10000000-0000-0000-0000-000000000001'', ''11111111-1111-1111-1111-111111111111'',
           ''ROAD_SEGMENT'', ''40000000-0000-0000-0000-000000000001'', ''RIGHT'',
           ''30000000-0000-0000-0000-000000000001'', 0.2, 1500, 1560,
           ''c0000000-0000-0000-0000-000000000099'')',
  'not active', 'pending account cannot create WIRs');

select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  'update profiles set role = ''super_admin'' where id = ''c0000000-0000-0000-0000-000000000001''',
  'Protected profile fields', 'contractor cannot self-escalate role');
select tests.expect_error(
  'update profiles set activation_status = ''active'', company_id = null
   where id = ''c0000000-0000-0000-0000-000000000001''',
  'Protected profile fields', 'contractor cannot change activation/company');

select tests.act('a0000000-0000-0000-0000-000000000001');
select public.admin_set_activation('c0000000-0000-0000-0000-000000000099', 'active');
select tests.act('c0000000-0000-0000-0000-000000000099');
select tests.eq((select count(*) from projects), 1::bigint, 'activated user sees assigned project');

rollback;
