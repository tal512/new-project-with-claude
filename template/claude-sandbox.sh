#!/bin/bash
# Claude Code in a sandbox: a container that sees only this folder and reaches only
# Anthropic and the npm registry (docker/init-firewall.sh).
#   ./claude-sandbox.sh            -> claude (normal permission prompts)
#   ./claude-sandbox.sh --yolo     -> claude --dangerously-skip-permissions
#   ./claude-sandbox.sh bash       -> a shell in the sandbox (or any other command)
#   ./claude-sandbox.sh --rebuild  -> rebuild the image from scratch first (e.g. to update Claude Code)
# More domains: EXTRA_ALLOWED_DOMAINS="pypi.org files.pythonhosted.org" ./claude-sandbox.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# Only compose.yaml: an override file (which code in the sandbox could write) is never loaded.
COMPOSE=(docker compose -f compose.yaml --profile sandbox)

# Files that would make code from the sandbox run on the host, and that the read-only mounts
# can't cover because they don't exist yet:
#   .git/commondir: git takes its config, hooks included, from the folder named there;
#   compose override files: a plain `docker compose` loads them (and could mount anything);
#   .devcontainer.json, .vscode/: read by VS Code when it opens the folder.
blocking() {
  local f
  for f in .git/commondir compose.override.yaml compose.override.yml docker-compose.override.yaml docker-compose.override.yml; do
    [ -e "$f" ] && echo "$f"
  done
  return 0
}

if [ -n "$(blocking)" ]; then
  echo "Refusing to start: these files could run code on the host. Check them and remove them:" >&2
  blocking | sed 's/^/  /' >&2
  exit 1
fi

# .env (UIDs, ports) as the dev container makes it; it is mounted read-only in the sandbox.
if [ ! -f .env ]; then
  sed "s/^HOST_UID=.*/HOST_UID=$(id -u)/; s/^HOST_GID=.*/HOST_GID=$(id -g)/" .env.example > .env
fi

# Commits made in the sandbox carry the host's git identity.
export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
GIT_AUTHOR_NAME="$(git config user.name || true)"
GIT_AUTHOR_EMAIL="$(git config user.email || true)"
GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"
GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
export EXTRA_ALLOWED_DOMAINS="${EXTRA_ALLOWED_DOMAINS:-}"

if [ "${1:-}" = "--rebuild" ]; then
  shift
  "${COMPOSE[@]}" build --pull --no-cache claude
fi
if [ "${1:-}" = "--yolo" ]; then
  shift
  set -- claude --dangerously-skip-permissions "$@"
fi

started="$(mktemp)"
trap 'rm -f "$started"' EXIT
status=0
TTY=(); [ -t 0 ] || TTY=(-T)
"${COMPOSE[@]}" run --rm --build "${TTY[@]}" claude "$@" || status=$?

# After the session: anything that would run on the host.
if [ -n "$(blocking)" ]; then
  echo >&2
  echo "WARNING: the sandbox left files that could run code on the host. Check them and remove them:" >&2
  blocking | sed 's/^/  /' >&2
fi
changed="$(find .devcontainer.json .vscode -newer "$started" 2>/dev/null || true)"
if [ -n "$changed" ]; then
  echo >&2
  echo "Note: changed in the sandbox, and read by VS Code on the host; review before opening the folder:" >&2
  echo "$changed" | sed 's/^/  /' >&2
fi
exit "$status"
