#!/bin/bash
# Entry point of the Claude Code sandbox: the firewall first, or nothing runs.
set -uo pipefail
# shellcheck disable=SC2086 # one argument per domain
if ! sudo /usr/local/bin/init-firewall.sh ${EXTRA_ALLOWED_DOMAINS:-} >/tmp/firewall.log 2>&1; then
  cat /tmp/firewall.log
  echo "Firewall setup failed; refusing to start." >&2
  exit 1
fi
exec "$@"
