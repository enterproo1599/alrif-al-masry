#!/usr/bin/env bash
# Run every RLS/business-rule test as the non-owner `authenticated` role.
set -uo pipefail
cd "$(dirname "$0")/../.."

PGHOST="${PGHOST:-127.0.0.1}"
PGPORT="${PGPORT:-5432}"
DB="${TEST_DB:-alrif_test}"
export PGPASSWORD="${PGPASSWORD:-auth}"
ACTOR="${PGUSER:-authenticated}"

fail=0
pass=0
for f in supabase/rls_tests/t*.sql; do
  name="$(basename "$f")"
  if out=$(psql -h "$PGHOST" -p "$PGPORT" -U "$ACTOR" -d "$DB" -v ON_ERROR_STOP=1 -q -tA -f "$f" 2>&1); then
    echo "PASS $name"
    pass=$((pass+1))
  else
    echo "FAIL $name"
    echo "$out" | sed 's/^/    /'
    fail=$((fail+1))
  fi
done

echo "----------------------------------------"
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
