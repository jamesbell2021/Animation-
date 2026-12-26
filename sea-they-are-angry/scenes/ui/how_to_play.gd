extends Control
## How to play, from the title and the pause menu: the controls as they're set now
## (Settings), the gamepad's, and a page each on the day, the night, the camp and Gull
## Rock, and keeping together. Left and right turn the pages; Back or Esc closes it.

signal closed

const GOLD := Color(1.0, 0.78, 0.42)
const PALE := Color(0.9, 0.92, 0.95)
const DIM := Color(0.72, 0.77, 0.82)

var page := 0
var _title: Label
var _body: VBoxContainer
var _tabs: HBoxContainer
var _back: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.06, 0.97)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 90.0
	box.offset_right = -90.0
	box.offset_top = 50.0
	box.offset_bottom = -40.0
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 22)
	box.add_child(_tabs)
	for i in pages().size():
		var b := _button(_tabs, pages()[i][0], _show.bind(i), 22)
		b.focus_entered.connect(_show.bind(i))
	_title = _label(box, "", 44, GOLD)
	Fonts.use_title(_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_body)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 30)
	box.add_child(foot)
	_back = _button(foot, "Back", _close, 30)
	var hint := _label(foot, "◀ ▶ turn the pages", 16, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_show(0)
	(_tabs.get_child(0) as Button).grab_focus.call_deferred()

## The pages: a tab name, a heading, and its lines ([key, what] pairs, or plain text).
func pages() -> Array:
	var k := func(a: String) -> String: return Settings.key_name(a)
	return [
		["Hold the Town", "Keyboard and mouse, then a gamepad", [
			["W A S D  ·  left stick", "Run"],
			["Mouse  ·  right stick", "Aim: the keeper faces where you point"],
			["Left button  ·  RT", "Fire, for as long as it's held (a pad also fires with the right stick pushed right over)"],
			["Right button  ·  LB", "Sweep the boathook: throws back everything within reach in front of you"],
			["Q, middle button  ·  RB", "Chest kick: sends the nearest few flying, and into the sea if the quay's edge is behind them"],
			["Space  ·  A", "Roll: nothing touches you on the way through"],
			["E  ·  B", "Take the harbour light when its bar is full: the beam goes where you aim, and what it falls on burns and bursts"],
			["Tab  ·  X", "Between the revolver and the gun you've found"],
			["F  ·  LT", "Throw a petrol bomb"],
			["B  ·  Y", "Build: Q and E (d-pad) choose, Tab (X) turns it, fire sets it down, right button (B) puts it away"],
			["R  ·  d-pad down", "Mend what's built beside you, or the kirk doors, for a scrap"],
			["V  ·  click the right stick", "Overhead, third person, first person"],
			["T  ·  d-pad up", "Between waves, talk to one of the seven: hear them out, send them to the kirk early, or keep one by you. In a wave, shout at the slow ones to run"],
			["1 2 3  ·  X Y B", "Take a knack when the crew gains a level"],
			["", "Watch the sea: it boils where they're about to come up. Two paces, chosen on the title: the slow tide, shoulder to shoulder and no end of them, or the frenzy, fewer and running."],
			["", "The dead leave sea-glass (the crew's levels) and scrap (to build with). Crates bring better guns. Keep the seven villagers out of the sea: whatever carries one off drops them if it's killed or kicked. Lose all seven, or have every keeper down, and it's over; but on the last night the town falls, and you run for the boat."],
			["", "There are four things to find here too: walk over them. And somebody's boarded up the back of the pub."],
		]],
		["Controls", "The story: keeper one's keys", [
			["%s %s %s %s" % [k.call("move_up"), k.call("move_left"), k.call("move_down"), k.call("move_right")], "Walk"],
			["Mouse", "Aim"],
			[k.call("attack"), "Swing the boathook the way you face, or fire what's in hand at the aim (hold to draw the bow or keep the flamer going)"],
			["%s, 1 to 5" % k.call("weapon_next"), "Change what's in hand: boathook, longbow, shotgun, flamer, petrol bombs (the wheel too, with two on one screen)"],
			[k.call("interact"), "Use: gather, mend, refuel, climb, row, take eggs; hold beside a downed keeper to revive them; talk to one of the seven"],
			["1 to 5, or the wheel and %s" % k.call("interact"), "In a conversation: choose what to say. Walk away to end it"],
			[k.call("operate"), "Work the lamp (walk in at the lighthouse door), or leave it"],
			[k.call("beam_mode"), "The beam: wide slows them, focused burns"],
			[k.call("flare"), "Fire a flare where you aim"],
			[k.call("use_dirty"), "Pour dirty fuel in at the lighthouse"],
			["C", "Chest kick: the creature in front of you leaves the ground, and goes into the sea if the edge is behind it"],
			[k.call("sprint"), "Sprint"],
			[k.call("jump"), "Jump (up a bank or a rock). Walk on into a fence and you climb over it"],
			[k.call("skip"), "Skip the rest of the day"],
			["Middle mouse, %s %s" % [k.call("cam_left"), k.call("cam_right")], "Playing alone: hold the middle button and drag, or the keys, to turn the camera round the island"],
			["Wheel, %s %s" % [k.call("cam_zoom_in"), k.call("cam_zoom_out")], "Playing alone: zoom in toward your keeper and out again"],
			[k.call("cam_reset"), "Camera back to the usual view"],
			[k.call("cam_view"), "Playing alone: overhead, third person, first person (or zoom right in)"],
			[k.call("hud_mode"), "Show more or less on screen: full, slim, off (hold it to bring everything back)"],
			["Esc", "Pause"],
			"",
			"Keys can be changed in Settings. A gamepad works too: left stick walks, right stick aims, A use (or jump, with nothing to use), X or right trigger attack, Y lamp, B beam, left trigger flare, left shoulder dirty fuel, right shoulder sprint, d-pad left and right change what's in hand, d-pad up and down zoom, a stick pressed in turns the camera, Start pauses.",
		]],
		["By day", "By day: get ready", [
			"Walk the beaches and gather what the sea brought: driftwood, scrap, kelp, glowing bio, now and then a drum of oil or a tin of cartridges.",
			"Mend the fences and buildings the night broke (a hammer and driftwood). Keep the lamp's tank full: bio is its fuel.",
			"Dig kelp into the garden's beds for potatoes by dawn. Eat at the cottage when you're hungry; get warm by a fire when you're cold.",
			"At the cottage: meals, flares, dirty fuel and upgrades. At the shed: the shotgun, a flamer, longbows, arrows, petrol bombs and rat poison for the trap cairns.",
			"Walk into the cottage, the shed and the camp's huts by their doors. Playing alone, the roof lifts away to show you inside; with friends, you see each other as outlines through the walls.",
			"The first days' jobs, down the right of the screen, walk you through it.",
			"Look round the back of things. Every place has things to find and somewhere hidden, and the seven will tell you what they've noticed if you ask. The logbook, on the title screen, keeps what you find, and a full set of six gives you something for every run after.",
		]],
		["At night", "At night: keep the light", [
			"At dusk the foghorn sounds and the fog comes in. Things walk up out of the sea toward the light, and the horn names the beach they land on.",
			"Work the lamp: its wide beam slows them, its focused beam burns them on the beaches. Out on the rock, hold them off with the boathook and whatever the shed gave you.",
			"If the lamp goes dark, or every keeper is down, it's over. A downed keeper gets up if a mate holds Use beside them, and everyone gets up at dawn.",
			"Something will climb the tower and smother the lamp: throw your boathook up at it from the crag top, then fetch the hook.",
			"In the story, hold out and arm for the last night. (On the LAN, the rock is played alone: hold out until the relief boat comes, and get everyone aboard.)",
		]],
		["The camp", "The holm, its camp, and Gull Rock", [
			"Across the rope bridge is the holm and the old wartime camp: a diesel generator for its searchlights and huts, a wind turbine for the lights round its wire, crops in its beds and greenhouse, research at the mess.",
			"Creatures raid it from the second night. Climb a tower and work its searchlight; mend what they wreck. The turbine down means a dark camp.",
			"From the east beach's jetty a rowing boat goes out to Gull Rock, by day and not in a storm. Take the gulls' eggs there; the cottage boils three into a meal. The gulls won't thank you.",
		]],
		["Kirkhaven", "Act One: Kirkhaven", [
			"The harbour light's clock stuck and the town's lamps are out. Seven of its people are left: by day they are about their doors, and at dusk they shut themselves in the kirk. Each brings something every dawn while they live.",
			"Stop and talk to them (%s). Each has a story, a bit more of it every day, and knows something of how things stand. Send them to the kirk early, or bring one with you: with somebody to hold the other end, hammering goes half as fast again." % k.call("interact"),
			"Fill the generator at the west end of the quay with diesel (a can a day at the fuel berth by the pier). Switch each street lamp in at its fuse box; they burn from dusk while the generator runs.",
			"The fog cannot lie in a burning lamp's light, and what stands in it is slowed and scorched. They would sooner come up a dark landing, so they make for the lamps and break them. One scrap mends a lamp.",
			"Work the harbour light on the pier. Keep the kirk doors mended: if they go down in the night, those inside are taken one by one. Splice the kirk's bell rope (%s, two scrap) and ring it in the dark, once a night: every burning lamp flares white." % k.call("use_dirty"),
			"The town cannot be held. On the third night, when the Mary Ann sounds her horn, the seven come out of the kirk and run for the boat at the pier head. Stay by them and keep their way lit: anything that gets within reach of one takes them. Then go aboard yourselves.",
		]],
		["Fishing", "Fishing: an evening on the pier, or an hour off", [
			["Left button  ·  RT", "Hold to draw back, and let go to cast. Held longer it goes further"],
			["Mouse, A D  ·  left stick", "Turn to where you want it, before you cast"],
			["1 2 3  ·  d-pad", "The bait: feathers, lugworm or a strip of mackerel. Each brings different fish"],
			["Left button  ·  RT", "Strike when the float goes under. Not when it only trembles"],
			["Left button  ·  RT", "With a fish on, hold to wind it in, and keep the line in the green. Let go when it runs"],
			["Mouse, A D  ·  left stick", "Lean the rod against the way it's running, and it tires sooner"],
			["Right button  ·  B", "Put it back. The next one comes sooner for it"],
			["V  ·  click the right stick", "Their own eyes"],
			"",
			"Gulls diving means fish at the top: cast in among them. There are thirteen kinds off this coast, some close in under the wall, some as far out as you can throw, and some only late in the day. The logbook keeps the best of each.",
			"In the story there's a rod standing at the end of the pier, and one on the edge by the garden on the rock. Playing alone, by day, pick it up (%s): what you keep is food in the store. The day goes on while you're at it, at half its pace." % k.call("interact"),
		]],
		["The Escape", "Between the acts: the Escape", [
			"The Mary Ann runs up the coast in the fog for the rock, whose light sweeps ahead. The card at the top of the screen says how far it is and how much her hull can take.",
			"Take the wheel (%s behind the wheelhouse) and steer with your move keys: up and down the screen, or left and right. Let go with %s. Nobody at it, a helper keeps it, or Dod Wiseman, who doesn't see so far ahead." % [k.call("interact"), k.call("interact")],
			"Steer round the rocks breaking white, and out from under an arm reared up out of the sea: it comes down on the ring of foam it marks. Enough arrows or shot in it while it's up, and it goes back under.",
			"Things swim up alongside and climb her sides (a ! over the gunwale where each one is). One blow knocks one back into the sea: the boathook at the rail, an arrow, the shotgun. Over the gunwale, the drowned go for the seven and take them over the side; a bloated one bursts among you.",
			"When the rock's light reaches her they fall back. Her hull broken, she founders, and Continue begins the crossing again.",
		]],
		["The last night", "Act Two: the rock, and what is coming", [
			"The survivors shelter in the old camp over the bridge. A hut wrecked in the night can cost one of them.",
			"Each day on the rock brings something (a wreck to strip before dusk, fish in close, a cave dry at low tide...), named at the top of the screen with a gold marker over the place. Some nights are different too: the morning gives a sign of a storm, a squid night, smotherers, a fog from every beach, the eel, or a big night.",
			"Now and then one of the seven asks a small thing for a day. Do it ([E] beside them) and they help more for the rest of the time on the rock. Each dawn's log ends by rating the night: the light, the souls, the holding.",
			"Nothing is coming to take you off. The diary in the camp says what came in 1944 and when it will come again: use the days to arm. Petrol bombs, cartridges, arrows, the flamer, the lamp full.",
			"On the last night it rises off the holm, takes the camp, then comes to the east beach for the lighthouse. An arm reared over you is about to come down: move. An arm lying ashore can be cut back.",
			"Hold the focused beam in its eyes and it goes blind: it cannot strike, and everything that hits it counts for more. That is when to throw all you have.",
		]],
		["Together", "Keepers together", [
			"There are always three keepers. Any nobody plays are the computer's helpers: one keeps the light, one the camp.",
		] + _knacks() + [
			"Up to three can play on one screen (the screen splits when you're apart), or each on their own machine over the LAN. A friend can join a game under way, by day: Insert for the arrow keys, or A on a second gamepad.",
			"F12 saves a snapshot of the moment to feedback.txt (in the game's user folder): press it when something feels wrong, and say what you were doing.",
			"Pick how hard the sea is on the title screen. A calm sea never runs you out of ammunition.",
		]],
	]

# A line for each keeper's own knack (Players.PERKS), whoever plays them.
func _knacks() -> Array:
	var rows := []
	for i in Players.MAX:
		var t: String = Players.PERK_TEXT[i]
		rows.append([Players.NAMES[i], t.left(1).to_upper() + t.substr(1)])
	return rows

func _show(i: int) -> void:
	page = clampi(i, 0, pages().size() - 1)
	for c in _body.get_children():
		c.queue_free()
	var p: Array = pages()[page]
	_title.text = p[1]
	for line in p[2]:
		if line is Array:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 18)
			_body.add_child(row)
			var key := _label(row, line[0], 21, GOLD)
			key.custom_minimum_size = Vector2(230, 0)
			key.autowrap_mode = TextServer.AUTOWRAP_OFF
			var what := _label(row, line[1], 19, PALE)
			what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			_label(_body, String(line), 19, PALE if line != "" else DIM)
	for j in _tabs.get_child_count():
		(_tabs.get_child(j) as Button).add_theme_color_override("font_color", GOLD if j == page else PALE)

func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, cb: Callable, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_size_override("font_size", size)
	Fonts.use_title(b)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		cb.call())
	parent.add_child(b)
	return b

func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	closed.emit()
	queue_free()
