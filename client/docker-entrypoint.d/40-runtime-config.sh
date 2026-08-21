#!/bin/sh
# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: RMIT Store repository documentation and official tool documentation; AI-assisted drafting with OpenAI Codex.

set -eu

export API_BASE_URL="${API_BASE_URL:-/api}"
export STORE_NAME="${STORE_NAME:-RMIT Store}"

envsubst '${API_BASE_URL} ${STORE_NAME}' > /usr/share/nginx/html/config.js <<'EOF'
window.__APP_CONFIG__ = {
  API_BASE_URL: '${API_BASE_URL}',
  STORE_NAME: '${STORE_NAME}'
}
EOF
