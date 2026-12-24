class_name Haptics
## Controller rumble, and phone vibration. Driven by the same "shake" the camera feels, so what you see and what
## you feel always match: your own broadside is a short kick, a hit thumps, a powder keg,
## a tidal wave or a Scorchasaur stomp nearby is a big, long rumble.
## Can be turned off in the menu; remembered in user://settings.cfg.

const SETTINGS := "user://settings.cfg"

static var enabled := true
static var _loaded := false
static var _until := 0.0       # when the current rumble ends
static var _strength := 0.0    # so a small bump never cuts short a big explosion


static func is_enabled() -> bool:
	if not _loaded:
		_loaded = true
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS)
		enabled = cfg.get_value("input", "rumble", true)
	return enabled


static func toggle() -> bool:
	enabled = not is_enabled()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("input", "rumble", enabled)
	cfg.save(SETTINGS)
	if enabled:
		pulse(0.6, 0.4, 0.25)   # a little buzz so you know it's on
	return enabled


## weak = the high-frequency motor, strong = the heavy low one, both 0..1.
static func pulse(weak: float, strong: float, seconds: float) -> void:
	if not is_enabled():
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty() and not OS.has_feature("mobile"):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var s := maxf(weak, strong)
	if now < _until and s < _strength:
		return
	_until = now + seconds
	_strength = s
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(int(clampf(seconds * 700.0, 20.0, 300.0)), clampf(s, 0.1, 1.0))
	for pad in pads:
		Input.start_joy_vibration(pad, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


## Maps a camera-shake amount (about 2 for a graze, 14 for a boss dying) to a rumble.
static func from_shake(amount: float) -> void:
	var k := clampf(amount / 14.0, 0.0, 1.0)
	if k < 0.05:
		return
	pulse(0.25 + 0.75 * k, k * k, 0.08 + k * 0.4)


static func stop() -> void:
	for pad in Input.get_connected_joypads():
		Input.stop_joy_vibration(pad)
	_until = 0.0
	_strength = 0.0
