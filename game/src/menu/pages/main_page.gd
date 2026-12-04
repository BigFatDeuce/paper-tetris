extends MenuPage
## Root of the menu: PLAY, GAME MODES, RECORDS, OPTIONS, CREDITS, QUIT.

const HINTS := {
	"play": "",
	"modes": "Marathon, Sprint, Ultra, Endless, Practice.",
	"records": "Your best runs, saved on this computer.",
	"online": "The 10 best players of each mode, worldwide.",
	"options": "Sound, controls, gameplay and display.",
	"credits": "Who made all this paper.",
	"quit": "See you soon!",
}


func _init() -> void:
	title = "MENU"
	tab_color = "red"
	menu_width = 420
	center_on = Vector2(960, 700)


func build_items() -> Array:
	var items := []
	if Online.latest_version != "":
		items.append({"id": "update", "text": tr("Update %s Available!") % Online.latest_version})
	items += [
		{"id": "play", "text": "Play"},
		{"id": "modes", "text": "Game Modes"},
		{"id": "records", "text": "Records"},
		{"id": "online", "text": "Online Rankings"},
		{"id": "options", "text": "Options"},
		{"id": "credits", "text": "Credits"},
	]
	# a web page cannot close its own tab
	if not OS.has_feature("web"):
		items.append({"id": "quit", "text": "Quit"})
	return items


func _ready() -> void:
	super._ready()
	# the release check answers a moment after start: add the entry then
	Online.update_available.connect(_on_update)


func _on_update(_version: String) -> void:
	var keep := menu.current_id()
	refresh()
	menu.select_id(keep)
	moved(keep)


func open() -> void:
	await super.open()
	if menu.current_id() == "update":
		menu.select_id("play")
		moved("play")


func moved(id: String) -> void:
	if id == "update":
		set_hint(tr("Version %s is out: open the download page.") % Online.latest_version)
	elif id == "play":
		var m := GameRules.mode_from_id(str(Settings.get_value("last_mode")))
		var t := tr(GameRules.mode_name(m))
		if m in [GameRules.Mode.MARATHON, GameRules.Mode.ENDLESS, GameRules.Mode.PRACTICE]:
			t += tr(", level %d") % int(Settings.get_value("last_level"))
		set_hint(tr("Start %s.") % t)
	else:
		set_hint(HINTS.get(id, ""))


func activate(id: String) -> void:
	match id:
		"update":
			Online.open_download_page()
		"play":
			nav.start_last()
		"modes":
			nav.push(preload("res://src/menu/pages/modes_page.gd").new())
		"records":
			nav.push(preload("res://src/menu/pages/records_page.gd").new())
		"online":
			nav.push(preload("res://src/menu/pages/online_page.gd").new())
		"options":
			nav.push(preload("res://src/menu/pages/options_page.gd").new())
		"credits":
			nav.go_credits()
		"quit":
			var c := preload("res://src/menu/pages/confirm_page.gd").new()
			c.question = "Quit Paper Tetris?"
			c.on_yes = func(): nav.quit_game()
			nav.push(c)


func back() -> void:
	Audio.sfx("menu_deny")
