extends Node
## Online leaderboards (the Cloudflare Worker in server/) and the check for
## a newer release on GitHub.
##
## The player is a random id kept in user://online.cfg with their name; the
## leaderboard only shows names. Finished runs are queued per mode and sent
## in the background, so a run played offline goes up at the next launch.

signal update_available(version: String)

const API := "https://paper-tetris-scores.holy-c.men"
const RELEASES_API := "https://api.github.com/repos/BigFatDeuce/paper-tetris/releases/latest"
const RELEASES_PAGE := "https://github.com/BigFatDeuce/paper-tetris/releases/latest"
const PATH := "user://online.cfg"
const MODES := ["marathon", "sprint", "ultra", "endless"]
## characters a name may use: the ones the Paper Mario font can draw
## (keep in sync with server/src/rules.js)
const NAME_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-ÀÁÂÄÇÈÉÊËÌÍÎÏÑÒÓÔÖÙÚÛÜßàáâäçèéêëìíîïñòóôöùúûü"
const NAME_MIN := 3
const NAME_MAX := 12

var path := PATH
var api := API
var player := ""
var player_name := ""
var pending := {}            # mode -> run not yet accepted by the server
var latest_version := ""     # newer release found on GitHub, "" if none
var _flushing := false


func _ready() -> void:
	# PAPER_TETRIS_API points a dev build at a local `wrangler dev`
	if OS.get_environment("PAPER_TETRIS_API") != "":
		api = OS.get_environment("PAPER_TETRIS_API")
	load_cfg()
	if player == "":
		player = Crypto.new().generate_random_bytes(16).hex_encode()
		save_cfg()
	flush.call_deferred()
	check_update.call_deferred()


func load_cfg() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	var id := str(cfg.get_value("online", "player", ""))
	if id.length() == 32 and id.is_valid_hex_number():
		player = id
	player_name = str(cfg.get_value("online", "name", ""))
	var p: Variant = cfg.get_value("online", "pending", {})
	pending = p if typeof(p) == TYPE_DICTIONARY else {}


func save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("online", "player", player)
	cfg.set_value("online", "name", player_name)
	cfg.set_value("online", "pending", pending)
	cfg.save(path)


func enabled() -> bool:
	return bool(Settings.get_value("online_scores"))


static func valid_name(n: String) -> bool:
	if n.length() < NAME_MIN or n.length() > NAME_MAX:
		return false
	for c in n:
		if not NAME_CHARS.contains(c):
			return false
	return true


# ------------------------------------------------------------- leaderboards

## Queues a finished run and sends it (only modes with online rankings).
func submit(mode_id: String, run: Dictionary) -> void:
	if not enabled() or not mode_id in MODES:
		return
	var entry := {
		"score": int(run.get("score", 0)), "lines": int(run.get("lines", 0)),
		"level": int(run.get("level", 1)), "pieces": int(run.get("pieces", 0)),
		"time": float(run.get("time", 0.0)),
	}
	var old: Variant = pending.get(mode_id)
	if old == null or SaveData.is_better(mode_id, entry, old):
		pending[mode_id] = entry
		save_cfg()
	flush()


## Sends the queued runs. A run the server refuses is dropped; one that
## could not reach it stays for the next try.
func flush() -> void:
	if _flushing or not enabled() or pending.is_empty():
		return
	_flushing = true
	for mode_id: String in pending.keys():
		var body: Dictionary = pending[mode_id].duplicate()
		body["player"] = player
		body["mode"] = mode_id
		body["version"] = str(ProjectSettings.get_setting("application/config/version"))
		var res := await _request(HTTPClient.METHOD_POST, "/v1/score", body)
		if res.get("ok", false) or res.get("error", "") in ["score", "player", "mode"]:
			pending.erase(mode_id)
			save_cfg()
	_flushing = false


## {top: [{rank, name, score, lines, level, time}], me: {...} or null}, or
## {error: "network" / "server"}.
func fetch_board(mode_id: String) -> Dictionary:
	await flush()
	var url := "/v1/board?mode=%s&player=%s" % [mode_id, player]
	var data := await _request(HTTPClient.METHOD_GET, url)
	var me: Variant = data.get("me")
	# the server lost the name kept on this device: send it again
	if typeof(me) == TYPE_DICTIONARY and me.get("name") == null and player_name != "":
		if await set_player_name(player_name) == "taken":
			player_name = ""
			save_cfg()
		data = await _request(HTTPClient.METHOD_GET, url)
	return data


## "" when the name is saved, else "invalid", "rude", "taken" or "network".
func set_player_name(n: String) -> String:
	if not valid_name(n):
		return "invalid"
	var res := await _request(HTTPClient.METHOD_POST, "/v1/name", {"player": player, "name": n})
	if res.get("ok", false):
		player_name = str(res.get("name", n))
		save_cfg()
		return ""
	return str(res.get("error", "network"))


func _request(method: int, route: String, body: Variant = null) -> Dictionary:
	return await _http(method, api + route, body)


func _http(method: int, url: String, body: Variant = null) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var err := http.request(url, headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"error": "network"}
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "network"}
	var data: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		return {"error": "server"}
	return data


# ------------------------------------------------------------------ updates

## Looks for a newer release on GitHub (the web version is always current).
func check_update() -> void:
	if OS.has_feature("web"):
		return
	var res := await _http(HTTPClient.METHOD_GET, RELEASES_API)
	var tag := str(res.get("tag_name", "")).trim_prefix("v")
	if tag != "" and is_newer(tag, str(ProjectSettings.get_setting("application/config/version"))):
		latest_version = tag
		update_available.emit(tag)


func open_download_page() -> void:
	OS.shell_open(RELEASES_PAGE)


## "1.10.0" > "1.9.2": compares the numbers one by one.
static func is_newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false
