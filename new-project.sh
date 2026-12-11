#!/bin/bash
# Create a new project from template/: Docker-based, with Claude Code sandboxed to the project
# folder (see template/README.md).
#   ./new-project.sh <directory> [title]
#     <directory>  where to create the project; must not exist, or be empty
#     [title]      display name for README.md etc. (default: the directory's name)
set -euo pipefail

TEMPLATE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/template"

if [ $# -lt 1 ] || [ $# -gt 2 ] || [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 1
fi

TARGET="$1"
if [ -e "$TARGET" ] && { [ ! -d "$TARGET" ] || [ -n "$(ls -A "$TARGET")" ]; }; then
  echo "Refusing: $TARGET already exists and is not an empty directory." >&2
  exit 1
fi

base="$(basename -- "$(realpath -m -- "$TARGET")")"
TITLE="${2:-$base}"
# Compose project name: lowercase letters, digits, '-' and '_', starting with a letter or digit.
SLUG="$(printf '%s' "$base" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9_-]/-/g; s/^[^a-z0-9]*//')"
if [ -z "$SLUG" ]; then
  echo "Refusing: can't make a project name out of '$base'; use letters or digits." >&2
  exit 1
fi
# Prefix of the environment variable that lets Claude Code run on the host (FOO_ALLOW_HOST_CLAUDE).
ENVNAME="$(printf '%s' "$SLUG" | tr '[:lower:]-' '[:upper:]_')"
[[ "$ENVNAME" =~ ^[A-Z_] ]] || ENVNAME="P_$ENVNAME"

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"
cp -a "$TEMPLATE"/. "$TARGET"/

# Fill in the placeholders. Escape what is special in a sed replacement.
esc() { printf '%s' "$1" | sed 's/[\\&|]/\\&/g'; }
find "$TARGET" -type f -exec sed -i \
  -e "s|__TITLE__|$(esc "$TITLE")|g" \
  -e "s|__SLUG__|$SLUG|g" \
  -e "s|__ENV__|$ENVNAME|g" {} +
chmod 755 "$TARGET/claude-sandbox.sh" "$TARGET"/docker/*.sh

cd "$TARGET"
sed "s/^HOST_UID=.*/HOST_UID=$(id -u)/; s/^HOST_GID=.*/HOST_GID=$(id -g)/" .env.example > .env

# A git repository from the start: the sandbox mounts .git/config and .git/hooks read-only, and
# they must exist for that.
git init -q -b main
git add -A
if git config user.name >/dev/null && git config user.email >/dev/null; then
  git commit -q -m "Start $TITLE from the project template"
  committed="with a first commit"
else
  committed="(files staged, not committed: set git user.name and user.email first)"
fi

cat <<MSG
Created $TITLE in $TARGET, a git repository $committed.

Next:
  cd $TARGET
  ./claude-sandbox.sh       # Claude Code in the sandbox (the first run builds the image)

Claude Code started on the host in that folder refuses to work; for tooling changes there,
start it with ${ENVNAME}_ALLOW_HOST_CLAUDE=1 claude.
MSG
