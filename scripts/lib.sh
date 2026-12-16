#!/usr/bin/env bash
# Shared helpers. Sourced by the other scripts; never executed directly.

kpe_sanitize() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9-]/-/g' -e 's/--*/-/g' -e 's/^-//' -e 's/-$//'
}

kpe_require_pr() {
  case "${1:-}" in
    '' | *[!0-9]*) echo "::error::pr-number must be a positive integer, got '${1:-}'" >&2; return 1 ;;
  esac
}

# kpe_namespace <prefix> <name> <pr>  ->  <prefix><name>-pr-<pr>, max 63 chars
kpe_namespace() {
  local prefix name pr suffix max
  prefix="$(kpe_sanitize "$1")"; [ -n "$prefix" ] && prefix="${prefix}-"
  name="$(kpe_sanitize "$2")"
  pr="$3"
  suffix="-pr-${pr}"
  max=$((63 - ${#prefix} - ${#suffix}))
  name="${name:0:$max}"
  name="${name%-}"
  printf '%s%s%s' "$prefix" "$name" "$suffix"
}

# kpe_host <template> <pr> <name> <domain>   placeholders: {pr} {name} {domain}
kpe_host() {
  local h="$1"
  h="${h//\{pr\}/$2}"
  h="${h//\{name\}/$3}"
  h="${h//\{domain\}/$4}"
  printf '%s' "$h"
}

# Lines in GitHub Actions log
kpe_group() { echo "::group::$*"; }
kpe_endgroup() { echo "::endgroup::"; }

kpe_set_output() { # key value
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf '%s=%s\n' "$1" "$2" >> "$GITHUB_OUTPUT"
  fi
}

# kpe_dns_warning <host>: prints a warning if the host is a dotted IP under a wildcard-IP DNS service
# (nip.io, sslip.io). Those services read the first four numeric labels, so "pr-101.1.2.3.4.nip.io"
# resolves to 101.1.2.3, not 1.2.3.4. The dashed form "pr-101.1-2-3-4.nip.io" works. Found on LKE.
kpe_dns_warning() {
  if printf '%s' "$1" | grep -Eq '(^|[.-])[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+\.(nip\.io|sslip\.io)$'; then
    echo "::warning::$1 will not resolve to the IP you expect: nip.io/sslip.io take the first four numbers. Use a dashed IP as the domain, e.g. 1-2-3-4.nip.io."
  fi
}

# kpe_helm_rollback_flag "<helm version --short>": Helm 4 deprecates --atomic in favour of --rollback-on-failure
# (seen on the LKE run with Helm v4.3.3); Helm 3 only knows --atomic.
kpe_helm_rollback_flag() {
  case "$1" in v[0-3].*) echo --atomic ;; *) echo --rollback-on-failure ;; esac
}
