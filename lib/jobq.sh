# shellcheck shell=bash

: "${QUEUE_DIR:=.jobq}"
: "${LOCK_TIMEOUT:=5}"
: "${RETRY_LIMIT:=3}"
: "${DONE_KEEP_DAYS:=7}"

jobq_usage_error() {
  printf 'jobq: %s\n' "$1" >&2
  return 2
}

jobq_validate_id() {
  case "$1" in
    ''|*[!A-Za-z0-9._-]*)
      printf 'jobq: invalid job id\n' >&2
      return 2
      ;;
  esac
}

jobq_load_config() {
  local file=$1
  local line key value
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%%#*}
    line=$(printf '%s' "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -n "$line" ] || continue
    case "$line" in
      *:*) ;;
      *) continue ;;
    esac
    key=${line%%:*}
    value=${line#*:}
    key=$(printf '%s' "$key" | tr -d '[:space:]')
    value=$(printf '%s' "$value" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$key" in
      queue_dir) QUEUE_DIR=$value ;;
      lock_timeout) LOCK_TIMEOUT=$value ;;
      retry_limit) RETRY_LIMIT=$value ;;
      done_keep_days) DONE_KEEP_DAYS=$value ;;
    esac
  done < "$file"
}

jobq_ensure_dirs() {
  mkdir -p -- "$QUEUE_DIR/pending" "$QUEUE_DIR/claimed" "$QUEUE_DIR/done" "$QUEUE_DIR/failed"
}

jobq_count_state() {
  local state=$1
  local count=0
  local file
  for file in "$QUEUE_DIR/$state"/*.job; do
    [ -e "$file" ] || continue
    count=$((count + 1))
  done
  printf '%s\n' "$count"
}

jobq_add() {
  [ "$#" -ge 1 ] || jobq_usage_error 'add requires a command'
  local command="$*"
  jobq_ensure_dirs
  local id
  id="job-$(date +%Y%m%d%H%M%S)-$$-$RANDOM"
  printf '%s\n' "$command" > "$QUEUE_DIR/pending/$id.job"
  printf '%s\n' "$id"
}

jobq_claim() {
  local worker=${1:-${USER:-worker}}
  local src id dst
  jobq_ensure_dirs
  for src in "$QUEUE_DIR/pending"/*.job; do
    [ -e "$src" ] || continue
    id=$(basename -- "$src")
    dst="$QUEUE_DIR/claimed/$id"
    if ln -- "$src" "$dst" 2>/dev/null; then
      rm -f -- "$src"
      printf '%s\n' "$id"
      return 0
    fi
  done
  printf 'jobq: no pending jobs for %s\n' "$worker" >&2
  return 1
}

jobq_done() {
  [ "$#" -eq 1 ] || jobq_usage_error 'done requires a job id'
  local id=$1
  jobq_validate_id "$id" || return 2
  local src="$QUEUE_DIR/claimed/$id.job"
  local dst="$QUEUE_DIR/done/$id.job"
  if [ ! -f "$src" ]; then
    printf 'jobq: job is not claimed: %s\n' "$id" >&2
    return 1
  fi
  mv -- "$src" "$dst"
  printf 'done %s\n' "$id"
}

jobq_fail() {
  [ "$#" -ge 1 ] || jobq_usage_error 'fail requires a job id'
  local id=$1
  local reason=${2:-manual fail}
  jobq_validate_id "$id" || return 2
  local src="$QUEUE_DIR/claimed/$id.job"
  local dst="$QUEUE_DIR/failed/$id.job"
  if [ ! -f "$src" ]; then
    printf 'jobq: job is not claimed: %s\n' "$id" >&2
    return 1
  fi
  printf '%s\n' "$reason" > "$QUEUE_DIR/failed/$id.reason"
  mv -- "$src" "$dst"
  printf 'failed %s\n' "$id"
}

jobq_status() {
  [ "$#" -eq 1 ] || jobq_usage_error 'status requires a job id'
  local id=$1
  jobq_validate_id "$id" || return 2
  local state file
  for state in pending claimed done failed; do
    file="$QUEUE_DIR/$state/$id.job"
    if [ -f "$file" ]; then
      printf 'id=%s\nstate=%s\ncommand=%s\n' "$id" "$state" "$(sed -n '1p' "$file")"
      return 0
    fi
  done
  printf 'jobq: unknown job: %s\n' "$id" >&2
  return 1
}

jobq_list() {
  local state
  jobq_ensure_dirs
  for state in pending claimed done failed; do
    printf '%s=%s\n' "$state" "$(jobq_count_state "$state")"
  done
}
