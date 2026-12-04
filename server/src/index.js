// Paper Tetris online leaderboards: a Cloudflare Worker over a D1 database.
//
//   GET  /v1/board?mode=marathon&player=<id>  top 10 + the player's best and rank
//   POST /v1/score {player, mode, score, lines, level, pieces, time, version}
//   POST /v1/name  {player, name}
//
// A player is a random 32-hex id made by the game; it is never shown, the
// leaderboard only lists names. Each player keeps one best run per mode.

import { MODES, TOP, better, checkName, checkScore, isPlayerId } from "./rules.js";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Access-Control-Max-Age": "86400",
};

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json", ...CORS } });

// ORDER BY clause and "strictly better than ?" condition for each mode
const ORDER = {
  sprint: "time ASC",
  other: "score DESC, lines DESC, time ASC",
};
const BETTER = {
  sprint: "time < ?3",
  other: "(score > ?1 OR (score = ?1 AND lines > ?2) OR (score = ?1 AND lines = ?2 AND time < ?3))",
};
const kind = (mode) => (mode === "sprint" ? "sprint" : "other");

function row(r) {
  return { name: r.name, score: r.score, lines: r.lines, level: r.level, time: r.time, date: r.date };
}

async function board(env, mode, player) {
  const k = kind(mode);
  const top = await env.DB.prepare(
    `SELECT s.*, p.name FROM scores s JOIN players p ON p.id = s.player
     WHERE s.mode = ? AND p.name IS NOT NULL ORDER BY ${ORDER[k]} LIMIT ${TOP}`,
  ).bind(mode).all();
  const out = { mode, top: top.results.map((r, i) => ({ rank: i + 1, ...row(r) })), me: null };
  if (isPlayerId(player)) {
    const mine = await env.DB.prepare(
      "SELECT s.*, p.name FROM scores s JOIN players p ON p.id = s.player WHERE s.mode = ? AND s.player = ?",
    ).bind(mode, player).first();
    if (mine) {
      const ahead = await env.DB.prepare(
        `SELECT COUNT(*) AS n FROM scores s JOIN players p ON p.id = s.player
         WHERE s.mode = ?4 AND p.name IS NOT NULL AND ${BETTER[k]}`,
      ).bind(mine.score, mine.lines, mine.time, mode).first();
      out.me = { rank: ahead.n + 1, ...row(mine) };
    }
  }
  return out;
}

async function postScore(env, body) {
  if (!isPlayerId(body.player)) return json({ error: "player" }, 400);
  const s = checkScore(body);
  if (!s) return json({ error: "score" }, 400);
  await env.DB.prepare("INSERT OR IGNORE INTO players (id, created) VALUES (?, ?)")
    .bind(body.player, Date.now()).run();
  const old = await env.DB.prepare("SELECT score, lines, time FROM scores WHERE player = ? AND mode = ?")
    .bind(body.player, s.mode).first();
  const improved = !old || better(s.mode, s, old);
  if (improved) {
    await env.DB.prepare(
      `INSERT OR REPLACE INTO scores (player, mode, score, lines, level, pieces, time, version, date)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).bind(body.player, s.mode, s.score, s.lines, s.level, s.pieces, s.time, s.version,
      new Date().toISOString().slice(0, 10)).run();
  }
  return json({ ok: true, improved, ...(await board(env, s.mode, body.player)) });
}

async function postName(env, body) {
  if (!isPlayerId(body.player)) return json({ error: "player" }, 400);
  const name = typeof body.name === "string" ? body.name.trim() : "";
  const bad = checkName(name);
  if (bad) return json({ error: bad }, 400);
  const taken = await env.DB.prepare("SELECT id FROM players WHERE name = ? COLLATE NOCASE AND id != ?")
    .bind(name, body.player).first();
  if (taken) return json({ error: "taken" }, 409);
  await env.DB.prepare(
    `INSERT INTO players (id, name, created) VALUES (?1, ?2, ?3)
     ON CONFLICT(id) DO UPDATE SET name = ?2`,
  ).bind(body.player, name, Date.now()).run();
  return json({ ok: true, name });
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    const url = new URL(request.url);
    try {
      if (request.method === "GET" && url.pathname === "/v1/board") {
        const mode = url.searchParams.get("mode");
        if (!MODES.includes(mode)) return json({ error: "mode" }, 400);
        return json(await board(env, mode, url.searchParams.get("player")));
      }
      if (request.method === "POST" && (url.pathname === "/v1/score" || url.pathname === "/v1/name")) {
        const ip = request.headers.get("CF-Connecting-IP") || "local";
        if (env.LIMITER && !(await env.LIMITER.limit({ key: ip })).success) return json({ error: "slow" }, 429);
        const text = await request.text();
        if (text.length > 2000) return json({ error: "size" }, 413);
        let body;
        try {
          body = JSON.parse(text);
        } catch {
          return json({ error: "json" }, 400);
        }
        return url.pathname === "/v1/score" ? postScore(env, body) : postName(env, body);
      }
      if (url.pathname === "/") return json({ name: "Paper Tetris leaderboards", modes: MODES });
      return json({ error: "not found" }, 404);
    } catch (e) {
      console.error(e);
      return json({ error: "server" }, 500);
    }
  },
};
