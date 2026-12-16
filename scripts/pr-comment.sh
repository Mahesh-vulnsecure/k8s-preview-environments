#!/usr/bin/env bash
# Create or update the single preview comment on a pull request.
# Env: GH_TOKEN REPO PR_NUMBER STATUS(success|failed|removed|deploying) URL NAMESPACE SHA RUN_URL DETAILS
set -euo pipefail
: "${GH_TOKEN:?}" "${REPO:?}" "${PR_NUMBER:?}" "${STATUS:?}"
marker='<!-- k8s-preview-environments -->'
sha7="${SHA:0:7}"

case "$STATUS" in
  success)   head="### :rocket: Preview environment ready" ;;
  failed)    head="### :x: Preview environment failed" ;;
  removed)   head="### :wastebasket: Preview environment removed" ;;
  *)         head="### :hourglass_flowing_sand: Preview environment deploying" ;;
esac

body="$marker
$head
"
if [ "$STATUS" = success ]; then
  body+="
| | |
|---|---|
| **URL** | ${URL} |
| **Commit** | \`${sha7}\` |
| **Namespace** | \`${NAMESPACE:-}\` |
| **Updated** | $(date -u +'%Y-%m-%d %H:%M UTC') |
"
elif [ "$STATUS" = removed ]; then
  body+="
Namespace \`${NAMESPACE:-}\` was deleted. Pushing to this PR again (or reopening it) creates a new one.
"
else
  body+="
Commit \`${sha7}\`${DETAILS:+ — ${DETAILS}}
"
fi
[ -n "${RUN_URL:-}" ] && body+="
[Workflow run](${RUN_URL})"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  printf '%s\n' "$body" >> "$GITHUB_STEP_SUMMARY"
fi

id="$(gh api --paginate "repos/${REPO}/issues/${PR_NUMBER}/comments" \
  --jq ".[] | select(.body | startswith(\"${marker}\")) | .id" | head -n1 || true)"

if [ -n "$id" ]; then
  gh api -X PATCH "repos/${REPO}/issues/comments/${id}" -f body="$body" > /dev/null
  echo "Updated comment $id"
else
  gh api -X POST "repos/${REPO}/issues/${PR_NUMBER}/comments" -f body="$body" > /dev/null
  echo "Created comment"
fi
