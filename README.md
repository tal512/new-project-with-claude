# New project template

`./new-project.sh <directory> [title]` creates a new project from `template/`, as basic as can
be since no tech stack is chosen yet:

- a `Dockerfile` (`base` toolchain stage, `dev`, and the Claude Code `sandbox`), `compose.yaml`
  and a VS Code dev container;
- `./claude-sandbox.sh`, which runs Claude Code in a container that sees only the project
  folder, behind a default-deny firewall (Anthropic and npm only), with the tooling files
  mounted read-only; on the host, `.claude/settings.json` hooks refuse to run Claude there;
- `README.md` and `CLAUDE.md` describing all that.

The script fills in the project's name (`__TITLE__`, `__SLUG__` for the compose project and its
volumes, `__ENV__` for the `<ENV>_ALLOW_HOST_CLAUDE` variable), writes `.env` with your user and
group IDs, and makes a git repository with a first commit.

```sh
./new-project.sh ../my-project "My Project"
cd ../my-project && ./claude-sandbox.sh
```

Edit `template/` to change what new projects start with.
