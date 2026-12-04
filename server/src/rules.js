// Validation shared by the Worker and its tests: what a score or a player
// name must look like to be accepted. The game is open source, so anyone
// can post a score by hand; these checks only reject impossible runs.

export const MODES = ["marathon", "sprint", "ultra", "endless"];
export const TOP = 10;

// 3 to 12 characters: letters, digits, - _ . and the accented letters the
// game's Paper Mario font can draw (keep in sync with online.gd NAME_CHARS)
const NAME_RE = /^[A-Za-z0-9_.\-ÀÁÂÄÇÈÉÊËÌÍÎÏÑÒÓÔÖÙÚÛÜßàáâäçèéêëìíîïñòóôöùúûü]{3,12}$/;

// Words a name may not contain, matched after folding accents and
// look-alike digits (0 -> o, 1 -> i, 3 -> e, 4 -> a, 5 -> s, 7 -> t).
const RUDE = [
  "fuck", "shit", "bitch", "cunt", "dick", "cock", "pussy", "nigg", "fag", "whore", "slut",
  "rape", "nazi", "hitler", "porn", "anal", "penis", "vagin",
  "merde", "pute", "salope", "connard", "connas", "encul", "batard", "bite", "couille",
  "nique", "niqu", "pede", "tapette", "negre", "bougnoul", "chatte", "branl", "foutre",
];

export function fold(name) {
  return name
    .normalize("NFD").replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/0/g, "o").replace(/1/g, "i").replace(/3/g, "e")
    .replace(/4/g, "a").replace(/5/g, "s").replace(/7/g, "t")
    .replace(/[_.\-]/g, "");
}

/** "" if the name is fine, else "invalid" or "rude". */
export function checkName(name) {
  if (typeof name !== "string" || !NAME_RE.test(name)) return "invalid";
  const f = fold(name);
  if (RUDE.some((w) => f.includes(w))) return "rude";
  return "";
}

export function isPlayerId(id) {
  return typeof id === "string" && /^[0-9a-f]{32}$/.test(id);
}

const int = (v) => Number.isInteger(v) && v >= 0;
const num = (v) => typeof v === "number" && Number.isFinite(v) && v >= 0;

/** The cleaned score, or null if it is malformed or impossible. */
export function checkScore(b) {
  if (!b || !MODES.includes(b.mode)) return null;
  const { score, lines, level, pieces, time } = b;
  if (!int(score) || !int(lines) || !int(level) || !int(pieces) || !num(time)) return null;
  if (level < 1 || level > 99 || time > 86400 || lines > 100000) return null;
  // every cleared line needs 10 cells, every piece brings 4
  if (pieces * 4 < lines * 10) return null;
  // nobody keeps up more than 12 pieces a second
  if (pieces > 12 * time + 10) return null;
  // the best clear (back-to-back T-spin triple or perfect clear) is worth
  // under 2000 points a line per level; combos add 50 x combo x level;
  // drops add at most 2 points per row, 40 rows a piece
  if (score > level * (2000 * lines + 25 * lines * lines) + 80 * pieces) return null;
  switch (b.mode) {
    case "marathon":
      if (lines > 150 || level > 15) return null;
      break;
    case "sprint":
      // a sprint only counts when the 40 lines are cleared
      if (lines < 40 || lines > 43 || time < 10) return null;
      break;
    case "ultra":
      if (time > 181 || level > 15) return null;
      break;
  }
  return {
    mode: b.mode, score, lines, level, pieces,
    time: Math.round(time * 1000) / 1000,
    version: typeof b.version === "string" ? b.version.slice(0, 16) : "",
  };
}

/** True if run a beats run b (same order as the game's local records). */
export function better(mode, a, b) {
  if (mode === "sprint") return a.time < b.time;
  if (a.score !== b.score) return a.score > b.score;
  if (a.lines !== b.lines) return a.lines > b.lines;
  return a.time < b.time;
}
