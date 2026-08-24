#!/usr/bin/env bash
# Prova executável do INV-1: o consumidor não lê a tabela base, mas lê a view.
set -Eeuo pipefail

: "${PGHOST:=localhost}"
: "${PGPORT:=5432}"
: "${PGDATABASE:=poc_data_contracts}"
export PGHOST PGPORT PGDATABASE

if ! command -v psql >/dev/null 2>&1; then
    echo 'psql é necessário para executar o teste de isolamento.' >&2
    exit 2
fi

if [[ -n "${ISOLATION_DB_USER:-}" ]]; then
    consumers=("$ISOLATION_DB_USER:${ISOLATION_DB_PASSWORD:?defina ISOLATION_DB_PASSWORD}")
else
    consumers=('role_execucao_app:execucao_dev' 'role_calculo_app:calculo_dev')
fi

for consumer in "${consumers[@]}"; do
    consumer_user="${consumer%%:*}"
    consumer_password="${consumer#*:}"
    denied_output="$(mktemp)"

    # Credenciais administrativas eventualmente exportadas pelo CI não podem
    # mascarar o teste: cada consulta autentica explicitamente como consumidor.
    if PGUSER="$consumer_user" PGPASSWORD="$consumer_password" \
        psql --no-psqlrc --set=ON_ERROR_STOP=1 \
        --command='SELECT id_obra FROM cadastro.obra LIMIT 1' \
        >"$denied_output" 2>&1; then
        echo "FALHA: $consumer_user conseguiu ler cadastro.obra." >&2
        cat "$denied_output" >&2
        rm -f "$denied_output"
        exit 1
    fi

    if ! grep -Eiq 'permission denied|permissão negada' "$denied_output"; then
        echo "FALHA: leitura por $consumer_user falhou por motivo diferente de permissão." >&2
        cat "$denied_output" >&2
        rm -f "$denied_output"
        exit 1
    fi
    rm -f "$denied_output"

    echo "OK: leitura de cadastro.obra por $consumer_user foi negada por permissão."
    PGUSER="$consumer_user" PGPASSWORD="$consumer_password" \
        psql --no-psqlrc --set=ON_ERROR_STOP=1 \
        --command='SELECT id_obra, titulo, situacao_cadastral, atualizado_em FROM cadastro.v_pub_obra_situacao ORDER BY id_obra LIMIT 1' \
        >/dev/null
    echo "OK: $consumer_user leu cadastro.v_pub_obra_situacao."
done
