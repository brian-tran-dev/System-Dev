#!/usr/bin/env bash
# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: Official Jenkins (https://www.jenkins.io/doc/book/pipeline/syntax/), Playwright (https://playwright.dev/docs/ci), Docker (https://docs.docker.com/engine/swarm/stack-deploy/), and AWS (https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-target-groups.html) documentation; AI-assisted drafting with OpenAI Codex.

set -Eeuo pipefail

for required in AWS_REGION LISTENER_ARN BLUE_TARGET_GROUP_ARN GREEN_TARGET_GROUP_ARN TARGET_IDS BLUE_URL GREEN_URL PRODUCTION_URL FRONTEND_IMAGE BACKEND_IMAGE APP_VERSION GIT_SHA; do
  [[ -n ${!required:-} ]] || { printf 'Required environment variable is empty: %s\n' "$required" >&2; exit 1; }
done

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PROJECT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)
active_target=$(aws elbv2 describe-listeners --region "$AWS_REGION" --listener-arns "$LISTENER_ARN" --query 'Listeners[0].DefaultActions[?Type==`forward`].TargetGroupArn | [0]' --output text)

case "$active_target" in
  "$BLUE_TARGET_GROUP_ARN") active_slot=blue; target_slot=green; candidate_url=$GREEN_URL ;;
  "$GREEN_TARGET_GROUP_ARN") active_slot=green; target_slot=blue; candidate_url=$BLUE_URL ;;
  *) printf 'Listener points to an unknown target group: %s\n' "$active_target" >&2; exit 1 ;;
esac

stack_name="rmit-store-production-$target_slot"
deployment_started=false

rollback_on_error() {
  status=$?
  trap - ERR
  current_target=$(aws elbv2 describe-listeners --region "$AWS_REGION" --listener-arns "$LISTENER_ARN" --query 'Listeners[0].DefaultActions[?Type==`forward`].TargetGroupArn | [0]' --output text 2>/dev/null || true)
  if [[ $current_target == "$BLUE_TARGET_GROUP_ARN" && $active_slot == green ]] ||
     [[ $current_target == "$GREEN_TARGET_GROUP_ARN" && $active_slot == blue ]]; then
    printf 'Failure occurred after cutover; restoring traffic to %s.\n' "$active_slot" >&2
    MODE=traffic ROLLBACK_SLOT="$active_slot" "$PROJECT_DIR/scripts/rollback.sh" || true
  elif [[ $deployment_started == true ]]; then
    printf 'Failure occurred before cutover; rolling back candidate stack %s.\n' "$stack_name" >&2
    MODE=services STACK_NAME="$stack_name" "$PROJECT_DIR/scripts/rollback.sh" || true
  fi
  exit "$status"
}
trap rollback_on_error ERR

APP_NETWORK_NAME=rmit-store-production \
  BACKEND_CONFIG_NAME=rmit-store-production-backend-env-v1 \
  DJANGO_SECRET_NAME=rmit-store-production-django-secret-v1 \
  DATABASE_URL_SECRET_NAME=rmit-store-production-database-url-v1 \
  "$PROJECT_DIR/scripts/run-migrations.sh"

deployment_started=true
ENVIRONMENT=production DEPLOY_SLOT="$target_slot" STACK_NAME="$stack_name" \
  FRONTEND_IMAGE="$FRONTEND_IMAGE" BACKEND_IMAGE="$BACKEND_IMAGE" \
  APP_VERSION="$APP_VERSION" GIT_COMMIT="$GIT_SHA" \
  "$PROJECT_DIR/scripts/deploy-stack.sh"

BASE_URL="$candidate_url" EXPECTED_VERSION="$APP_VERSION" EXPECTED_COMMIT="$GIT_SHA" \
  "$PROJECT_DIR/scripts/smoke-check.sh"

TARGET_SLOT="$target_slot" EXPECTED_CURRENT_SLOT="$active_slot" \
  "$PROJECT_DIR/scripts/production-target.sh" register-and-switch

BASE_URL="$PRODUCTION_URL" EXPECTED_VERSION="$APP_VERSION" EXPECTED_COMMIT="$GIT_SHA" \
  "$PROJECT_DIR/scripts/smoke-check.sh"

trap - ERR
printf 'Production release %s is live on the %s slot.\n' "$APP_VERSION" "$target_slot"
