#!/usr/bin/env bash
# Optional 100k-row fixture for RLS performance testing. Run as postgres.
set -euo pipefail
cd "$(dirname "$0")/../.."
PGHOST="${PGHOST:-127.0.0.1}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-postgres}"
export PGPASSWORD="${PGPASSWORD:-postgres}"
DB="${TEST_DB:-alrif_test}"

psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$DB" -v ON_ERROR_STOP=1 -q <<'SQL'
-- Bulk fixture: triggers disabled only while loading test data.
set session_replication_role = replica;
insert into public.stations(road_id, project_id, company_id, station_m, offset_m)
select '40000000-0000-0000-0000-000000000001',
       '10000000-0000-0000-0000-000000000001',
       '11111111-1111-1111-1111-111111111111', 100000 + g, 0
from generate_series(1, 100000) g
on conflict do nothing;
set session_replication_role = origin;
analyze public.stations;
SQL
echo "OK: 100k station rows loaded"
