## 10. LAB TESTS, SAND CONE & COMPACTION

Lab registry: each material/layer links to a lab test with MDD (g/cm3), OMC (%), test no., date, attached file. Field tests must reference one; otherwise flag "no MDD".

Sand cone (units g, cm3, g/cm3), fast offline form linked to WIR/station/layer:
- Calibration (stored with date, reused until replaced): rho_s = M_sand_in_container / V_container; cone sand Mc.
- Field: sand in hole = M_jar_initial − M_jar_final − Mc; V_hole = sand_in_hole / rho_s.
- Wet density rho_w = M_wet_soil / V_hole.
- Moisture w% = (M_wet − M_dry) / M_dry x 100 (or direct entry).
- Dry density rho_d = rho_w / (1 + w/100).
- Compaction % = rho_d / MDD_applicable x 100.
- Oversize correction (ASTM D4718 principle), optional: from a field sieve test get coarse fraction Pc (retained on the correction sieve) and Pf = 1 − Pc. Correct the LAB values to total-material basis: MDD_corrected = 1 / (Pf / MDD_fines + Pc / (Gm x 1.0)); OMC_corrected = Pf x OMC_fines + Pc x w_coarse. Compare field total-material rho_d with MDD_corrected. Show uncorrected AND corrected results and the method used; Gm editable (DEFAULT – verify).
- Pass/Fail vs required compaction % configurable per project/layer (no hard-coded value). Show badge, test no., station, depth, server time, GPS point, operator, optional photo.
- Compacted quantity: area x layer thickness in m3, linked only to approved segments.
- Validation: no negatives, V_hole > 0, plausible-range warnings, visible rounding rules. Provide a unit-test table with hand-calculated examples. Results attach to the WIR PDF and QR page.
