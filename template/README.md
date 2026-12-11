# __TITLE__

No tech stack has been chosen yet. Everything runs in Docker; the host needs only Docker (and
VS Code with the Dev Containers extension, if you use it).

## Running

### VS Code

Open the folder in VS Code and choose **Reopen in Container**. This creates `.env` if missing,
starts the `app` service and attaches the editor to it.

### Command line

```sh
docker compose up -d                   # start the app container
docker compose run --rm app <command>  # run a command with the project's toolchain
docker compose down                    # stop
```

`.env` holds your user and group IDs, so files the containers write are owned by you. It is
created by `./claude-sandbox.sh` and by VS Code; to create it by hand:

```sh
sed "s/^HOST_UID=.*/HOST_UID=$(id -u)/; s/^HOST_GID=.*/HOST_GID=$(id -g)/" .env.example > .env
```

## Choosing a stack

- Add the toolchain to the `base` stage of the `Dockerfile` (or change its `FROM`, keeping Node,
  which Claude Code needs). Both the `app` container and the sandbox are built from it.
- Give the `dev` stage a real `CMD` (the dev server) and publish its port in `compose.yaml`.
- If the sandbox needs a package registry other than npm, allow it with
  `EXTRA_ALLOWED_DOMAINS`, or add it to `ALLOWED_DOMAINS` in `docker/init-firewall.sh`.
- Fill in this README and `CLAUDE.md`.

## Claude Code in a sandbox

`./claude-sandbox.sh` runs Claude Code in a container (the `claude` service, `sandbox` stage)
that sees only this folder and can reach only Anthropic and the npm registry. It is the only
way Claude Code works here: started on the host in this folder, its project hooks
(`.claude/settings.json`) refuse every prompt and tool call. Tooling files are read-only in the
sandbox, so to change them with Claude on the host, start it with
`__ENV___ALLOW_HOST_CLAUDE=1 claude`. This guards against starting it here by mistake; it is
not a security boundary (anyone at the host can turn it off).

```sh
./claude-sandbox.sh              # claude, with its normal permission prompts
./claude-sandbox.sh --yolo       # claude --dangerously-skip-permissions
./claude-sandbox.sh bash         # a shell in the sandbox (or any other command)
./claude-sandbox.sh --rebuild    # rebuild the image from scratch first (e.g. to update Claude Code)
EXTRA_ALLOWED_DOMAINS="pypi.org files.pythonhosted.org" ./claude-sandbox.sh
```

The first time, log in inside it (copy the URL into a browser on the host and paste the code
back) or set `ANTHROPIC_API_KEY`. The login, Claude's memory and the shell history are kept in
this project's own volumes (`__SLUG___claude_config`, `__SLUG___claude_history`). The project's
working rules are in `CLAUDE.md`, which Claude reads in and out of the sandbox.

What is isolated:

- **Files:** only this folder, at `/app`. No `~/.ssh`, `~/.claude`, `~/.aws`, SSH agent, Docker
  socket or tokens.
- **Network:** a default-deny firewall (`docker/init-firewall.sh`): HTTPS to Anthropic's
  domains and `registry.npmjs.org` only; everything else is rejected, GitHub included, and IPv6
  is blocked. It runs once as the container starts (the only thing `node` may run as root) and
  refuses later calls, so nothing inside can widen it. WebSearch works (it runs on Anthropic's
  side); WebFetch reaches only allowlisted sites.
- **Commits, not pushes:** commits get your host `git config user.name` / `user.email`. A push
  fails: GitHub is unreachable and there is no key; `.claude/settings.json` also denies
  `git push`.
- **Read-only in the sandbox:** what runs on the host or decides how the sandbox is built:
  `.git/config`, `.git/hooks`, `.devcontainer/`, `.claude/settings.json`, `compose.yaml`,
  `Dockerfile`, `.dockerignore`, `docker/`, `claude-sandbox.sh` and `.env`. Change tooling from
  outside the sandbox.
- **Guard:** the script runs only `compose.yaml` (never an override file) and refuses to start
  while `.git/commondir` or a compose override file exists, since either would make code from
  the sandbox run on the host; after a session it warns about them, and about changes to
  `.devcontainer.json` or `.vscode/`, which VS Code reads on the host.

Limits:

- Everything else in the folder can be read, changed or deleted, `.git`'s history included.
  Commit often, and review what the sandbox changed before running it outside (build scripts,
  package scripts and the like): the `app` container has no firewall.
- DNS queries go to any server, so small amounts of data could leak through DNS lookups.
- Allowlisted domains are resolved to IP addresses at start; if a CDN moves, restart the sandbox.
