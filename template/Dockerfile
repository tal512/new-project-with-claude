# syntax=docker/dockerfile:1

# ---- base: the project's toolchain, running as a user matching the host UID/GID ----
# No stack is chosen yet. Add the project's tools (compilers, runtimes, package managers) here,
# so the dev container and the sandbox both get them. Node is here because Claude Code needs it.
FROM node:24-bookworm-slim AS base
ARG HOST_UID=1000
ARG HOST_GID=1000
RUN apt-get update \
 && apt-get install -y --no-install-recommends git openssh-client ca-certificates \
 && rm -rf /var/lib/apt/lists/*
RUN groupmod -o -g "${HOST_GID}" node \
 && usermod -o -u "${HOST_UID}" -g "${HOST_GID}" node \
 && mkdir -p /app \
 && chown node:node /app
WORKDIR /app
USER node

# ---- dev: source is bind-mounted by compose; also the VS Code dev container ----
# Replace the CMD with the project's dev server once there is one.
FROM base AS dev
CMD ["sleep", "infinity"]

# ---- sandbox: Claude Code behind a default-deny firewall ----
# base plus Claude Code and the firewall's tools. `node` may run the firewall script as root and
# nothing else; the entry point runs it before anything else. Run with ./claude-sandbox.sh.
FROM base AS sandbox
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      iptables ipset iproute2 dnsutils curl sudo ripgrep less procps \
 && rm -rf /var/lib/apt/lists/*
COPY docker/init-firewall.sh docker/sandbox-entrypoint.sh /usr/local/bin/
RUN chmod 755 /usr/local/bin/init-firewall.sh /usr/local/bin/sandbox-entrypoint.sh \
 && echo "node ALL=(root) NOPASSWD: /usr/local/bin/init-firewall.sh" > /etc/sudoers.d/node-firewall \
 && chmod 0440 /etc/sudoers.d/node-firewall
# Global npm packages go somewhere `node` owns; the volumes' mount points belong to `node`, so
# new named volumes do too.
ENV NPM_CONFIG_PREFIX=/usr/local/share/npm-global
ENV PATH=$PATH:/usr/local/share/npm-global/bin
RUN mkdir -p /usr/local/share/npm-global /home/node/.claude /commandhistory \
 && chown -R node:node /usr/local/share/npm-global /home/node/.claude /commandhistory
USER node
ENV SHELL=/bin/bash \
    CLAUDE_CONFIG_DIR=/home/node/.claude \
    HISTFILE=/commandhistory/.bash_history \
    PROMPT_COMMAND="history -a"
RUN npm install -g @anthropic-ai/claude-code
ENTRYPOINT ["/usr/local/bin/sandbox-entrypoint.sh"]
CMD ["claude"]
