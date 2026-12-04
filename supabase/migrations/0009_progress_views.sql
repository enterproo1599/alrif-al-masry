-- 0009_progress_views.sql
-- Progress is derived only from approved, non-superseded WIR segments.
-- Views use security_invoker so the caller's RLS still applies.

create or replace view public.v_effective_approved_segments
with (security_invoker = true) as
select
  s.id                as segment_id,
  w.id                as wir_id,
  w.project_id,
  w.company_id,
  w.road_id,
  w.layer_id,
  w.element,
  s.from_m,
  s.to_m,
  (s.to_m - s.from_m) as length_m,
  coalesce(w.width_m, ts.width_m, l.default_width_m, 0)          as width_m,
  coalesce(w.layer_depth_m, ts.thickness_m, l.default_thickness_m, 0) as thickness_m,
  s.outcome_code,
  w.decided_at
from public.wirs w
join public.wir_segments s on s.wir_id = w.id
join public.approval_codes ac on ac.code = s.outcome_code and ac.counts_as_progress
left join public.typical_sections ts
  on ts.road_id = w.road_id and ts.layer_id = w.layer_id and ts.element = w.element and ts.is_active
left join public.layers l on l.id = w.layer_id
where w.status = 'DECIDED'
  and not w.is_deleted
  and w.target_type = 'ROAD_SEGMENT'
  and app.is_approved_segment_effective(w.id, s.from_m, s.to_m);

create or replace view public.v_item_progress
with (security_invoker = true) as
select
  b.id                as boq_item_id,
  b.project_id,
  b.road_id,
  b.work_item_id,
  b.layer_id,
  b.element,
  b.design_quantity,
  b.unit,
  wi.quantity_basis,
  coalesce(q.approved_quantity, 0) as approved_quantity,
  case when b.design_quantity > 0
       then round(coalesce(q.approved_quantity, 0) / b.design_quantity * 100, 2)
       else null end as progress_pct_raw,
  case when b.design_quantity > 0
       then least(round(coalesce(q.approved_quantity, 0) / b.design_quantity * 100, 2), 100)
       else null end as progress_pct_display,
  (b.design_quantity > 0 and coalesce(q.approved_quantity, 0) > b.design_quantity) as is_exception
from public.boq_items b
join public.work_items wi on wi.id = b.work_item_id
left join lateral (
  select sum(
    case wi.quantity_basis
      when 'LENGTH' then s.length_m
      when 'AREA'   then s.length_m * s.width_m
      when 'VOLUME' then s.length_m * s.width_m * s.thickness_m
      when 'COUNT'  then 1
      else 0
    end
  ) as approved_quantity
  from public.v_effective_approved_segments s
  where s.project_id = b.project_id
    and (b.road_id is null or s.road_id = b.road_id)
    and (b.layer_id is null or s.layer_id = b.layer_id)
    and (b.element = 'BOTH' or s.element = b.element or s.element = 'BOTH')
) q on true
where b.is_active;

create or replace view public.v_road_progress
with (security_invoker = true) as
select
  r.id as road_id,
  r.project_id,
  r.axis_code,
  coalesce(sum(p.design_quantity), 0)   as design_quantity,
  coalesce(sum(p.approved_quantity), 0) as approved_quantity,
  case when sum(p.design_quantity) > 0
       then round(sum(p.approved_quantity) / sum(p.design_quantity) * 100, 2)
       else 0 end as progress_pct_raw,
  case when sum(p.design_quantity) > 0
       then least(round(sum(p.approved_quantity) / sum(p.design_quantity) * 100, 2), 100)
       else 0 end as progress_pct_display,
  (sum(p.approved_quantity) > sum(p.design_quantity)) as is_exception
from public.roads r
left join public.v_item_progress p on p.road_id = r.id
where not r.is_deleted
group by r.id, r.project_id, r.axis_code;

create or replace view public.v_project_progress
with (security_invoker = true) as
select
  pr.id as project_id,
  pr.code,
  coalesce(sum(p.design_quantity), 0)   as design_quantity,
  coalesce(sum(p.approved_quantity), 0) as approved_quantity,
  case when sum(p.design_quantity) > 0
       then round(sum(p.approved_quantity) / sum(p.design_quantity) * 100, 2)
       else 0 end as progress_pct_raw,
  case when sum(p.design_quantity) > 0
       then least(round(sum(p.approved_quantity) / sum(p.design_quantity) * 100, 2), 100)
       else 0 end as progress_pct_display,
  (sum(p.approved_quantity) > sum(p.design_quantity)) as is_exception
from public.projects pr
left join public.v_item_progress p on p.project_id = pr.id
where pr.is_active
group by pr.id, pr.code;

-- Basins: approved volume is derived from the approved fraction of each WIR
-- (segment length ratio when a range exists, otherwise full only when APPROVED).
-- DEFAULT assumption — basin volume entry is verified with the project forms.
create or replace view public.v_basin_progress
with (security_invoker = true) as
select
  b.id as basin_id,
  b.project_id,
  b.code,
  b.design_volume_m3,
  coalesce(sum(
    coalesce(w.target_area_m2, 0) * coalesce(w.layer_depth_m, 0) *
    case
      when w.overall_status = 'APPROVED' then 1
      when w.overall_status = 'PARTIALLY_APPROVED'
           and w.to_station_m is not null and w.from_station_m is not null
           and w.to_station_m > w.from_station_m then
        coalesce((
          select sum(case when ac.counts_as_progress then s.to_m - s.from_m else 0 end)
          from public.wir_segments s
          join public.approval_codes ac on ac.code = s.outcome_code
          where s.wir_id = w.id
        ), 0) / (w.to_station_m - w.from_station_m)
      else 0
    end
  ), 0) as approved_volume_m3,
  case when b.design_volume_m3 > 0 then
    least(round(coalesce(sum(
      coalesce(w.target_area_m2, 0) * coalesce(w.layer_depth_m, 0) *
      case
        when w.overall_status = 'APPROVED' then 1
        when w.overall_status = 'PARTIALLY_APPROVED'
             and w.to_station_m is not null and w.from_station_m is not null
             and w.to_station_m > w.from_station_m then
          coalesce((
            select sum(case when ac.counts_as_progress then s.to_m - s.from_m else 0 end)
            from public.wir_segments s
            join public.approval_codes ac on ac.code = s.outcome_code
            where s.wir_id = w.id
          ), 0) / (w.to_station_m - w.from_station_m)
        else 0
      end
    ), 0) / b.design_volume_m3 * 100, 2), 100)
  else 0 end as progress_pct_display
from public.basins b
left join public.wirs w on w.basin_id = b.id and w.status = 'DECIDED' and not w.is_deleted
where not b.is_deleted
group by b.id, b.project_id, b.code, b.design_volume_m3;

grant select on public.v_effective_approved_segments to authenticated;
grant select on public.v_item_progress to authenticated;
grant select on public.v_road_progress to authenticated;
grant select on public.v_project_progress to authenticated;
grant select on public.v_basin_progress to authenticated;
