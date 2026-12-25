CREATE TABLE IF NOT EXISTS default.logs (
  received DateTime64(3), backend String, level String, message String,
  inserted DateTime64(3) DEFAULT now64(3)
) ENGINE=MergeTree ORDER BY (backend,received)
