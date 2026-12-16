#!/usr/bin/env bash
# Offline unit tests for scripts/lib.sh helpers (no cluster needed).
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/lib.sh
. scripts/lib.sh
fail() { echo "FAIL: $*"; exit 1; }
[ "$(kpe_namespace preview- sample 101)" = preview-sample-pr-101 ] || fail namespace
[ "$(kpe_host 'pr-{pr}.{domain}' 101 sample 1-2-3-4.nip.io)" = pr-101.1-2-3-4.nip.io ] || fail host
# Wildcard-IP DNS trap seen on LKE: dotted IP after a numeric label is read as a different IP.
[ -n "$(kpe_dns_warning pr-101.172.105.50.157.nip.io)" ] || fail "no warning for dotted nip.io"
[ -n "$(kpe_dns_warning pr-7.10.0.0.1.sslip.io)" ] || fail "no warning for dotted sslip.io"
[ -z "$(kpe_dns_warning pr-101.172-105-50-157.nip.io)" ] || fail "warning for dashed nip.io"
[ -z "$(kpe_dns_warning pr-101.preview.example.com)" ] || fail "warning for normal domain"
[ "$(kpe_helm_rollback_flag v3.16.2+g13654a5)" = --atomic ] || fail "helm 3 flag"
[ "$(kpe_helm_rollback_flag v4.3.3+gcd79a89)" = --rollback-on-failure ] || fail "helm 4 flag"
echo "lib unit test OK"
