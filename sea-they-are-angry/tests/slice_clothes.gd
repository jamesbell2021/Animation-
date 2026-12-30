extends SceneTree
## Everybody's dressed in cloth: each keeper, each gansey, each of the townspeople and each of
## the dead who were people has a map of what they've on (art/textures/cloth), it goes with them
## when they change, and it stays on them when they're tinted, soaked, burnt or melting.
##   godot --headless --path . --script res://tests/slice_clothes.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

const FABRICS := ["skin", "hair", "wool", "twill", "canvas", "linen", "knit", "tweed", "oilskin", "leather", "rubber", "metal", "plain", "wax", "cord"]
# What each of them has to have on, or there's something wrong with their map.
const WEARS := {
	"callum_keeper": ["wool", "knit", "twill", "rubber"], "hamish_keeper": ["wax", "canvas", "leather"],
	"mairi_keeper": ["knit", "tweed", "twill", "rubber"], "ewan_keeper": ["canvas", "twill", "rubber"],
	"gansey_callum_keeper": ["knit", "twill", "rubber"], "gansey_hamish_keeper": ["knit", "canvas", "leather"],
	"gansey_mairi_keeper": ["knit", "twill", "rubber"], "gansey_ewan_keeper": ["knit", "twill", "rubber"],
	"folk_baird": ["wool"], "folk_buchan": ["linen", "wool"], "folk_coull": ["twill", "rubber"], "folk_duthie": ["knit", "linen", "tweed"],
	"folk_geddes": ["wool", "linen"], "folk_main": ["knit", "cord", "leather"], "folk_rennie": ["canvas", "twill"], "folk_wiseman": ["oilskin", "wool", "rubber"],
	"drowned": ["knit", "canvas"], "drowned_b": ["oilskin", "canvas"], "drowned_c": ["canvas"], "bloated": ["oilskin", "canvas"], "smotherer": ["linen"],
}

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var Rig = load("res://scenes/util/character_rig.gd")
	var Cl = load("res://scenes/util/clothes.gd")
	var Out = load("res://scenes/people/outfits.gd")
	var here := Node3D.new()
	root.add_child(here)
	await process_frame

	print("-- everybody has a map of what they've on")
	var bare: Array[String] = []
	var wrong: Array[String] = []
	for who: String in WEARS:
		var rig = Rig.create(who)
		here.add_child(rig)
		if rig.material == null or float(rig.material.get_shader_parameter("cloth_wide")) <= 0.5 or rig.material.get_shader_parameter("fabrics") == null:
			bare.append(who)
		elif Cl.paint(rig.material) == null or Cl.folds(rig.material) == null:
			bare.append(who + " (no colours or no folds)")
		var img := Image.load_from_file(ProjectSettings.globalize_path(Cl.MAP % who))
		var seen := {}
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				var k := img.get_pixel(x, y).r8 / 16
				seen[k] = int(seen.get(k, 0)) + 1
		for k: int in seen:
			if k >= FABRICS.size():
				wrong.append("%s has a cloth numbered %d" % [who, k])
		for f: String in WEARS[who]:
			if int(seen.get(FABRICS.find(f), 0)) < 60:
				wrong.append("%s has no %s on" % [who, f])
		rig.queue_free()
	check(bare.is_empty(), "each of the %d is drawn with real cloth over their own colours%s" % [WEARS.size(), "" if bare.is_empty() else ": not " + ", ".join(bare)])
	check(wrong.is_empty(), "and the maps say what they wear%s" % ("" if wrong.is_empty() else ": " + "; ".join(wrong)))
	# Anyone added later shows up here.
	var missed: Array[String] = []
	for f in DirAccess.get_files_at("res://art/characters"):
		var n := f.trim_suffix(".import").trim_suffix(".glb")
		if f.contains(".glb") and not WEARS.has(n) and not n in ["all_four_keepers", "crab", "squid", "eel_head"] and not missed.has(n):
			missed.append(n)
	check(missed.is_empty(), "there's nobody made without clothes%s" % ("" if missed.is_empty() else ": " + ", ".join(missed)))

	print("-- it goes with them")
	var callum = Rig.create("callum_keeper")
	here.add_child(callum)
	var own_map = callum.material.get_shader_parameter("cloth_tex")
	var edge := ShaderMaterial.new()
	callum.material.next_pass = edge
	Out.wear(callum, "gansey", "callum_keeper")
	check(callum.worn == "gansey_callum_keeper" and callum.material.get_shader_parameter("cloth_tex") != own_map and callum.mesh.material_override == callum.material, "a gansey pulled on is knitted")
	check(callum.material.next_pass == edge, "and the moonlight's still along their edge")
	callum.tint(Color(0.5, 0.6, 0.7), Color(1.0, 0.0, 0.0), 0.4)
	check((callum.material.get_shader_parameter("tint") as Color).is_equal_approx(Color(0.5, 0.6, 0.7)) and is_equal_approx(callum.material.get_shader_parameter("glow_much"), 0.4), "it takes a colour and a glow")
	callum.tint(Color.WHITE)
	check(is_zero_approx(callum.material.get_shader_parameter("glow_much")), "and loses the glow again")
	var isla = Out.person("rennie")
	here.add_child(isla)
	Out.dress(isla, "rennie")
	check(isla.model == "folk_rennie" and float(isla.material.get_shader_parameter("cloth_wide")) > 0.5, "one of the town's own comes dressed")
	var dead = Rig.create("drowned_b")
	here.add_child(dead)
	dead.tint(Color(0.8, 0.9, 1.0))
	dead.burn(0.6)
	check(dead.mesh.material_overlay != null and dead.mesh.material_overlay == dead.charred(), "one that's burning chars over its clothes")
	dead.melt(0.3)
	var going := dead.mesh.material_override as ShaderMaterial
	check(going != null and going != dead.material and float(going.get_shader_parameter("cloth_wide")) == float(dead.material.get_shader_parameter("cloth_wide")) and going.get_shader_parameter("cloth_tex") == dead.material.get_shader_parameter("cloth_tex"), "and one that's melting has them on till it's gone")

	print("-- by day there's no moonlight")
	var Look_ = load("res://scenes/util/look.gd")
	Look_.daylight(1.0)
	check(is_equal_approx(Look_.day, 1.0), "Look knows it's day")
	Look_.daylight(0.0)

	print("-- %s --" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
