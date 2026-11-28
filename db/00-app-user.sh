#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -z "${MYSQL_APP_PASSWORD:-}" ]]; then
  echo "MYSQL_APP_PASSWORD is required." >&2
  exit 1
fi

if [[ "${MYSQL_APP_PASSWORD}" == *"'"* || "${MYSQL_APP_PASSWORD}" == *"\\"* ]]; then
  echo "MYSQL_APP_PASSWORD must not contain single quotes or backslashes." >&2
  exit 1
fi

mysql --protocol=socket -uroot -p"${MYSQL_ROOT_PASSWORD}" <<SQL
CREATE USER IF NOT EXISTS 'richy_mcp'@'%' IDENTIFIED BY '${MYSQL_APP_PASSWORD}';
ALTER USER 'richy_mcp'@'%' IDENTIFIED BY '${MYSQL_APP_PASSWORD}';
GRANT SELECT, INSERT, UPDATE ON richy_ops.* TO 'richy_mcp'@'%';
FLUSH PRIVILEGES;
SQL
