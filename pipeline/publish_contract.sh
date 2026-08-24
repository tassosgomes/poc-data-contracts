#!/usr/bin/env bash
# Export every producer contract and generate the static Pages catalog.
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${1:-${ROOT_DIR}/site}"
CONTRACT="$ROOT_DIR/cadastro/contracts/obra-situacao.odcs.yaml"
mkdir -p "$OUTPUT_DIR"

datacontract lint "$CONTRACT"
datacontract export html "$CONTRACT" --output "$OUTPUT_DIR/obra-situacao.html"
python3 "$ROOT_DIR/pipeline/generate_contract_index.py" \
    --output "$OUTPUT_DIR" "$CONTRACT"
echo "Contract site generated at $OUTPUT_DIR"
