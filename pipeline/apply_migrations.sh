#!/usr/bin/env bash
# Apply the Phase 1 SQL in the same order used by the Compose bootstrap.
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
: "${PGHOST:=localhost}"
: "${PGPORT:=5432}"
: "${PGDATABASE:=poc_data_contracts}"
: "${PGUSER:=postgres}"
: "${PGPASSWORD:=postgres}"
export PGHOST PGPORT PGDATABASE PGUSER PGPASSWORD

psql_args=(--no-psqlrc --set=ON_ERROR_STOP=1)
apply_file() {
    local migration="$1"
    echo "Applying ${migration#"$ROOT_DIR/"}"
    psql "${psql_args[@]}" --file "$migration"
}

apply_directory() {
    local directory="$1"
    local migration
    local migrations=()
    while IFS= read -r -d '' migration; do
        migrations+=("$migration")
    done < <(find "$directory" -maxdepth 1 -type f -name 'V*.sql' -print0 | sort -z)
    if ((${#migrations[@]} == 0)); then
        echo "No migrations found in $directory" >&2
        return 1
    fi
    for migration in "${migrations[@]}"; do
        apply_file "$migration"
    done
}

apply_file "$ROOT_DIR/db/roles/V001__create_roles.sql"
apply_directory "$ROOT_DIR/db/cadastro"
apply_file "$ROOT_DIR/db/roles/V002__grant_contract_view.sql"
apply_directory "$ROOT_DIR/db/execucao"
apply_directory "$ROOT_DIR/db/calculo"
echo 'Migrations applied successfully.'
