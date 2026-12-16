#!/usr/bin/env bash
# Deploy one pull request into its own namespace with Helm and wait until healthy.
# All configuration comes from environment variables (set by the composite action).
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"

: "${PR_NUMBER:?}" "${DOMAIN:?}" "${IMAGE_REPO:?}" "${IMAGE_TAG:?}" "${CHART:?}"
NAME="${NAME:-app}"
NS_PREFIX="${NS_PREFIX-preview-}"
HOST_TEMPLATE="${HOST_TEMPLATE:-}"; [ -n "$HOST_TEMPLATE" ] || HOST_TEMPLATE='pr-{pr}.{domain}'
TIMEOUT="${TIMEOUT:-5m}"
PROBE="${PROBE:-true}"
PROBE_TIMEOUT="${PROBE_TIMEOUT:-180}"
HEALTH_PATH="${HEALTH_PATH:-/healthz}"
POD_SECURITY="${POD_SECURITY:-baseline}"
RELEASE="${RELEASE:-preview}"
kpe_require_pr "$PR_NUMBER" || exit 1

NAMESPACE="$(kpe_namespace "$NS_PREFIX" "$NAME" "$PR_NUMBER")"
HOST="$(kpe_host "$HOST_TEMPLATE" "$PR_NUMBER" "$(kpe_sanitize "$NAME")" "$DOMAIN")"
SCHEME=http; [ "${TLS_ENABLED:-false}" = "true" ] && SCHEME=https
URL="${SCHEME}://${HOST}/"
now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

kpe_set_output namespace "$NAMESPACE"
kpe_set_output url "$URL"
echo "namespace=$NAMESPACE host=$HOST"
kpe_dns_warning "$HOST"

repo_label="$(kpe_sanitize "${REPO:-unknown}")"
repo_label="${repo_label:0:63}"; repo_label="${repo_label%-}"

kpe_group "Namespace $NAMESPACE"
{
  cat <<YAML
apiVersion: v1
kind: Namespace
metadata:
  name: $NAMESPACE
  labels:
    kpe.dev/managed: "true"
    kpe.dev/pr: "$PR_NUMBER"
    kpe.dev/repo: "$repo_label"
    pod-security.kubernetes.io/enforce: "$POD_SECURITY"
  annotations:
    kpe.dev/last-deployed: "$now"
    kpe.dev/url: "$URL"
YAML
  if [ -n "${TTL_HOURS:-}" ]; then printf '    kpe.dev/ttl-hours: "%s"\n' "$TTL_HOURS"; fi
} | kubectl apply -f - || { kpe_set_output status failed; exit 1; }
kpe_endgroup

rollback_flag="$(kpe_helm_rollback_flag "$(helm version --short 2>/dev/null)")"
args=(upgrade --install "$RELEASE" "$CHART" --namespace "$NAMESPACE"
  "$rollback_flag" --wait --timeout "$TIMEOUT"
  --set-string "preview.pr=$PR_NUMBER" --set-string "preview.sha=${SHA:-}" --set-string "preview.repo=${REPO:-}"
  --set-string "image.repository=$IMAGE_REPO" --set-string "image.tag=$IMAGE_TAG"
  --set-string "ingress.host=$HOST" --set-string "ingress.className=${INGRESS_CLASS:-nginx}"
  --set "ingress.tls.enabled=${TLS_ENABLED:-false}"
  --set "postgres.enabled=${POSTGRES:-false}")
[ -n "${CLUSTER_ISSUER:-}" ] && args+=(--set-string "ingress.tls.clusterIssuer=$CLUSTER_ISSUER")
[ -n "${VALUES_FILE:-}" ] && args+=(-f "$VALUES_FILE")
# EXTRA_SET: one "key=value" per line, passed to --set
while IFS= read -r line; do
  [ -n "$line" ] && args+=(--set "$line")
done <<< "${EXTRA_SET:-}"

diagnostics() {
  echo "---- diagnostics for $NAMESPACE ----"
  kubectl -n "$NAMESPACE" get all,ingress,networkpolicy,resourcequota 2>&1 | head -60
  kubectl -n "$NAMESPACE" describe pods 2>&1 | tail -60
  kubectl -n "$NAMESPACE" get events --sort-by=.lastTimestamp 2>&1 | tail -25
}

kpe_group "helm upgrade --install"
if ! helm "${args[@]}"; then
  kpe_endgroup
  kpe_set_output status failed
  kpe_set_output details "helm did not become ready within $TIMEOUT (rolled back)"
  diagnostics
  exit 1
fi
kpe_endgroup

if [ "$PROBE" = "true" ]; then
  kpe_group "Probe $URL"
  curl_args=(-fsS -o /dev/null --max-time 5)
  [ -n "${PROBE_RESOLVE:-}" ] && curl_args+=(--resolve "${HOST}:80:${PROBE_RESOLVE}" --resolve "${HOST}:443:${PROBE_RESOLVE}")
  [ "${PROBE_INSECURE:-false}" = "true" ] && curl_args+=(-k)
  deadline=$((SECONDS + PROBE_TIMEOUT)); ok=0
  while [ "$SECONDS" -lt "$deadline" ]; do
    if curl "${curl_args[@]}" "${SCHEME}://${HOST}${HEALTH_PATH}"; then ok=1; break; fi
    sleep 5
  done
  kpe_endgroup
  if [ "$ok" != 1 ]; then
    kpe_set_output status failed
    kpe_set_output details "pods are ready but ${URL} did not answer within ${PROBE_TIMEOUT}s (check DNS wildcard, ingress controller, TLS)"
    diagnostics
    exit 1
  fi
fi

kpe_set_output status success
echo "Preview ready: $URL"
