class_name StoryPages
extends CanvasLayer
## The keeper's log, shown a page at a time: the whole screen is an open logbook (cream
## ruled paper, a darker edge, the spine's shadow down the left), each page a pencil
## drawing set a little off-square with a typed line or two under it. The drawing comes
## in as if being drawn, then the entry types itself out along the ruled lines.
##
##   var book := StoryPages.open(self, StoryText.intro(), "title")
##   book.finished.connect(...)
##
## A page is {"image": "res://art/story/intro_1.png" (or "" for words alone),
## "text": String, "date": String (a small heading, optional)}. Any key, click or pad
## button turns the page; a page turns itself after about nine seconds; holding Esc (or
## Start or B on a pad) for half a second skips the rest. `finished` is emitted once the
## screen has gone dark after the last page (or the skip); the book then clears and
## frees itself. It runs while the tree is paused and never pauses or unpauses it.
##
## The entries are set in Special Elite (Fonts.LOGBOOK, the typed log the HUD's reports
## already use): it sits on the ruled lines and stays readable at a distance, where IM
## Fell in pencil grey went thin and faint over the rules. Dates are IM Fell small caps.

signal finished

## A page turns by itself this long after its last word is down, and never sooner than
## TURN_AFTER.
const TURN_AFTER := 9.0
const HELD_BEAT := 4.2
## The drawing's pencilling-in, when the words start under it, the entry's typing
## (letters a second, with a breath at each stop), the page's turning.
const DRAW_TIME := 3.4
const WORDS_FROM := 1.9
const TYPE_RATE := 30.0
const STOP_PAUSE := 0.55
const COMMA_PAUSE := 0.2
const FLIP_TIME := 0.45
const SKIP_HOLD := 0.5
const FADE_OUT := 0.35
## A time in a page's direction that is this much or more is counted from the entry's
## last letter (StoryText.W + 0.3: a third of a second after the words are down).
const AFTER_WORDS := 100.0
## How long a drawing's slow move across itself takes.
const VIEW_TIME := 15.0
const PENCIL := Color(0.20, 0.20, 0.23)
const FAINT := Color(0.20, 0.20, 0.23, 0.6)
## The stills' own paper (shaders/sketch.gdshader's `paper`): divided out, so only the
## pencil is laid on the page and the ruled lines show through the drawing.
const STILL_PAPER := Color(0.945, 0.925, 0.87)
const STILL_SHAPE := 1200.0 / 760.0
## How far off-square each drawing sits, in degrees, page after page.
const TILTS := [-1.1, 0.7, -0.5, 1.0]
## The layout is drawn for a screen 900 high and scaled to the one there is.
const DESIGN_H := 900.0
const SPINE := 96.0
const MARGIN := 182.0
const RULE_TOP := 92.0
const RULE_GAP := 46.0
const PLATE_TOP := 76.0
const PLATE_H := 612.0
const ENTRY_W := 1080.0
const ENTRY_SIZE := 30
const WORDS_SIZE := 38
const DATE_SIZE := 27
const HINT_SIZE := 16

const BOOK_SHADER := """
shader_type canvas_item;
// The open logbook: ruled cream paper, a red margin line, the fold's shadow, edges
// gone brown, and the shadow that crosses as a page turns.
uniform vec2 size = vec2(1600.0, 900.0);
uniform float spine = 96.0;
uniform float margin = 182.0;
uniform float rule_top = 92.0;
uniform float rule_gap = 46.0;
uniform float unit = 1.0;
uniform float turn = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return v;
}
void fragment() {
	vec2 px = UV * size;
	vec2 u = px / unit;
	vec3 paper = vec3(0.925, 0.893, 0.80);
	// Foxing and the paper's tooth.
	paper *= 1.0 - (fbm(u * 0.006) - 0.5) * 0.09;
	paper -= (vnoise(u * 0.9) - 0.5) * 0.022;
	paper -= smoothstep(0.82, 1.0, vnoise(vec2(u.x * 0.02, u.y * 0.7))) * 0.012;
	// The rules, and the margin line.
	float dx = px.x - spine;
	float on_page = step(0.0, dx);
	float r = abs(fract((px.y - rule_top) / rule_gap + 0.5) - 0.5) * rule_gap;
	float rule = (1.0 - smoothstep(0.4 * unit, 1.3 * unit, r)) * step(rule_top - rule_gap * 0.5, px.y);
	rule *= 0.75 + 0.25 * vnoise(vec2(u.x * 0.05, floor((px.y - rule_top) / rule_gap + 0.5)));
	paper = mix(paper, vec3(0.50, 0.60, 0.72), rule * 0.34);
	float m = 1.0 - smoothstep(0.5 * unit, 1.5 * unit, abs(px.x - margin));
	paper = mix(paper, vec3(0.74, 0.36, 0.34), m * 0.38 * on_page);
	// The fold: its shadow on both pages, the dark line of the gutter, and the page
	// rising out of it.
	float g = abs(dx) / unit;
	paper *= 1.0 - exp(-g / 46.0) * 0.6;
	paper *= 1.0 - (1.0 - smoothstep(0.0, 2.5, g)) * 0.5;
	float rise = (dx / unit - 120.0) / 70.0;
	paper *= 1.0 + exp(-rise * rise) * 0.025;
	paper *= mix(0.9, 1.0, on_page);
	// Edges gone brown with handling.
	vec2 e = min(px, size - px) / unit;
	float edge = 1.0 - smoothstep(0.0, 150.0, min(e.x, e.y) + (fbm(u * 0.012) - 0.5) * 70.0);
	vec2 c = UV - 0.5;
	float corner = smoothstep(0.42, 0.78, length(c * vec2(1.0, 1.1)));
	paper = mix(paper, paper * vec3(0.66, 0.55, 0.42), clamp(edge * 0.55 + corner * 0.4, 0.0, 0.85));
	// A page turning: its shadow sweeps from the right edge to the fold.
	if (turn > 0.0 && turn < 1.0) {
		float at = mix(size.x + 200.0 * unit, spine - 200.0 * unit, turn);
		float off = (px.x - at) / (150.0 * unit);
		float band = exp(-off * off);
		paper *= 1.0 - band * 0.42 * sin(turn * 3.14159);
	}
	COLOR = vec4(paper, 1.0);
}
"""

const PLATE_SHADER := """
shader_type canvas_item;
render_mode blend_mul;
// A still laid on the page: its own paper is divided out and the pencil multiplied on,
// so the ruled lines run through the drawing. `drawn` (0 to 1) pencils it in: the hard
// lines first, patch by patch across the plate, then the shading laid over them stroke
// by stroke along the hatching. Once down it does not sit still: the line boils a
// little as a drawn film's does, the view creeps across it (`view`), and the weather
// of the entry moves in it (rain, fog, the light's beam, the dark coming, a wash of
// blue), all of it in pencil or in the rubbing out of pencil.
uniform sampler2D still : filter_linear_mipmap, repeat_disable;
uniform vec3 still_paper = vec3(0.945, 0.925, 0.87);
uniform vec2 size = vec2(870.0, 552.0);
uniform float drawn = 1.0;
uniform float ink = 1.0;
uniform float time = 0.0;
uniform float boil = 0.0;
uniform vec3 view = vec3(0.5, 0.5, 1.0);
uniform float rain = 0.0;
uniform float fog = 0.0;
uniform vec2 fog_dir = vec2(-1.0, 0.0);
uniform float beam = 0.0;
uniform vec2 beam_at = vec2(0.5, 0.3);
uniform float beam_ang = 0.0;
uniform float beam_len = 0.6;
uniform float dark = 0.0;
uniform float dark_front = 0.0;
uniform float wash = -1.0;
uniform float wash_y = 0.8;
uniform float stark = 0.0;
uniform float writhe = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return v;
}
void fragment() {
	vec2 px = UV * size;
	// The line's boil: the whole drawing redrawn a hair off, a few times a second.
	vec2 jit = (vec2(vnoise(px * 0.035 + boil * 17.3), vnoise(px * 0.035 + boil * 31.7 + 9.0)) - 0.5) * 2.6 / size;
	vec2 suv = (UV - 0.5) * view.z + view.xy + jit;
	// What lives in it stirs (on twos, as a model moved by hand between frames does).
	float wt = floor(time * 9.0) / 9.0;
	suv.x += sin(suv.y * 11.0 + wt * 1.7) * 0.0035 * writhe * (1.0 - suv.y);
	suv.y += sin(suv.x * 9.0 - wt * 1.3) * 0.0025 * writhe;
	vec2 sp = suv * size;
	vec3 c = clamp(texture(still, suv).rgb / still_paper, 0.0, 1.0);
	float mark = 1.0 - dot(c, vec3(0.299, 0.587, 0.114));
	// Bare paper in the still is bare page here, grain and all.
	c = mix(vec3(1.0), c, smoothstep(0.03, 0.10, mark));
	// Lightning: for an instant only the blacks.
	c = mix(c, vec3(smoothstep(0.42, 0.62, 1.0 - mark)), stark * 0.75);
	// The dark coming over it from the west: graphite scumbled on.
	if (dark > 0.001) {
		float m = smoothstep(dark_front + 0.14, dark_front - 0.14, suv.x + (vnoise(sp * 0.01) - 0.5) * 0.25);
		float h = 0.5 + 0.5 * vnoise(vec2((sp.x + sp.y) * 0.33, (sp.x - sp.y) * 0.012));
		vec2 e = (UV - 0.5) * vec2(2.0, 2.1);
		float within = 1.0 - smoothstep(0.55, 1.0, length(e) + (vnoise(px * 0.02) - 0.5) * 0.25);
		c *= 1.0 - dark * m * h * 0.5 * within;
	}
	// The sky washed blue from the west: the one colour in the book.
	if (wash > -0.5) {
		float sky = 1.0 - smoothstep(wash_y - 0.07, wash_y + 0.02, suv.y + (vnoise(sp * 0.012) - 0.5) * 0.07);
		float front = smoothstep(wash, wash - 0.3, suv.x + (fbm(sp * 0.006) - 0.5) * 0.4);
		// Laid with a wet brush: a ragged edge well inside the drawing's own, thinner
		// toward the horizon, the pigment pooled where the brush stopped.
		vec2 q = abs(UV - 0.5) * 2.0;
		float out_by = length(max(q - vec2(0.5, 0.42), 0.0)) + (fbm(px * 0.011) - 0.5) * 0.34;
		float within = 1.0 - smoothstep(0.1, 0.3, out_by);
		float m = sky * front * within;
		float keep = 1.0 - smoothstep(0.3, 0.6, mark);
		c = mix(c, vec3(1.0), m * 0.8 * keep);
		float pool = max(front * (1.0 - front), within * (1.0 - within)) * 4.0;
		float gran = 0.75 + 0.5 * fbm(sp * 0.02) + 0.12 * (vnoise(sp * 0.3) - 0.5);
		float thin = mix(0.45, 1.0, smoothstep(wash_y, wash_y - 0.5, suv.y));
		c *= mix(vec3(1.0), vec3(0.60, 0.77, 0.92), clamp(m * keep * thin * (0.62 * gran + 0.3 * pool), 0.0, 1.0));
	}
	// The light's beam: ruled faintly and rubbed out inside.
	if (beam > 0.001) {
		vec2 dv = (suv - beam_at) * vec2(size.x / size.y, 1.0);
		float r = length(dv);
		float da = abs(mod(atan(dv.y, dv.x) - beam_ang + 3.14159, 6.28318) - 3.14159);
		float w = 0.13;
		float reach = smoothstep(beam_len, beam_len * 0.55, r) * smoothstep(0.0, 0.03, r);
		float inside_beam = smoothstep(w, w * 0.6, da) * reach;
		float edge = (1.0 - smoothstep(0.0, 0.012, abs(da - w))) * reach * (0.6 + 0.4 * vnoise(sp * 0.08));
		float halo = smoothstep(0.075, 0.0, r);
		c = mix(c, vec3(1.0), max(inside_beam * 0.85, halo) * beam);
		c *= 1.0 - edge * 0.5 * beam;
		// And what is outside it a shade darker, so it reads on bare sky.
		c *= 1.0 - (1.0 - inside_beam) * (1.0 - halo) * 0.16 * beam * smoothstep(0.75, 0.1, r) * (0.6 + 0.4 * vnoise(vec2((sp.x + sp.y) * 0.3, (sp.x - sp.y) * 0.012)));
	}
	// Fog: the pencil rubbed away where it lies, with a soft grey lip.
	if (fog > 0.001) {
		float f = fbm(suv * vec2(3.0, 5.5) - fog_dir * time * 0.045);
		float side = dot(suv - 0.5, -fog_dir);
		float thr = 1.0 - fog * 1.15;
		float m = smoothstep(thr - 0.16, thr + 0.16, f + 0.22 + side * 0.7 * (1.0 - fog)) * smoothstep(0.0, 0.08, fog);
		c = mix(c, vec3(1.0), m * 0.8);
		c *= 1.0 - m * (1.0 - m) * 0.42;
	}
	// Rain: short slanting strokes.
	if (rain > 0.001) {
		vec2 d = normalize(vec2(-0.3, 1.0));
		vec2 pn = vec2(d.y, -d.x);
		float col = dot(sp, pn) / 8.0;
		float cid = floor(col);
		float along = dot(sp, d) / 80.0 - time * (4.5 + hash(vec2(cid, 1.0)) * 2.5) + hash(vec2(cid, 3.0)) * 10.0;
		float seg = fract(along);
		float on = step(0.66, hash(vec2(cid, floor(along))));
		float line = on * smoothstep(0.0, 0.1, seg) * smoothstep(0.65, 0.35, seg) * (1.0 - smoothstep(0.12, 0.3, abs(fract(col) - 0.5)));
		c *= 1.0 - line * 0.36 * rain;
	}
	// Pencilling it in. Lines: patch by patch, working across from the top left.
	float p_line = clamp(drawn / 0.6, 0.0, 1.0);
	vec2 cell = floor(px / 110.0);
	float t_line = (UV.x * 0.6 + UV.y * 0.4) * 0.62 + hash(cell) * 0.3;
	float line_show = smoothstep(t_line, t_line + 0.07, p_line + (vnoise(px * 0.05) - 0.5) * 0.06);
	// Shading: stroke by stroke along the hatching, each stroke run from one end.
	float p_shade = clamp((drawn - 0.3) / 0.7, 0.0, 1.0);
	float across = (px.x + px.y) * 0.7071 / 22.0;
	float sid = floor(across + (vnoise(px * 0.02) - 0.5) * 0.8);
	float h = hash(vec2(sid, 7.0));
	float run = (px.x - px.y + size.y) / (size.x + size.y);
	run = mix(run, 1.0 - run, step(0.5, hash(vec2(sid, 2.0))));
	float begin = (sid * 22.0 / ((size.x + size.y) * 0.7071)) * 0.5 + h * 0.3;
	float shade_show = smoothstep(run - 0.04, run + 0.04, (p_shade - begin) / 0.2);
	float is_line = smoothstep(0.34, 0.56, mark);
	float show = mix(shade_show, max(shade_show, line_show), is_line);
	show = max(show, line_show * 0.12);
	show = mix(show, 1.0, step(1.0, drawn));
	vec2 b = min(UV, 1.0 - UV);
	float inside = smoothstep(0.0, 0.05, min(b.x, b.y));
	COLOR = vec4(mix(vec3(1.0), c, show * ink * inside), 1.0);
}
"""

const LIGHT_SHADER := """
shader_type canvas_item;
render_mode blend_mul;
// The room the book lies in, as it falls on the page: an oil lamp's pool of light that
// breathes and gutters, the dark beyond it, the writer's hand across the page, rain on
// the window running down as shadow, lightning with the window's glazing bars in it,
// and (for the last page) a lighthouse beam passing over.
uniform vec2 size = vec2(1600.0, 900.0);
uniform float unit = 1.0;
uniform float time = 0.0;
uniform float lamp = 1.0;
uniform float flicker = 1.0;
uniform vec2 hand = vec2(800.0, 450.0);
uniform float hand_a = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float sweep = -1.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
void fragment() {
	vec2 px = UV * size;
	vec2 u = px / unit;
	vec2 full = size / unit;
	// The lamp stands off the page's top left; its pool takes in the drawing and the
	// entry and lets the corners go.
	vec2 d = (u - vec2(full.x * 0.44, full.y * 0.36)) / vec2(full.x * 0.74, full.y * 0.86);
	float pool = exp(-dot(d, d) * 1.5);
	pool = clamp(pool * (0.5 + 0.6 * lamp) * flicker, 0.0, 1.0);
	vec3 m = mix(vec3(0.20, 0.14, 0.10), vec3(1.0, 0.975, 0.92), smoothstep(0.0, 0.85, pool));
	// Rain on the window, thrown on the page as shadow: runnels wandering down.
	if (storm > 0.001) {
		float x = u.x * 0.03 + sin(u.y * 0.006 + time * 0.4) * 0.5;
		float runnel = smoothstep(0.5, 0.9, vnoise(vec2(x * 2.2, u.y * 0.003 - time * 0.5)));
		m *= 1.0 - runnel * 0.07 * storm;
	}
	// The hand that writes: a soft shadow under and to the right of the point.
	if (hand_a > 0.001) {
		vec2 hp = hand / unit;
		float dist = seg(u, hp + vec2(46.0, 40.0), hp + vec2(560.0, 470.0));
		float along = clamp(dot(u - hp, normalize(vec2(1.0, 0.85))) / 600.0, 0.0, 1.0);
		float sh = 1.0 - smoothstep(10.0 + along * 70.0, 150.0 + along * 190.0, dist);
		m *= 1.0 - sh * sh * 0.24 * hand_a;
	}
	// Lightning through the window: the room goes blue-white, the glazing bars black.
	if (flash > 0.001) {
		vec2 w = vec2(u.x + u.y * 0.35, u.y - u.x * 0.12);
		float bars = min(abs(fract(w.x / 520.0 + 0.2) - 0.5) * 520.0, abs(fract(w.y / 380.0 + 0.4) - 0.5) * 380.0);
		float bar = 1.0 - smoothstep(10.0, 22.0, bars);
		m = mix(m, vec3(0.90, 0.95, 1.0) * (1.0 - bar * 0.5), flash);
	}
	// The beam passing over.
	if (sweep > -0.5) {
		float off = (UV.x + UV.y * 0.3 - sweep) / 0.11;
		float band = exp(-off * off);
		m = mix(m, vec3(1.0, 0.985, 0.93), band * 0.9);
	}
	COLOR = vec4(m, 1.0);
}
"""

var pages: Array = []
var music := ""
## The page that's open (0 for the first; -1 before any).
var index := -1
var _root: Control
var _book: ColorRect
var _book_mat: ShaderMaterial
var _plate: ColorRect
var _plate_mat: ShaderMaterial
var _light: ColorRect
var _light_mat: ShaderMaterial
var _date: Label
var _entry: Label
var _hint: Label
var _bar: ColorRect
var _shade: ColorRect
## Seconds the open page has been up, and when it turns itself.
var _page_t := 0.0
var _turn_at := TURN_AFTER
## The page being turned to (-1 for none) and how far the turn has got (0 to 1).
var _pending := -1
var _flip := 1.0
var _holding := false
var _hold := 0.0
var _closing := false
var _has_plate := false
var _mouse_before := Input.MOUSE_MODE_VISIBLE
## The open page's direction (StoryText.DIRECTION: what moves in it and what is heard).
var _dir: Dictionary = {}
## When each letter of the entry goes down (seconds after the words start), and when
## the last has.
var _letter_t := PackedFloat32Array()
var _words_done := 0.0
var _typed := 0
var _key_t := 0.0
## The page's sounds still to come ([when, key, db]), its lightning and its jolts.
var _cues: Array = []
var _flashes: Array = []
var _jolts: Array = []
var _flash := 0.0
var _jolt := 0.0
## The beds under the pages: key -> player, and the level each is making for.
var _beds := {}
var _bed_to := {}
var _clock := 0.0
var _gutter := 0.0
var _gutter_in := 3.0
var _hand := Vector2.ZERO
var _hand_a := 0.0
var _pencil_2 := false
var _rng := RandomNumberGenerator.new()

## Open the log over `parent` and start on its first page.
static func open(parent: Node, p_pages: Array, p_music: String = "") -> StoryPages:
	var book := StoryPages.new()
	book.pages = p_pages
	book.music = p_music
	parent.add_child(book)
	return book

func _ready() -> void:
	layer = 40
	# (Nothing slides in over what's being told: AchievementNote.)
	add_to_group("hush")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rng.seed = 1987
	_build()
	if music != "":
		Audio.music(music, 2.0)
	if pages.is_empty():
		_finish.call_deferred()
		return
	_show(0)
	# Up out of the dark.
	create_tween().tween_property(_shade, "color:a", 0.0, 0.9)

func _exit_tree() -> void:
	if not _closing:
		Input.mouse_mode = _mouse_before

# ---- building it ----

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_book = ColorRect.new()
	_book.set_anchors_preset(Control.PRESET_FULL_RECT)
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book_mat = _material(BOOK_SHADER)
	_book.material = _book_mat
	_root.add_child(_book)
	_plate = ColorRect.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_mat = _material(PLATE_SHADER)
	_plate_mat.set_shader_parameter("still_paper", Vector3(STILL_PAPER.r, STILL_PAPER.g, STILL_PAPER.b))
	_plate.material = _plate_mat
	_root.add_child(_plate)
	_date = _label(Fonts.title(), PENCIL)
	_entry = _label(Fonts.logbook(), PENCIL)
	_entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# The room's light, over the page and all that is on it.
	_light = ColorRect.new()
	_light.set_anchors_preset(Control.PRESET_FULL_RECT)
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light_mat = _material(LIGHT_SHADER)
	_light.material = _light_mat
	_root.add_child(_light)
	_hint = _label(Fonts.logbook(), Color(0.86, 0.80, 0.68, 0.55))
	_bar = ColorRect.new()
	_bar.color = Color(0.86, 0.80, 0.68, 0.8)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar)
	_shade = ColorRect.new()
	_shade.color = Color(0.0, 0.0, 0.0, 1.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shade)
	_root.resized.connect(_layout)

func _material(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _label(font: Font, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	_root.add_child(l)
	return l

# ---- a page ----

## A page's drawing, or null: a still that's missing leaves the words on a bare page.
func _still(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	# Not imported yet (a still just made): read the file itself.
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null

func _show(i: int) -> void:
	index = i
	var page: Dictionary = pages[i] if pages[i] is Dictionary else {}
	var d = page.get("dir", {})
	_dir = d if d is Dictionary else {}
	var tex := _still(String(page.get("image", "")))
	_has_plate = tex != null
	_plate.visible = _has_plate
	_pencil_2 = false
	if _has_plate:
		_plate_mat.set_shader_parameter("still", tex)
		_plate_mat.set_shader_parameter("drawn", 0.0)
		Audio.sfx("pencil", Vector3.INF, -8.0, 0.1)
	_date.text = String(page.get("date", ""))
	_entry.text = String(page.get("text", ""))
	_entry.visible_characters = 0
	_typed = 0
	_page_t = 0.0
	_time_letters(_entry.text)
	_words_done = _words_from() + (_letter_t[_letter_t.size() - 1] if _letter_t.size() > 0 else 0.0)
	_turn_at = maxf(TURN_AFTER, _words_done + HELD_BEAT)
	_cues = _timed(_dir.get("cues", []))
	_flashes = _timed(_dir.get("flash", []))
	_jolts = _timed(_dir.get("jolt", []))
	_set_beds(_dir.get("beds", {}))
	_hint.text = "Hold %s to skip" % ("B" if InputSetup.pad_active else "Esc")
	_layout()
	_animate()

func _words_from() -> float:
	return WORDS_FROM if _has_plate else 0.6

## When each letter goes down: a steady hand, a breath at a comma, a longer one at a stop.
func _time_letters(text: String) -> void:
	_letter_t = PackedFloat32Array()
	_letter_t.resize(text.length())
	var t := 0.0
	for k in text.length():
		t += 1.0 / TYPE_RATE
		_letter_t[k] = t
		var ch := text[k]
		if k + 1 < text.length():
			if ch == "." or ch == "?" or ch == "!":
				t += STOP_PAUSE
			elif ch == "," or ch == ":" or ch == ";":
				t += COMMA_PAUSE

## A direction's times made plain seconds into the page, soonest first. Each row's first
## element is its time (a bare number is a row of one).
func _timed(rows) -> Array:
	var out: Array = []
	if not (rows is Array):
		return out
	for r in rows:
		var row: Array = (r as Array).duplicate() if r is Array else [r]
		if row.is_empty():
			continue
		var t := float(row[0])
		row[0] = (_words_done + t - AFTER_WORDS) if t >= AFTER_WORDS else t
		out.append(row)
	out.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	return out

## Everything in its place for the screen there is. The entry's lines sit on the rules.
func _layout() -> void:
	if _root == null or index < 0:
		return
	var size := _root.size
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2(get_viewport().get_visible_rect().size)
	var u := size.y / DESIGN_H
	var gap := RULE_GAP * u
	var top := RULE_TOP * u
	_book_mat.set_shader_parameter("size", size)
	_book_mat.set_shader_parameter("unit", u)
	_book_mat.set_shader_parameter("spine", SPINE * u)
	_book_mat.set_shader_parameter("margin", MARGIN * u)
	_book_mat.set_shader_parameter("rule_top", top)
	_book_mat.set_shader_parameter("rule_gap", gap)
	_light_mat.set_shader_parameter("size", size)
	_light_mat.set_shader_parameter("unit", u)
	var left := (MARGIN + 34.0) * u
	var right := size.x - 64.0 * u
	var mid := (left + right) * 0.5
	# The date, on the first rule.
	_set_type(_date, roundi(DATE_SIZE * u), gap)
	_date.position = Vector2(left, top - _ascent(_date))
	# The drawing.
	var ph := PLATE_H * u
	var pw := minf(ph * STILL_SHAPE, right - left)
	ph = pw / STILL_SHAPE
	_plate.size = Vector2(pw, ph)
	_plate_home = Vector2(mid - pw * 0.5, PLATE_TOP * u)
	_plate.position = _plate_home
	_plate.pivot_offset = _plate.size * 0.5
	_plate.rotation_degrees = float(TILTS[index % TILTS.size()])
	_plate_mat.set_shader_parameter("size", _plate.size / u)
	# The entry: under the drawing, or, with no drawing, alone in the upper half of the page.
	var width := minf(ENTRY_W * u, right - left)
	_set_type(_entry, roundi((ENTRY_SIZE if _has_plate else WORDS_SIZE) * u), gap)
	_entry.size = Vector2(width, 0.0)
	_entry.custom_minimum_size = Vector2(width, 0.0)
	_entry.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _has_plate else HORIZONTAL_ALIGNMENT_CENTER
	var under := (PLATE_TOP * u + ph + gap * 0.2) if _has_plate else size.y * 0.36
	var rule := ceilf((under - top) / gap)
	_entry.position = Vector2(mid - width * 0.5, top + rule * gap - _ascent(_entry) - 1.0 * u)
	# The hint and its line, bottom right.
	_set_type(_hint, roundi(HINT_SIZE * u), 0.0)
	var hint_size := _hint.get_minimum_size()
	_hint.position = Vector2(size.x - hint_size.x - 46.0 * u, size.y - hint_size.y - 26.0 * u)
	_bar.position = _hint.position + Vector2(0.0, hint_size.y + 2.0 * u)
	_bar.size = Vector2(hint_size.x * clampf(_hold / SKIP_HOLD, 0.0, 1.0), maxf(2.0 * u, 1.0))

## A label's size of type, and (with `line` over 0) its lines set that far apart.
func _set_type(l: Label, px: int, line: float) -> void:
	l.add_theme_font_size_override("font_size", maxi(px, 6))
	if line > 0.0:
		var f := l.get_theme_font("font")
		l.add_theme_constant_override("line_spacing", roundi(line - f.get_height(maxi(px, 6))))

func _ascent(l: Label) -> float:
	return l.get_theme_font("font").get_ascent(l.get_theme_font_size("font_size"))

## How many letters are down `t` seconds after the words began.
func _letters_at(t: float) -> int:
	var n := 0
	while n < _letter_t.size() and _letter_t[n] <= t:
		n += 1
	return n

## The open page as it stands `_page_t` seconds in: the drawing pencilled in and moving,
## the words going down, the room's light on all of it.
func _animate() -> void:
	var t := _page_t
	var u := (_root.size.y if _root.size.y > 0.0 else DESIGN_H) / DESIGN_H
	var drawn := 1.0
	if _has_plate:
		drawn = clampf(t / DRAW_TIME, 0.0, 1.0)
		_plate_mat.set_shader_parameter("drawn", drawn)
		_plate_mat.set_shader_parameter("time", t)
		_plate_mat.set_shader_parameter("boil", floorf(t * 6.0))
		_direct(t, u)
	var letters := _entry.text.length()
	var typed := clampi(_letters_at(t - _words_from()), 0, letters)
	_entry.visible_characters = -1 if typed >= letters else typed
	_date.modulate.a = clampf(t / 0.5, 0.0, 1.0)
	# The page being left fades as it turns; the new one comes up from nothing.
	var ink := 1.0
	if _pending >= 0:
		ink = clampf(1.0 - _flip * 2.0, 0.0, 1.0)
	_plate_mat.set_shader_parameter("ink", ink)
	_entry.modulate.a = ink
	_date.modulate.a *= ink
	_book_mat.set_shader_parameter("turn", _flip)
	# The hand: over the drawing while it is drawn, at the letter while it is written,
	# then off the page.
	var want := 0.0
	var to := _hand
	if _has_plate and drawn < 1.0 and t < _words_from():
		want = 1.0
		to = _plate.position + _plate.size * Vector2(0.12 + 0.76 * drawn, 0.5 + 0.28 * sin(t * 5.3))
	elif typed < letters and t >= _words_from():
		want = 1.0
		to = _caret(typed, u)
	_hand = to if _hand == Vector2.ZERO else _hand.lerp(to, 0.2)
	_hand_a = move_toward(_hand_a, want * ink, 0.05)
	_light_mat.set_shader_parameter("hand", _hand)
	_light_mat.set_shader_parameter("hand_a", _hand_a)
	# The lamp: it breathes, and now and then it gutters.
	var flick := 1.0 + 0.022 * sin(_clock * 9.1) * sin(_clock * 2.3) + 0.012 * sin(_clock * 23.0)
	flick -= 0.16 * _gutter
	_light_mat.set_shader_parameter("flicker", flick)
	_light_mat.set_shader_parameter("time", _clock)
	_light_mat.set_shader_parameter("lamp", float(_dir.get("lamp", 1.0)))
	_light_mat.set_shader_parameter("storm", float(_dir.get("storm", 0.0)) * ink)
	_light_mat.set_shader_parameter("flash", _flash)
	var sweep := -1.0
	if _dir.has("sweep"):
		# The beam comes round every seven seconds, the first time as the words finish.
		var st := fposmod(t - _words_done + 1.2, 7.0)
		sweep = -0.45 + st / 1.9 * 2.0 if st < 1.9 and t > _words_done - 1.2 else -1.0
	_light_mat.set_shader_parameter("sweep", sweep)

## Where the next letter goes, in the page's own pixels.
func _caret(typed: int, u: float) -> Vector2:
	if typed > 0 and _entry.has_method("get_character_bounds"):
		var r: Rect2 = _entry.call("get_character_bounds", typed - 1)
		if r.size.y > 0.0:
			return _entry.position + r.position + Vector2(r.size.x, r.size.y * 0.5)
	return _entry.position + Vector2(0.0, RULE_GAP * u * 0.5)

## What moves in the drawing, from the page's direction.
func _direct(t: float, u: float) -> void:
	var m := _plate_mat
	# The slow move across it.
	var view = _dir.get("view", [0.5, 0.5, 0.97, 0.5, 0.5, 0.9])
	var k := smoothstep(0.0, 1.0, clampf(t / VIEW_TIME, 0.0, 1.0))
	m.set_shader_parameter("view", Vector3(lerpf(view[0], view[3], k), lerpf(view[1], view[4], k), lerpf(view[2], view[5], k)))
	m.set_shader_parameter("rain", float(_dir.get("rain", 0.0)))
	m.set_shader_parameter("writhe", float(_dir.get("writhe", 0.0)))
	# Fog: [from, to, over how long, (from when)], and the way it travels.
	var fog = _dir.get("fog", null)
	if fog is Array:
		var f0: float = fog[3] if fog.size() > 3 else 0.0
		m.set_shader_parameter("fog", lerpf(fog[0], fog[1], smoothstep(0.0, 1.0, clampf((t - f0) / fog[2], 0.0, 1.0))))
		m.set_shader_parameter("fog_dir", _dir.get("fog_dir", Vector2(-1.0, 0.0)))
	else:
		m.set_shader_parameter("fog", 0.0)
	# The dark: [from when, over how long, how deep].
	var dark = _dir.get("dark", null)
	if dark is Array:
		m.set_shader_parameter("dark", float(dark[2]))
		m.set_shader_parameter("dark_front", -0.2 + 1.5 * clampf((t - dark[0]) / dark[1], 0.0, 1.0))
	else:
		m.set_shader_parameter("dark", 0.0)
	# The wash: [from when, over how long, the horizon].
	var wash = _dir.get("wash", null)
	if wash is Array and t >= float(wash[0]):
		m.set_shader_parameter("wash", -0.1 + 1.7 * smoothstep(0.0, 1.0, clampf((t - wash[0]) / wash[1], 0.0, 1.0)))
		m.set_shader_parameter("wash_y", float(wash[2]))
	else:
		m.set_shader_parameter("wash", -1.0)
	# The beam: {"at", "len", "from"} going round as a light seen from the side does,
	# or with "to" held on one thing and shaking with the strain of it.
	var beam = _dir.get("beam", null)
	if beam is Dictionary:
		var since := t - float(beam.get("from", DRAW_TIME * 0.7))
		var on := clampf(since / 0.8, 0.0, 1.0)
		var at: Vector2 = beam.get("at", Vector2(0.5, 0.3))
		var reach := float(beam.get("len", 0.6))
		m.set_shader_parameter("beam_at", at)
		if beam.has("to"):
			var to: Vector2 = beam["to"]
			var dv := (to - at) * Vector2(STILL_SHAPE, 1.0)
			m.set_shader_parameter("beam_ang", dv.angle() + 0.012 * sin(t * 31.0))
			m.set_shader_parameter("beam_len", dv.length() * 1.25)
			m.set_shader_parameter("beam", on * (0.82 + 0.18 * sin(t * 17.0) * sin(t * 5.1)))
		else:
			var turn := cos(since * 0.85)
			var slope := float(beam.get("slope", 0.05))
			m.set_shader_parameter("beam_ang", slope if turn >= 0.0 else PI - slope)
			m.set_shader_parameter("beam_len", maxf(0.05, absf(turn)) * reach)
			m.set_shader_parameter("beam", on)
	else:
		m.set_shader_parameter("beam", 0.0)
	m.set_shader_parameter("stark", _flash)
	# On the water the drawing rides; at a jolt it starts.
	var tilt := float(TILTS[index % TILTS.size()])
	var sway := float(_dir.get("sway", 0.0))
	var shake := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _jolt * 9.0 * u
	_plate.rotation_degrees = tilt + sway * sin(t * 1.1) + _jolt * _rng.randf_range(-0.5, 0.5)
	_plate.position = _plate_home + Vector2(shake.x, sway * 5.0 * u * sin(t * 1.1 + 1.2) + shake.y)

var _plate_home := Vector2.ZERO

func _process(delta: float) -> void:
	_run_beds(delta)
	if _closing or index < 0:
		return
	if _holding:
		_hold += delta
		_bar.size.x = _hint.size.x * clampf(_hold / SKIP_HOLD, 0.0, 1.0)
		if _hold >= SKIP_HOLD:
			skip()
			return
	if _flip < 1.0:
		_flip = minf(1.0, _flip + delta / FLIP_TIME)
		if _pending >= 0 and _flip >= 0.5:
			_land()
	_page_t += delta
	_clock += delta
	_room(delta)
	_animate()
	_sound()
	if _pending < 0 and _page_t >= _turn_at:
		turn()

## The room's own time: the lamp guttering, lightning dying away, a jolt settling.
func _room(delta: float) -> void:
	_gutter = maxf(0.0, _gutter - delta * 5.0)
	_gutter_in -= delta
	if _gutter_in <= 0.0:
		_gutter_in = _rng.randf_range(2.5, 7.0)
		_gutter = _rng.randf_range(0.4, 1.0)
	_flash = maxf(0.0, _flash - delta * 3.2)
	_jolt = maxf(0.0, _jolt - delta * 2.6)
	while not _flashes.is_empty() and _page_t >= float(_flashes[0][0]):
		var f: Array = _flashes.pop_front()
		_flash = float(f[1]) if f.size() > 1 else 1.0
	while not _jolts.is_empty() and _page_t >= float(_jolts[0][0]):
		var j: Array = _jolts.pop_front()
		_jolt = float(j[1]) if j.size() > 1 else 1.0

## What is heard as the page goes: the pencil, the keys, and the page's own cues.
func _sound() -> void:
	if _pending >= 0:
		return
	if _has_plate and not _pencil_2 and _page_t >= DRAW_TIME * 0.45:
		_pencil_2 = true
		Audio.sfx("pencil", Vector3.INF, -10.0, 0.12)
	var typed := clampi(_letters_at(_page_t - _words_from()), 0, _entry.text.length())
	if typed > _typed:
		if _clock - _key_t > 0.05 and _entry.text[typed - 1] != " ":
			_key_t = _clock
			Audio.sfx("type_key", Vector3.INF, -19.0, 0.1)
		_typed = typed
	while not _cues.is_empty() and _page_t >= float(_cues[0][0]):
		var c: Array = _cues.pop_front()
		if c.size() >= 2:
			var key := String(c[1])
			if key.begins_with("-"):
				# "-clock_tick": that bed stops dead.
				_bed_to[key.substr(1)] = -80.0
				if _beds.has(key.substr(1)):
					(_beds[key.substr(1)] as AudioStreamPlayer).stop()
			else:
				Audio.sfx(key, Vector3.INF, float(c[2]) if c.size() > 2 else -8.0, 0.03)

# ---- the beds ----

## The loops under this page ({key: db}); those of the last page that it does not name die away.
func _set_beds(want) -> void:
	for key in _bed_to:
		_bed_to[key] = -80.0
	if not (want is Dictionary):
		return
	for key in want:
		_bed_to[key] = float(want[key])
		if not _beds.has(key):
			var st: AudioStream = Audio.stream(String(key))
			if st == null:
				continue
			var p := AudioStreamPlayer.new()
			p.stream = st
			p.bus = "SFX"
			p.volume_db = -50.0
			add_child(p)
			_beds[key] = p
		var pl: AudioStreamPlayer = _beds[key]
		if not pl.playing:
			pl.volume_db = -50.0
			pl.play()

func _run_beds(delta: float) -> void:
	for key in _beds:
		var p: AudioStreamPlayer = _beds[key]
		if not p.playing:
			continue
		var to := float(_bed_to.get(key, -80.0))
		p.volume_db = move_toward(p.volume_db, to, delta * (60.0 if _closing else 24.0))
		if p.volume_db <= -58.0 and to <= -58.0:
			p.stop()

# ---- turning ----

## On to the next page; from the last, the end. (A second turn before the first has
## landed lands it at once.)
func turn() -> void:
	if _closing:
		return
	if _pending >= 0:
		_land()
	if index + 1 >= pages.size():
		_finish()
		return
	Audio.sfx("page_turn", Vector3.INF, -4.0, 0.05)
	_pending = index + 1
	_flip = 0.0

func _land() -> void:
	var to := _pending
	_pending = -1
	_show(to)

## Straight to the end.
func skip() -> void:
	if _closing:
		return
	Audio.sfx("page_turn", Vector3.INF, -4.0, 0.05)
	_finish()

# The screen goes dark, `finished` is emitted, and the book clears and frees itself.
func _finish() -> void:
	_closing = true
	_holding = false
	for key in _bed_to:
		_bed_to[key] = -80.0
	var tw := create_tween()
	tw.tween_property(_shade, "color:a", 1.0, FADE_OUT)
	tw.tween_callback(_gone)
	tw.tween_property(_shade, "color:a", 0.0, FADE_OUT)
	tw.tween_callback(queue_free)

func _gone() -> void:
	for c in _root.get_children():
		if c != _shade:
			(c as CanvasItem).visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = _mouse_before
	finished.emit()

func _input(event: InputEvent) -> void:
	var pressed := false
	var skips := false
	if event is InputEventKey:
		if event.echo:
			get_viewport().set_input_as_handled()
			return
		pressed = event.pressed
		skips = event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE
	elif event is InputEventJoypadButton:
		pressed = event.pressed
		skips = event.button_index == JOY_BUTTON_START or event.button_index == JOY_BUTTON_B
	elif event is InputEventMouseButton:
		if event.button_index > MOUSE_BUTTON_MIDDLE:
			return
		pressed = event.pressed
	elif event is InputEventAction:
		pressed = event.pressed
		skips = event.action == &"pause" or event.action == &"ui_cancel"
	else:
		return
	# Nothing under the book hears a key while it's open (the pause menu least of all).
	get_viewport().set_input_as_handled()
	if _closing:
		return
	if skips:
		if pressed:
			_holding = true
			_hold = 0.0
		elif _holding:
			# Let go early: a tap, which turns the page like any other key.
			_holding = false
			_hold = 0.0
			_bar.size.x = 0.0
			turn()
	elif pressed:
		turn()
