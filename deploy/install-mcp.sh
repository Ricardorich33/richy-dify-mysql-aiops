#!/usr/bin/env bash
set -Eeuo pipefail

INSTALL_DIR="/opt/richy-mysql-mcp"
SERVICE_USER="richy-mcp"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run this installer as root." >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required." >&2
  exit 1
fi

if ! id "${SERVICE_USER}" >/dev/null 2>&1; then
  useradd --system --home-dir "${INSTALL_DIR}" --shell /sbin/nologin "${SERVICE_USER}"
fi

install -d -m 0750 -o "${SERVICE_USER}" -g "${SERVICE_USER}" "${INSTALL_DIR}"

if [[ ! -x "${INSTALL_DIR}/.venv/bin/python" ]]; then
  python3 -m venv "${INSTALL_DIR}/.venv"
fi

"${INSTALL_DIR}/.venv/bin/pip" install --upgrade pip
"${INSTALL_DIR}/.venv/bin/pip" install -r "${PROJECT_DIR}/mcp/requirements.txt"

if [[ ! -f "${INSTALL_DIR}/.env" ]]; then
  install -m 0640 -o root -g "${SERVICE_USER}" \
    "${PROJECT_DIR}/deploy/mysql-mcp.env.example" \
    "${INSTALL_DIR}/.env"
fi

chown -R "${SERVICE_USER}:${SERVICE_USER}" "${INSTALL_DIR}/.venv"
install -m 0644 "${PROJECT_DIR}/deploy/systemd/richy-mysql-mcp.service" \
  /etc/systemd/system/richy-mysql-mcp.service

systemctl daemon-reload
systemctl enable richy-mysql-mcp

echo
echo "Installation complete."
echo "Edit ${INSTALL_DIR}/.env, then start the service:"
echo "  systemctl start richy-mysql-mcp"
echo "  systemctl status richy-mysql-mcp"
