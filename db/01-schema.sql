CREATE DATABASE IF NOT EXISTS richy_ops
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE richy_ops;

CREATE TABLE IF NOT EXISTS users (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Primary key',
  username VARCHAR(50) NOT NULL COMMENT 'Unique account name',
  email VARCHAR(100) NOT NULL COMMENT 'Contact email',
  age INT UNSIGNED NULL COMMENT 'User age',
  status TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '1 enabled, 2 disabled',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Creation time',
  PRIMARY KEY (id),
  UNIQUE KEY uk_users_username (username)
) ENGINE=InnoDB COMMENT='Richy AIOps demo users';

CREATE TABLE IF NOT EXISTS operations_log (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Primary key',
  operator VARCHAR(50) NOT NULL COMMENT 'Operator name',
  action VARCHAR(50) NOT NULL COMMENT 'Operation type',
  target VARCHAR(100) NOT NULL COMMENT 'Operation target',
  detail VARCHAR(500) NULL COMMENT 'Operation detail',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Creation time',
  PRIMARY KEY (id),
  KEY idx_operations_log_created_at (created_at)
) ENGINE=InnoDB COMMENT='Richy AIOps demo audit log';
