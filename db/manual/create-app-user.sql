-- Manual initialization path for an existing MySQL instance.
-- Docker Compose users do not need this file: db/00-app-user.sh runs automatically.
-- Run as a MySQL administrator and replace CHANGE_ME before execution.
-- Keep the real password outside Git and use a unique credential per environment.

CREATE USER IF NOT EXISTS 'richy_mcp'@'%'
  IDENTIFIED BY 'CHANGE_ME';

CREATE DATABASE IF NOT EXISTS richy_ops
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

GRANT SELECT, INSERT, UPDATE ON richy_ops.* TO 'richy_mcp'@'%';
FLUSH PRIVILEGES;
