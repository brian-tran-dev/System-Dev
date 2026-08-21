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
: "${BACKEND_IMAGE:?Set BACKEND_IMAGE to an immutable ECR image reference}"
: "${APP_NETWORK_NAME:?Set APP_NETWORK_NAME}"
: "${BACKEND_CONFIG_NAME:?Set BACKEND_CONFIG_NAME}"
: "${DJANGO_SECRET_NAME:?Set DJANGO_SECRET_NAME}"
: "${DATABASE_URL_SECRET_NAME:?Set DATABASE_URL_SECRET_NAME}"

MIGRATION_TIMEOUT=${MIGRATION_TIMEOUT:-600}
[[ $MIGRATION_TIMEOUT =~ ^[1-9][0-9]*$ ]] || { printf 'MIGRATION_TIMEOUT must be a positive integer\n' >&2; exit 1; }

for object in "$APP_NETWORK_NAME"; do docker network inspect "$object" >/dev/null; done
for object in "$BACKEND_CONFIG_NAME"; do docker config inspect "$object" >/dev/null; done
for object in "$DJANGO_SECRET_NAME" "$DATABASE_URL_SECRET_NAME"; do docker secret inspect "$object" >/dev/null; done

service_name="rmit-store-migrate-$(date +%s)-$$"
cleanup() {
  docker service rm "$service_name" >/dev/null 2>&1 || true
}
trap cleanup EXIT

migration_command=$(cat <<'EOF'
while IFS='=' read -r key value; do
  case "$key" in
    ALLOWED_HOSTS|CLIENT_URL|CONN_MAX_AGE|CORS_ALLOWED_ORIGINS|CSRF_TRUSTED_ORIGINS|SECURE_SSL_REDIRECT|SECURE_HSTS_SECONDS|SESSION_COOKIE_SECURE|CSRF_COOKIE_SECURE|USE_S3|AWS_STORAGE_BUCKET_NAME|AWS_S3_REGION_NAME|AWS_S3_QUERYSTRING_AUTH|LOG_LEVEL|TIME_ZONE|EMAIL_BACKEND|EMAIL_HOST|EMAIL_PORT|EMAIL_HOST_USER|EMAIL_USE_TLS|DEFAULT_FROM_EMAIL|STORE_NOTIFICATION_EMAIL)
      export "$key=$value"
      ;;
  esac
done < /run/configs/backend_env
export SECRET_KEY="$(cat /run/secrets/django_secret_key)"
export DATABASE_URL="$(cat /run/secrets/database_url)"
export DJANGO_SETTINGS_MODULE=config.settings.prod
exec python manage.py migrate --noinput
EOF
)

docker service create \
  --name "$service_name" \
  --with-registry-auth \
  --restart-condition none \
  --network "$APP_NETWORK_NAME" \
  --config "source=$BACKEND_CONFIG_NAME,target=/run/configs/backend_env,mode=0444" \
  --secret "source=$DJANGO_SECRET_NAME,target=django_secret_key,mode=0444" \
  --secret "source=$DATABASE_URL_SECRET_NAME,target=database_url,mode=0444" \
  --entrypoint /bin/sh \
  "$BACKEND_IMAGE" -ec "$migration_command" >/dev/null

deadline=$((SECONDS + MIGRATION_TIMEOUT))
while (( SECONDS < deadline )); do
  mapfile -t shutdown_tasks < <(docker service ps --filter desired-state=shutdown --format '{{.ID}}' "$service_name")
  task_id=${shutdown_tasks[0]:-}
  if [[ -n $task_id ]]; then
    task_id=${task_id%%$'\n'*}
    exit_code=$(docker inspect --format '{{if .Status.ContainerStatus}}{{.Status.ContainerStatus.ExitCode}}{{else}}1{{end}}' "$task_id")
    if [[ $exit_code == 0 ]]; then
      printf 'Migration completed successfully with image %s\n' "$BACKEND_IMAGE"
      exit 0
    fi
    docker service logs --raw "$service_name" >&2 || true
    printf 'Migration failed with exit code %s\n' "$exit_code" >&2
    exit "$exit_code"
  fi
  sleep 2
done

docker service logs --raw "$service_name" >&2 || true
printf 'Migration timed out after %s seconds\n' "$MIGRATION_TIMEOUT" >&2
exit 1
