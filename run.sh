#!/usr/bin/env bash
set -euo pipefail

docker compose up --build --detach --wait

echo "Frontend:       http://localhost:8080"
echo "API Cadastro:   http://localhost:3001"
echo "API Execução:   http://localhost:3002"
echo "API Cálculo:    http://localhost:3003"
echo "Isolamento:     PGHOST=localhost PGDATABASE=poc_data_contracts db/roles/test_isolation.sh"
