#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)

# shellcheck source=../lib/jobq.sh
. "$REPO_ROOT/lib/jobq.sh"

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
QUEUE_DIR="$TMP_DIR/queue"

jobq_ensure_dirs

set +e
jobq_claim worker-a >/dev/null 2>&1
empty_code=$?
set -e
[ "$empty_code" -eq 1 ] || { printf 'empty claim should exit 1\n' >&2; exit 1; }

jobq_add 'echo guard' >/dev/null
id=$(jobq_claim worker-a)
jobq_done "$id" >/dev/null

set +e
jobq_done "$id" >/dev/null 2>&1
repeat_code=$?
set -e
[ "$repeat_code" -eq 1 ] || { printf 'repeat done should exit 1\n' >&2; exit 1; }

printf 'guard tests passed\n'
