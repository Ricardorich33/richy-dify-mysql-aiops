-- Run as a MySQL administrator on the database server.
-- Replace CHANGE_ME before execution and keep the password outside Git.

CREATE USER IF NOT EXISTS 'richy_mcp'@'%'
  IDENTIFIED BY 'CHANGE_ME';

CREATE DATABASE IF NOT EXISTS richy_ops
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

GRANT SELECT, INSERT, UPDATE ON richy_ops.* TO 'richy_mcp'@'%';
FLUSH PRIVILEGES;
