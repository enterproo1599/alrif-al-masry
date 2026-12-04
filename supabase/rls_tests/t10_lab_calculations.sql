-- t10_lab_calculations.sql — hand-calculated sand-cone and oversize correction.
begin;

-- Seeded SC-001: jar 9000/4500 g, cone 300 g, rho 1.5 g/cm3,
-- wet soil 6300 g, dry soil 5625 g.
select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.near((select volume_hole_cm3 from soil_tests where test_no = 'SC-001'),
  2800, 0.01, 'hole volume = (9000-4500-300)/1.5');
select tests.near((select wet_density_g_cm3 from soil_tests where test_no = 'SC-001'),
  2.25, 0.0001, 'wet density = 6300/2800');
select tests.near((select moisture_pct from soil_tests where test_no = 'SC-001'),
  12.00, 0.01, 'moisture = (6300-5625)/5625*100');
select tests.near((select dry_density_g_cm3 from soil_tests where test_no = 'SC-001'),
  2.0089, 0.0001, 'dry density = 2.25/1.12');
select tests.near((select compaction_pct from soil_tests where test_no = 'SC-001'),
  95.66, 0.01, 'compaction = 2.0089/2.10*100');
select tests.ok((select passed from soil_tests where test_no = 'SC-001'),
  'SC-001 passes the configured 95% requirement');

-- Oversize correction: Pc=0.2, Gm=2.65, coarse moisture=5%.
-- MDD_corr = 1/(0.8/2.10 + 0.2/2.65) = 2.1909
-- OMC_corr = 0.8*12.5 + 0.2*5 = 11.00
-- dry 2.0089 / 2.1909 = 91.69% -> fails the 95% requirement.
select tests.act('b0000000-0000-0000-0000-000000000002');
insert into soil_tests
  (id, wir_id, station_m, layer_id, test_type, lab_test_id, calibration_id, test_no,
   m_jar_initial_g, m_jar_final_g, m_wet_soil_g, m_dry_soil_g,
   coarse_fraction_pc, gm_g_cm3, coarse_moisture_pct, tested_by)
values
  ('90000000-0000-0000-0000-000000000002', '80000000-0000-0000-0000-000000000003', 40,
   '30000000-0000-0000-0000-000000000001', 'SAND_CONE', '60000000-0000-0000-0000-000000000001',
   '70000000-0000-0000-0000-000000000001', 'SC-CORR-001', 9000, 4500, 6300, 5625,
   0.2, 2.65, 5, 'b0000000-0000-0000-0000-000000000002');

select tests.near((select corrected_mdd_g_cm3 from soil_tests where test_no = 'SC-CORR-001'),
  2.1909, 0.0002, 'ASTM D4718 corrected MDD');
select tests.near((select corrected_omc_pct from soil_tests where test_no = 'SC-CORR-001'),
  11.00, 0.01, 'corrected OMC');
select tests.near((select compaction_corrected_pct from soil_tests where test_no = 'SC-CORR-001'),
  91.69, 0.01, 'corrected compaction percentage');
select tests.ok(not (select passed from soil_tests where test_no = 'SC-CORR-001'),
  'corrected result correctly fails');

-- Invalid inputs are rejected by the server.
select tests.expect_error(
  'insert into soil_tests(wir_id, station_m, layer_id, lab_test_id, calibration_id, test_no,
     m_jar_initial_g, m_jar_final_g, m_wet_soil_g, tested_by)
   values (''80000000-0000-0000-0000-000000000003'', 60,
     ''30000000-0000-0000-0000-000000000001'', ''60000000-0000-0000-0000-000000000001'',
     ''70000000-0000-0000-0000-000000000001'', ''SC-BAD-001'', 4000, 5000, 1000,
     ''b0000000-0000-0000-0000-000000000002'')',
  'Initial jar mass must be greater', 'initial < final is rejected');

rollback;
