## 8. DATA MODEL (SQL migrations with constraints + indexes)

Minimum tables: profiles, companies, projects, project_members, roads (axis_code, declared_length_m, geometry LineString 4326, anchor_station_m, anchor_point), typical_sections (road/layer: width_m, thickness_m), sectors, stations, basins (polygon geometry, design_volume_m3), work_items, layers (with requires_layer_id prerequisite), boq_items (design quantity per road/work item/layer: quantity, unit, optional weight/value), approval_codes, wirs, wir_segments, wir_amendments, wir_attachments, wir_comments, wir_reviews, station_sheet_rows, lab_tests, sieve_tests, sand_cone_calibrations, soil_tests, survey_files, geometry_features (JSONB attributes), imports, import_conflicts, chat_* (R3), handover_notes (R3), ai_requests (R3), admin_approvals, audit_log (append-only), branding_settings, app_settings, devices, sync tables, pdf_versions, notifications.

Approval codes (configurable; DEFAULT – verify): A = Approved, B = Approved with comments, C = Revise & resubmit, D = Rejected. Flags per code: counts_as_progress (A,B true), requires_resubmission (C,D true).

WIR fields: id, req_no, project_id, company_id, target_type (ROAD_SEGMENT | BASIN | AREA), road_id/basin_id, element (Left/Right/Center/Both), layer_id, layer_depth_m, from_station_m, to_station_m, length_m (= to − from), width_m (default from typical section), inspection_description (e.g., "دمك - مساحة"), submitted_at (server), client_captured_at, codes, survey_comments, consultant_comments, overall_status (derived), attempt_no, supersedes_wir_id, qc_name, qa_name, signatories, qr_token, created_by, timestamps, version (for optimistic concurrency).

wir_segments: wir_id, from_m, to_m, outcome_code, reason, decided_by, decided_at. Segments of one WIR must tile the requested range without gaps/overlaps (DB constraint/trigger).

Req. No: configurable pattern (DEFAULT {PROJECT}-{COMPANY}-{SEQ:4}), unique per project+company; allow manual entry for legacy imports.

Constraints: to > from; enums; soft delete only (is_deleted + audit); units in column names (m, m2, m3, ml); numeric(precision) for engineering values; rounding half-up with displayed decimals configurable (DEFAULT 2).
