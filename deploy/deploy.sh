#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

check_ingress=false
if [[ ${1:-} == --check-ingress ]]; then check_ingress=true; shift; fi
DEPLOY_USER=${1:-${DEPLOY_USER:-}}
: "${DEPLOY_USER:?Pass the SSH username with npm run deploy -- USER or set DEPLOY_USER}"
[[ -s dist/index.html ]] || { echo 'Run npm run build first.' >&2; exit 1; }
# The Nginx listener is the source of truth for local and public checks.
port=$(awk '$1 == "listen" {sub(/;$/, "", $2); print $2; exit}' deploy/nginx.conf)
[[ $port =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) || { echo 'Invalid Nginx listen port.' >&2; exit 1; }
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

options=(-p 7301 -l "$DEPLOY_USER" -o ConnectTimeout=15 -o StrictHostKeyChecking=yes
         -o "UserKnownHostsFile=$PWD/deploy/known_hosts" -o GlobalKnownHostsFile=/dev/null)
if [[ -n ${DEPLOY_SSH_KEY:-} ]]; then
  printf '%s\n' "$DEPLOY_SSH_KEY" > "$work/key"
  unset DEPLOY_SSH_KEY DEPLOY_PASSWORD
  options+=(-i "$work/key" -o IdentitiesOnly=yes -o BatchMode=yes)
elif [[ -n ${DEPLOY_PASSWORD:-} ]]; then
  printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$DEPLOY_PASSWORD"' > "$work/askpass"
  chmod 700 "$work/askpass"
  export SSH_ASKPASS="$work/askpass" SSH_ASKPASS_REQUIRE=force
  options+=(-o PreferredAuthentications=password -o NumberOfPasswordPrompts=1)
elif [[ ${GITHUB_ACTIONS:-} == true ]]; then
  echo 'Set DEPLOY_SSH_KEY or DEPLOY_PASSWORD in GitHub Actions secrets.' >&2
  exit 1
fi

if [[ $check_ingress == true ]]; then
  ssh "${options[@]}" 38.175.207.19 "python3 - \"\$SSH_CONNECTION\" $port" < deploy/check-ingress.py > "$work/ingress" &
  observer=$!
  for ((i=0; i<60; i++)); do
    if grep -q 'Observer ready' "$work/ingress" || ! kill -0 "$observer" 2>/dev/null; then break; fi
    sleep 0.5
  done
  curl --noproxy '*' --silent --show-error --connect-timeout 5 --max-time 7 -o /dev/null "http://38.175.207.19:$port/" || true
  wait "$observer"
  cat "$work/ingress"
  exit 0
fi

if [[ ${ENABLE_NGINX:-false} == true ]]; then
  sync_program=$(python3 -c 'import shlex, sys; print(shlex.quote(sys.stdin.read()))' < deploy/sync-runtime-host.py)
  if ssh "${options[@]}" 38.175.207.19 "python3 -c $sync_program $port" < deploy/nginx.conf; then
    : # The existing site keeps its live proxy_pass.
  else
    result=$?
    [[ $result == 3 ]] || exit "$result"
    ssh "${options[@]}" 38.175.207.19 "port=$port; $(cat deploy/enable-nginx.sh)" < deploy/nginx.conf
  fi
fi

COPYFILE_DISABLE=1 tar -czf "$work/site.tar.gz" -C dist .
checksum=$(shasum -a 256 "$work/site.tar.gz" | cut -d ' ' -f 1)
# SSH carries the installer as the command and the checked archive on stdin.
program=$(python3 -c 'import shlex, sys; print(shlex.quote(sys.stdin.read()))' < deploy/publish.py)
ssh "${options[@]}" 38.175.207.19 "python3 -c $program $checksum $port" < "$work/site.tar.gz"
if [[ -n ${GITHUB_OUTPUT:-} ]]; then echo "port=$port" >> "$GITHUB_OUTPUT"; fi
