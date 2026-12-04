-- t11_auth_activation.sql — signup bootstrap, company assignment and activation.
begin;

-- Contractor signup: pending, inactive, no company yet.
select tests.create_auth_user(
  'e0000000-0000-0000-0000-000000000001', 'newcontractor@example.local',
  '{"full_name":"م. مقاول جديد","phone":"01000000001","affiliation":"company","entity_name":"شركة جديدة"}'::jsonb,
  false);
select tests.act('e0000000-0000-0000-0000-000000000001');
select tests.eq((select role::text from profiles where id='e0000000-0000-0000-0000-000000000001'),
  'contractor', 'company signup maps to contractor');
select tests.eq((select activation_status::text from profiles where id='e0000000-0000-0000-0000-000000000001'),
  'pending', 'new account starts pending');
select tests.eq((select is_active from profiles where id='e0000000-0000-0000-0000-000000000001'),
  false, 'pending account is inactive');
select tests.eq((select company_id from profiles where id='e0000000-0000-0000-0000-000000000001'),
  null::uuid, 'company is assigned by the admin, not self-declared');

-- Consultant signup maps to survey consultant and stays pending.
select tests.create_auth_user(
  'e0000000-0000-0000-0000-000000000002', 'newconsultant@example.local',
  '{"full_name":"م. مساح جديد","affiliation":"consultant_office"}'::jsonb, false);
select tests.act('e0000000-0000-0000-0000-000000000002');
select tests.eq((select role::text from profiles where id='e0000000-0000-0000-0000-000000000002'),
  'survey_consultant', 'consultant signup maps to survey consultant');
select tests.eq((select activation_status::text from profiles where id='e0000000-0000-0000-0000-000000000002'),
  'pending', 'consultant starts pending');

-- Anonymous guest gets immediate read-only guest access (project visibility is separate).
select tests.create_auth_user('e0000000-0000-0000-0000-000000000003', null, '{}'::jsonb, true);
select tests.act('e0000000-0000-0000-0000-000000000003');
select tests.eq((select role::text from profiles where id='e0000000-0000-0000-0000-000000000003'),
  'guest', 'anonymous user maps to guest');
select tests.eq((select activation_status::text from profiles where id='e0000000-0000-0000-0000-000000000003'),
  'active', 'guest does not wait for activation');
select tests.eq((select affiliation::text from profiles where id='e0000000-0000-0000-0000-000000000003'),
  'guest', 'guest affiliation is enforced');

-- A contractor cannot activate itself or anyone else.
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  $$select public.admin_set_activation('e0000000-0000-0000-0000-000000000001','active')$$,
  'Only a Super Admin', 'contractor cannot activate accounts');

-- Activation without a company must fail even for the super admin.
select tests.act('a0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  $$select public.admin_set_activation('e0000000-0000-0000-0000-000000000001','active')$$,
  'Assign a company', 'contractor activation requires a company');

-- Admin assigns the real company, then activates.
select public.admin_update_account(
  'e0000000-0000-0000-0000-000000000001', 'م. مقاول معتمد', 'contractor',
  '11111111-1111-1111-1111-111111111111', 'شركة الفتح للمقاولات');
select public.admin_set_activation('e0000000-0000-0000-0000-000000000001', 'active');
select tests.eq((select activation_status::text from profiles where id='e0000000-0000-0000-0000-000000000001'),
  'active', 'account becomes active');
select tests.eq((select is_active from profiles where id='e0000000-0000-0000-0000-000000000001'),
  true, 'active account is enabled');
select tests.eq((select company_id from profiles where id='e0000000-0000-0000-0000-000000000001'),
  '11111111-1111-1111-1111-111111111111'::uuid, 'company assignment persisted');

select tests.act('e0000000-0000-0000-0000-000000000001');
select tests.eq(app.current_role()::text, 'contractor', 'activated contractor has a role');
select tests.eq(app.current_company_id(), '11111111-1111-1111-1111-111111111111'::uuid,
  'activated contractor is scoped to its company');

-- A super admin may not suspend itself.
select tests.act('a0000000-0000-0000-0000-000000000001');
select tests.expect_error(
  $$select public.admin_set_activation('a0000000-0000-0000-0000-000000000001','suspended')$$,
  'cannot suspend their own account', 'self-suspension is blocked');

-- The last active super admin cannot be demoted.
select public.admin_set_activation('a0000000-0000-0000-0000-000000000002', 'suspended');
select tests.expect_error(
  $$select public.admin_update_account('a0000000-0000-0000-0000-000000000001','م/ عمرو حسين عيسى','contractor','11111111-1111-1111-1111-111111111111',null)$$,
  'At least one active Super Admin', 'admin continuity is enforced');

rollback;
