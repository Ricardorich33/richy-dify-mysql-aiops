USE richy_ops;

INSERT INTO users (username, email, age, status)
VALUES
  ('richy', 'richy@example.com', 28, 1),
  ('richy_ops', 'richy_ops@example.com', 24, 1),
  ('richy_dba', 'richy_dba@example.com', 35, 1),
  ('richy_dev', 'richy_dev@example.com', 22, 1),
  ('richy_guest', 'richy_guest@example.com', 31, 1)
AS new
ON DUPLICATE KEY UPDATE
  email = new.email,
  age = new.age,
  status = new.status;

INSERT INTO operations_log (operator, action, target, detail)
VALUES
  ('Richy', 'SCHEMA_CHECK', 'richy_ops.users', 'Verified table structure'),
  ('Richy', 'SEED_DATA', 'richy_ops.users', 'Loaded five demo users');
