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

require_command() {
  command -v "$1" >/dev/null 2>&1 || { printf 'Required command not found: %s\n' "$1" >&2; exit 1; }
}

require_value() {
  local name=$1
  [[ -n ${!name:-} ]] || { printf 'Required environment variable is empty: %s\n' "$name" >&2; exit 1; }
}

reject_newlines() {
  local name=$1 value=${!1:-}
  [[ $value != *$'\n'* && $value != *$'\r'* ]] || { printf '%s must be a single line\n' "$name" >&2; exit 1; }
}

require_command docker
require_value ENVIRONMENT
require_value SECRET_KEY
require_value DATABASE_URL
require_value ALLOWED_HOSTS
require_value CLIENT_URL

case "$ENVIRONMENT" in
  staging|production) ;;
  *) printf 'ENVIRONMENT must be staging or production\n' >&2; exit 1 ;;
esac

DJANGO_SECRET_NAME=${DJANGO_SECRET_NAME:-rmit-store-${ENVIRONMENT}-django-secret-v1}
DATABASE_URL_SECRET_NAME=${DATABASE_URL_SECRET_NAME:-rmit-store-${ENVIRONMENT}-database-url-v1}
BACKEND_CONFIG_NAME=${BACKEND_CONFIG_NAME:-rmit-store-${ENVIRONMENT}-backend-env-v1}
APP_NETWORK_NAME=${APP_NETWORK_NAME:-rmit-store-${ENVIRONMENT}}
ALLOW_EXISTING=${ALLOW_EXISTING:-false}

for name in SECRET_KEY DATABASE_URL ALLOWED_HOSTS CLIENT_URL CONN_MAX_AGE CORS_ALLOWED_ORIGINS CSRF_TRUSTED_ORIGINS SECURE_SSL_REDIRECT SECURE_HSTS_SECONDS SESSION_COOKIE_SECURE CSRF_COOKIE_SECURE USE_S3 AWS_STORAGE_BUCKET_NAME AWS_S3_REGION_NAME AWS_S3_QUERYSTRING_AUTH LOG_LEVEL TIME_ZONE EMAIL_BACKEND EMAIL_HOST EMAIL_PORT EMAIL_HOST_USER EMAIL_USE_TLS DEFAULT_FROM_EMAIL STORE_NOTIFICATION_EMAIL; do
  reject_newlines "$name"
done

if [[ $(docker info --format '{{.Swarm.LocalNodeState}}') != active || $(docker info --format '{{.Swarm.ControlAvailable}}') != true ]]; then
  printf 'This operation must run on a Docker Swarm manager\n' >&2
  exit 1
fi

if [[ ${USE_S3:-False} =~ ^([Tt][Rr][Uu][Ee]|1|yes|on)$ && -z ${AWS_STORAGE_BUCKET_NAME:-} ]]; then
  printf 'AWS_STORAGE_BUCKET_NAME is required when USE_S3 is true\n' >&2
  exit 1
fi

if [[ $ALLOW_EXISTING != true ]]; then
  for name in "$DJANGO_SECRET_NAME" "$DATABASE_URL_SECRET_NAME"; do
    ! docker secret inspect "$name" >/dev/null 2>&1 || { printf 'Secret %s exists; use a new versioned name or set ALLOW_EXISTING=true\n' "$name" >&2; exit 1; }
  done
  ! docker config inspect "$BACKEND_CONFIG_NAME" >/dev/null 2>&1 || { printf 'Config %s exists; use a new versioned name or set ALLOW_EXISTING=true\n' "$BACKEND_CONFIG_NAME" >&2; exit 1; }
fi

create_secret() {
  local name=$1 value=$2
  if docker secret inspect "$name" >/dev/null 2>&1; then
    [[ $ALLOW_EXISTING == true ]] || { printf 'Secret %s exists; use a new versioned name or set ALLOW_EXISTING=true\n' "$name" >&2; exit 1; }
    printf 'Reusing existing secret %s (content cannot be compared)\n' "$name"
    return
  fi
  printf '%s' "$value" | docker secret create "$name" - >/dev/null
  printf 'Created secret %s\n' "$name"
}

create_secret "$DJANGO_SECRET_NAME" "$SECRET_KEY"
create_secret "$DATABASE_URL_SECRET_NAME" "$DATABASE_URL"

if docker config inspect "$BACKEND_CONFIG_NAME" >/dev/null 2>&1; then
  [[ $ALLOW_EXISTING == true ]] || { printf 'Config %s exists; use a new versioned name or set ALLOW_EXISTING=true\n' "$BACKEND_CONFIG_NAME" >&2; exit 1; }
  printf 'Reusing existing config %s (content cannot be compared)\n' "$BACKEND_CONFIG_NAME"
else
  {
    printf 'ALLOWED_HOSTS=%s\n' "${ALLOWED_HOSTS:-localhost}"
    printf 'CLIENT_URL=%s\n' "${CLIENT_URL:-http://localhost}"
    printf 'CONN_MAX_AGE=%s\n' "${CONN_MAX_AGE:-60}"
    printf 'CORS_ALLOWED_ORIGINS=%s\n' "${CORS_ALLOWED_ORIGINS:-}"
    printf 'CSRF_TRUSTED_ORIGINS=%s\n' "${CSRF_TRUSTED_ORIGINS:-}"
    printf 'SECURE_SSL_REDIRECT=%s\n' "${SECURE_SSL_REDIRECT:-False}"
    printf 'SECURE_HSTS_SECONDS=%s\n' "${SECURE_HSTS_SECONDS:-0}"
    printf 'SESSION_COOKIE_SECURE=%s\n' "${SESSION_COOKIE_SECURE:-True}"
    printf 'CSRF_COOKIE_SECURE=%s\n' "${CSRF_COOKIE_SECURE:-True}"
    printf 'USE_S3=%s\n' "${USE_S3:-False}"
    printf 'AWS_STORAGE_BUCKET_NAME=%s\n' "${AWS_STORAGE_BUCKET_NAME:-}"
    printf 'AWS_S3_REGION_NAME=%s\n' "${AWS_S3_REGION_NAME:-ap-southeast-2}"
    printf 'AWS_S3_QUERYSTRING_AUTH=%s\n' "${AWS_S3_QUERYSTRING_AUTH:-True}"
    printf 'LOG_LEVEL=%s\n' "${LOG_LEVEL:-INFO}"
    printf 'TIME_ZONE=%s\n' "${TIME_ZONE:-Australia/Melbourne}"
    printf 'EMAIL_BACKEND=%s\n' "${EMAIL_BACKEND:-django.core.mail.backends.console.EmailBackend}"
    printf 'EMAIL_HOST=%s\n' "${EMAIL_HOST:-}"
    printf 'EMAIL_PORT=%s\n' "${EMAIL_PORT:-587}"
    printf 'EMAIL_HOST_USER=%s\n' "${EMAIL_HOST_USER:-}"
    printf 'EMAIL_USE_TLS=%s\n' "${EMAIL_USE_TLS:-True}"
    printf 'DEFAULT_FROM_EMAIL=%s\n' "${DEFAULT_FROM_EMAIL:-RMIT Store <no-reply@rmit-store.local>}"
    printf 'STORE_NOTIFICATION_EMAIL=%s\n' "${STORE_NOTIFICATION_EMAIL:-store-admin@rmit-store.local}"
  } | docker config create "$BACKEND_CONFIG_NAME" - >/dev/null
  printf 'Created config %s\n' "$BACKEND_CONFIG_NAME"
fi

if docker network inspect "$APP_NETWORK_NAME" >/dev/null 2>&1; then
  network_driver=$(docker network inspect --format '{{.Driver}}' "$APP_NETWORK_NAME")
  network_scope=$(docker network inspect --format '{{.Scope}}' "$APP_NETWORK_NAME")
  [[ $network_driver == overlay && $network_scope == swarm ]] || { printf 'Network %s is not a Swarm overlay network\n' "$APP_NETWORK_NAME" >&2; exit 1; }
else
  docker network create --driver overlay "$APP_NETWORK_NAME" >/dev/null
  printf 'Created overlay network %s\n' "$APP_NETWORK_NAME"
fi

printf 'Export DJANGO_SECRET_NAME=%q DATABASE_URL_SECRET_NAME=%q BACKEND_CONFIG_NAME=%q APP_NETWORK_NAME=%q\n' \
  "$DJANGO_SECRET_NAME" "$DATABASE_URL_SECRET_NAME" "$BACKEND_CONFIG_NAME" "$APP_NETWORK_NAME"
