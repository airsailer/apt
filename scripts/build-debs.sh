#!/bin/sh
set -eu
umask 022

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"

AGENT_BIN=""
CONTROL_BIN=""
VERSION="0.1.0-1"
OS_CODENAME="trixie"
ARCH="amd64"
OUT_DIR="${REPO_ROOT}/packages"

while [ $# -gt 0 ]; do
  case "$1" in
    --agent-bin=*) AGENT_BIN="${1#*=}" ;;
    --control-bin=*) CONTROL_BIN="${1#*=}" ;;
    --version=*) VERSION="${1#*=}" ;;
    --os=*) OS_CODENAME="${1#*=}" ;;
    --arch=*) ARCH="${1#*=}" ;;
    --out-dir=*) OUT_DIR="${1#*=}" ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ -z "${AGENT_BIN}" ] && [ -z "${CONTROL_BIN}" ]; then
  echo "Usage: $0 [--agent-bin=PATH] [--control-bin=PATH] [--version=0.1.0-1] [--os=trixie|noble] [--out-dir=DIR]" >&2
  exit 1
fi

case "${VERSION}" in
  ""|*[!0-9A-Za-z.+:~-]*)
    echo "Invalid Debian --version: ${VERSION}" >&2
    exit 1
    ;;
esac
case "${OS_CODENAME}" in
  ""|*[!a-z0-9-]*)
    echo "Invalid --os codename: ${OS_CODENAME}" >&2
    exit 1
    ;;
esac
case "${ARCH}" in
  ""|*[!a-z0-9-]*)
    echo "Invalid --arch: ${ARCH}" >&2
    exit 1
    ;;
esac

DEB_VERSION="${VERSION}~${OS_CODENAME}"
mkdir -p "${OUT_DIR}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

build_agent_deb() {
  STAGE="${WORK_DIR}/airsailer-agent"
  install -d -m 0755 "${STAGE}/DEBIAN" "${STAGE}/usr/bin" "${STAGE}/usr/lib/systemd/system"
  install -m 0755 "${AGENT_BIN}" "${STAGE}/usr/bin/airsailer-agent"
  install -m 0644 "${REPO_ROOT}/systemd/airsailer-agent.service" "${STAGE}/usr/lib/systemd/system/airsailer-agent.service"
  install -m 0644 "${REPO_ROOT}/systemd/airsailer-trim.service" "${STAGE}/usr/lib/systemd/system/airsailer-trim.service"
  install -m 0644 "${REPO_ROOT}/systemd/airsailer-trim.timer" "${STAGE}/usr/lib/systemd/system/airsailer-trim.timer"
  install -m 0755 "${REPO_ROOT}/scripts/airsailer-agent-post-install.sh" "${STAGE}/DEBIAN/postinst"
  install -m 0755 "${REPO_ROOT}/scripts/airsailer-agent-pre-remove.sh" "${STAGE}/DEBIAN/prerm"
  install -m 0755 "${REPO_ROOT}/scripts/airsailer-post-remove.sh" "${STAGE}/DEBIAN/postrm"

  INST_SIZE="$(du -sk "${STAGE}/usr" | awk '{s+=$1} END {print s}')"
  cat > "${STAGE}/DEBIAN/control" <<EOF
Package: airsailer-agent
Version: ${DEB_VERSION}
Section: admin
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${INST_SIZE}
Depends: lxc, lxcfs, nginx, lvm2, thin-provisioning-tools, iproute2, nftables, openssl, e2fsprogs
Maintainer: Airsailer <support@airsailer.io>
Homepage: https://airsailer.io
Description: Airsailer single-node LXC and Nginx agent
 Manages LXC system containers (via liblxc and LXCFS), LVM thin-pool storage,
 host network routing, and Nginx HA proxy reconciliation for Airsailer nodes.
EOF

  OUT_DEB="${OUT_DIR}/airsailer-agent_${DEB_VERSION}_${ARCH}.deb"
  dpkg-deb --root-owner-group --build "${STAGE}" "${OUT_DEB}"
  echo "Built ${OUT_DEB}"
}

build_control_deb() {
  STAGE="${WORK_DIR}/airsailer-control"
  install -d -m 0755 "${STAGE}/DEBIAN" "${STAGE}/usr/bin" "${STAGE}/usr/lib/systemd/system"
  install -m 0755 "${CONTROL_BIN}" "${STAGE}/usr/bin/airsailer-control"
  install -m 0644 "${REPO_ROOT}/systemd/airsailer-control.service" "${STAGE}/usr/lib/systemd/system/airsailer-control.service"
  install -m 0755 "${REPO_ROOT}/scripts/airsailer-control-post-install.sh" "${STAGE}/DEBIAN/postinst"
  install -m 0755 "${REPO_ROOT}/scripts/airsailer-control-pre-remove.sh" "${STAGE}/DEBIAN/prerm"
  install -m 0755 "${REPO_ROOT}/scripts/airsailer-post-remove.sh" "${STAGE}/DEBIAN/postrm"

  INST_SIZE="$(du -sk "${STAGE}/usr" | awk '{s+=$1} END {print s}')"
  cat > "${STAGE}/DEBIAN/control" <<EOF
Package: airsailer-control
Version: ${DEB_VERSION}
Section: admin
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${INST_SIZE}
Depends: openssl, ca-certificates
Maintainer: Airsailer <support@airsailer.io>
Homepage: https://airsailer.io
Description: Airsailer multi-node control plane and Admin Web UI
 Central control plane, REST API, SQLite WAL state store, TOTP 2FA authentication,
 TLS certificate management, and embedded Admin Web UI for Airsailer clusters.
EOF

  OUT_DEB="${OUT_DIR}/airsailer-control_${DEB_VERSION}_${ARCH}.deb"
  dpkg-deb --root-owner-group --build "${STAGE}" "${OUT_DEB}"
  echo "Built ${OUT_DEB}"
}

build_meta_deb() {
  STAGE="${WORK_DIR}/airsailer"
  install -d -m 0755 "${STAGE}/DEBIAN" "${STAGE}/usr/share/doc/airsailer"
  cat > "${STAGE}/usr/share/doc/airsailer/README" <<EOF
Airsailer all-in-one meta-package.
Installs both airsailer-agent and airsailer-control in lockstep for single-node
or co-located deployments. For dedicated compute nodes, install airsailer-agent
alone; for dedicated control-plane nodes, install airsailer-control alone.
EOF
  chmod 0644 "${STAGE}/usr/share/doc/airsailer/README"

  INST_SIZE="$(du -sk "${STAGE}/usr" | awk '{s+=$1} END {print s}')"
  cat > "${STAGE}/DEBIAN/control" <<EOF
Package: airsailer
Version: ${DEB_VERSION}
Section: metapackages
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${INST_SIZE}
Depends: airsailer-agent (= ${DEB_VERSION}), airsailer-control (= ${DEB_VERSION})
Maintainer: Airsailer <support@airsailer.io>
Homepage: https://airsailer.io
Description: Airsailer cloud orchestrator (agent + control plane meta-package)
 Convenience meta-package that installs both airsailer-agent and
 airsailer-control at matching versions for single-server deployments.
EOF

  OUT_DEB="${OUT_DIR}/airsailer_${DEB_VERSION}_${ARCH}.deb"
  dpkg-deb --root-owner-group --build "${STAGE}" "${OUT_DEB}"
  echo "Built ${OUT_DEB}"
}

if [ -n "${AGENT_BIN}" ]; then
  build_agent_deb
fi

if [ -n "${CONTROL_BIN}" ]; then
  build_control_deb
fi

if [ -n "${AGENT_BIN}" ] && [ -n "${CONTROL_BIN}" ]; then
  build_meta_deb
fi
