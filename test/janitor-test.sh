#!/usr/bin/env bash
# Offline unit test for the janitor's decision logic (no cluster needed).
set -euo pipefail
cd "$(dirname "$0")/.."
f="$(mktemp)"; trap 'rm -f "$f"' EXIT
now=$(date -u -d '2026-01-10T00:00:00Z' +%s)
cat > "$f" <<'L'
preview-a-pr-1|2026-01-09T00:00:00Z|||2026-01-01T00:00:00Z
preview-a-pr-2|2026-01-01T00:00:00Z|||2026-01-01T00:00:00Z
preview-a-pr-3|2026-01-01T00:00:00Z||true|2026-01-01T00:00:00Z
preview-a-pr-4||48||2026-01-05T00:00:00Z
preview-a-pr-5|2026-01-09T22:00:00Z|3||2026-01-01T00:00:00Z
kube-system|2025-01-01T00:00:00Z|||2025-01-01T00:00:00Z
L
out="$(KPE_LIST_FILE="$f" KPE_NOW_EPOCH=$now TTL_HOURS=72 DRY_RUN=true scripts/janitor.sh)"
echo "$out"
check() { grep -E "$1" <<<"$out" >/dev/null || { echo "FAIL: expected /$1/"; exit 1; }; }
check 'preview-a-pr-1 .*keep \(within TTL\)'
check 'preview-a-pr-2 .*would delete'
check 'preview-a-pr-3 .*keep \(kpe.dev/keep=true\)'
check 'preview-a-pr-4 .*would delete'
check 'preview-a-pr-5 .*keep \(within TTL\)'
check 'skip protected namespace kube-system'
check 'Result: 2 would be deleted, 3 kept, 0 failed'
echo "janitor unit test OK"
