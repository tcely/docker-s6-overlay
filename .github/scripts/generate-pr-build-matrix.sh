#!/usr/bin/env bash
set -euo pipefail

# Detects versions changed in a pull request and writes a build matrix to GITHUB_OUTPUT.
# Matches: library/{version}/{.empty,Dockerfile,docker-bake.hcl}

if [ -z "${GITHUB_BASE_REF:-}" ]; then
  GITHUB_BASE_REF='main'
fi

if [ -z "${GITHUB_OUTPUT:-}" ]; then
  GITHUB_OUTPUT='/dev/null'
fi

if [ -z "${RUNNER_TEMP:-}" ]; then
  RUNNER_TEMP='/tmp'
fi

log() {
  printf '[%s] %s\n' "${1}" "${2}" >&2
}

if [ -z "${GITHUB_HEAD_REF:-}" ]; then
  log 'WARN' 'This script must run in a pull request context.'
  exit 1
fi

manifest=$(mktemp "${RUNNER_TEMP}/versions.XXXXXX")
trap 'rm -f "${manifest:?}"' EXIT

log 'INFO' "Comparing HEAD against origin/${GITHUB_BASE_REF}"

changed=$(git diff --name-only --diff-filter=d "origin/${GITHUB_BASE_REF}...HEAD")

while IFS= read -r file; do
  [ -n "${file}" ] || continue
  log 'INFO' "Changed: ${file}"

  case "${file}" in
    library/*/.empty | library/*/Dockerfile | library/*/docker-bake.hcl)
      version=${file#library/}
      version=${version%%/*}
      printf '%s\n' "${version}" >> "${manifest}"
      ;;
  esac
done <<< "${changed}"

matrix=$(sort -u "${manifest}" | jq -Rsc 'split("\n") | map(select(length > 0) | {version: .}) | {include: .}')

count=$(jq '.include | length' <<< "${matrix}")
if [ "${count}" -eq 0 ]; then
  log 'WARN' 'No changed versions found; the matrix is empty.'
fi

log 'INFO' "Matrix: ${matrix}"
printf 'matrix=%s\n' "${matrix}" >> "${GITHUB_OUTPUT}"
