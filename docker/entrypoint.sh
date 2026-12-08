#!/usr/bin/env bash
set -euo pipefail

# Copy host SSH keys mounted at /tmp/host-ssh into /root/.ssh with strict
# POSIX permissions so OpenSSH accepts keys mounted from Windows filesystems.
if [[ -d /tmp/host-ssh ]]; then
  mkdir -p /root/.ssh
  cp -a /tmp/host-ssh/. /root/.ssh/
  chmod 700 /root/.ssh
  find /root/.ssh -maxdepth 1 -type f ! -name '*.pub' ! -name 'known_hosts*' -exec chmod 600 {} +
  find /root/.ssh -maxdepth 1 -type f \( -name '*.pub' -o -name 'known_hosts*' \) -exec chmod 644 {} +
fi

if [[ $# -eq 0 ]]; then
  exec ansible-playbook --version
fi

exec "$@"
