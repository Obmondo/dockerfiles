#!/bin/sh
# cron starts its jobs with an empty environment, so a REPOSRC set on the
# container never reaches snapshot_repo. Without it snapshot_repo fell back to
# /var/cache/packagesign, the snapshot path matched the live mirror path and the
# weekly run emptied the live mirrors. Write REPOSRC into the crontab itself.
set -eu

: "${REPOSRC:?REPOSRC must be set to the packagesign base dir}"

if [ ! -d "${REPOSRC}" ]; then
  echo "REPOSRC ${REPOSRC} is not a directory, is the volume mounted?" >&2
  exit 1
fi

printf 'REPOSRC=%s\n0 10 * * 0 /usr/local/bin/snapshot_repo >> /var/log/snapshot_repo.log 2>&1\n' "${REPOSRC}" | crontab -

exec cron -f
