#!/bin/sh
set -eu

if [ "${1:-}" = "remove" ] || [ "${1:-}" = "purge" ]; then
  if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
    systemctl disable --now airsailer-trim.timer >/dev/null 2>&1 || true
    systemctl disable --now airsailer-agent.service >/dev/null 2>&1 || true
  fi
fi
