#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

run_timed() {
  local label="$1"
  shift
  printf '\n[%s] %s\n' "$(date -Is)" "$label"
  /usr/bin/time -p "$@"
}

if [[ -z "${CAPTURE_URL:-}" || -z "${CAPTURE_DIR:-}" ]]; then
  printf 'CAPTURE_URL and CAPTURE_DIR are required.\n' >&2
  exit 1
fi
if [[ ! "$CAPTURE_URL" =~ ^https?:// ]]; then
  printf 'CAPTURE_URL must be an absolute HTTP(S) URL.\n' >&2
  exit 1
fi
if [[ -z "${RUNTIME_DIR:-}" || ! -f "$RUNTIME_DIR/scripts/default-capture.mjs" ]]; then
  printf 'Capture runtime is unavailable: %s\n' "${RUNTIME_DIR:-<unset>}" >&2
  exit 1
fi

run_timed 'prepare external capture evidence directory' mkdir -p "$CAPTURE_DIR"
run_timed 'validate capture script syntax' bash -n "$PROJECT_DIR/capture.sh"
run_timed 'open exact URL and capture desktop/mobile screenshots' node "$RUNTIME_DIR/scripts/default-capture.mjs"
