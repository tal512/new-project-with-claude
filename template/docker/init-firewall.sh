#!/bin/bash
# Default-deny outbound firewall for the Claude Code sandbox. Allows DNS, loopback, replies,
# and HTTPS to an allowlist: Anthropic's domains and the npm registry (Claude Code itself is an
# npm package). Not GitHub: pushing is never wanted. More domains: EXTRA_ALLOWED_DOMAINS.
#
# Extra domains are passed as arguments: init-firewall.sh pypi.org files.pythonhosted.org
# The script runs once per container start; later calls (e.g. from inside the sandbox, to widen
# the allowlist) are refused.
set -euo pipefail
IFS=$'\n\t'

MARKER=/run/claude-firewall-initialized
if [ -e "$MARKER" ]; then
  echo "Firewall already initialized for this container; refusing to modify it." >&2
  exit 1
fi
touch "$MARKER"   # set before doing anything, so a failed run can't be retried either

ALLOWED_DOMAINS=(
  api.anthropic.com
  statsig.anthropic.com
  statsig.com
  sentry.io
  claude.ai
  console.anthropic.com
  platform.claude.com
  registry.npmjs.org
)
for d in "$@"; do
  [[ "$d" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$ ]] \
    || { echo "ERROR: invalid domain: $d" >&2; exit 1; }
  ALLOWED_DOMAINS+=("$d")
done

# Keep Docker's embedded-DNS NAT rules before flushing.
DOCKER_DNS_RULES=$(iptables-save -t nat | grep "127\.0\.0\.11" || true)

iptables -F; iptables -X
iptables -t nat -F; iptables -t nat -X
iptables -t mangle -F; iptables -t mangle -X
ipset destroy allowed-domains 2>/dev/null || true

if [ -n "$DOCKER_DNS_RULES" ]; then
  iptables -t nat -N DOCKER_OUTPUT 2>/dev/null || true
  iptables -t nat -N DOCKER_POSTROUTING 2>/dev/null || true
  while IFS= read -r rule; do
    IFS=' ' read -r -a args <<< "$rule"
    iptables -t nat "${args[@]}"
  done <<< "$(echo "$DOCKER_DNS_RULES" | grep '^-A' || true)"
fi

# DNS and loopback (needed before we resolve anything; loopback also carries anything
# the sandbox serves to itself, such as a dev server or browser tests).
iptables -A OUTPUT -p udp --dport 53 -j ACCEPT
iptables -A OUTPUT -p tcp --dport 53 -j ACCEPT
iptables -A INPUT  -p udp --sport 53 -j ACCEPT
iptables -A INPUT  -p tcp --sport 53 -j ACCEPT
iptables -A INPUT  -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT

ipset create allowed-domains hash:net

for domain in "${ALLOWED_DOMAINS[@]}"; do
  echo "Resolving $domain..."
  ips=$(dig +short A "$domain" | grep -E '^[0-9.]+$' || true)
  if [ -z "$ips" ]; then
    echo "WARNING: could not resolve $domain, skipping"
    continue
  fi
  while read -r ip; do
    ipset add allowed-domains "$ip" -exist
  done <<< "$ips"
done

# Default deny.
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

iptables -A INPUT  -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m set --match-set allowed-domains dst -p tcp --dport 443 -j ACCEPT
# Reject (not drop) the rest so tools fail fast instead of hanging.
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

# Block IPv6 entirely, if the container has it.
if command -v ip6tables >/dev/null && ip6tables -L >/dev/null 2>&1; then
  ip6tables -P INPUT DROP; ip6tables -P FORWARD DROP; ip6tables -P OUTPUT DROP
  ip6tables -A INPUT -i lo -j ACCEPT; ip6tables -A OUTPUT -o lo -j ACCEPT
fi

echo "Verifying firewall..."
if curl -fsS --max-time 5 https://example.com >/dev/null 2>&1; then
  echo "ERROR: example.com is reachable; firewall is NOT working"; exit 1
fi
if curl -fsS --max-time 5 https://api.github.com/zen >/dev/null 2>&1; then
  echo "ERROR: api.github.com is reachable; GitHub should be blocked"; exit 1
fi
curl -fsS --max-time 10 https://registry.npmjs.org/ >/dev/null \
  || { echo "ERROR: registry.npmjs.org is not reachable"; exit 1; }
echo "Firewall active: only allowlisted domains are reachable."
