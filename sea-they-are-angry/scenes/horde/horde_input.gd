class_name HordeInput
extends RefCounted
## The fast game's controls. Each person playing on this machine has a "seat" with a
## device: the keyboard and mouse, or a gamepad. Every frame a seat is read into a plain
## dictionary (read()), which is also what a keeper on another machine sends over the
## LAN, so a Fighter never cares where its controls come from.
##
##   keyboard and mouse: WASD move, the mouse aims, left button fires, right button
##     sweeps the boathook, Space rolls, B builds (wheel or Q/E choose, left places,
##     right puts it away), Tab changes guns, F throws a petrol bomb, R mends, E takes
##     the harbour light when it's charged, V goes between overhead and third person,
##     Q (or the middle button) kicks, T talks to one of the seven (or shouts at them to run)
##   gamepad: left stick moves, right stick aims (and fires when pushed right over, or
##     the right trigger), LB sweeps, A rolls, Y builds (d-pad chooses, RT places,
##     B puts it away), X changes guns, LT throws, d-pad down mends, B takes the light, a click of
##     the right stick goes between overhead and third person, RB kicks,
##     d-pad up talks

const KEYBOARD := -1
const ACTIONS := ["left", "right", "up", "down", "aim_left", "aim_right", "aim_up", "aim_down",
	"fire", "sweep", "roll", "build", "next", "prev", "swap", "throw", "mend", "light", "view", "talk", "kick", "pick1", "pick2", "pick3", "cancel"]
## The right stick pushed this far fires as well as aims.
const STICK_FIRE := 0.82
const STICK_AIM := 0.3

## The device of each local seat (KEYBOARD or a joypad id).
static var seats: Array[int] = [KEYBOARD]
## Seat 0 alone: a pad may be picked up as well as the keyboard (whichever was last used).
static var solo_pad := -1
static var _solo_on_pad := false

static func act(seat: int, a: String) -> String:
	return "h%d_%s" % [seat, a]

## Set the seats for `n` people on this machine, from what's plugged in.
static func configure(n: int) -> void:
	var pads := Input.get_connected_joypads()
	seats = []
	solo_pad = -1
	if n <= 1:
		seats = [KEYBOARD]
		solo_pad = pads[0] if not pads.is_empty() else 0
	elif pads.size() >= n:
		for i in n:
			seats.append(pads[i])
	else:
		seats.append(KEYBOARD)
		for i in n - 1:
			seats.append(pads[i] if i < pads.size() else i)
	for s in seats.size():
		_bind(s, seats[s])
	if solo_pad >= 0:
		_bind(1, solo_pad)

static func label(seat: int) -> String:
	if seat >= seats.size():
		return ""
	var d := seats[seat]
	if d == KEYBOARD:
		return "keyboard and mouse"
	var n := Input.get_joy_name(d)
	return "gamepad %d%s" % [d + 1, "" if n != "" else " (not plugged in)"]

static func _bind(seat: int, device: int) -> void:
	for a: String in ACTIONS:
		var n := act(seat, a)
		if InputMap.has_action(n):
			InputMap.erase_action(n)
		InputMap.add_action(n, 0.2)
	if device == KEYBOARD:
		_key(seat, "left", KEY_A)
		_key(seat, "right", KEY_D)
		_key(seat, "up", KEY_W)
		_key(seat, "down", KEY_S)
		_mouse(seat, "fire", MOUSE_BUTTON_LEFT)
		_mouse(seat, "sweep", MOUSE_BUTTON_RIGHT)
		_key(seat, "sweep", KEY_SHIFT)
		_key(seat, "roll", KEY_SPACE)
		_key(seat, "build", KEY_B)
		_key(seat, "next", KEY_E)
		_key(seat, "prev", KEY_Q)
		_mouse(seat, "next", MOUSE_BUTTON_WHEEL_DOWN)
		_mouse(seat, "prev", MOUSE_BUTTON_WHEEL_UP)
		_key(seat, "swap", KEY_TAB)
		_key(seat, "throw", KEY_F)
		_key(seat, "mend", KEY_R)
		_key(seat, "light", KEY_E)
		_key(seat, "view", KEY_V)
		_key(seat, "talk", KEY_T)
		_key(seat, "kick", KEY_Q)
		_mouse(seat, "kick", MOUSE_BUTTON_MIDDLE)
		_key(seat, "pick1", KEY_1)
		_key(seat, "pick2", KEY_2)
		_key(seat, "pick3", KEY_3)
		_mouse(seat, "cancel", MOUSE_BUTTON_RIGHT)
		return
	_axis(seat, "left", device, JOY_AXIS_LEFT_X, -1.0)
	_axis(seat, "right", device, JOY_AXIS_LEFT_X, 1.0)
	_axis(seat, "up", device, JOY_AXIS_LEFT_Y, -1.0)
	_axis(seat, "down", device, JOY_AXIS_LEFT_Y, 1.0)
	_axis(seat, "aim_left", device, JOY_AXIS_RIGHT_X, -1.0)
	_axis(seat, "aim_right", device, JOY_AXIS_RIGHT_X, 1.0)
	_axis(seat, "aim_up", device, JOY_AXIS_RIGHT_Y, -1.0)
	_axis(seat, "aim_down", device, JOY_AXIS_RIGHT_Y, 1.0)
	_axis(seat, "fire", device, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_button(seat, "sweep", device, JOY_BUTTON_LEFT_SHOULDER)
	_button(seat, "roll", device, JOY_BUTTON_A)
	_button(seat, "kick", device, JOY_BUTTON_RIGHT_SHOULDER)
	_button(seat, "build", device, JOY_BUTTON_Y)
	_button(seat, "next", device, JOY_BUTTON_DPAD_RIGHT)
	_button(seat, "prev", device, JOY_BUTTON_DPAD_LEFT)
	_button(seat, "swap", device, JOY_BUTTON_X)
	_axis(seat, "throw", device, JOY_AXIS_TRIGGER_LEFT, 1.0)
	_button(seat, "mend", device, JOY_BUTTON_DPAD_DOWN)
	_button(seat, "light", device, JOY_BUTTON_B)
	_button(seat, "view", device, JOY_BUTTON_RIGHT_STICK)
	_button(seat, "talk", device, JOY_BUTTON_DPAD_UP)
	_button(seat, "pick1", device, JOY_BUTTON_X)
	_button(seat, "pick2", device, JOY_BUTTON_Y)
	_button(seat, "pick3", device, JOY_BUTTON_B)
	_button(seat, "cancel", device, JOY_BUTTON_B)

static func _key(seat: int, a: String, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(act(seat, a), ev)

static func _mouse(seat: int, a: String, b: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = b
	InputMap.action_add_event(act(seat, a), ev)

static func _button(seat: int, a: String, device: int, b: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = b
	InputMap.action_add_event(act(seat, a), ev)

static func _axis(seat: int, a: String, device: int, axis: JoyAxis, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = v
	InputMap.action_add_event(act(seat, a), ev)

## Notice which device seat 0 is using when alone.
static func note(ev: InputEvent) -> void:
	if solo_pad < 0:
		return
	if ev is InputEventJoypadButton and ev.pressed or ev is InputEventJoypadMotion and absf(ev.axis_value) > 0.5:
		_solo_on_pad = true
	elif ev is InputEventKey or ev is InputEventMouseButton or ev is InputEventMouseMotion and ev.relative.length() > 2.0:
		_solo_on_pad = false

static func on_pad(seat: int) -> bool:
	if seat < seats.size() and seats[seat] != KEYBOARD:
		return true
	return seat == 0 and solo_pad >= 0 and _solo_on_pad

static func blank() -> Dictionary:
	return {"move": Vector2.ZERO, "aim": Vector3.ZERO, "point": Vector3.INF, "fire": false, "sweep": false, "roll": false,
		"build": false, "next": false, "prev": false, "swap": false, "throw": false, "mend": false, "light": false, "view": false, "talk": false, "kick": false, "stick": Vector2.ZERO, "pick": 0, "cancel": false}

## This frame's controls for a seat. `mouse_point`: where the mouse meets the ground in
## that seat's view (INF if it doesn't); `from`: where the keeper stands.
static func read(seat: int, from: Vector3, mouse_point: Vector3) -> Dictionary:
	var c := blank()
	var s := seat
	# Alone on a pad: the pad's actions are bound under seat 1.
	if seat == 0 and solo_pad >= 0 and _solo_on_pad:
		s = 1
	var pad := on_pad(seat)
	c["move"] = Input.get_vector(act(s, "left"), act(s, "right"), act(s, "up"), act(s, "down"))
	c["fire"] = Input.is_action_pressed(act(s, "fire"))
	if pad:
		var stick := Input.get_vector(act(s, "aim_left"), act(s, "aim_right"), act(s, "aim_up"), act(s, "aim_down"))
		c["stick"] = stick
		if stick.length() > STICK_AIM:
			c["aim"] = Vector3(stick.x, 0.0, stick.y).normalized()
			c["point"] = from + (c["aim"] as Vector3) * 9.0 * clampf(stick.length(), 0.4, 1.0)
			if stick.length() > STICK_FIRE:
				c["fire"] = true
	elif mouse_point != Vector3.INF:
		var d := mouse_point - from
		d.y = 0.0
		c["point"] = mouse_point
		if d.length() > 0.15:
			c["aim"] = d.normalized()
	for a: String in ["sweep", "roll", "build", "next", "prev", "swap", "throw", "mend", "light", "view", "talk", "kick", "cancel"]:
		c[a] = Input.is_action_just_pressed(act(s, a))
	for i in 3:
		if Input.is_action_just_pressed(act(s, "pick%d" % (i + 1))):
			c["pick"] = i + 1
	return c

## Which of the three knacks a seat pressed for this frame (0: none).
static func pick_pressed(seat: int) -> int:
	var s := 1 if seat == 0 and solo_pad >= 0 and _solo_on_pad else seat
	for i in 3:
		if Input.is_action_just_pressed(act(s, "pick%d" % (i + 1))):
			return i + 1
	return 0
