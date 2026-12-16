#!/usr/bin/env bash
# Delete the namespace of one pull request. Idempotent.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
: "${PR_NUMBER:?}"
NAME="${NAME:-app}"; NS_PREFIX="${NS_PREFIX-preview-}"
kpe_require_pr "$PR_NUMBER" || exit 1
NAMESPACE="$(kpe_namespace "$NS_PREFIX" "$NAME" "$PR_NUMBER")"
kpe_set_output namespace "$NAMESPACE"

if ! out="$(kubectl get namespace "$NAMESPACE" -o jsonpath='{.metadata.labels.kpe\.dev/managed}' 2>&1)"; then
  case "$out" in
    *NotFound*) echo "Namespace $NAMESPACE does not exist; nothing to do."; kpe_set_output status removed; exit 0 ;;
    *) echo "::error::kubectl failed: $out" >&2; kpe_set_output status failed; exit 1 ;;
  esac
fi
if [ "$out" != "true" ]; then
  echo "::error::Refusing to delete $NAMESPACE: it lacks the label kpe.dev/managed=true" >&2
  kpe_set_output status failed
  exit 1
fi
kubectl delete namespace "$NAMESPACE" --wait=true --timeout=180s || { kpe_set_output status failed; exit 1; }
kpe_set_output status removed
echo "Deleted $NAMESPACE"
