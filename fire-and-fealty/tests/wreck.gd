class_name Wreck
## Puts a board through a hard battle in no time: burnt rooms, felled trees, and walls in every state from chipped to gone.

static func through(b: Battle, seed_value := 1) -> void:
	for i in b.board.buildings.size():
		for h: int in b.board.buildings[i].hexes:
			if (h + i) % 5 == 0:
				b.ground[h] = Board.R
	for e in b.edges.size():
		var h := e / 6
		var id := b.board.edge_id(h, e % 6)
		if e != id or not b.is_wall(h, e % 6) or BoardBuilder.rnd(id * seed_value) > 0.4:
			continue
		var hp: int = b.wall_hp(b.board.wall_material(h, e % 6))
		b._damage_wall(h, e % 6, 1 + int(BoardBuilder.rnd(id * seed_value + 9) * hp))
	for h in b.board.hexes:
		if b.ground[h] == Board.T and h % 2:
			b.ground[h] = Board.A
	b.events.clear()
