-- t07_audit_immutability.sql — append-only audit and role access.
begin;

select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.eq((select count(*) from audit_log), 0::bigint, 'contractor cannot read audit log');

select tests.act('b0000000-0000-0000-0000-000000000001');
select tests.eq((select count(*) from audit_log), 0::bigint, 'staff cannot read audit log');

select tests.act('a0000000-0000-0000-0000-000000000001');
select tests.ok((select count(*) from audit_log) > 0, 'super admin can read audit log');
update companies set name_ar = name_ar where id = '11111111-1111-1111-1111-111111111111';
select tests.ok(exists (
  select 1 from audit_log
  where entity = 'companies' and action = 'UPDATE'
    and entity_id = '11111111-1111-1111-1111-111111111111'
    and before_json is not null and after_json is not null
), 'update writes before/after audit row');

select tests.expect_error('delete from audit_log', 'permission denied', 'audit rows cannot be deleted');
select tests.expect_error('update audit_log set action = ''X''', 'permission denied', 'audit rows cannot be updated');
select tests.expect_error('insert into audit_log(entity, action) values (''x'', ''y'')',
  'permission denied', 'audit rows cannot be inserted by clients');

rollback;
