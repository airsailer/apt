#!/bin/sh
set -eu

if [ "${1:-}" != "configure" ]; then
  exit 0
fi

install -d -m 0755 /etc/airsailer
install -d -m 0700 /etc/airsailer/certs
install -d -m 0755 /var/lib/airsailer
install -d -m 0755 /var/lib/airsailer/acme-challenges
install -d -m 0755 /etc/nginx/stream.d

if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  systemctl daemon-reload
  if [ -z "${2:-}" ]; then
    systemctl enable airsailer-agent.service >/dev/null 2>&1 || true
    systemctl enable --now airsailer-trim.timer >/dev/null 2>&1 || true
  fi
  if [ -f /etc/airsailer/agent.json ]; then
    systemctl try-restart airsailer-agent.service || true
  else
    echo "airsailer-agent installed. Run interactive setup to initialize this node:"
    echo "  sudo airsailer-agent setup --interactive --write-config=/etc/airsailer/agent.json"
    echo "  sudo systemctl start airsailer-agent"
  fi
fi
