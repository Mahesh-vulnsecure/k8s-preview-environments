#!/usr/bin/env bash
# Delete preview namespaces that have been idle longer than a TTL.
#
# A namespace is a candidate only if it has the label kpe.dev/managed=true.
# Idle time = now - annotation kpe.dev/last-deployed (falls back to creation time).
# Per-namespace overrides: annotation kpe.dev/ttl-hours=<n>, annotation kpe.dev/keep=true.
#
# Env: TTL_HOURS (default 72, decimals ok, 0 = everything) DRY_RUN (default true)
#      KPE_LIST_FILE (tests only: read "name|last|ttl|keep|created" lines instead of kubectl)
#      KPE_NOW_EPOCH (tests only)
set -uo pipefail
TTL_HOURS="${TTL_HOURS:-72}"
DRY_RUN="${DRY_RUN:-true}"
now="${KPE_NOW_EPOCH:-$(date -u +%s)}"

case "$TTL_HOURS" in '' | *[!0-9.]*) echo "::error::TTL_HOURS must be a number" >&2; exit 1 ;; esac
case "$DRY_RUN" in true | false) ;; *) echo "::error::DRY_RUN must be true or false" >&2; exit 1 ;; esac

list() {
  if [ -n "${KPE_LIST_FILE:-}" ]; then cat "$KPE_LIST_FILE"; return; fi
  kubectl get namespaces -l kpe.dev/managed=true -o \
    jsonpath='{range .items[*]}{.metadata.name}|{.metadata.annotations.kpe\.dev/last-deployed}|{.metadata.annotations.kpe\.dev/ttl-hours}|{.metadata.annotations.kpe\.dev/keep}|{.metadata.creationTimestamp}{"\n"}{end}'
}

mode="DELETE"; [ "$DRY_RUN" = true ] && mode="DRY-RUN (nothing will be deleted)"
echo "Janitor: default TTL ${TTL_HOURS}h, mode: $mode"
printf '%-40s %10s %8s  %s\n' NAMESPACE IDLE_H TTL_H ACTION

deleted=0; kept=0; failed=0
summary=""
while IFS='|' read -r name last ttl keep created; do
  [ -n "$name" ] || continue
  case "$name" in kube-* | default | ingress-nginx | cert-manager) echo "skip protected namespace $name"; continue ;; esac
  ref="${last:-$created}"
  if ! ts="$(date -u -d "$ref" +%s 2>/dev/null)"; then
    printf '%-40s %10s %8s  %s\n' "$name" '?' '?' "skip (unparseable timestamp '$ref')"; kept=$((kept+1)); continue
  fi
  eff="${ttl:-$TTL_HOURS}"
  case "$eff" in '' | *[!0-9.]*) eff="$TTL_HOURS" ;; esac
  idle=$((now - ts))
  limit="$(awk -v t="$eff" 'BEGIN{printf "%d", t*3600}')"
  idle_h="$(awk -v s="$idle" 'BEGIN{printf "%.1f", s/3600}')"
  if [ "$keep" = true ]; then action="keep (kpe.dev/keep=true)"; kept=$((kept+1))
  elif [ "$idle" -ge "$limit" ]; then
    if [ "$DRY_RUN" = true ]; then action="would delete"; deleted=$((deleted+1))
    elif kubectl delete namespace "$name" --wait=true --timeout=180s >/dev/null; then action="deleted"; deleted=$((deleted+1))
    else action="DELETE FAILED"; failed=$((failed+1)); fi
  else action="keep (within TTL)"; kept=$((kept+1)); fi
  printf '%-40s %10s %8s  %s\n' "$name" "$idle_h" "$eff" "$action"
  summary+="| \`$name\` | $idle_h | $eff | $action |"$'\n'
done < <(list)

echo "Result: ${deleted} $( [ "$DRY_RUN" = true ] && echo 'would be deleted' || echo deleted ), ${kept} kept, ${failed} failed"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Preview janitor ($mode)"
    echo "| Namespace | Idle (h) | TTL (h) | Action |"; echo "|---|---|---|---|"
    printf '%s' "$summary"
  } >> "$GITHUB_STEP_SUMMARY"
fi
[ "$failed" -eq 0 ]
