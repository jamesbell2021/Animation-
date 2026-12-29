extends Node
## Autoload "Net": LAN multiplayer plumbing (no gameplay rules here).
##
## Host-authoritative model:
##   client --input (30/s, unreliable)--> host runs Sim --snapshots (30/s, unreliable)--> clients
##                                                    --events (reliable, batched per tick)-->
## Input carries absolute press counters, so a dropped packet can delay a shot but never lose it.
## Hosts shout a UDP broadcast "beacon" every second so classroom PCs find the game by themselves.
##
## Version 2.2 can play with 2.0 and 2.1. To keep it that way, don't add, remove or change any @rpc
## function (Godot compares the lists when two copies connect): bump C.MAGIC if you have to.

signal hosts_changed
signal welcomed(you_id: int, state: Dictionary)
signal rejected(reason: String)
signal host_lost(reason: String)
signal woke                  # this phone or PC was asleep, or frozen, for a few seconds
signal got_snapshot(snap: Dictionary)
signal got_events(events: Array)
signal got_stats(stats: Array)
# Host side. `who` stands for the person: the same every time they join from the same machine.
signal player_hello(peer: int, player_name: String, team: int, who: String)
signal player_left(peer: int)
signal player_input(peer: int, life: int, sail: int, rudder: float, fire_l: int, fire_r: int, mine: int)
signal player_buy(peer: int, kind: int)

enum Mode { OFFLINE, HOST, CLIENT }

var mode := Mode.OFFLINE
var host_name := ""
var host_info := ""          # shown in beacons: "5/20 playing"
## Discovered hosts: ip -> {"name", "info", "seen"}
var hosts := {}

var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _beacon_t := 0.0
var _ip := ""                # where the host is, and how we introduced ourselves
var _me: Array = []

# --- Keeping in touch (players) ---
# Phones get locked, calls come in, Wi-Fi hiccups. None of that should end anyone's game.
# If the host goes quiet, we wait: their phone is probably asleep, and the game carries on when it
# wakes. If the host has dropped us (it was this phone that slept), we say hello again, and the
# host knows who we are and hands our ship back.
const WAIT_FOR_HOST := 45.0  # how long to wait for a quiet host before connecting again
const KEEP_TRYING := 30.0    # ...and how long to keep trying that before giving up
const ASLEEP := 4.0          # two frames this far apart mean this machine was asleep

var silence := 0.0           # seconds since we last heard from the host (time asleep doesn't count)
var rejoining := false
var _in_game := false        # a host has let us in, so there's something to get back to
var _ticked := 0.0           # the time of day at the last frame
var _doubt := 0.0            # above 0: there's reason to think the host has dropped us
var _advert_t := 0.0         # how long the quiet host has been advertising its game
var _trying_t := 0.0         # how long we've been trying to get back
var _attempt_t := 0.0        # ...and how long this attempt has been going


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


# =============================================================================================
# Hosting
# =============================================================================================

func host(display_name: String) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	# More places than ships: after a hiccup the old connections take a while to go away, and nobody
	# should be locked out by their own ghost. Game decides who gets a ship.
	var err := peer.create_server(C.PORT, C.MAX_SHIPS * 4)
	if err != OK:
		return "Could not open port %d (is another game already hosting on this PC?)" % C.PORT
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	host_name = display_name
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.peer_connected.connect(_be_patient)
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	return ""


## A cheap phone freezes for a few seconds while it draws the map, and phones on busy Wi-Fi go
## quiet now and then. Don't drop anyone who's been silent for less than 15 seconds. (The second
## number is for when the host itself was asleep: it mustn't wake up and drop everybody.)
func _be_patient(id: int) -> void:
	_set_patience(id, 15000, 120000)


func _set_patience(id: int, least_ms: int, most_ms: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(id):
		enet.get_peer(id).set_timeout(0, least_ms, most_ms)


func _on_peer_disconnected(id: int) -> void:
	player_left.emit(id)


## That player is back on a new connection. Nobody's at the other end of the old one, so stop being
## patient with it, and it'll time out within a second or two.
func drop(peer: int) -> void:
	if mode == Mode.HOST and peer in multiplayer.get_peers():
		_set_patience(peer, 500, 1000)


## Local IPv4 addresses other PCs can reach (shown on the host's screen for typing in by hand).
func local_ips() -> Array[String]:
	var out: Array[String] = []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			out.append(ip)
	# Wi-Fi and hotspot addresses first: phones also have one for the mobile network.
	out.sort_custom(func(a, b): return _lan_rank(a) < _lan_rank(b))
	return out


static func _lan_rank(ip: String) -> int:
	return 0 if ip.begins_with("192.168.") else (1 if ip.begins_with("172.") else 2)


func _send_beacon() -> void:
	var msg := ("%s|%s|%s" % [C.MAGIC, host_name, host_info]).to_utf8_buffer()
	var targets := ["255.255.255.255"]
	for ip in local_ips():
		var parts := ip.split(".")
		targets.append("%s.%s.%s.255" % [parts[0], parts[1], parts[2]])
	for t in targets:
		_beacon.set_dest_address(t, C.DISCOVERY_PORT)
		_beacon.put_packet(msg)


# =============================================================================================
# Joining
# =============================================================================================

func start_discovery() -> void:
	hosts.clear()
	_listener = PacketPeerUDP.new()
	# Android throws broadcasts away unless an app holds its "multicast lock"; this takes it.
	_listener.set_broadcast_enabled(true)
	if _listener.bind(C.DISCOVERY_PORT) != OK:
		_listener = null   # another copy on this PC has the port; joining by IP still works


func stop_discovery() -> void:
	if _listener:
		_listener.close()
		_listener = null


func join(ip: String, player_name: String, team: int) -> String:
	leave()
	_ip = ip.strip_edges()
	_me = [player_name, team]
	return _connect()


func _connect() -> String:
	_disconnect()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(_ip, C.PORT) != OK:
		return "Could not reach %s" % _ip
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	multiplayer.connected_to_server.connect(_on_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(_on_connect_failed, CONNECT_ONE_SHOT)
	multiplayer.server_disconnected.connect(_on_server_disconnected, CONNECT_ONE_SHOT)
	return ""


func _on_connected() -> void:
	_set_patience(1, 60000, 120000)     # _keep_in_touch decides when to stop waiting, not ENet
	_c_hello.rpc_id(1, C.MAGIC, sign_name(_me[0], Settings.device_id()), _me[1])


func _on_connect_failed() -> void:
	if rejoining:
		_attempt_t = maxf(_attempt_t, 4.0)     # try again in a second
		return
	leave()
	rejected.emit("Couldn't connect. Check the IP, and that the host allowed the game through its firewall.")


func _on_server_disconnected() -> void:
	# Did the host close the game, or did we lose each other? If it was still talking to us until
	# now, it closed the game.
	if rejoining:
		_on_connect_failed()
	elif _in_game and (silence > 3.0 or _doubt > 0.0 or _time_of_day() - _ticked > ASLEEP):
		_rejoin()
	else:
		leave()
		host_lost.emit("The host closed the game.")


## Called every frame while we're in someone's game.
func _keep_in_touch(delta: float) -> void:
	var now := _time_of_day()
	if now - _ticked > ASLEEP:
		_doubt = 5.0
		woke.emit()
	_ticked = now
	delta = minf(delta, 0.25)
	silence += delta
	_doubt -= delta
	if rejoining:
		_trying_t += delta
		_attempt_t += delta
		if _trying_t > KEEP_TRYING:
			leave()
			host_lost.emit("Lost touch with the host. If the game's still going, join again and you'll have your ship back.")
		elif _attempt_t > (10.0 if _connected() else 5.0):
			_attempt_t = 0.0
			_connect()
		return
	# A host that's advertising its game, but not sending us any of it, has dropped us.
	if silence > 3.0 and silence - delta <= 3.0:
		start_discovery()
	_advert_t = _advert_t + delta if silence > 3.0 and hosts.has(_ip) else 0.0
	if _advert_t > 2.0:
		_doubt = 1.0
	if silence > (1.5 if _doubt > 0.0 else WAIT_FOR_HOST):
		_rejoin()


func _rejoin() -> void:
	rejoining = true
	_trying_t = 0.0
	_attempt_t = INF     # _keep_in_touch starts the first attempt next frame


func _connected() -> bool:
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _heard_from_host() -> void:
	silence = 0.0
	if _doubt < 4.0:      # a second after waking up, this can't be old news: they haven't dropped us
		_doubt = 0.0
	if _in_game and _listener:
		stop_discovery()


## By the clock on the wall: the game's own clock stops while a phone is asleep.
static func _time_of_day() -> float:
	return Time.get_unix_time_from_system()


## The id goes on the end of the name as invisible characters. Older versions trim those off, so
## they can still play with this one.
static func sign_name(player_name: String, id: String) -> String:
	var out := player_name.strip_edges()
	for ch in id:
		out += String.chr(16 + ch.hex_to_int())
	return out


## Undoes sign_name: [name, id]. The id is "" for a player on an older version.
static func read_name(signed: String) -> Array:
	var id := ""
	var n := signed.length()
	while n > 0 and signed.unicode_at(n - 1) >= 16 and signed.unicode_at(n - 1) < 32:
		n -= 1
		id = "%x%s" % [signed.unicode_at(n) - 16, id]
	return [signed.left(n).strip_edges(), id]


func leave() -> void:
	_disconnect()
	if _in_game:
		stop_discovery()
	_in_game = false
	rejoining = false
	silence = 0.0
	_doubt = 0.0


func _disconnect() -> void:
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for sig in [multiplayer.peer_connected, multiplayer.peer_disconnected, multiplayer.connected_to_server, multiplayer.connection_failed, multiplayer.server_disconnected]:
		for c in sig.get_connections():
			sig.disconnect(c["callable"])
	mode = Mode.OFFLINE
	_beacon = null


func _process(delta: float) -> void:
	if _in_game:
		_keep_in_touch(delta)
	if mode == Mode.HOST and _beacon:
		_beacon_t -= delta
		if _beacon_t <= 0.0:
			_beacon_t = 1.0
			_send_beacon()
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var pkt := _listener.get_packet().get_string_from_utf8()
			var ip := _listener.get_packet_ip()
			var parts := pkt.split("|")
			if parts.size() >= 3 and parts[0] == C.MAGIC:
				changed = changed or not hosts.has(ip)
				hosts[ip] = {"name": parts[1], "info": parts[2], "seen": Time.get_ticks_msec()}
		for ip in hosts.keys():
			if Time.get_ticks_msec() - hosts[ip].seen > 4000:
				hosts.erase(ip)
				changed = true
		if changed:
			hosts_changed.emit()


# =============================================================================================
# Messages: client -> host
# =============================================================================================

@rpc("any_peer", "call_remote", "reliable")
func _c_hello(magic: String, player_name: String, team: int) -> void:
	if mode != Mode.HOST:
		return
	var peer := multiplayer.get_remote_sender_id()
	if magic != C.MAGIC:
		reject(peer, "Your game is a different version from the host's. Everyone needs the same build.")
		return
	var said := read_name(player_name)
	player_hello.emit(peer, said[0], team, "%s/%s" % [said[1], said[0]])


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _c_input(life: int, sail: int, rudder: float, fire_l: int, fire_r: int, mine: int) -> void:
	if mode == Mode.HOST:
		player_input.emit(multiplayer.get_remote_sender_id(), life, sail, rudder, fire_l, fire_r, mine)


@rpc("any_peer", "call_remote", "reliable")
func _c_buy(kind: int) -> void:
	if mode == Mode.HOST:
		player_buy.emit(multiplayer.get_remote_sender_id(), kind)


func send_input(life: int, sail: int, rudder: float, fire_l: int, fire_r: int, mine: int) -> void:
	if mode == Mode.CLIENT and _connected():
		_c_input.rpc_id(1, life, sail, rudder, fire_l, fire_r, mine)


func send_buy(kind: int) -> void:
	if mode == Mode.CLIENT and _connected():
		_c_buy.rpc_id(1, kind)


# =============================================================================================
# Messages: host -> clients
# =============================================================================================

func welcome(peer: int, you_id: int, state: Dictionary) -> void:
	_h_welcome.rpc_id(peer, you_id, state)


func reject(peer: int, reason: String) -> void:
	_h_reject.rpc_id(peer, reason)
	# Give the message a moment to leave before dropping the connection.
	get_tree().create_timer(0.5).timeout.connect(func():
		if mode == Mode.HOST and multiplayer.multiplayer_peer:
			multiplayer.multiplayer_peer.disconnect_peer(peer))


func broadcast_events(events: Array) -> void:
	if mode == Mode.HOST and not events.is_empty() and not multiplayer.get_peers().is_empty():
		_h_events.rpc(events)


func broadcast_snapshot(snap: Dictionary) -> void:
	if mode == Mode.HOST and not multiplayer.get_peers().is_empty():
		_h_snap.rpc(encode_snapshot(snap))


func broadcast_stats(stats: Array) -> void:
	if mode == Mode.HOST and not multiplayer.get_peers().is_empty():
		_h_stats.rpc(stats)


@rpc("authority", "call_remote", "reliable")
func _h_welcome(you_id: int, state: Dictionary) -> void:
	_in_game = true
	rejoining = false
	_doubt = 0.0
	_ticked = _time_of_day()
	_heard_from_host()
	welcomed.emit(you_id, state)


@rpc("authority", "call_remote", "reliable")
func _h_reject(reason: String) -> void:
	leave()
	rejected.emit(reason)


@rpc("authority", "call_remote", "reliable")
func _h_events(events: Array) -> void:
	_heard_from_host()
	got_events.emit(events)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _h_snap(bytes: PackedByteArray) -> void:
	_heard_from_host()
	got_snapshot.emit(decode_snapshot(bytes))


@rpc("authority", "call_remote", "reliable")
func _h_stats(stats: Array) -> void:
	_heard_from_host()
	got_stats.emit(stats)


# =============================================================================================
# Snapshot packing: ~26 bytes a ship, so 20 ships at 30/s is ~16 KB/s per client.
# =============================================================================================

static func encode_snapshot(snap: Dictionary) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_double(snap.t)
	b.put_u8(snap.state)
	b.put_float(snap.round_t)
	b.put_u8(snap.get("mode", 0))
	b.put_u8(snap.get("weather", 0))
	b.put_16(snap.get("score_a", 0))
	b.put_16(snap.get("score_b", 0))
	b.put_u8(snap.ships.size())
	for id in snap.ships:
		var f: Array = snap.ships[id]
		b.put_u8(id)
		b.put_u16(f[6])
		b.put_u16(clampi(int(f[0] * 10.0), 0, 65535))
		b.put_u16(clampi(int(f[1] * 10.0), 0, 65535))
		b.put_u16(int((wrapf(f[2], -PI, PI) + PI) / TAU * 65535.0))
		b.put_u16(clampi(int(f[3] * 10.0), 0, 65535))
		b.put_u16(clampi(int(f[4] * 10.0), 0, 65535))
		b.put_u8(clampi(int(f[5]), 0, 255))
		b.put_u8(f[7] + 1)
		b.put_u8(clampi(int(f[8] * 10.0), 0, 255))
		b.put_u8(f[9] + 1)
		b.put_u8(clampi(int(f[10] * 255.0), 0, 255))
		b.put_u8(clampi(int(f[11] * 255.0), 0, 255))
		b.put_u8(clampi(int(f[12] * 20.0), 0, 255))
		b.put_u8(clampi(f[13], 0, 255))
		b.put_u32(maxi(f[14], 0))
		b.put_u16(f[15] & 0xFFFF)
		b.put_8(f[16])
		b.put_u8(clampi(int(f[17] * 10.0), 0, 255))
	return b.data_array


static func decode_snapshot(bytes: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var snap := {"t": b.get_double(), "state": b.get_u8(), "round_t": b.get_float(), "ships": {}}
	snap.mode = b.get_u8()
	snap.weather = b.get_u8()
	snap.score_a = b.get_16()
	snap.score_b = b.get_16()
	var n := b.get_u8()
	for i in n:
		var id := b.get_u8()
		var flags := b.get_u16()
		var x := b.get_u16() / 10.0
		var y := b.get_u16() / 10.0
		var rot := b.get_u16() / 65535.0 * TAU - PI
		var hp := b.get_u16() / 10.0
		var mhp := b.get_u16() / 10.0
		var spd := float(b.get_u8())
		var power := b.get_u8() - 1
		var power_t := b.get_u8() / 10.0
		var docked := b.get_u8() - 1
		var rl := b.get_u8() / 255.0
		var rr := b.get_u8() / 255.0
		var sink := b.get_u8() / 20.0
		var mines := b.get_u8()
		var gold := b.get_u32()
		var life := b.get_u16()
		var cargo_from := b.get_8()
		var respawn := b.get_u8() / 10.0
		snap.ships[id] = [x, y, rot, hp, mhp, spd, flags, power, power_t, docked, rl, rr, sink, mines, gold, life, cargo_from, respawn]
	return snap
