#!/usr/bin/env bash
# Automated demonstration of the four gates described in FASE 5.
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE_CONTRACT="$ROOT_DIR/cadastro/contracts/obra-situacao.odcs.yaml"
CHECKER="$ROOT_DIR/pipeline/check_contract_compatibility.py"
TMP_DIR="$(mktemp -d)"

: "${PGHOST:=localhost}"
: "${PGPORT:=5432}"
: "${PGDATABASE:=poc_data_contracts}"
: "${ADMIN_DB_USER:=postgres}"
: "${ADMIN_DB_PASSWORD:=postgres}"
: "${ISOLATION_DB_PASSWORD:=execucao_dev}"
export PGHOST PGPORT PGDATABASE ISOLATION_DB_PASSWORD

admin_psql() {
    PGUSER="$ADMIN_DB_USER" PGPASSWORD="$ADMIN_DB_PASSWORD" \
        psql --no-psqlrc --set=ON_ERROR_STOP=1 "$@"
}

cleanup() {
    # A failed test must not leave the deliberately loosened grant behind.
    admin_psql --command='REVOKE ALL PRIVILEGES ON TABLE cadastro.obra FROM role_execucao_app' >/dev/null 2>&1 || true
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

python3 - "$BASE_CONTRACT" "$TMP_DIR" <<'PY'
import copy
import re
import sys
from pathlib import Path

import yaml

base_path = Path(sys.argv[1])
out_dir = Path(sys.argv[2])
base = yaml.safe_load(base_path.read_text(encoding="utf-8"))


def write(name, value):
    (out_dir / name).write_text(
        yaml.safe_dump(value, allow_unicode=True, sort_keys=False), encoding="utf-8"
    )


write("base.yaml", base)

description = copy.deepcopy(base)
description["description"]["purpose"] = "Descrição revisada sem mudança do esquema."
write("description.yaml", description)

addition = copy.deepcopy(base)
base_version = str(base.get("version", ""))
version_match = re.fullmatch(r"(\d+)\.(\d+)\.\d+(?:[-+].*)?", base_version)
if version_match is None:
    raise ValueError(f"unsupported contract version for fixtures: {base_version!r}")
base_major = int(version_match.group(1))
base_minor = int(version_match.group(2))
addition["version"] = f"{base_major}.{base_minor + 1}.0"
existing_names = {
    prop["name"]
    for prop in addition["schema"][0]["properties"]
    if isinstance(prop, dict) and isinstance(prop.get("name"), str)
}
addition_name = "codigo_teste_opcional"
suffix = 2
while addition_name in existing_names:
    addition_name = f"codigo_teste_opcional_{suffix}"
    suffix += 1
addition["schema"][0]["properties"].append(
    {
        "id": addition_name,
        "name": addition_name,
        "logicalType": "string",
        "physicalType": "text",
        "required": False,
        "description": "Campo opcional adicionado de forma compatível.",
    }
)
write("addition.yaml", addition)

removal = copy.deepcopy(base)
removal["schema"][0]["properties"] = removal["schema"][0]["properties"][:-1]
write("removal.yaml", removal)

removal_major = copy.deepcopy(removal)
removal_major["version"] = f"{base_major + 1}.0.0"
write("removal-major.yaml", removal_major)

enum_change = copy.deepcopy(base)
for prop in enum_change["schema"][0]["properties"]:
    if prop["name"] == "situacao_cadastral":
        for custom in prop["customProperties"]:
            if custom["property"] == "enumValues":
                custom["value"] = custom["value"][:-1]
write("enum-change.yaml", enum_change)

nullable_old = copy.deepcopy(base)
for prop in nullable_old["schema"][0]["properties"]:
    if prop["name"] == "titulo":
        prop["required"] = False
write("nullable-old.yaml", nullable_old)
write("nullable-new.yaml", base)
PY

for fixture in "$TMP_DIR"/*.yaml; do
    datacontract lint "$fixture" >/dev/null
done

expect_pass() {
    local label="$1" old="$2" new="$3"
    echo "[scenario] $label (expected PASS)"
    "$CHECKER" "$TMP_DIR/$old" "$TMP_DIR/$new"
}

expect_fail() {
    local label="$1" old="$2" new="$3" output status
    output="$TMP_DIR/${label//[^A-Za-z0-9_-]/_}.log"
    echo "[scenario] $label (expected FAIL)"
    set +e
    "$CHECKER" "$TMP_DIR/$old" "$TMP_DIR/$new" >"$output" 2>&1
    status=$?
    set -e
    if ((status == 0)); then
        cat "$output"
        echo "ERROR: scenario '$label' unexpectedly passed" >&2
        exit 1
    fi
    grep -Eiq 'BREAKING CHANGE|breaking|minor bump|nullable|enum' "$output" || {
        cat "$output"
        echo "ERROR: scenario '$label' failed without a useful explanation" >&2
        exit 1
    }
    sed -n '1,12p' "$output"
}

# 1. Description-only edits do not require a version bump.
expect_pass "description-only" base.yaml description.yaml
# 2. An optional field is compatible only with a minor (or major) bump.
expect_pass "optional-addition" base.yaml addition.yaml
# 3. Removing a published field without major is rejected.
expect_fail "remove-without-major" base.yaml removal.yaml
# A major bump is the documented escape hatch for an approved breaking change.
expect_pass "remove-with-major" base.yaml removal-major.yaml
# Enum and nullability changes are explicitly covered beyond structural removal.
expect_fail "enum-change" base.yaml enum-change.yaml
expect_fail "nullability-tightening" nullable-old.yaml nullable-new.yaml

if ! admin_psql --command='SELECT 1' >/dev/null 2>&1; then
    if [[ "${REQUIRE_DB_FOR_SCENARIOS:-0}" == "1" ]]; then
        echo 'ERROR: database scenario is required but PostgreSQL is unavailable.' >&2
        exit 1
    fi
    echo '[scenario] grant-loosening (SKIPPED: PostgreSQL is unavailable)'
    exit 0
fi

# 4. A grant that exposes the private table makes the isolation proof fail.
echo '[scenario] grant-loosening (expected FAIL after deliberate grant)'
"$ROOT_DIR/pipeline/run_isolation.sh"
admin_psql --command='GRANT SELECT ON TABLE cadastro.obra TO role_execucao_app'
set +e
"$ROOT_DIR/pipeline/run_isolation.sh" >"$TMP_DIR/grant-loosening.log" 2>&1
status=$?
set -e
if ((status == 0)); then
    cat "$TMP_DIR/grant-loosening.log"
    echo 'ERROR: isolation test passed after the base-table grant was loosened' >&2
    exit 1
fi
grep -Eiq 'conseguiu ler|FALHA|base|permission' "$TMP_DIR/grant-loosening.log" || {
    cat "$TMP_DIR/grant-loosening.log"
    echo 'ERROR: isolation failure did not identify the loosened grant' >&2
    exit 1
}
sed -n '1,12p' "$TMP_DIR/grant-loosening.log"
admin_psql --command='REVOKE ALL PRIVILEGES ON TABLE cadastro.obra FROM role_execucao_app'
"$ROOT_DIR/pipeline/run_isolation.sh"
echo 'All FASE 5 contract scenarios behaved as expected.'
