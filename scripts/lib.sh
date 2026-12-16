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
