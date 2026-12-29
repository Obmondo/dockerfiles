#!/bin/sh
# Applies a tag retention policy to Harbor projects and a garbage collection schedule
# to Harbor, through the Harbor API. Harbor itself deletes the images: retention removes
# them, and garbage collection then frees their disk space.
#
# An image is deleted only when none of these rules keep it:
#   - it has a tag that matches KEEP_TAGS
#   - it is tagged, and was pushed or pulled in the last KEEP_TAGGED_DAYS days
#   - it is one of the KEEP_NEWEST_TAGGED newest tagged images in its repository
#   - it was pushed in the last KEEP_UNTAGGED_DAYS days, tagged or not
#
# Required env vars:
#   HARBOR_URL       Harbor base URL, e.g. http://harbor-core
#   HARBOR_PASSWORD  password of HARBOR_USER
#   PROJECTS         space-separated project names
#
# Optional env vars:
#   HARBOR_USER         a Harbor system administrator (default: admin)
#   DRY_RUN             true: Harbor only logs what it would delete (default: true)
#   KEEP_TAGS           tag pattern (default: versions, latest and main)
#   KEEP_TAGGED_DAYS    (default: 30)
#   KEEP_NEWEST_TAGGED  (default: 10)
#   KEEP_UNTAGGED_DAYS  (default: 7)
#   RETENTION_SCHEDULE  6 fields, the first is seconds and must be 0, UTC (default: daily
#                       at 01:00). Not used with DRY_RUN.
#   GC_SCHEDULE         same format (default: Sunday at 03:00)
set -eu

: "${HARBOR_URL:?HARBOR_URL is required}"
: "${HARBOR_PASSWORD:?HARBOR_PASSWORD is required}"
: "${PROJECTS:?PROJECTS is required (space-separated project names)}"
: "${HARBOR_USER:=admin}"
: "${DRY_RUN:=true}"
: "${KEEP_TAGS:={latest,main,*v[0-9]*.[0-9]*,[0-9]*.[0-9]*\}}"
: "${KEEP_TAGGED_DAYS:=30}"
: "${KEEP_NEWEST_TAGGED:=10}"
: "${KEEP_UNTAGGED_DAYS:=7}"
: "${RETENTION_SCHEDULE:=0 0 1 * * *}"
: "${GC_SCHEDULE:=0 0 3 * * 0}"
export HARBOR_USER HARBOR_PASSWORD

case "$DRY_RUN" in
  true | false) ;;
  *)
    echo "ERROR: DRY_RUN must be true or false, not '$DRY_RUN'" >&2
    exit 1
    ;;
esac

for days in "$KEEP_TAGGED_DAYS" "$KEEP_NEWEST_TAGGED" "$KEEP_UNTAGGED_DAYS"; do
  case "$days" in
    '' | 0* | *[!0-9]*)
      echo "ERROR: the KEEP_* numbers must be 1 or higher, not '$days'" >&2
      exit 1
      ;;
  esac
done

# Reads the credentials from the environment, which keeps them off the argument vector.
api() {
  method=$1
  path=$2
  shift 2
  curl -sS --fail-with-body --max-time 60 \
    --variable %HARBOR_USER --variable %HARBOR_PASSWORD \
    --expand-user '{{HARBOR_USER}}:{{HARBOR_PASSWORD}}' \
    -H 'Content-Type: application/json' \
    -X "$method" "${HARBOR_URL%/}/api/v2.0$path" "$@"
}

get_project() {
  api GET "/projects/$1" -H 'X-Is-Resource-Name: true'
}

# Harbor cannot schedule a retention dry run, so DRY_RUN leaves the policy without a
# schedule and this script starts the dry run.
if [ "$DRY_RUN" = "true" ]; then
  retention_cron=""
else
  retention_cron=$RETENTION_SCHEDULE
fi

retention_policy() {
  jq -n \
    --argjson project_id "$1" \
    --arg cron "$retention_cron" \
    --arg keep_tags "$KEEP_TAGS" \
    --argjson tagged_days "$KEEP_TAGGED_DAYS" \
    --argjson newest "$KEEP_NEWEST_TAGGED" \
    --argjson untagged_days "$KEEP_UNTAGGED_DAYS" '
    def rule($template; $params; $pattern; $untagged): {
      action: "retain",
      template: $template,
      params: $params,
      tag_selectors: [{
        kind: "doublestar", decoration: "matches", pattern: $pattern,
        extras: ({untagged: $untagged} | tojson)
      }],
      scope_selectors: {
        repository: [{kind: "doublestar", decoration: "repoMatches", pattern: "**"}]
      }
    };
    {
      algorithm: "or",
      scope: {level: "project", ref: $project_id},
      trigger: {kind: "Schedule", settings: {cron: $cron}},
      rules: [
        rule("always"; {}; $keep_tags; false),
        rule("nDaysSinceLastPush"; {nDaysSinceLastPush: $tagged_days}; "**"; false),
        rule("nDaysSinceLastPull"; {nDaysSinceLastPull: $tagged_days}; "**"; false),
        rule("latestPushedK"; {latestPushedK: $newest}; "**"; false),
        rule("nDaysSinceLastPush"; {nDaysSinceLastPush: $untagged_days}; "**"; true)
      ]
    }'
}

for project in $PROJECTS; do
  info=$(get_project "$project")
  project_id=$(printf '%s' "$info" | jq -er .project_id)
  retention_id=$(printf '%s' "$info" | jq -r '.metadata.retention_id // empty')
  policy=$(retention_policy "$project_id")

  if [ -n "$retention_id" ]; then
    api PUT "/retentions/$retention_id" -d "$policy"
    echo "$project: updated retention policy $retention_id"
  else
    api POST /retentions -d "$policy"
    info=$(get_project "$project")
    retention_id=$(printf '%s' "$info" | jq -er .metadata.retention_id)
    echo "$project: created retention policy $retention_id"
  fi

  if [ "$DRY_RUN" = "true" ]; then
    api POST "/retentions/$retention_id/executions" -d '{"dry_run":true}'
    echo "$project: started a retention dry run"
  fi
done

# Garbage collection ignores the age of untagged images, so it must not delete them:
# the retention policy already removes the old ones.
gc=$(jq -n --arg cron "$GC_SCHEDULE" --argjson dry_run "$DRY_RUN" '{
  schedule: {type: "Custom", cron: $cron},
  parameters: {delete_untagged: false, dry_run: $dry_run}
}')
api PUT /system/gc/schedule -d "$gc"
echo "set the garbage collection schedule (dry run: $DRY_RUN)"
