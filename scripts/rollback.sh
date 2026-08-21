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

MODE=${MODE:-traffic}
ROLLBACK_TIMEOUT=${ROLLBACK_TIMEOUT:-600}
[[ $ROLLBACK_TIMEOUT =~ ^[1-9][0-9]*$ ]] || { printf 'ROLLBACK_TIMEOUT must be a positive integer\n' >&2; exit 1; }
case "$MODE" in traffic|services|both) ;; *) printf 'MODE must be traffic, services, or both\n' >&2; exit 1 ;; esac

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

if [[ $MODE == services || $MODE == both ]]; then
  command -v docker >/dev/null 2>&1 || { printf 'Required command not found: docker\n' >&2; exit 1; }
  : "${STACK_NAME:?Set STACK_NAME for service rollback}"
  mapfile -t services < <(docker stack services "$STACK_NAME" --format '{{.Name}}')
  [[ ${#services[@]} -gt 0 ]] || { printf 'No services found for stack %s\n' "$STACK_NAME" >&2; exit 1; }
  for service in "${services[@]}"; do
    docker service update --rollback --detach=true "$service" >/dev/null
  done

  deadline=$((SECONDS + ROLLBACK_TIMEOUT))
  rollback_complete=false
  while (( SECONDS < deadline )); do
    all_ready=true
    while read -r service replicas; do
      [[ -n ${service:-} ]] || continue
      actual=${replicas%%/*}
      desired=${replicas##*/}
      [[ $actual == "$desired" && $desired != 0 ]] || all_ready=false
      state=$(docker service inspect --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}' "$service")
      [[ $state != rollback_paused ]] || { printf 'Rollback paused for %s\n' "$service" >&2; exit 1; }
      [[ $state != rollback_started ]] || all_ready=false
    done < <(docker stack services "$STACK_NAME" --format '{{.Name}} {{.Replicas}}')
    if [[ $all_ready == true ]]; then
      printf 'Service rollback completed for stack %s\n' "$STACK_NAME"
      rollback_complete=true
      break
    fi
    sleep 5
  done
  [[ $rollback_complete == true ]] || { printf 'Service rollback timed out\n' >&2; exit 1; }
fi

if [[ $MODE == traffic || $MODE == both ]]; then
  : "${ROLLBACK_SLOT:?Set ROLLBACK_SLOT to blue or green}"
  case "$ROLLBACK_SLOT" in blue) EXPECTED_CURRENT_SLOT=${EXPECTED_CURRENT_SLOT:-green} ;; green) EXPECTED_CURRENT_SLOT=${EXPECTED_CURRENT_SLOT:-blue} ;; *) printf 'ROLLBACK_SLOT must be blue or green\n' >&2; exit 1 ;; esac
  TARGET_SLOT=$ROLLBACK_SLOT EXPECTED_CURRENT_SLOT=$EXPECTED_CURRENT_SLOT "$SCRIPT_DIR/production-target.sh" switch
fi
