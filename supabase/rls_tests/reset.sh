#!/usr/bin/env bash
# Recreate the local test database, apply bootstrap + migrations + seed.
set -euo pipefail
cd "$(dirname "$0")/../.."

PGHOST="${PGHOST:-127.0.0.1}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-postgres}"
export PGPASSWORD="${PGPASSWORD:-postgres}"
DB="${TEST_DB:-alrif_test}"

echo "== reset database $DB =="
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d postgres -v ON_ERROR_STOP=1 \
  -c "drop database if exists $DB with (force);" \
  -c "create database $DB;"

echo "== bootstrap =="
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$DB" -v ON_ERROR_STOP=1 -q \
  -f supabase/rls_tests/00_local_bootstrap.sql

echo "== migrations =="
for f in supabase/migrations/*.sql; do
  echo "  -> $f"
  psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$DB" -v ON_ERROR_STOP=1 -q -f "$f"
done

echo "== seed =="
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$DB" -v ON_ERROR_STOP=1 -q \
  -f supabase/seed/0010_seed.sql

echo "OK: database $DB ready"
