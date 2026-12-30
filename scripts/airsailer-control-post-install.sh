#!/bin/sh
set -eu

if [ "${1:-}" != "configure" ]; then
  exit 0
fi

if ! getent group airsailer >/dev/null 2>&1; then
  groupadd --system airsailer
fi
if ! getent passwd airsailer >/dev/null 2>&1; then
  useradd --system --gid airsailer --no-create-home --home-dir /var/lib/airsailer/control --shell /usr/sbin/nologin airsailer
fi

install -d -m 0755 /etc/airsailer
install -d -m 0755 /var/lib/airsailer
install -d -m 0750 -o airsailer -g airsailer /var/lib/airsailer/control

FRESH_DB=0
if [ ! -f /var/lib/airsailer/control/control.db ]; then
  FRESH_DB=1
fi

if [ ! -e /etc/airsailer/control.env ] && [ ! -L /etc/airsailer/control.env ]; then
  (
    umask 077
    MASTER_KEY="$(openssl rand -hex 32)"
    TMP_ENV="$(mktemp /etc/airsailer/.control.env.XXXXXX)"
    cat > "${TMP_ENV}" <<EOF
# Airsailer Control Plane environment (keep mode 0600, owned by airsailer:airsailer)
AIRSAILER_HOST=127.0.0.1
AIRSAILER_PORT=8080
AIRSAILER_MASTER_KEY=${MASTER_KEY}
AIRSAILER_AGENT_TOKEN=
EOF
    chown airsailer:airsailer "${TMP_ENV}"
    chmod 0600 "${TMP_ENV}"
    if ! mv -n "${TMP_ENV}" /etc/airsailer/control.env; then
      rm -f "${TMP_ENV}"
    fi
  )
fi

if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  systemctl daemon-reload
  if [ -z "${2:-}" ]; then
    systemctl enable --now airsailer-control.service >/dev/null 2>&1 || true
  else
    systemctl try-restart airsailer-control.service || true
  fi
fi

if [ "${FRESH_DB}" -eq 1 ]; then
  echo "airsailer-control installed. Create your initial super_admin account:"
  echo "  AIRSAILER_SUPERADMIN_PASSWORD='change-me-strong-password' sudo --preserve-env=AIRSAILER_SUPERADMIN_PASSWORD -u airsailer airsailer-control reset-superadmin --email=admin@example.com --db=/var/lib/airsailer/control/control.db"
fi
