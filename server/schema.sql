-- Paper Tetris leaderboards (Cloudflare D1)
CREATE TABLE IF NOT EXISTS players (
  id      TEXT PRIMARY KEY,           -- random 32-hex id made by the game, never shown
  name    TEXT UNIQUE COLLATE NOCASE, -- NULL until the player picks one
  created INTEGER NOT NULL
);

-- one best run per player and mode
CREATE TABLE IF NOT EXISTS scores (
  player  TEXT NOT NULL REFERENCES players(id),
  mode    TEXT NOT NULL,
  score   INTEGER NOT NULL,
  lines   INTEGER NOT NULL,
  level   INTEGER NOT NULL,
  pieces  INTEGER NOT NULL,
  time    REAL NOT NULL,
  version TEXT NOT NULL DEFAULT '',
  date    TEXT NOT NULL,
  PRIMARY KEY (player, mode)
);

CREATE INDEX IF NOT EXISTS scores_by_score ON scores (mode, score DESC, lines DESC, time ASC);
CREATE INDEX IF NOT EXISTS scores_by_time ON scores (mode, time ASC);
