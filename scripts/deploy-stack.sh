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

command -v docker >/dev/null 2>&1 || { printf 'Required command not found: docker\n' >&2; exit 1; }
: "${ENVIRONMENT:?Set ENVIRONMENT to staging or production}"
: "${FRONTEND_IMAGE:?Set FRONTEND_IMAGE to an immutable ECR image reference}"
: "${BACKEND_IMAGE:?Set BACKEND_IMAGE to an immutable ECR image reference}"
: "${APP_VERSION:?Set APP_VERSION}"
: "${GIT_COMMIT:?Set GIT_COMMIT}"

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PROJECT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)
WAIT_TIMEOUT=${WAIT_TIMEOUT:-600}
WAIT_INTERVAL=${WAIT_INTERVAL:-5}
DJANGO_SECRET_NAME=${DJANGO_SECRET_NAME:-rmit-store-${ENVIRONMENT}-django-secret-v1}
DATABASE_URL_SECRET_NAME=${DATABASE_URL_SECRET_NAME:-rmit-store-${ENVIRONMENT}-database-url-v1}
BACKEND_CONFIG_NAME=${BACKEND_CONFIG_NAME:-rmit-store-${ENVIRONMENT}-backend-env-v1}
APP_NETWORK_NAME=${APP_NETWORK_NAME:-rmit-store-${ENVIRONMENT}}

[[ $WAIT_TIMEOUT =~ ^[1-9][0-9]*$ && $WAIT_INTERVAL =~ ^[1-9][0-9]*$ ]] || { printf 'Wait values must be positive integers\n' >&2; exit 1; }

case "$ENVIRONMENT" in
  staging)
    DEPLOY_SLOT=staging
    STACK_NAME=${STACK_NAME:-rmit-store-staging}
    FRONTEND_PORT=${FRONTEND_PORT:-8080}
    stack_file="$PROJECT_DIR/deploy/staging-stack.yml"
    ;;
  production)
    : "${DEPLOY_SLOT:?Set DEPLOY_SLOT to blue or green}"
    case "$DEPLOY_SLOT" in blue|green) ;; *) printf 'DEPLOY_SLOT must be blue or green\n' >&2; exit 1 ;; esac
    STACK_NAME=${STACK_NAME:-rmit-store-production-${DEPLOY_SLOT}}
    if [[ $DEPLOY_SLOT == blue ]]; then FRONTEND_PORT=${FRONTEND_PORT:-8080}; else FRONTEND_PORT=${FRONTEND_PORT:-8081}; fi
    stack_file="$PROJECT_DIR/deploy/production-stack.yml"
    ;;
  *) printf 'ENVIRONMENT must be staging or production\n' >&2; exit 1 ;;
esac

[[ $FRONTEND_PORT =~ ^[1-9][0-9]*$ && $FRONTEND_PORT -le 65535 ]] || { printf 'FRONTEND_PORT must be between 1 and 65535\n' >&2; exit 1; }

export DEPLOY_SLOT STACK_NAME FRONTEND_PORT DJANGO_SECRET_NAME DATABASE_URL_SECRET_NAME BACKEND_CONFIG_NAME APP_NETWORK_NAME

docker stack config --compose-file "$stack_file" >/dev/null
docker stack deploy --with-registry-auth --prune --compose-file "$stack_file" "$STACK_NAME"

deadline=$((SECONDS + WAIT_TIMEOUT))
while (( SECONDS < deadline )); do
  services=$(docker stack services "$STACK_NAME" --format '{{.Name}} {{.Replicas}}')
  all_ready=true
  service_count=0
  while read -r service replicas; do
    [[ -n ${service:-} ]] || continue
    ((service_count += 1))
    actual=${replicas%%/*}
    desired=${replicas##*/}
    [[ $actual == "$desired" && $desired != 0 ]] || all_ready=false
    update_state=$(docker service inspect --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}' "$service")
    case "$update_state" in paused|rollback_paused) printf 'Service update paused: %s\n' "$service" >&2; exit 1 ;; esac
    case "$update_state" in updating|rollback_started) all_ready=false ;; esac
  done <<< "$services"
  if [[ $service_count -gt 0 && $all_ready == true ]]; then
    printf 'Stack %s is ready at version %s (%s)\n' "$STACK_NAME" "$APP_VERSION" "$GIT_COMMIT"
    exit 0
  fi
  sleep "$WAIT_INTERVAL"
done

docker stack services "$STACK_NAME" >&2 || true
printf 'Stack %s did not become ready within %s seconds\n' "$STACK_NAME" "$WAIT_TIMEOUT" >&2
exit 1
