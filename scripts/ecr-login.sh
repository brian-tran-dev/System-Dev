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

for command_name in aws docker; do
  command -v "$command_name" >/dev/null 2>&1 || { printf 'Required command not found: %s\n' "$command_name" >&2; exit 1; }
done

: "${AWS_REGION:?Set AWS_REGION}"
: "${AWS_ACCOUNT_ID:?Set AWS_ACCOUNT_ID}"

ECR_REGISTRY=${ECR_REGISTRY:-${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com}
[[ $ECR_REGISTRY != *$'\n'* && $ECR_REGISTRY != *$'\r'* ]] || { printf 'ECR_REGISTRY must be a single line\n' >&2; exit 1; }

aws ecr get-login-password --region "$AWS_REGION" |
  docker login --username AWS --password-stdin "$ECR_REGISTRY"
