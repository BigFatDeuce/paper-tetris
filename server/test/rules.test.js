import { test } from "node:test";
import assert from "node:assert/strict";
import { better, checkName, checkScore } from "../src/rules.js";

const run = (o) => ({ mode: "marathon", score: 120000, lines: 80, level: 9, pieces: 230, time: 400, ...o });

test("names", () => {
  assert.equal(checkName("Maskass"), "");
  assert.equal(checkName("Éloïse_42"), "");
  assert.equal(checkName("ab"), "invalid");
  assert.equal(checkName("thirteen_char"), "invalid");
  assert.equal(checkName("two words"), "invalid");
  assert.equal(checkName("<script>"), "invalid");
  assert.equal(checkName("Øyvind"), "invalid");   // the game font has no Ø
  assert.equal(checkName("M3rd3"), "rude");
  assert.equal(checkName("Sal.0pe"), "rude");
});

test("plausible runs pass", () => {
  assert.ok(checkScore(run()));
  assert.ok(checkScore(run({ mode: "sprint", score: 9000, lines: 40, level: 1, pieces: 100, time: 45.123 })));
  assert.ok(checkScore(run({ mode: "ultra", time: 180 })));
  assert.ok(checkScore(run({ mode: "endless", level: 30, lines: 300, pieces: 760, time: 1500, score: 2_000_000 })));
});

test("impossible runs fail", () => {
  assert.equal(checkScore(run({ mode: "practice" })), null);
  assert.equal(checkScore(run({ score: -1 })), null);
  assert.equal(checkScore(run({ score: 1.5 })), null);
  assert.equal(checkScore(run({ pieces: 10 })), null);              // too few pieces for 80 lines
  assert.equal(checkScore(run({ time: 5 })), null);                 // 46 pieces a second
  assert.equal(checkScore(run({ score: 999_999_999 })), null);
  assert.equal(checkScore(run({ lines: 151, pieces: 400 })), null); // marathon stops at 150
  assert.equal(checkScore(run({ mode: "sprint", lines: 39 })), null);
  assert.equal(checkScore(run({ mode: "sprint", lines: 40, time: 8, pieces: 100 })), null);
  assert.equal(checkScore(run({ mode: "ultra", time: 200 })), null);
});

test("ranking order matches the game", () => {
  assert.ok(better("marathon", { score: 2, lines: 0, time: 9 }, { score: 1, lines: 9, time: 1 }));
  assert.ok(better("marathon", { score: 1, lines: 5, time: 9 }, { score: 1, lines: 4, time: 1 }));
  assert.ok(better("marathon", { score: 1, lines: 5, time: 8 }, { score: 1, lines: 5, time: 9 }));
  assert.ok(better("sprint", { score: 0, time: 40 }, { score: 9999, time: 41 }));
});
