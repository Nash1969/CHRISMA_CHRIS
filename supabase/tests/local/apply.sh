#!/usr/bin/env bash
# Recreate a local test database and apply the Supabase stub + all migrations in order.
# Usage: supabase/tests/local/apply.sh [dbname]   (env: PGHOST, PGPORT, PGUSER)
set -euo pipefail
DB="${1:-chrisma_test}"
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
export PGHOST="${PGHOST:-/tmp}" PGPORT="${PGPORT:-54329}" PGUSER="${PGUSER:-postgres}"
if [ "$DB" != "postgres" ]; then
  psql -q -d postgres -c "drop database if exists $DB with (force)" -c "create database $DB"
fi
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$ROOT/supabase/tests/local/00_supabase_stub.sql"
for f in "$ROOT"/supabase/migrations/*.sql; do
  psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" || { echo "FAILED: $f"; exit 1; }
done
echo "applied $(ls "$ROOT"/supabase/migrations/*.sql | wc -l) migrations to $DB"
