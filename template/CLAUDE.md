# Working on __TITLE__

No tech stack has been chosen yet. Everything runs in Docker (see `README.md`): add the
project's tools to the `base` stage of the `Dockerfile`, not to the host.

## Rules

- **Sandbox only.** Claude Code works on this project in the sandbox (`./claude-sandbox.sh`);
  on the host, hooks in `.claude/settings.json` refuse prompts and tool calls unless the session
  was started with `__ENV___ALLOW_HOST_CLAUDE=1` (for tooling files, read-only in the sandbox).
- **Commit, never push.** Pushing is the owner's job (`.claude/settings.json` denies it; in the
  sandbox there is no key and GitHub is unreachable anyway).
- **Tooling changes are the owner's.** The `Dockerfile`, `compose.yaml`, `docker/`,
  `.devcontainer/` and `.claude/settings.json` are read-only in the sandbox. When the project
  needs a new tool or an allowlisted domain, say what to change and the owner applies it from
  the host.
