#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)

# shellcheck source=../lib/jobq.sh
. "$REPO_ROOT/lib/jobq.sh"

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
QUEUE_DIR="$TMP_DIR/queue"

failures=0

assert_eq() {
  local expected=$1
  local actual=$2
  local label=$3
  if [ "$expected" != "$actual" ]; then
    printf 'not ok - %s: expected [%s] got [%s]\n' "$label" "$expected" "$actual" >&2
    failures=$((failures + 1))
  else
    printf 'ok - %s\n' "$label"
  fi
}

assert_contains() {
  local needle=$1
  local haystack=$2
  local label=$3
  case "$haystack" in
    *"$needle"*) printf 'ok - %s\n' "$label" ;;
    *)
      printf 'not ok - %s: missing [%s]\n' "$label" "$needle" >&2
      failures=$((failures + 1))
      ;;
  esac
}

jobq_ensure_dirs
assert_eq 'pending=0' "$(jobq_list | sed -n '1p')" 'empty queue starts at zero'

id=$(jobq_add 'printf "hello\n"')
assert_eq 'pending' "$(jobq_status "$id" | sed -n '2s/^state=//p')" 'new job is pending'

claimed=$(jobq_claim worker-a)
assert_eq "$id" "$claimed" 'claim returns the next job id'
assert_eq 'claimed' "$(jobq_status "$id" | sed -n '2s/^state=//p')" 'claimed job changes state'

jobq_done "$id" >/dev/null
assert_eq 'done' "$(jobq_status "$id" | sed -n '2s/^state=//p')" 'done job changes state'

jobq_add 'echo two' >/dev/null
second=$(jobq_claim worker-b)
jobq_fail "$second" 'bad exit' >/dev/null
assert_eq 'failed' "$(jobq_status "$second" | sed -n '2s/^state=//p')" 'failed job changes state'
assert_eq 'bad exit' "$(cat "$QUEUE_DIR/failed/$second.reason")" 'fail reason is stored'

set +e
jobq_status '../escape' >/dev/null 2>&1
status_code=$?
set -e
assert_eq '2' "$status_code" 'invalid id exits two'

CONFIG_FILE="$TMP_DIR/jobq.yml"
printf 'queue_dir: %s\nretry_limit: 9\n' "$TMP_DIR/configured" > "$CONFIG_FILE"
QUEUE_DIR="$TMP_DIR/original"
jobq_load_config "$CONFIG_FILE"
assert_eq "$TMP_DIR/configured" "$QUEUE_DIR" 'config overrides queue_dir'
assert_eq '9' "$RETRY_LIMIT" 'config sets retry limit'

if [ "$failures" -ne 0 ]; then
  printf '%s test(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'all tests passed\n'
