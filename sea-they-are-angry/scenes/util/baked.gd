class_name Baked
extends Resource
## What comes out the same every time, made once for a build of the game and only read in
## when it's played: the ground, the grass and flowers on it, the sea's pictures of its
## shores, the sounds that aren't recordings. They're sums that take seconds, and they were
## done at every start (the sounds at the first one on each computer).
##
## take() is given a name and how to make it. In the project itself it's always made, so a
## change to the sums shows at once. For a build, tools/bake.gd (scripts/pack_itch.sh runs
## it) has them made with `baking` on and puts what was made by then in DIR, and the built
## game reads that. If it isn't there, it makes its own.

const DIR := "res://art/baked/"

## The thing itself: a mesh, a shape, a picture, a row of numbers, or a lot of them by name.
@export_storage var it

static var baking := false
## What's been made while baking, by name.
static var made := {}

static func take(what: String, make: Callable) -> Variant:
	var path := DIR + what + ".res"
	if OS.has_feature("template") and ResourceLoader.exists(path):
		var kept := load(path) as Baked
		if kept != null:
			return kept.it
	var out: Variant = make.call()
	if baking:
		made[what] = out
	return out
