extends MenuPage
## Online leaderboards: the 10 best players of each mode and your own best.

var mode := 0
var _table: GridContainer
var _me: GridContainer
var _status: Label
var _req := 0                # only the latest request may fill the table


func _init() -> void:
	title = "ONLINE RANKINGS"
	tab_color = "green"
	menu_width = 820
	center_on = Vector2(960, 590)


func _ready() -> void:
	super._ready()
	mode = GameRules.mode_from_id(str(Settings.get_value("last_mode")))
	if not GameRules.mode_id(mode) in Online.MODES:
		mode = GameRules.Mode.MARATHON
	_table = _grid()
	extra.add_child(_table)
	var sep := ColorRect.new()
	sep.color = Color(UIKit.INK_SOFT, 0.3)
	sep.custom_minimum_size = Vector2(0, 3)
	extra.add_child(sep)
	_me = _grid()
	extra.add_child(_me)
	_status = UIKit.label("", 2, UIKit.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	extra.add_child(_status)


func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 2)
	return g


func _modes() -> Array:
	return [GameRules.Mode.MARATHON, GameRules.Mode.SPRINT, GameRules.Mode.ULTRA, GameRules.Mode.ENDLESS]


func _name_value() -> String:
	return Online.player_name if Online.player_name != "" else tr("Choose...")


func build_items() -> Array:
	return [
		{"id": "mode", "text": "Mode", "value": GameRules.mode_name(mode)},
		{"id": "name", "text": "Your Name", "info": _name_value()},
		{"id": "send", "text": "Send My Scores", "value": "On" if Online.enabled() else "Off"},
	]


func open() -> void:
	_fill({})
	_load()
	await super.open()
	if Online.player_name == "":
		menu.select_id("name")
		moved("name")


func moved(id: String) -> void:
	match id:
		"mode": set_hint("")
		"name": set_hint("Choose a name to appear in the rankings." if Online.player_name == "" else "Change the name shown in the rankings.")
		"send": set_hint("Your finished runs are sent to the online rankings.")


func step(id: String, dir: int) -> void:
	match id:
		"mode":
			var ms := _modes()
			mode = ms[wrapi(ms.find(mode) + dir, 0, ms.size())]
			menu.set_value_text("mode", GameRules.mode_name(mode))
			_load()
		"send":
			Settings.set_value("online_scores", not Online.enabled())
			menu.set_value_text("send", "On" if Online.enabled() else "Off")
			if Online.enabled():
				_load()


func activate(id: String) -> void:
	if id == "name":
		nav.push(preload("res://src/menu/pages/name_page.gd").new())


func _load() -> void:
	_req += 1
	var req := _req
	var m := mode
	_status.text = tr("Loading...")
	var data: Dictionary = await Online.fetch_board(GameRules.mode_id(m))
	if req != _req or not is_inside_tree():
		return
	if data.has("error"):
		_fill({})
		_status.text = tr("No connection to the online rankings.")
		return
	_fill(data)


func _cell(t: String, color := UIKit.INK, right := false) -> Label:
	return UIKit.label(t, 2, color, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT)


func _row(g: GridContainer, rank: String, e: Dictionary, col: Color) -> void:
	var sprint := mode == GameRules.Mode.SPRINT
	g.add_child(_cell(rank, col))
	var who := str(e.get("name")) if e.get("name") != null else tr("(no name yet)")
	var name_cell := _cell(who, col)
	name_cell.custom_minimum_size.x = 250
	g.add_child(name_cell)
	if sprint:
		g.add_child(_cell(UIKit.format_time(float(e.get("time", 0.0))), col, true))
	else:
		g.add_child(_cell(UIKit.format_int(int(e.get("score", 0))), col, true))
	g.add_child(_cell(str(int(e.get("lines", 0))), col, true))
	g.add_child(_cell(str(e.get("date", "")), UIKit.INK_SOFT))


func _fill(data: Dictionary) -> void:
	for g: GridContainer in [_table, _me]:
		for c in g.get_children():
			g.remove_child(c)
			c.queue_free()
	var sprint := mode == GameRules.Mode.SPRINT
	for h: String in ["#", "NAME", "TIME" if sprint else "SCORE", "LINES", "DATE"]:
		_table.add_child(_cell(h, UIKit.RED))
	var top: Array = data.get("top", [])
	for i in 10:
		if i < top.size():
			var e: Dictionary = top[i]
			var mine: bool = Online.player_name != "" and str(e.get("name", "")) == Online.player_name
			_row(_table, "%d." % (i + 1), e, UIKit.GREEN if mine else (UIKit.BLUE if i == 0 else UIKit.INK))
		else:
			_table.add_child(_cell("%d." % (i + 1), UIKit.DISABLED))
			_table.add_child(_cell("-", UIKit.DISABLED))
			for k in 2:
				_table.add_child(_cell("-", UIKit.DISABLED, true))
			_table.add_child(_cell("", UIKit.DISABLED))
	_status.text = ""
	var me: Variant = data.get("me")
	if typeof(me) == TYPE_DICTIONARY:
		_row(_me, "%d." % int(me.get("rank", 0)), me, UIKit.GREEN)
		if Online.player_name == "":
			_status.text = tr("Choose a name so your score shows in the top 10.")
	elif data.has("top"):
		_status.text = tr("No online score of yours in this mode yet.")
