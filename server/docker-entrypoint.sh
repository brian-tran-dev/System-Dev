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

python manage.py collectstatic --noinput
exec "$@"
