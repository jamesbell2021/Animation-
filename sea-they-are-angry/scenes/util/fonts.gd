class_name Fonts
extends RefCounted
## Typefaces: IM Fell English (old-print serif) for titles and warnings,
## Special Elite (typewriter, the keeper's logbook) for everyday text.
## Special Elite is also the project's default GUI font (project.godot).

const TITLE := "res://fonts/IMFellEnglishSC.ttf"
const SERIF := "res://fonts/IMFellEnglish.ttf"
const LOGBOOK := "res://fonts/SpecialElite.ttf"

static func get_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path)
	return null

static func title() -> Font:
	return get_font(TITLE)

static func serif() -> Font:
	return get_font(SERIF)

static func logbook() -> Font:
	return get_font(LOGBOOK)

## Apply the title face to a control if the font is available.
static func use_title(c: Control) -> void:
	var f := title()
	if f:
		c.add_theme_font_override("font", f)

static func use_serif(c: Control) -> void:
	var f := serif()
	if f:
		c.add_theme_font_override("font", f)

# A label's colour or size, or a bar's, only when it's not that already: set again, even to
# the same, it has its text shaped and its whole card laid out afresh (a third of a frame's
# work, once). For anything that says every frame what colour it ought to be.

static func ink(l: Control, c: Color) -> void:
	if l.get_theme_color("font_color") != c:
		l.add_theme_color_override("font_color", c)

static func size(l: Control, px: int) -> void:
	if l.get_theme_font_size("font_size") != px:
		l.add_theme_font_size_override("font_size", px)

static func fill(b: ProgressBar, c: Color) -> void:
	var box := b.get_theme_stylebox("fill") as StyleBoxFlat
	if box.bg_color != c:
		box.bg_color = c
