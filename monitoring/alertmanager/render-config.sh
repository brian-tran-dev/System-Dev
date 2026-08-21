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

: "${SMTP_SMARTHOST:?SMTP_SMARTHOST is required}"
: "${SMTP_FROM:?SMTP_FROM is required}"
: "${SMTP_AUTH_USERNAME:?SMTP_AUTH_USERNAME is required}"
: "${SMTP_AUTH_PASSWORD:?SMTP_AUTH_PASSWORD is required}"
: "${ALERT_EMAIL_TO:?ALERT_EMAIL_TO is required}"

SMTP_REQUIRE_TLS=${SMTP_REQUIRE_TLS:-true}
case "$SMTP_REQUIRE_TLS" in
  true|false) ;;
  *)
    printf '%s\n' "SMTP_REQUIRE_TLS must be true or false" >&2
    exit 1
    ;;
esac

yaml_escape() {
  case "$1" in
    *"
"*)
      printf '%s\n' "Alertmanager environment values must not contain newlines" >&2
      exit 1
      ;;
  esac
  printf '%s' "$1" | sed 's/[\\&|\"]/\\&/g'
}

sed \
  -e "s|__SMTP_SMARTHOST__|$(yaml_escape "$SMTP_SMARTHOST")|g" \
  -e "s|__SMTP_FROM__|$(yaml_escape "$SMTP_FROM")|g" \
  -e "s|__SMTP_AUTH_USERNAME__|$(yaml_escape "$SMTP_AUTH_USERNAME")|g" \
  -e "s|__SMTP_AUTH_PASSWORD__|$(yaml_escape "$SMTP_AUTH_PASSWORD")|g" \
  -e "s|__SMTP_REQUIRE_TLS__|$SMTP_REQUIRE_TLS|g" \
  -e "s|__ALERT_EMAIL_TO__|$(yaml_escape "$ALERT_EMAIL_TO")|g" \
  /etc/alertmanager/alertmanager.yml.tmpl > /tmp/alertmanager.yml

exec /bin/alertmanager \
  --config.file=/tmp/alertmanager.yml \
  --storage.path=/alertmanager
