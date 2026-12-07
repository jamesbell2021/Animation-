class_name Festive
## Christmas mode: snow, Santa hats, fairy lights, Christmas trees, presents and a festive tune.
## "auto" (the default) switches it on from 1 December to 6 January (Twelfth Night); it can be
## forced on or off from the menu, or with --festive / --nofestive on the command line.
## Purely cosmetic and decided on each PC, so it never affects the network game.

const SETTINGS := "user://settings.cfg"
const CHOICES := ["auto", "on", "off"]

static var choice := "auto"
static var _forced := ""
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	choice = cfg.get_value("display", "festive", "auto")
	if not choice in CHOICES:
		choice = "auto"


## Command-line override for this run only (used for testing and screenshots).
static func force(on: bool) -> void:
	_forced = "on" if on else "off"


static func in_season() -> bool:
	var d := Time.get_date_dict_from_system()
	return d.month == 12 or (d.month == 1 and d.day <= 6)


static func is_on() -> bool:
	_load()
	var c := _forced if _forced != "" else choice
	if c == "auto":
		return in_season()
	return c == "on"


## Cycles auto -> on -> off and saves it. Returns the new choice.
static func cycle() -> String:
	_load()
	_forced = ""
	choice = CHOICES[(CHOICES.find(choice) + 1) % CHOICES.size()]
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("display", "festive", choice)
	cfg.save(SETTINGS)
	return choice


static func label() -> String:
	_load()
	if choice == "auto":
		return "Festive: auto (%s)" % ("on" if is_on() else "off")
	return "Festive: %s" % choice
