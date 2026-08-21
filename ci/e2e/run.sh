#!/usr/bin/env bash
# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: Official Jenkins (https://www.jenkins.io/doc/book/pipeline/syntax/), Playwright (https://playwright.dev/docs/docker), Docker (https://docs.docker.com/), and AWS (https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html) documentation; AI-assisted drafting with OpenAI Codex.

set -Eeuo pipefail

: "${BASE_URL:?Set BASE_URL}"
: "${EXPECTED_VERSION:?Set EXPECTED_VERSION}"
: "${EXPECTED_COMMIT:?Set EXPECTED_COMMIT}"
: "${PLAYWRIGHT_IMAGE:?Set PLAYWRIGHT_IMAGE to an approved Playwright image}"

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPORT_DIR=$(cd -- "$SCRIPT_DIR/../reports" && pwd)

# The package is installed only in the disposable container, leaving client/package.json untouched.
docker run --rm --init \
  --ipc=host \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  -e BASE_URL="${BASE_URL%/}" \
  -e EXPECTED_VERSION \
  -e EXPECTED_COMMIT \
  -v "$SCRIPT_DIR:/tests:ro" \
  -v "$REPORT_DIR:/reports" \
  -w /tmp \
  "$PLAYWRIGHT_IMAGE" \
  bash -ceu 'mkdir e2e && cp /tests/*.cjs e2e/ && cd e2e && npm install --no-save --package-lock=false --ignore-scripts @playwright/test@1.55.0 >/dev/null && npx playwright test --config=playwright.config.cjs'
