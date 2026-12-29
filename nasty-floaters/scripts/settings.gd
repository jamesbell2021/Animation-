class_name Settings
## Accessibility and control options, remembered in user://settings.cfg:
## bigger text, colour-blind colours, and which keys do what.

static var file := "user://settings.cfg"     # tests point this somewhere else
const TEXT_SCALES := [1.0, 1.2, 1.4]
const TEXT_NAMES := ["normal", "large", "extra large"]

## action -> [what it's called, main key, spare key]
const ACTIONS := {
	"sail_up": ["Raise sail", KEY_W, KEY_UP],
	"sail_down": ["Lower sail", KEY_S, KEY_DOWN],
	"steer_left": ["Steer left", KEY_A, KEY_LEFT],
	"steer_right": ["Steer right", KEY_D, KEY_RIGHT],
	"fire_port": ["Fire left guns", KEY_Q, KEY_J],
	"fire_starboard": ["Fire right guns", KEY_E, KEY_L],
	"drop_mine": ["Drop powder keg", KEY_SPACE, KEY_F],
	"scores": ["Show scores", KEY_TAB, KEY_NONE],
}
## Keys the game needs for itself.
const RESERVED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_F10, KEY_F11, KEY_1, KEY_2, KEY_3, KEY_4, KEY_N, KEY_R, KEY_BACKSPACE]

static var colorblind := false
static var text_size := 0
static var _custom := {}       # action -> key, only the ones that were changed
static var _id := ""           # see device_id


static func load_all() -> void:
	var cfg := ConfigFile.new()
	cfg.load(file)
	colorblind = cfg.get_value("access", "colorblind", false)
	text_size = clampi(cfg.get_value("access", "text_size", 0), 0, TEXT_SCALES.size() - 1)
	_custom = {}
	for a in ACTIONS:
		var k: int = cfg.get_value("keys", a, 0)
		if k != 0 and k != ACTIONS[a][1]:
			_custom[a] = k
	apply_keys()


static func save_value(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(file)     # load first, so the other settings in the file survive
	cfg.set_value(section, key, value)
	cfg.save(file)


## A random number that stands for this copy of the game, so a host can tell when the same player
## comes back. It says nothing about the person or the machine.
static func device_id() -> String:
	if _id == "":
		var cfg := ConfigFile.new()
		cfg.load(file)
		_id = cfg.get_value("player", "id", "")
		if _id.length() != 8 or not _id.is_valid_hex_number():
			_id = "%08x" % (randi() & 0xFFFFFFFF)
			save_value("player", "id", _id)
	return _id


static func text_scale() -> float:
	return TEXT_SCALES[text_size]


static func cycle_text() -> void:
	text_size = (text_size + 1) % TEXT_SCALES.size()
	save_value("access", "text_size", text_size)


static func toggle_colorblind() -> void:
	colorblind = not colorblind
	save_value("access", "colorblind", colorblind)


# --- Keys --------------------------------------------------------------------------------------

static func key_of(action: String) -> int:
	return _custom.get(action, ACTIONS[action][1])


static func key_name(action: String) -> String:
	return OS.get_keycode_string(_label_key(key_of(action))).to_upper()


## Keys are stored by position on the keyboard; show the letter printed there on this keyboard.
static func _label_key(k: int) -> int:
	if DisplayServer.get_name() == "headless":
		return k
	var shown := DisplayServer.keyboard_get_keycode_from_physical(k)
	return shown if shown != KEY_NONE else k


## Gives an action a new key. If another action had it, the two swap, so nothing is left without
## one. Returns "" or why the key can't be used.
static func bind(action: String, key: int) -> String:
	if key in RESERVED:
		return "%s is used by the game itself. Pick another key." % OS.get_keycode_string(key)
	var old := key_of(action)
	for other in ACTIONS:
		if other != action and key_of(other) == key:
			_set_key(other, old)
	_set_key(action, key)
	apply_keys()
	return ""


static func _set_key(action: String, key: int) -> void:
	if key == ACTIONS[action][1]:
		_custom.erase(action)
	else:
		_custom[action] = key
	save_value("keys", action, key)


static func reset_keys() -> void:
	_custom.clear()
	for a in ACTIONS:
		save_value("keys", a, ACTIONS[a][1])
	apply_keys()


static func apply_keys() -> void:
	var taken := {}
	for a in ACTIONS:
		taken[key_of(a)] = true
	for a in ACTIONS:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.25)
		for e in InputMap.action_get_events(a):
			if e is InputEventKey:
				InputMap.action_erase_event(a, e)
		_add_key(a, key_of(a))
		var spare: int = ACTIONS[a][2]
		if spare != KEY_NONE and not taken.has(spare):
			_add_key(a, spare)


static func _add_key(action: String, key: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key as Key
	InputMap.action_add_event(action, e)
