-- t09_performance.sql — RLS over 100k rows (run load_perf.sh first).
begin;

select tests.act('c0000000-0000-0000-0000-000000000001');
select tests.ok((select count(*) from stations) >= 100000,
  'performance fixture missing: run supabase/rls_tests/load_perf.sh');

do $$
declare
  t0 timestamptz := clock_timestamp();
  c bigint;
  ms numeric;
begin
  select count(*) into c from public.stations;
  ms := extract(epoch from (clock_timestamp() - t0)) * 1000;
  raise notice 'RLS stations count: % rows in % ms', c, round(ms, 2);
  if c < 100000 then
    raise exception 'ASSERT FAILED: expected >=100000 visible stations, got %', c;
  end if;
  if ms > 1500 then
    raise exception 'ASSERT FAILED: RLS count took % ms (limit 1500 ms)', round(ms, 2);
  end if;
end $$;

do $$
declare
  t0 timestamptz := clock_timestamp();
  ms numeric;
  c bigint;
begin
  select count(*) into c
  from public.stations
  where road_id = '40000000-0000-0000-0000-000000000001'
    and station_m between 100000 and 100100;
  ms := extract(epoch from (clock_timestamp() - t0)) * 1000;
  raise notice 'RLS indexed range: % rows in % ms', c, round(ms, 2);
  if c <> 100 then
    raise exception 'ASSERT FAILED: expected 100 rows, got %', c;
  end if;
  if ms > 200 then
    raise exception 'ASSERT FAILED: indexed RLS query took % ms (limit 200 ms)', round(ms, 2);
  end if;
end $$;

rollback;
