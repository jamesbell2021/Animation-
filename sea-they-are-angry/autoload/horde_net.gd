extends Node
## The fast game over a network: up to four keepers, a machine each.
##
## The lobby, finding hosts and the connection itself are Net's (the same ones the story
## uses, over ENet on the LAN). This carries the fast game across it:
##   - each machine moves its own keeper and tells the host where it is, where it aims
##     and whether the trigger is down, 30 times a second: nobody waits on the network
##     to walk or turn;
##   - the host runs the horde, decides what every shot hits, and sends everyone the
##     creatures (ten bytes each, 15 times a second), the keepers, and the state of the
##     run; what's built goes out twice a second;
##   - things that happen once (a wave's horn, a crate, a bomb, a level, the end) go as
##     reliable events; a client asks the host to build, mend, throw or take a knack.
##
## It talks only to Godot's MultiplayerPeer, so the transport can be changed without
## touching this: ENet for a LAN today; a Steam peer (GodotSteam's SteamMultiplayerPeer)
## can be set in Net.use_peer() once the game has a Steam app id. docs/MULTIPLAYER.md.

const SNAP_HZ := 15.0
const OWNER_HZ := 30.0
const BUILT_HZ := 2.0
const MAX_PLAYERS := 4
## The longest the first wave waits for somebody whose computer's still getting the town
## ready (s). The first time ever on a computer that's a minute and more (Rehearsal).
const LATE := 90.0

var lobby: Array:
	get:
		return Net.lobby
var my_slot: int:
	get:
		return Net.my_slot

var _game: Node
var _snap_t := 0.0
var _owner_t := 0.0
var _built_t := 0.0
## Which game this is since the lobby (Again is another); and, for the host, who's in the
## town, by their place in the lobby, and how long the host has been.
var _round := 0
var _in := {}
var _there := 0.0
## Everybody who was in it as it began, by their place: what they're called. (Some may have
## left since.)
var _called := {}

func online() -> bool:
	return Net.fast and Net.online() and Net.started

func is_client() -> bool:
	return online() and Net.is_client()

func is_host() -> bool:
	return online() and Net.is_host()

func name_of(slot: int) -> String:
	for e in Net.lobby:
		if int(e["slot"]) == slot:
			return String(e["name"])
	return String(_called.get(slot, Players.NAMES[slot % Players.NAMES.size()]))

## Whether whoever plays this keeper is still in the game.
func here(slot: int) -> bool:
	return Net.lobby.any(func(e: Dictionary) -> bool: return int(e["slot"]) == slot)

## How many keepers it began with. (The same on every machine, whoever's left while they
## were getting the town ready: the host sends the keepers in order.)
func places() -> int:
	return maxi(1, _called.size())

func leave() -> void:
	if Net.fast:
		Net.leave()
	Net.fast = false
	_game = null

# ---- starting ----

## The host: everyone in the lobby into the town.
func start() -> void:
	if not Net.is_host():
		return
	Net.started = true
	multiplayer.multiplayer_peer.refuse_new_connections = true
	_go.rpc(HordeGame.frenzy, _round + 1)
	_go(HordeGame.frenzy, _round + 1)

## Into the town, at the host's pace.
@rpc("authority", "reliable")
func _go(frenzy: bool, which: int) -> void:
	HordeGame.frenzy = frenzy
	_round = which
	Net.close_up()
	_called.clear()
	for e in Net.lobby:
		_called[int(e["slot"])] = String(e["name"])
	_in.clear()
	_there = 0.0
	Net.started = true
	Net.fast = true
	_game = null
	Run.active = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/horde/horde.tscn")

func restart() -> void:
	if Net.is_host():
		_go.rpc(HordeGame.frenzy, _round + 1)
		_go(HordeGame.frenzy, _round + 1)

## A machine that's in the town, telling the host so.
@rpc("any_peer", "reliable")
func _here(which: int) -> void:
	if Net.is_host() and which == _round:
		_in[_slot_of(multiplayer.get_remote_sender_id())] = true

## The host: who isn't in the town yet ("" when everybody is, or it's been long enough).
func waiting_for() -> String:
	if is_host() and _there < LATE:
		for e in Net.lobby:
			if int(e["slot"]) > 0 and not _in.has(int(e["slot"])):
				return String(e["name"])
	return ""

func _slot_of(id: int) -> int:
	for e in Net.lobby:
		if int(e["id"]) == id:
			return int(e["slot"])
	return -1

func _find_game() -> Node:
	if _game != null and is_instance_valid(_game):
		return _game
	var s := get_tree().current_scene
	# (Not while it's still behind the loading line: what's in it then isn't the game's.)
	_game = s if s is HordeGame and s.is_node_ready() and not Loading.up() else null
	if _game != null and is_client():
		_here.rpc_id(1, _round)
	return _game

# ---- the stream ----

func _physics_process(delta: float) -> void:
	if not online():
		return
	var g := _find_game()
	if g == null:
		return
	if Net.is_host():
		_there += delta
		_snap_t -= delta
		if _snap_t <= 0.0:
			_snap_t = 1.0 / SNAP_HZ
			var fs: Array = []
			for f in g.fighters:
				fs.append(f.snap())
			var st := [g.wave, g.phase, g.phase_t, g.kirk_hp, g.scrap, g.xp, g.level, g.score, g.combo, g.swarm.alive, g.swarm.kills, g.time, g.light.snap(), g.folk.snap()]
			_snap.rpc(g.swarm.snap(), fs, st)
		_built_t -= delta
		if _built_t <= 0.0:
			_built_t = 1.0 / BUILT_HZ
			_built.rpc(g.build.snap())
	else:
		_owner_t -= delta
		if _owner_t <= 0.0 and not g.seats.is_empty():
			_owner_t = 1.0 / OWNER_HZ
			_owner.rpc_id(1, g.seats[0].owner_snap())

@rpc("authority", "unreliable_ordered")
func _snap(mobs: PackedByteArray, fs: Array, st: Array) -> void:
	var g := _find_game()
	if g == null:
		return
	g.swarm.apply_snap(mobs)
	for i in mini(fs.size(), g.fighters.size()):
		g.fighters[i].apply(fs[i], g.fighters[i].local)
	g.wave = int(st[0])
	g.phase = String(st[1]) if g.phase != "won" and g.phase != "lost" else g.phase
	g.phase_t = float(st[2])
	g.kirk_hp = float(st[3])
	g.scrap = int(st[4])
	g.xp = int(st[5])
	g.score = int(st[7])
	g.combo = int(st[8])
	g.swarm.alive = int(st[9])
	g.swarm.kills = int(st[10])
	g.time = float(st[11])
	g.light.apply_snap(st[12])
	g.folk.apply_snap(st[13])

@rpc("authority", "reliable")
func _built(list: Array) -> void:
	var g := _find_game()
	if g != null:
		g.build.apply_snap(list)

@rpc("any_peer", "unreliable_ordered")
func _owner(a: Array) -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g == null or not Net.is_host() or slot <= 0 or slot >= g.fighters.size() or a.size() < 5:
		return
	g.fighters[slot].apply_owner(a)

# ---- things that happen once ----

func send_event(kind: String, args: Array) -> void:
	if is_host():
		_event.rpc(kind, args)

@rpc("authority", "reliable")
func _event(kind: String, a: Array) -> void:
	var g := _find_game()
	if g == null:
		return
	match kind:
		"banner":
			if g.hordehud != null:
				g.hordehud.banner(String(a[0]), String(a[1]))
		"alert":
			if g.hordehud != null:
				g.hordehud.alert(String(a[0]), bool(a[1]))
		"sfx":
			Audio.sfx(String(a[0]), Vector3.INF, -2.0, 0.0)
		"drop":
			g.loot.drop(String(a[0]), a[1], int(a[2]), String(a[3]))
		"gun":
			var f: Fighter = g.fighters[int(a[0])]
			f.give_gun(String(a[1]))
			g.say(f, String(HordeArms.GUNS[String(a[1])]["name"]))
		"level":
			g.level_from_host(int(a[0]))
		"boil":
			g.boil(a[0], a[1], float(a[2]))
		"bomb":
			g.show_bomb(a[0], a[1], int(a[2]), false)
		"find":
			Finds.got(String(a[0]))
		"earned":
			Achievements.heard(a[0])
		"boards":
			for b in get_tree().get_nodes_in_group("boarded"):
				b.set_left(float(a[0]))
		"finish":
			g.phase = "won" if a[0] else "lost"
			g.lost_to = String(a[1])
			if g.hordehud != null:
				g.hordehud.finish(bool(a[0]))

func send_perk(key: String) -> void:
	_perk.rpc_id(1, key)

@rpc("any_peer", "reliable")
func _perk(key: String) -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g != null and Net.is_host() and slot > 0 and slot < g.fighters.size() and HordePerks.PERKS.has(key):
		HordePerks.take(g.fighters[slot], key)

func send_build(kind: String, cell: Vector2i, turned: bool) -> void:
	_build.rpc_id(1, kind, cell, turned)

@rpc("any_peer", "reliable")
func _build(kind: String, cell: Vector2i, turned: bool) -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g == null or not Net.is_host() or slot <= 0 or slot >= g.fighters.size() or not HordeBuild.PIECES.has(kind):
		return
	var size: Vector2i = HordeBuild.PIECES[kind]["size"]
	if turned:
		size = Vector2i(size.y, size.x)
	var cells: Array = []
	for j in size.y:
		for i in size.x:
			cells.append(cell + Vector2i(i, j))
	g.place(g.fighters[slot], kind, cells, turned)

func send_light() -> void:
	_light.rpc_id(1)

@rpc("any_peer", "reliable")
func _light() -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g != null and Net.is_host() and slot > 0 and slot < g.fighters.size():
		g.light.take(g.fighters[slot])

func send_mend() -> void:
	_mend.rpc_id(1)

@rpc("any_peer", "reliable")
func _mend() -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g != null and Net.is_host() and slot > 0 and slot < g.fighters.size():
		g.mend_for(g.fighters[slot])

func send_folk(i: int, order: String) -> void:
	_folk.rpc_id(1, i, order)

@rpc("any_peer", "reliable")
func _folk(i: int, order: String) -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g == null or not Net.is_host() or slot <= 0 or slot >= g.fighters.size():
		return
	if order == "shout":
		g.folk.shout(g.fighters[slot].global_position, HordeTalk.SHOUT)
	elif order in ["kirk", "follow", "stay"] and g.phase == "breath":
		g.folk.order(i, order, slot)

func send_bomb(to: Vector3) -> void:
	_bomb.rpc_id(1, to)

@rpc("any_peer", "reliable")
func _bomb(to: Vector3) -> void:
	var g := _find_game()
	var slot := _slot_of(multiplayer.get_remote_sender_id())
	if g != null and Net.is_host() and slot > 0 and slot < g.fighters.size():
		g.launch_bomb(g.fighters[slot], to)
