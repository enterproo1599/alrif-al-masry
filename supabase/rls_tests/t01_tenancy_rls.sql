-- t01_tenancy_rls.sql — visibility by role and company.
begin;

select tests.act('c0000000-0000-0000-0000-000000000001'); -- contractor ALFATH
select tests.eq((select count(*) from projects), 2::bigint, 'contractor sees assigned projects');
select tests.eq((select count(*) from roads), 4::bigint, 'contractor sees only own-company roads');
select tests.eq((select count(*) from wirs), 5::bigint, 'contractor sees only own-company WIRs');
select tests.eq((select count(*) from profiles), 1::bigint, 'contractor sees only own profile');
select tests.eq((select count(*) from boq_items), 8::bigint, 'contractor sees BOQ for own roads');
select tests.expect_error('select weight_value from boq_items limit 1', 'permission denied',
  'financial BOQ weight is not readable by contractors');

select tests.act('b0000000-0000-0000-0000-000000000001'); -- survey consultant
select tests.eq((select count(*) from projects), 2::bigint, 'staff sees assigned projects');
select tests.eq((select count(*) from roads), 11::bigint, 'staff sees all roads');
select tests.eq((select count(*) from wirs), 6::bigint, 'staff sees all WIRs in assigned projects');
select tests.eq((select count(*) from boq_items), 22::bigint, 'staff sees all BOQ items');

select tests.act('d0000000-0000-0000-0000-000000000001'); -- guest
select tests.eq((select count(*) from projects), 1::bigint, 'guest sees only public project');
select tests.eq((select count(*) from roads), 9::bigint, 'guest sees public project roads only');
select tests.eq((select count(*) from wirs), 0::bigint, 'guest never sees WIR details');
select tests.eq((select count(*) from boq_items), 0::bigint, 'guest never sees BOQ');
select tests.eq((select count(*) from companies), 0::bigint, 'guest never sees companies');
select tests.eq((select count(*) from profiles), 1::bigint, 'guest sees only own profile');

select tests.act('a0000000-0000-0000-0000-000000000001'); -- super admin
select tests.eq((select count(*) from projects), 2::bigint, 'super admin sees all projects');
select tests.eq((select count(*) from roads), 11::bigint, 'super admin sees all roads');
select tests.ok((select count(*) from audit_log) > 0, 'seed wrote audit entries');

rollback;
