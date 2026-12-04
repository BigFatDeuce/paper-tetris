extends MenuPage
## Picks the name shown on the online leaderboards: an on-screen keyboard
## for gamepad, mouse and touch; a physical keyboard types directly.

const ROWS := ["ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ-_.é", "0123456789"]
const SPECIAL := ["shift", "del", "ok"]
const SPECIAL_TEXT := {"shift": "Aa", "del": "Erase", "ok": "OK"}
const KEY_W := 58

var text := ""
var _lower := false
var _busy := false
var _r := 0
var _c := 0
var _name_lbl: Label
var _status: Label
var _keys: Array = []        # rows of Labels, the last row = SPECIAL
var _stick := {}


func _init() -> void:
	title = "YOUR NAME"
	tab_color = "gold"
	menu_width = 640


func _ready() -> void:
	super._ready()
	menu.visible = false
	text = Online.player_name
	_name_lbl = UIKit.label("", 4, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	extra.add_child(_name_lbl)
	var grid := VBoxContainer.new()
	grid.add_theme_constant_override("separation", 2)
	extra.add_child(grid)
	for r in ROWS.size() + 1:
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 6 if r < ROWS.size() else 30)
		grid.add_child(hb)
		var row: Array = []
		var count: int = ROWS[r].length() if r < ROWS.size() else SPECIAL.size()
		for c in count:
			var l := UIKit.label("", 3, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
			l.custom_minimum_size = Vector2(KEY_W if r < ROWS.size() else 150, 54)
			l.mouse_filter = Control.MOUSE_FILTER_STOP
			var rr := r
			var cc := c
			l.gui_input.connect(func(ev: InputEvent):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					_r = rr
					_c = cc
					_press()
					accept_event())
			hb.add_child(l)
			row.append(l)
		_keys.append(row)
	_status = UIKit.label("", 2, UIKit.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	extra.add_child(_status)
	_status.text = tr("Shown on the online leaderboards. 3 to 12 letters, digits, - _ .")
	_redraw()


func _key_text(r: int, c: int) -> String:
	if r >= ROWS.size():
		return tr(SPECIAL_TEXT[SPECIAL[c]])
	var ch: String = ROWS[r][c]
	return ch.to_lower() if _lower else ch.to_upper()


func _redraw() -> void:
	_name_lbl.text = text + ("_" if text.length() < Online.NAME_MAX else "")
	for r in _keys.size():
		for c in (_keys[r] as Array).size():
			var l: Label = _keys[r][c]
			l.text = _key_text(r, c)
			var sel := r == _r and c == _c
			l.add_theme_color_override("font_color", UIKit.SELECT if sel else UIKit.INK)
			l.scale = Vector2(1.15, 1.15) if sel else Vector2.ONE
			l.pivot_offset = l.custom_minimum_size * 0.5


func _type(ch: String) -> void:
	if text.length() < Online.NAME_MAX and Online.NAME_CHARS.contains(ch):
		text += ch
		Audio.sfx("menu_tick")
	else:
		Audio.sfx("menu_deny")
	_redraw()


func _erase() -> void:
	if text.is_empty():
		Audio.sfx("menu_deny")
		return
	text = text.left(-1)
	Audio.sfx("menu_back")
	_redraw()


func _press() -> void:
	if _busy:
		return
	if _r < ROWS.size():
		_type(_key_text(_r, _c))
		return
	match SPECIAL[_c]:
		"shift":
			_lower = not _lower
			Audio.sfx("menu_tick")
			_redraw()
		"del":
			_erase()
		"ok":
			_confirm()


func _confirm() -> void:
	if not Online.valid_name(text):
		Audio.sfx("menu_deny")
		_status.text = tr("3 to 12 letters, digits, - _ .")
		return
	_busy = true
	_status.text = tr("Saving...")
	var err: String = await Online.set_player_name(text)
	_busy = false
	if not is_inside_tree():
		return
	match err:
		"":
			Audio.sfx("menu_select")
			nav.pop()
			return
		"taken": _status.text = tr("This name is already taken.")
		"rude": _status.text = tr("Please choose another name.")
		"invalid": _status.text = tr("3 to 12 letters, digits, - _ .")
		_: _status.text = tr("No connection. Try again later.")
	Audio.sfx("menu_deny")


func _move(dr: int, dc: int) -> void:
	var last := ROWS.size()
	if dr != 0:
		var frac := (_c + 0.5) / float((_keys[_r] as Array).size())
		_r = wrapi(_r + dr, 0, last + 1)
		_c = clampi(int(frac * (_keys[_r] as Array).size()), 0, (_keys[_r] as Array).size() - 1)
	else:
		_c = wrapi(_c + dc, 0, (_keys[_r] as Array).size())
	Audio.sfx("menu_move")
	_redraw()


func _input(event: InputEvent) -> void:
	# a physical keyboard types straight into the name
	if not visible or _busy or not (event is InputEventKey) or not event.pressed:
		return
	var k := event as InputEventKey
	if k.keycode == KEY_BACKSPACE:
		_erase()
	elif k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_confirm()
	elif k.keycode == KEY_ESCAPE:
		back()
	elif k.unicode > 32 and Online.NAME_CHARS.contains(char(k.unicode)) and not k.ctrl_pressed:
		_type(char(k.unicode))
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _busy or event.is_echo():
		return
	if event is InputEventJoypadMotion:
		var fresh := false
		for a: String in ["ui_down", "ui_up", "ui_left", "ui_right"]:
			if event.is_action(a):
				var on := event.is_action_pressed(a)
				fresh = fresh or (on and not _stick.get(a, false))
				_stick[a] = on
		if not fresh:
			return
	if event.is_action_pressed("ui_up"):
		_move(-1, 0)
	elif event.is_action_pressed("ui_down"):
		_move(1, 0)
	elif event.is_action_pressed("ui_left"):
		_move(0, -1)
	elif event.is_action_pressed("ui_right"):
		_move(0, 1)
	elif event.is_action_pressed("ui_accept"):
		_press()
	elif event.is_action_pressed("ui_cancel"):
		if text.is_empty():
			back()
		else:
			_erase()
	else:
		return
	get_viewport().set_input_as_handled()


func back() -> void:
	Audio.sfx("menu_back")
	nav.pop()
