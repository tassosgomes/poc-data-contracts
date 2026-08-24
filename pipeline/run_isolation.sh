#!/usr/bin/env bash
# CI-facing wrapper around the authoritative Phase 1 isolation proof.
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec "$ROOT_DIR/db/roles/test_isolation.sh"
