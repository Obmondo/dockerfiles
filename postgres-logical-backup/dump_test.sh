#!/usr/bin/env bash
# Runs dump.sh with stand-ins for the database and storage tools.

set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/dump.sh"
FAILED=0

function stub {
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$WORK/$1"
  chmod +x "$WORK/$1"
}

# run <provider> <exit code of the dump> <exit code of the upload>
function run {
  WORK=$(mktemp -d)
  mkdir -p "$WORK/bin" "$WORK/pg/16/bin" "$WORK/tmp"

  stub pg/16/bin/pg_dump "echo dumped; exit $2"
  stub pg/16/bin/pg_dumpall "echo dumped-all; exit $2"
  stub pg/16/bin/psql "echo 1000"
  stub bin/pigz "exec gzip"

  # Keeps what is uploaded, from a file or from stdin, and notes each call.
  local store='
echo "$(basename "$0") $*" >> "$WORK/calls"
source=""
for arg in "$@"; do
  if [[ "$arg" == - || -f "$arg" ]]; then source="$arg"; break; fi
done
case "$*" in
  *list-objects*) printf "old\nnewer\n" ;;
  *delete-object*) ;;
  *) cat "$source" | gzip -d > "$WORK/uploaded"; exit '"$3"' ;;
esac'
  stub bin/aws "$store"
  stub bin/az "$store"
  stub bin/gsutil "$store"

  touch "$WORK/calls"
  STATUS=0
  env WORK="$WORK" PATH="$WORK/bin:$PATH" PG_DIR="$WORK/pg" TMPDIR="$WORK/tmp" \
    PG_VERSION=16 PGHOST=db PGPASSWORD=test PGDATABASE=shop USE_PG_DUMP="${USE_PG_DUMP:-true}" \
    LOGICAL_BACKUP_PROVIDER="$1" LOGICAL_BACKUP_S3_BUCKET=bucket LOGICAL_BACKUP_S3_REGION= \
    LOGICAL_BACKUP_S3_BUCKET_SCOPE_SUFFIX=shop LOGICAL_BACKUP_S3_RETENTION_TIME="30 days" \
    LOGICAL_BACKUP_AZURE_STORAGE_ACCOUNT_NAME=account LOGICAL_BACKUP_AZURE_STORAGE_ACCOUNT_KEY=test \
    LOGICAL_BACKUP_AZURE_STORAGE_CONTAINER=container LOGICAL_BACKUP_GOOGLE_APPLICATION_CREDENTIALS=/key \
    "$SCRIPT" > "$WORK/output" 2>&1 || STATUS=$?
}

# check <description> <command...>
function check {
  local description="$1"
  shift
  if "$@"; then
    echo "ok: $description"
    return
  fi
  echo "FAILED: $description"
  sed 's/^/    /' "$WORK/output" "$WORK/calls"
  FAILED=1
}

function succeeded { [[ $STATUS == 0 ]]; }
function failed { [[ $STATUS != 0 ]]; }
function uploaded { [[ "$(cat "$WORK/uploaded" 2>/dev/null)" == "$1" ]]; }
function storage_untouched { [[ ! -s "$WORK/calls" ]]; }
function called { grep -q -- "$1" "$WORK/calls"; }
function not_called { ! called "$1"; }

for provider in s3 gcs az; do
  run "$provider" 0 0
  check "$provider: a good dump succeeds" succeeded
  check "$provider: a good dump is uploaded" uploaded dumped

  run "$provider" 1 0
  check "$provider: a failed dump fails the job" failed
  check "$provider: a failed dump leaves the storage alone" storage_untouched

  run "$provider" 0 1
  check "$provider: a failed upload fails the job" failed
done

run s3 0 0
check "s3: old dumps are deleted after a good upload" called "delete-object .*--key old"
check "s3: the last old dump is kept" not_called "--key newer"

run s3 0 1
check "s3: a failed upload deletes no old dumps" not_called delete-object

USE_PG_DUMP=false run s3 0 0
check "s3: pg_dumpall is used without USE_PG_DUMP" uploaded dumped-all

run ftp 0 0
check "an unknown provider fails the job" failed

exit $FAILED
