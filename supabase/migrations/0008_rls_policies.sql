-- 0008_rls_policies.sql
-- Default deny: RLS enabled everywhere, explicit policies only.
-- Contractors are isolated by company_id; guests never see WIR detail.

-- ---------------------------------------------------------------------------
-- Protected profile fields
-- ---------------------------------------------------------------------------
create or replace function app.profile_guard()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if app.is_service() or app.is_super_admin() then return new; end if;
  if new.id is distinct from old.id
     or new.role is distinct from old.role
     or new.affiliation is distinct from old.affiliation
     or new.company_id is distinct from old.company_id
     or new.activation_status is distinct from old.activation_status
     or new.is_active is distinct from old.is_active
     or new.created_by is distinct from old.created_by
     or new.entity_name is distinct from old.entity_name then
    raise exception 'Protected profile fields can only be changed by an administrator';
  end if;
  return new;
end;
$$;

drop trigger if exists profile_guard_trg on public.profiles;
create trigger profile_guard_trg before update on public.profiles
  for each row execute function app.profile_guard();

-- ---------------------------------------------------------------------------
-- Enable RLS
-- ---------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'companies','profiles','projects','project_members','permissions','devices',
    'app_settings','branding_settings','approval_codes','req_counters',
    'roads','work_items','layers','sectors','stations','typical_sections','boq_items','basins',
    'wirs','wir_segments','wir_reviews','wir_comments','wir_attachments','wir_amendments',
    'station_sheet_rows','pdf_versions','notifications',
    'lab_tests','sand_cone_calibrations','soil_tests','sieve_tests',
    'survey_files','geometry_features','imports','import_conflicts',
    'audit_log','sync_changes','sync_cursors','sync_operations','admin_approvals'
  ]
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Tenancy / admin
-- ---------------------------------------------------------------------------
create policy companies_select on public.companies for select to authenticated
  using (app.is_super_admin() or app.is_staff() or id = app.current_company_id());
create policy companies_admin on public.companies for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy profiles_select on public.profiles for select to authenticated
  using (
    id = app.auth_uid()
    or app.is_super_admin()
    or (app.is_staff() and exists (
      select 1 from public.project_members pm
      where pm.profile_id = public.profiles.id and pm.is_active
        and app.has_project(pm.project_id)
    ))
  );
create policy profiles_update_self on public.profiles for update to authenticated
  using (id = app.auth_uid()) with check (id = app.auth_uid());
create policy profiles_admin on public.profiles for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy projects_select on public.projects for select to authenticated
  using (app.has_project(id));
create policy projects_admin on public.projects for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy project_members_select on public.project_members for select to authenticated
  using (profile_id = app.auth_uid() or app.is_super_admin()
         or (app.is_staff() and app.has_project(project_id)));
create policy project_members_admin on public.project_members for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy permissions_select on public.permissions for select to authenticated using (true);
create policy permissions_admin on public.permissions for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy devices_own on public.devices for all to authenticated
  using (profile_id = app.auth_uid() or app.is_super_admin())
  with check (profile_id = app.auth_uid() or app.is_super_admin());

create policy app_settings_select on public.app_settings for select to authenticated using (true);
create policy app_settings_admin on public.app_settings for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy branding_select on public.branding_settings for select to anon, authenticated using (true);
create policy branding_admin on public.branding_settings for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

create policy approval_codes_select on public.approval_codes for select to authenticated using (true);
create policy approval_codes_admin on public.approval_codes for all to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

-- req_counters: no policies on purpose (security-definer allocation only).

-- ---------------------------------------------------------------------------
-- Assets
-- ---------------------------------------------------------------------------
create policy roads_select on public.roads for select to authenticated
  using (
    app.has_project(project_id)
    and (
      app.is_super_admin() or app.is_staff()
      or app.current_role() = 'guest'
      or (app.current_role() = 'contractor'
          and (company_id is null or company_id = app.current_company_id()))
    )
  );
create policy roads_write on public.roads for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)));

create policy sectors_select on public.sectors for select to authenticated
  using (exists (select 1 from public.roads r where r.id = road_id and (
    app.has_project(r.project_id)
    and (app.is_super_admin() or app.is_staff() or app.current_role() = 'guest'
         or (app.current_role() = 'contractor' and (company_id is null or company_id = app.current_company_id())))
  )));
create policy sectors_write on public.sectors for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))))
  with check (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))));

create policy work_items_select on public.work_items for select to authenticated
  using (app.has_project(project_id));
create policy work_items_write on public.work_items for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)));

create policy layers_select on public.layers for select to authenticated
  using (app.has_project(project_id));
create policy layers_write on public.layers for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)));

create policy stations_select on public.stations for select to authenticated
  using (
    project_id in (select app.accessible_project_ids())
    and ((select app.current_role()) <> 'contractor'
         or company_id is null or company_id = (select app.current_company_id()))
  );
create policy stations_insert on public.stations for insert to authenticated
  with check (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))));
create policy stations_update on public.stations for update to authenticated
  using (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))))
  with check (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))));
create policy stations_delete on public.stations for delete to authenticated
  using (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))));

create policy typical_sections_select on public.typical_sections for select to authenticated
  using (exists (select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id)));
create policy typical_sections_write on public.typical_sections for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))))
  with check (app.is_super_admin() or (app.is_staff() and exists (
    select 1 from public.roads r where r.id = road_id and app.has_project(r.project_id))));

create policy boq_select on public.boq_items for select to authenticated
  using (
    app.has_project(project_id) and app.current_role() <> 'guest'
    and (app.is_super_admin() or app.is_staff()
         or road_id is null
         or exists (select 1 from public.roads r where r.id = road_id
                    and (r.company_id is null or r.company_id = app.current_company_id())))
  );
create policy boq_write on public.boq_items for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)));

create policy basins_select on public.basins for select to authenticated
  using (
    app.has_project(project_id)
    and (app.is_super_admin() or app.is_staff() or app.current_role() = 'guest'
         or (app.current_role() = 'contractor'
             and (company_id is null or company_id = app.current_company_id())))
  );
create policy basins_write on public.basins for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)));

-- ---------------------------------------------------------------------------
-- WIR
-- ---------------------------------------------------------------------------
create policy wirs_select on public.wirs for select to authenticated
  using (app.can_view_wir(id));
create policy wirs_insert on public.wirs for insert to authenticated
  with check (
    app.is_active_user()
    and app.has_project(project_id)
    and (app.is_super_admin()
         or (app.current_role() = 'contractor' and company_id = app.current_company_id()))
  );
create policy wirs_update on public.wirs for update to authenticated
  using (app.can_edit_wir(id))
  with check (
    app.is_super_admin()
    or (app.is_active_user() and app.has_project(project_id)
        and (app.current_role() = 'consultant_engineer'
             or app.current_role() = 'survey_consultant'
             or (app.current_role() = 'contractor' and company_id = app.current_company_id())))
  );

create policy segments_select on public.wir_segments for select to authenticated
  using (app.can_view_wir(wir_id));
create policy segments_write on public.wir_segments for all to authenticated
  using (app.is_super_admin() or (
    app.current_role() = 'consultant_engineer'
    and exists (select 1 from public.wirs w where w.id = wir_id and app.has_project(w.project_id))))
  with check (app.is_super_admin() or (
    app.current_role() = 'consultant_engineer'
    and exists (select 1 from public.wirs w where w.id = wir_id and app.has_project(w.project_id))));

create policy reviews_select on public.wir_reviews for select to authenticated
  using (app.can_view_wir(wir_id));

create policy comments_select on public.wir_comments for select to authenticated
  using (app.can_view_wir(wir_id));
create policy comments_insert on public.wir_comments for insert to authenticated
  with check (author_id = app.auth_uid() and app.can_view_wir(wir_id));
create policy comments_update on public.wir_comments for update to authenticated
  using (author_id = app.auth_uid() or app.is_super_admin())
  with check (author_id = app.auth_uid() or app.is_super_admin());

create policy attachments_select on public.wir_attachments for select to authenticated
  using (app.can_view_wir(wir_id));
create policy attachments_write on public.wir_attachments for all to authenticated
  using (uploaded_by = app.auth_uid() or app.is_super_admin())
  with check (uploaded_by = app.auth_uid() and app.can_view_wir(wir_id));

create policy amendments_select on public.wir_amendments for select to authenticated
  using (app.can_view_wir(wir_id));
create policy amendments_insert on public.wir_amendments for insert to authenticated
  with check (app.is_super_admin() or (
    app.current_role() = 'consultant_engineer'
    and exists (select 1 from public.wirs w where w.id = wir_id and app.has_project(w.project_id))));

create policy station_sheet_select on public.station_sheet_rows for select to authenticated
  using (app.can_view_wir(wir_id));
create policy station_sheet_write on public.station_sheet_rows for all to authenticated
  using (app.can_edit_wir(wir_id)) with check (app.can_edit_wir(wir_id));

create policy pdf_versions_select on public.pdf_versions for select to authenticated
  using (app.can_view_wir(wir_id));

create policy notifications_select on public.notifications for select to authenticated
  using (profile_id = app.auth_uid());
create policy notifications_update on public.notifications for update to authenticated
  using (profile_id = app.auth_uid()) with check (profile_id = app.auth_uid());

-- ---------------------------------------------------------------------------
-- Lab / field tests
-- ---------------------------------------------------------------------------
create policy lab_tests_select on public.lab_tests for select to authenticated
  using (app.has_project(project_id)
         and (app.is_super_admin() or app.is_staff()
              or company_id is null or company_id = app.current_company_id()));
create policy lab_tests_write on public.lab_tests for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()));

create policy calibration_select on public.sand_cone_calibrations for select to authenticated
  using (app.has_project(project_id)
         and (app.is_super_admin() or app.is_staff()
              or company_id is null or company_id = app.current_company_id()));
create policy calibration_write on public.sand_cone_calibrations for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()));

create policy soil_tests_select on public.soil_tests for select to authenticated
  using (app.can_view_wir(wir_id));
create policy soil_tests_write on public.soil_tests for all to authenticated
  using (app.can_view_wir(wir_id)
         and (app.is_super_admin() or app.is_staff()
              or app.current_role() = 'contractor'))
  with check (app.can_view_wir(wir_id)
         and (app.is_super_admin() or app.is_staff()
              or app.current_role() = 'contractor'));

create policy sieve_select on public.sieve_tests for select to authenticated
  using (exists (select 1 from public.soil_tests st where st.id = soil_test_id and app.can_view_wir(st.wir_id))
         or exists (select 1 from public.lab_tests lt where lt.id = lab_test_id and app.has_project(lt.project_id)));
create policy sieve_write on public.sieve_tests for all to authenticated
  using (exists (select 1 from public.soil_tests st where st.id = soil_test_id and app.can_view_wir(st.wir_id))
         or exists (select 1 from public.lab_tests lt where lt.id = lab_test_id and app.has_project(lt.project_id)))
  with check (exists (select 1 from public.soil_tests st where st.id = soil_test_id and app.can_view_wir(st.wir_id))
         or exists (select 1 from public.lab_tests lt where lt.id = lab_test_id and app.has_project(lt.project_id)));

-- ---------------------------------------------------------------------------
-- Ingestion / GIS / audit / sync
-- ---------------------------------------------------------------------------
create policy survey_files_select on public.survey_files for select to authenticated
  using (app.has_project(project_id)
         and (app.is_super_admin() or app.is_staff()
              or company_id is null or company_id = app.current_company_id()));
create policy survey_files_write on public.survey_files for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()));

create policy geometry_select on public.geometry_features for select to authenticated
  using (app.has_project(project_id));
create policy geometry_write on public.geometry_features for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id)));

create policy imports_select on public.imports for select to authenticated
  using (app.has_project(project_id)
         and (app.is_super_admin() or app.is_staff()
              or company_id is null or company_id = app.current_company_id()));
create policy imports_write on public.imports for all to authenticated
  using (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()))
  with check (app.is_super_admin() or (app.is_staff() and app.has_project(project_id))
         or (app.current_role() = 'contractor' and app.has_project(project_id)
             and company_id = app.current_company_id()));

create policy import_conflicts_select on public.import_conflicts for select to authenticated
  using (exists (select 1 from public.imports i where i.id = import_id and app.has_project(i.project_id)
                 and (app.is_super_admin() or app.is_staff()
                      or i.company_id is null or i.company_id = app.current_company_id())));
create policy import_conflicts_write on public.import_conflicts for all to authenticated
  using (exists (select 1 from public.imports i where i.id = import_id and app.has_project(i.project_id)
                 and (app.is_super_admin() or app.is_staff()
                      or i.company_id is null or i.company_id = app.current_company_id())))
  with check (exists (select 1 from public.imports i where i.id = import_id and app.has_project(i.project_id)
                 and (app.is_super_admin() or app.is_staff()
                      or i.company_id is null or i.company_id = app.current_company_id())));

create policy audit_select on public.audit_log for select to authenticated
  using (app.is_super_admin());
-- audit_log has no insert/update/delete policy: append-only via security-definer trigger.

create policy sync_changes_select on public.sync_changes for select to authenticated
  using (
    app.is_super_admin()
    or (project_id is not null and app.current_role() = 'guest' and app.has_project(project_id))
    or (project_id is not null and app.has_project(project_id)
        and (app.is_staff() or company_id = app.current_company_id()))
  );

create policy sync_cursors_own on public.sync_cursors for all to authenticated
  using (profile_id = app.auth_uid()) with check (profile_id = app.auth_uid());

create policy sync_operations_own on public.sync_operations for all to authenticated
  using (profile_id = app.auth_uid()) with check (profile_id = app.auth_uid());

create policy admin_approvals_select on public.admin_approvals for select to authenticated
  using (requested_by = app.auth_uid() or app.is_super_admin());
create policy admin_approvals_insert on public.admin_approvals for insert to authenticated
  with check (requested_by = app.auth_uid());
create policy admin_approvals_update on public.admin_approvals for update to authenticated
  using (app.is_super_admin()) with check (app.is_super_admin());

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;
grant usage on schema app to anon, authenticated;
grant select on public.branding_settings to anon;

grant select, insert, update, delete on all tables in schema public to authenticated;
-- Audit is read-only for admins and writable only by the audit trigger.
revoke insert, update, delete on public.audit_log from authenticated;
revoke insert, update, delete on public.audit_log from anon;
-- Financial weight is not exposed to contractors at the column level.
revoke select on public.boq_items from authenticated;
grant select (id, project_id, road_id, work_item_id, layer_id, element, design_quantity, unit, is_active, created_at)
  on public.boq_items to authenticated;

-- Internal mutation helpers must not be callable by clients.
revoke execute on function app.next_req_no(uuid, uuid) from public, anon, authenticated;
revoke execute on function app.validate_segment_tiling(uuid) from public, anon, authenticated;
revoke execute on function app.derive_wir_overall_status(uuid) from public, anon, authenticated;
revoke execute on function app.audit_row() from public, anon, authenticated;
revoke execute on function app.soil_test_calc() from public, anon, authenticated;
