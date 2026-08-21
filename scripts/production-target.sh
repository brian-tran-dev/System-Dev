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

command -v aws >/dev/null 2>&1 || { printf 'Required command not found: aws\n' >&2; exit 1; }

ACTION=${1:-}
: "${AWS_REGION:?Set AWS_REGION}"
: "${LISTENER_ARN:?Set LISTENER_ARN}"
: "${BLUE_TARGET_GROUP_ARN:?Set BLUE_TARGET_GROUP_ARN}"
: "${GREEN_TARGET_GROUP_ARN:?Set GREEN_TARGET_GROUP_ARN}"
: "${TARGET_SLOT:?Set TARGET_SLOT to blue or green}"
: "${TARGET_IDS:?Set TARGET_IDS to comma-separated EC2 instance IDs or IP addresses}"

case "$ACTION" in register|switch|register-and-switch) ;; *) printf 'Usage: %s {register|switch|register-and-switch}\n' "$0" >&2; exit 2 ;; esac
case "$TARGET_SLOT" in blue) target_group=$BLUE_TARGET_GROUP_ARN; target_port=${BLUE_PORT:-8080} ;; green) target_group=$GREEN_TARGET_GROUP_ARN; target_port=${GREEN_PORT:-8081} ;; *) printf 'TARGET_SLOT must be blue or green\n' >&2; exit 1 ;; esac
[[ $target_port =~ ^[1-9][0-9]*$ && $target_port -le 65535 ]] || { printf 'Target port is invalid\n' >&2; exit 1; }

IFS=',' read -r -a target_ids <<< "$TARGET_IDS"
targets=()
for target_id in "${target_ids[@]}"; do
  [[ $target_id =~ ^[A-Za-z0-9._:-]+$ ]] || { printf 'Invalid target ID: %s\n' "$target_id" >&2; exit 1; }
  targets+=("Id=$target_id,Port=$target_port")
done
[[ ${#targets[@]} -gt 0 ]] || { printf 'No targets supplied\n' >&2; exit 1; }

if [[ $ACTION == register || $ACTION == register-and-switch ]]; then
  aws elbv2 register-targets --region "$AWS_REGION" --target-group-arn "$target_group" --targets "${targets[@]}"
fi

aws elbv2 wait target-in-service --region "$AWS_REGION" --target-group-arn "$target_group" --targets "${targets[@]}"

if [[ $ACTION == switch || $ACTION == register-and-switch ]]; then
  action_count=$(aws elbv2 describe-listeners --region "$AWS_REGION" --listener-arns "$LISTENER_ARN" --query 'length(Listeners[0].DefaultActions)' --output text)
  if [[ $action_count != 1 && ${ALLOW_COMPLEX_LISTENER:-false} != true ]]; then
    printf 'Listener has %s default actions; refusing to replace them without ALLOW_COMPLEX_LISTENER=true\n' "$action_count" >&2
    exit 1
  fi
  current_target=$(aws elbv2 describe-listeners --region "$AWS_REGION" --listener-arns "$LISTENER_ARN" --query 'Listeners[0].DefaultActions[?Type==`forward`].TargetGroupArn | [0]' --output text)
  [[ $current_target != None && -n $current_target ]] || { printf 'Listener does not use a simple target-group forward action\n' >&2; exit 1; }
  if [[ $current_target != "$target_group" && -z ${EXPECTED_CURRENT_SLOT:-} && ${ALLOW_UNGUARDED_SWITCH:-false} != true ]]; then
    printf 'Set EXPECTED_CURRENT_SLOT to guard against a concurrent or mistaken cutover\n' >&2
    exit 1
  fi
  if [[ $current_target != "$target_group" && -n ${EXPECTED_CURRENT_SLOT:-} ]]; then
    case "$EXPECTED_CURRENT_SLOT" in blue) expected_current=$BLUE_TARGET_GROUP_ARN ;; green) expected_current=$GREEN_TARGET_GROUP_ARN ;; *) printf 'EXPECTED_CURRENT_SLOT must be blue or green\n' >&2; exit 1 ;; esac
    [[ $current_target == "$expected_current" ]] || { printf 'Listener points to unexpected target group %s\n' "$current_target" >&2; exit 1; }
  fi
  if [[ $current_target == "$target_group" ]]; then
    printf 'Listener already points to %s slot\n' "$TARGET_SLOT"
  else
    aws elbv2 modify-listener --region "$AWS_REGION" --listener-arn "$LISTENER_ARN" --default-actions "Type=forward,TargetGroupArn=$target_group" >/dev/null
    updated_target=$(aws elbv2 describe-listeners --region "$AWS_REGION" --listener-arns "$LISTENER_ARN" --query 'Listeners[0].DefaultActions[?Type==`forward`].TargetGroupArn | [0]' --output text)
    [[ $updated_target == "$target_group" ]] || { printf 'Listener switch verification failed\n' >&2; exit 1; }
    printf 'Production listener switched from %s to %s slot\n' "$current_target" "$TARGET_SLOT"
  fi
fi
