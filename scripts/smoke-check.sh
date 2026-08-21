#!/usr/bin/env bash
# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: Official Docker and AWS documentation; AI-assisted drafting with OpenAI Codex.

set -Eeuo pipefail

for command_name in curl jq; do
  command -v "$command_name" >/dev/null 2>&1 || { printf 'Required command not found: %s\n' "$command_name" >&2; exit 1; }
done

: "${BASE_URL:?Set BASE_URL, for example https://staging.example.com}"
: "${EXPECTED_VERSION:?Set EXPECTED_VERSION}"

EXPECTED_COMMIT=${EXPECTED_COMMIT:-}
SMOKE_RETRIES=${SMOKE_RETRIES:-12}
SMOKE_DELAY=${SMOKE_DELAY:-5}
[[ $SMOKE_RETRIES =~ ^[1-9][0-9]*$ && $SMOKE_DELAY =~ ^[1-9][0-9]*$ ]] || { printf 'Retry values must be positive integers\n' >&2; exit 1; }
BASE_URL=${BASE_URL%/}

response_file=$(mktemp)
cleanup() { rm -f "$response_file"; }
trap cleanup EXIT

for ((attempt = 1; attempt <= SMOKE_RETRIES; attempt++)); do
  if curl --fail --silent --show-error --location --max-time 10 "$BASE_URL/readyz/" >/dev/null &&
     curl --fail --silent --show-error --location --max-time 10 "$BASE_URL/api/version/" --output "$response_file"; then
    actual_version=$(jq -er '.version | strings' "$response_file")
    actual_commit=$(jq -er '.commit | strings' "$response_file")
    if [[ $actual_version == "$EXPECTED_VERSION" && ( -z $EXPECTED_COMMIT || $actual_commit == "$EXPECTED_COMMIT" ) ]]; then
      printf 'Smoke check passed: exact version %s, commit %s\n' "$actual_version" "$actual_commit"
      exit 0
    fi
    printf 'Attempt %s returned version %s, commit %s; expected %s%s\n' "$attempt" "$actual_version" "$actual_commit" "$EXPECTED_VERSION" "${EXPECTED_COMMIT:+/$EXPECTED_COMMIT}" >&2
  fi
  (( attempt < SMOKE_RETRIES )) && sleep "$SMOKE_DELAY"
done

printf 'Smoke check failed for %s\n' "$BASE_URL" >&2
exit 1
