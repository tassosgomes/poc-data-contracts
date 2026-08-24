#!/usr/bin/env bash
set -euo pipefail

apply_directory() {
  local directory="$1"
  local migration

  for migration in "$directory"/*.sql; do
    psql --set ON_ERROR_STOP=1 \
      --username "$POSTGRES_USER" \
      --dbname "$POSTGRES_DB" \
      --file "$migration"
  done
}

# A ordem preserva a fronteira: roles, produtor/view, grants e consumidores.
psql --set ON_ERROR_STOP=1 --username "$POSTGRES_USER" \
  --dbname "$POSTGRES_DB" --file /migrations/roles/V001__create_roles.sql
apply_directory /migrations/cadastro
psql --set ON_ERROR_STOP=1 --username "$POSTGRES_USER" \
  --dbname "$POSTGRES_DB" --file /migrations/roles/V002__grant_contract_view.sql
apply_directory /migrations/execucao
apply_directory /migrations/calculo

