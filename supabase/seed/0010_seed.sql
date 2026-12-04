-- 0010_seed.sql — LOCAL/STAGING ONLY. Demo data is fake and clearly labeled.
-- Demo credentials do not exist in production.

-- ---------------------------------------------------------------------------
-- Auth users (local stub compatible with Supabase auth.users)
-- ---------------------------------------------------------------------------
insert into auth.users(id, email) values
  ('a0000000-0000-0000-0000-000000000001', 'creator@example.local'),
  ('a0000000-0000-0000-0000-000000000002', 'backup-admin@example.local'),
  ('b0000000-0000-0000-0000-000000000001', 'survey@example.local'),
  ('b0000000-0000-0000-0000-000000000002', 'engineer@example.local'),
  ('b0000000-0000-0000-0000-000000000003', 'owner@example.local'),
  ('b0000000-0000-0000-0000-000000000004', 'supervisor@example.local'),
  ('c0000000-0000-0000-0000-000000000001', 'contractor1@example.local'),
  ('c0000000-0000-0000-0000-000000000002', 'contractor2@example.local'),
  ('c0000000-0000-0000-0000-000000000003', 'contractor3@example.local'),
  ('d0000000-0000-0000-0000-000000000001', 'guest@example.local')
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Companies
-- ---------------------------------------------------------------------------
insert into public.companies(id, name_ar, name_en, short_code, is_contractor) values
  ('11111111-1111-1111-1111-111111111111', 'شركة الفتح للمقاولات', 'Al-Fath Contracting', 'ALFATH', true),
  ('22222222-2222-2222-2222-222222222222', 'شركة النيل للإنشاءات', 'Al-Nile Construction', 'NILE', true),
  ('33333333-3333-3333-3333-333333333333', 'شركة الصعيد للأعمال المدنية', 'Al-Saeed Civil', 'SAEED', true)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------------------
insert into public.profiles
  (id, full_name, phone, email, affiliation, entity_name, company_id, role, activation_status, is_active)
values
  ('a0000000-0000-0000-0000-000000000001', 'م/ عمرو حسين عيسى', '01032258579', 'creator@example.local',
   'consultant_office', 'مكتب أ.د/ حسن مهدي للاستشارات الهندسية', null, 'super_admin', 'active', true),
  ('a0000000-0000-0000-0000-000000000002', 'م. محمد حسن (احتياطي)', null, 'backup-admin@example.local',
   'consultant_office', 'مكتب أ.د/ حسن مهدي للاستشارات الهندسية', null, 'super_admin', 'active', true),
  ('b0000000-0000-0000-0000-000000000001', 'م. أحمد المساح', null, 'survey@example.local',
   'consultant_office', 'مكتب أ.د/ حسن مهدي للاستشارات الهندسية', null, 'survey_consultant', 'active', true),
  ('b0000000-0000-0000-0000-000000000002', 'م. خالد الاستشاري', null, 'engineer@example.local',
   'consultant_office', 'مكتب أ.د/ حسن مهدي للاستشارات الهندسية', null, 'consultant_engineer', 'active', true),
  ('b0000000-0000-0000-0000-000000000003', 'م. طارق المالك', null, 'owner@example.local',
   'owner', 'شركة تنمية الريف المصري الجديد', null, 'owner_engineer', 'active', true),
  ('b0000000-0000-0000-0000-000000000004', 'م. سامي المشرف', null, 'supervisor@example.local',
   'consultant_office', 'مكتب أ.د/ حسن مهدي للاستشارات الهندسية', null, 'project_supervisor', 'active', true),
  ('c0000000-0000-0000-0000-000000000001', 'م. علي الموقع', null, 'contractor1@example.local',
   'company', 'شركة الفتح للمقاولات', '11111111-1111-1111-1111-111111111111', 'contractor', 'active', true),
  ('c0000000-0000-0000-0000-000000000002', 'م. ياسر الموقع', null, 'contractor2@example.local',
   'company', 'شركة النيل للإنشاءات', '22222222-2222-2222-2222-222222222222', 'contractor', 'active', true),
  ('c0000000-0000-0000-0000-000000000003', 'م. كريم الموقع', null, 'contractor3@example.local',
   'company', 'شركة الصعيد للأعمال المدنية', '33333333-3333-3333-3333-333333333333', 'contractor', 'active', true),
  ('d0000000-0000-0000-0000-000000000001', 'زائر تجريبي', null, 'guest@example.local',
   'guest', 'ضيف', null, 'guest', 'active', true)
on conflict (id) do update set
  full_name = excluded.full_name, phone = excluded.phone, email = excluded.email,
  affiliation = excluded.affiliation, entity_name = excluded.entity_name,
  company_id = excluded.company_id, role = excluded.role,
  activation_status = excluded.activation_status, is_active = excluded.is_active;

update public.profiles set created_by = 'a0000000-0000-0000-0000-000000000001'
where id <> 'a0000000-0000-0000-0000-000000000001' and created_by is null;

-- One demo pending account to exercise activation.
insert into auth.users(id, email) values ('c0000000-0000-0000-0000-000000000099', 'pending@example.local')
on conflict (id) do nothing;
insert into public.profiles
  (id, full_name, phone, email, affiliation, entity_name, company_id, role, activation_status, is_active)
values
  ('c0000000-0000-0000-0000-000000000099', 'م. مستخدم بانتظار التفعيل', null, 'pending@example.local',
   'company', 'شركة الفتح للمقاولات', '11111111-1111-1111-1111-111111111111', 'contractor', 'pending', false)
on conflict (id) do update set
  full_name = excluded.full_name, phone = excluded.phone, email = excluded.email,
  affiliation = excluded.affiliation, entity_name = excluded.entity_name,
  company_id = excluded.company_id, role = excluded.role,
  activation_status = excluded.activation_status, is_active = excluded.is_active;

-- ---------------------------------------------------------------------------
-- Projects
-- ---------------------------------------------------------------------------
insert into public.projects
  (id, code, name_ar, name_en, declared_length_m, crs_epsg, station_interval_m,
   review_mode, layer_prereq_enabled, guest_visibility, settings)
values
  ('10000000-0000-0000-0000-000000000001', 'P1',
   'مشروع تنفيذ شبكة مدقات ترابية مثبتة بطبقة أساس مساعد (تربة زلطية) بطول 154.5 كم — مشروع مزرعتك في مصر بمنطقة غرب غرب المنيا',
   'P1 — 154.5 km farm road network', 154500, 32636, 20, 'sequential', true, true,
   '{"req_no_pattern":"{PROJECT}-{COMPANY}-{SEQ:4}","rounding_decimals":2,"required_photos":2}'::jsonb),
  ('10000000-0000-0000-0000-000000000002', 'P2',
   'مشروع المجمع الخدمي الصناعي بطول 7 كم بغرب غرب المنيا',
   'P2 — 7 km service/industrial complex', 7000, 32636, 20, 'sequential', true, false,
   '{"req_no_pattern":"{PROJECT}-{COMPANY}-{SEQ:4}","rounding_decimals":2,"required_photos":2}'::jsonb)
on conflict (id) do nothing;

insert into public.project_members(project_id, profile_id, role) values
  ('10000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001', 'super_admin'),
  ('10000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'survey_consultant'),
  ('10000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 'consultant_engineer'),
  ('10000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000003', 'owner_engineer'),
  ('10000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000004', 'project_supervisor'),
  ('10000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'contractor'),
  ('10000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000002', 'contractor'),
  ('10000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000003', 'contractor'),
  ('10000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000099', 'contractor'),
  ('10000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000001', 'super_admin'),
  ('10000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001', 'survey_consultant'),
  ('10000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002', 'consultant_engineer'),
  ('10000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000003', 'owner_engineer'),
  ('10000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000001', 'contractor'),
  ('10000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000002', 'contractor')
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Approval codes / settings / branding
-- ---------------------------------------------------------------------------
insert into public.approval_codes(code, label_ar, label_en, counts_as_progress, requires_resubmission, sort_order) values
  ('A', 'معتمد', 'Approved', true, false, 1),
  ('B', 'معتمد مع ملاحظات', 'Approved with comments', true, false, 2),
  ('C', 'إعادة تقديم', 'Revise and resubmit', false, true, 3),
  ('D', 'مرفوض', 'Rejected', false, true, 4)
on conflict (code) do nothing;

insert into public.app_settings(key, value) values
  ('general', '{
     "required_photos": 2,
     "rounding_decimals": 2,
     "overdue_days": 3,
     "photo_max_px": 1600,
     "photo_quality": 80,
     "length_tolerance_pct": 0.5,
     "gps_warn_distance_m": 100,
     "guest_rate_limit_per_min": 30,
     "compaction_default_note": "DEFAULT – verify against project specification"
   }'::jsonb),
  ('features', '{"r2": false, "r3_chat": false, "r3_telegram": false, "ai_copilot": false}'::jsonb)
on conflict (key) do nothing;

insert into public.branding_settings(id) values (1) on conflict (id) do nothing;

-- Permission matrix (role x action x resource)
insert into public.permissions(role, action, resource, allowed) values
  ('contractor', 'wir.create', 'wirs', true),
  ('contractor', 'wir.submit', 'wirs', true),
  ('contractor', 'wir.withdraw', 'wirs', true),
  ('contractor', 'wir.comment', 'wirs', true),
  ('contractor', 'wir.decide', 'wirs', false),
  ('contractor', 'geometry.edit', 'roads', false),
  ('survey_consultant', 'wir.review_survey', 'wirs', true),
  ('survey_consultant', 'geometry.edit', 'roads', true),
  ('survey_consultant', 'wir.decide', 'wirs', false),
  ('survey_consultant', 'report.executive', 'reports', false),
  ('consultant_engineer', 'wir.decide', 'wirs', true),
  ('consultant_engineer', 'wir.review_surface', 'wirs', true),
  ('consultant_engineer', 'report.executive', 'reports', true),
  ('consultant_engineer', 'geometry.edit', 'roads', true),
  ('owner_engineer', 'report.executive', 'reports', true),
  ('owner_engineer', 'wir.comment', 'wirs', true),
  ('owner_engineer', 'wir.decide', 'wirs', false),
  ('project_supervisor', 'report.executive', 'reports', true),
  ('project_supervisor', 'report.exception', 'reports', true),
  ('super_admin', 'user.activate', 'profiles', true),
  ('super_admin', 'branding.edit', 'branding_settings', true),
  ('super_admin', 'audit.read', 'audit_log', true),
  ('super_admin', 'wir.decide', 'wirs', true)
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Work items / layers
-- ---------------------------------------------------------------------------
insert into public.work_items(id, project_id, code, name_ar, unit, quantity_basis, sort_order) values
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'FARMA', 'فرمة', 'm', 'LENGTH', 1),
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'HAFR', 'حفر', 'm3', 'VOLUME', 2),
  ('20000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'RADM', 'ردم', 'm3', 'VOLUME', 3),
  ('20000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000001', 'BASE1', 'الطبقة الأولى', 'm3', 'VOLUME', 4),
  ('20000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000001', 'BASE2', 'الطبقة الثانية', 'm3', 'VOLUME', 5),
  ('20000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000002', 'FARMA', 'فرمة', 'm', 'LENGTH', 1),
  ('20000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000002', 'BASE1', 'الطبقة الأولى', 'm3', 'VOLUME', 2),
  ('20000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000002', 'BASE2', 'الطبقة الثانية', 'm3', 'VOLUME', 3)
on conflict do nothing;

insert into public.layers
  (id, project_id, work_item_id, code, name_ar, sequence_no, default_width_m, default_thickness_m,
   compaction_required_pct, tolerance_m)
values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000004', 'L1', 'الطبقة الأولى', 1, 7.000, 0.200, 95.00, 0.030),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000005', 'L2', 'الطبقة الثانية', 2, 7.000, 0.200, 95.00, 0.030),
  ('30000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000007', 'L1', 'الطبقة الأولى', 1, 6.000, 0.200, 95.00, 0.030),
  ('30000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000008', 'L2', 'الطبقة الثانية', 2, 6.000, 0.200, 95.00, 0.030)
on conflict do nothing;

update public.layers set requires_layer_id = '30000000-0000-0000-0000-000000000001'
where id = '30000000-0000-0000-0000-000000000002';
update public.layers set requires_layer_id = '30000000-0000-0000-0000-000000000003'
where id = '30000000-0000-0000-0000-000000000004';

-- ---------------------------------------------------------------------------
-- Roads (demo geometry only — not survey-grade)
-- ---------------------------------------------------------------------------
insert into public.roads
  (id, project_id, axis_code, name_ar, declared_length_m, geometry, anchor_station_m, anchor_point, company_id)
values
  ('40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'SR1', 'SR1', 25000,
   ST_GeomFromText('LINESTRING(28.6000 28.2000, 28.8500 28.2000)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.2000)', 4326), '11111111-1111-1111-1111-111111111111'),
  ('40000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'MR2', 'MR2', 18000,
   ST_GeomFromText('LINESTRING(28.6000 28.2200, 28.8000 28.2200)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.2200)', 4326), '22222222-2222-2222-2222-222222222222'),
  ('40000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'SR2', 'SR2', 20000,
   ST_GeomFromText('LINESTRING(28.6000 28.2400, 28.8200 28.2400)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.2400)', 4326), '11111111-1111-1111-1111-111111111111'),
  ('40000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000001', 'MR3', 'MR3', 16000,
   ST_GeomFromText('LINESTRING(28.6000 28.2600, 28.7800 28.2600)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.2600)', 4326), '33333333-3333-3333-3333-333333333333'),
  ('40000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000001', 'SR3', 'SR3', 17000,
   ST_GeomFromText('LINESTRING(28.6000 28.2800, 28.7900 28.2800)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.2800)', 4326), '22222222-2222-2222-2222-222222222222'),
  ('40000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000001', 'MR4', 'MR4', 15000,
   ST_GeomFromText('LINESTRING(28.6000 28.3000, 28.7700 28.3000)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.3000)', 4326), '33333333-3333-3333-3333-333333333333'),
  ('40000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000001', 'SR4', 'SR4', 14000,
   ST_GeomFromText('LINESTRING(28.6000 28.3200, 28.7600 28.3200)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.3200)', 4326), '11111111-1111-1111-1111-111111111111'),
  ('40000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000001', 'SR5', 'SR5', 16000,
   ST_GeomFromText('LINESTRING(28.6000 28.3400, 28.7800 28.3400)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.3400)', 4326), '22222222-2222-2222-2222-222222222222'),
  ('40000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-000000000001', 'MR5', 'MR5', 13500,
   ST_GeomFromText('LINESTRING(28.6000 28.3600, 28.7550 28.3600)', 4326), 0,
   ST_GeomFromText('POINT(28.6000 28.3600)', 4326), '33333333-3333-3333-3333-333333333333'),
  ('40000000-0000-0000-0000-000000000010', '10000000-0000-0000-0000-000000000002', 'SR1', 'SR1 (P2)', 3500,
   ST_GeomFromText('LINESTRING(28.5500 28.1000, 28.5900 28.1000)', 4326), 0,
   ST_GeomFromText('POINT(28.5500 28.1000)', 4326), '11111111-1111-1111-1111-111111111111'),
  ('40000000-0000-0000-0000-000000000011', '10000000-0000-0000-0000-000000000002', 'MR2', 'MR2 (P2)', 3500,
   ST_GeomFromText('LINESTRING(28.5500 28.1200, 28.5900 28.1200)', 4326), 0,
   ST_GeomFromText('POINT(28.5500 28.1200)', 4326), '22222222-2222-2222-2222-222222222222')
on conflict do nothing;

insert into public.typical_sections(road_id, layer_id, element, width_m, thickness_m)
select r.id, l.id, 'BOTH', l.default_width_m, l.default_thickness_m
from public.roads r
join public.layers l on l.project_id = r.project_id
on conflict do nothing;

insert into public.boq_items(project_id, road_id, work_item_id, layer_id, element, design_quantity, unit)
select r.project_id, r.id, w.id, l.id, 'BOTH',
       case w.quantity_basis
         when 'LENGTH' then r.declared_length_m
         when 'AREA' then r.declared_length_m * coalesce(l.default_width_m, 0)
         when 'VOLUME' then r.declared_length_m * coalesce(l.default_width_m, 0) * coalesce(l.default_thickness_m, 0)
         else 0
       end,
       w.unit
from public.roads r
join public.layers l on l.project_id = r.project_id
join public.work_items w on w.id = l.work_item_id
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Basins (P2 demo)
-- ---------------------------------------------------------------------------
insert into public.basins(id, project_id, code, name_ar, basin_type, design_volume_m3, company_id, geometry) values
  ('50000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000002', 'B6000-1',
   'حوض 6000 م3', '6000', 6000, '11111111-1111-1111-1111-111111111111',
   ST_GeomFromText('POLYGON((28.5510 28.1000, 28.5530 28.1000, 28.5530 28.1010, 28.5510 28.1010, 28.5510 28.1000))', 4326)),
  ('50000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', 'B1000-1',
   'حوض 1000 م3', '1000', 1000, '22222222-2222-2222-2222-222222222222',
   ST_GeomFromText('POLYGON((28.5540 28.1000, 28.5550 28.1000, 28.5550 28.1010, 28.5540 28.1010, 28.5540 28.1000))', 4326))
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Lab test + calibration
-- ---------------------------------------------------------------------------
insert into public.lab_tests(id, project_id, layer_id, company_id, test_no, mdd_g_cm3, omc_pct, test_date, lab_name, created_by)
values
  ('60000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111',
   'LAB-2026-001', 2.1000, 12.50, '2026-11-01', 'معمل تجريبي (بيانات تجريبية)',
   'b0000000-0000-0000-0000-000000000002')
on conflict do nothing;

insert into public.sand_cone_calibrations
  (id, project_id, company_id, calibration_date, sand_mass_g, container_volume_cm3, cone_sand_mc_g, rho_sand_g_cm3, created_by)
values
  ('70000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', '2026-11-01', 6000, 4000, 300, 1.5,
   'b0000000-0000-0000-0000-000000000002')
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- WIRs: draft, in-progress, partial + resubmission chain, layer 2, withdrawn
-- ---------------------------------------------------------------------------
insert into public.wirs
  (id, req_no, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
   from_station_m, to_station_m, inspection_description, status, submitted_at, created_by)
values
  ('80000000-0000-0000-0000-000000000001', 'P1-ALFATH-0001', '10000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
   'RIGHT', '30000000-0000-0000-0000-000000000001', 0.200, 200, 280,
   'دمك - مساحة', 'DRAFT', null, 'c0000000-0000-0000-0000-000000000001'),
  ('80000000-0000-0000-0000-000000000002', 'P1-ALFATH-0002', '10000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000003',
   'RIGHT', '30000000-0000-0000-0000-000000000001', 0.200, 0, 100,
   'دمك - مساحة', 'SUBMITTED', now() - interval '2 hours', 'c0000000-0000-0000-0000-000000000001'),
  ('80000000-0000-0000-0000-000000000003', 'P1-ALFATH-0003', '10000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
   'RIGHT', '30000000-0000-0000-0000-000000000001', 0.200, 0, 100,
   'دمك - مساحة', 'CONSULTANT_REVIEW', now() - interval '1 day', 'c0000000-0000-0000-0000-000000000001'),
  ('80000000-0000-0000-0000-000000000004', 'P1-ALFATH-0004', '10000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
   'RIGHT', '30000000-0000-0000-0000-000000000001', 0.200, 40, 100,
   'إعادة تقديم الجزء المرفوض', 'CONSULTANT_REVIEW', now() - interval '2 hours', 'c0000000-0000-0000-0000-000000000001'),
  ('80000000-0000-0000-0000-000000000005', 'P1-NILE-0001', '10000000-0000-0000-0000-000000000001',
   '22222222-2222-2222-2222-222222222222', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000002',
   'LEFT', '30000000-0000-0000-0000-000000000001', 0.200, 500, 560,
   'دمك - مساحة', 'WITHDRAWN', now() - interval '3 days', 'c0000000-0000-0000-0000-000000000002')
on conflict (id) do nothing;

update public.wirs set supersedes_wir_id = '80000000-0000-0000-0000-000000000003', attempt_no = 2
where id = '80000000-0000-0000-0000-000000000004';
update public.wirs set withdrawal_reason = 'خطأ في المحطات', withdrawn_at = now() - interval '2 days'
where id = '80000000-0000-0000-0000-000000000005';

insert into public.wir_segments(wir_id, from_m, to_m, outcome_code, reason, decided_by, decided_at) values
  ('80000000-0000-0000-0000-000000000003', 0, 40, 'A', null,
   'b0000000-0000-0000-0000-000000000002', now() - interval '20 hours'),
  ('80000000-0000-0000-0000-000000000003', 40, 100, 'C', 'المنسوب أقل من التصميم',
   'b0000000-0000-0000-0000-000000000002', now() - interval '20 hours'),
  ('80000000-0000-0000-0000-000000000004', 40, 100, 'A', null,
   'b0000000-0000-0000-0000-000000000002', now() - interval '1 hour')
on conflict do nothing;

update public.wirs
set status = 'DECIDED',
    overall_status = app.derive_wir_overall_status(id),
    decided_at = now() - interval '20 hours'
where id = '80000000-0000-0000-0000-000000000003';

update public.wirs
set status = 'DECIDED',
    overall_status = app.derive_wir_overall_status(id),
    decided_at = now() - interval '1 hour'
where id = '80000000-0000-0000-0000-000000000004';

-- Layer 2 WIR on top of the approved range (prerequisite satisfied by W4).
insert into public.wirs
  (id, req_no, project_id, company_id, target_type, road_id, element, layer_id, layer_depth_m,
   from_station_m, to_station_m, inspection_description, status, submitted_at, created_by)
values
  ('80000000-0000-0000-0000-000000000006', 'P1-ALFATH-0006', '10000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'ROAD_SEGMENT', '40000000-0000-0000-0000-000000000001',
   'RIGHT', '30000000-0000-0000-0000-000000000002', 0.200, 40, 100,
   'دمك الطبقة الثانية', 'CONSULTANT_REVIEW', now() - interval '30 minutes', 'c0000000-0000-0000-0000-000000000001')
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Station sheet + sand cone example (W3)
-- ---------------------------------------------------------------------------
insert into public.station_sheet_rows(wir_id, station_m, offset_code, design_level_m, actual_level_m, tolerance_flag) values
  ('80000000-0000-0000-0000-000000000003', 0, 'R', 10.000, 10.010, false),
  ('80000000-0000-0000-0000-000000000003', 20, 'R', 10.020, 10.050, true),
  ('80000000-0000-0000-0000-000000000003', 40, 'R', 10.040, 10.045, false)
on conflict do nothing;

insert into public.soil_tests
  (id, wir_id, station_m, layer_id, test_type, lab_test_id, calibration_id, test_no,
   m_jar_initial_g, m_jar_final_g, m_wet_soil_g, m_dry_soil_g, tested_by, gps_point)
values
  ('90000000-0000-0000-0000-000000000001', '80000000-0000-0000-0000-000000000003', 20,
   '30000000-0000-0000-0000-000000000001', 'SAND_CONE', '60000000-0000-0000-0000-000000000001',
   '70000000-0000-0000-0000-000000000001', 'SC-001', 9000, 4500, 6300, 5625,
   'c0000000-0000-0000-0000-000000000001', ST_GeomFromText('POINT(28.6100 28.2000)', 4326))
on conflict do nothing;

-- Request counters aligned with seeded request numbers.
insert into public.req_counters(project_id, company_id, last_seq) values
  ('10000000-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 6),
  ('10000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 1),
  ('10000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 0),
  ('10000000-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', 0),
  ('10000000-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 0)
on conflict (project_id, company_id) do update set last_seq = greatest(public.req_counters.last_seq, excluded.last_seq);
