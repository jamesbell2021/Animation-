class_name Playsheet
extends RefCounted
## The rules in the box, written out from the same tables the rules engine uses, so that the
## sheet can't disagree with the game.

const PAGES := ["The turn", "Shooting", "Hand to hand", "Fire", "Sieges", "Results", "Controls"]
const INK := "#2b1c14"
const RUBRIC := "#8c1c16"


static func page(name: String) -> String:
	match name:
		"The turn": return _turn()
		"Shooting": return _shooting()
		"Hand to hand": return _melee()
		"Fire": return _fire()
		"Sieges": return _siege()
		"Results": return _results()
	return _controls()


static func _h(text: String) -> String:
	return "[color=%s][font_size=26]%s[/font_size][/color]\n" % [RUBRIC, text]


static func _table(rows: Array, widths := 0) -> String:
	var n: int = rows[0].size()
	var out := "[table=%d]" % n
	for i in rows.size():
		for cell: Variant in rows[i]:
			out += "[cell padding=0,1,18,1]%s[/cell]" % (("[color=%s]%s[/color]" % [RUBRIC, cell]) if i == 0 else str(cell))
	return out + "[/table]\n"


static func _turn() -> String:
	return _h("Taking a turn") + """Red takes a whole turn, then Blue. Each turn has the same steps, and a step nobody can use is skipped:

1. [b]Short bows shoot.[/b]
2. [b]Crossbows, hand cannons and siege engines shoot.[/b] A man who fought hand to hand last turn is too busy.
3. [b]Movement.[/b] Any or all of your figures. A crossbow or gun that has just been fired stays where it is.
4. [b]Short bows shoot again.[/b]
5. [b]Hand to hand.[/b] Each figure may attack one neighbour.

Then stunned figures on your side recover.

""" + _h("Getting about") + "Every figure has movement points to spend on the hexes it enters:\n\n" + _table([
		["Ground", "Points", ""], ["Open, room, rampart", "1", "Horses can't go indoors or up on the walls"], ["Scrub, trees", "2", "Horses can't enter trees. Dogs pay 1"],
		["Ash", "1", ""], ["Ruin, rubble, mantlet", "2", ""], ["Bank, breach or stairs", "+1", "on top, to cross that edge"], ["Ladder", "+2", "men on foot only"],
		["Bodies", "x2", "3 or more on a hex. A dead horse counts as 3. 6 blocks it"]]) + "\nYou can pass through friends but not stop on them. A bead of red on a base means a wound: the figure fights and moves with the lower numbers on its card. A second wound, or a wound on top of a stun, kills."


static func _shooting() -> String:
	var rows := [["Weapon", "Close", "Middling", "Long"]]
	for w: String in ["shortbow", "crossbow", "handgun"]:
		var row := [Hud.WEAPON_NAMES[w]]
		for band: Array in Battle.RANGES[w]:
			row.append("%d to %d hexes" % [band[1], band[0]])
		rows.append(row)
	return _h("How it works") + "Divide the shot's strength by the target's defence, ignoring any remainder. That gives the odds: 38 against 9 is 4-1. Take one off for light cover and two for medium cover. Roll the die and read the result in that column.\n\n" + _table(rows) + """
[b]Light cover:[/b] trees, scrub, ruins, rubble, or a target above you on a wall.
[b]Medium cover:[/b] mantlets, battlements, behind a bank, or indoors seen through a doorway from more than one hex away.

Walls, trees, smoke and burning hexes in between block a shot. So do figures, except that short bows can drop arrows over up to four of them, as long as none is right in front of the target.

A [b]hand cannon[/b] takes a turn to reload, and on a 10 it misfires and stuns the gunner."""


static func _melee() -> String:
	return _h("Blows") + """Divide the attacker's strength by the defender's defence, ignoring any remainder. Below 1-1 you can't attack. Then shift the column for the ground:

""" + _table([["The attacker is...", "Shift"], ["on better ground", "+1"], ["on much better ground", "+2"], ["on worse ground", "-1"], ["on much worse ground", "-2"], ["a dog going for a horse", "+1"]]) + """
Rooms and ramparts are good ground. Open ground is ordinary. Beside a bank is poor, and so is the bottom of a ladder or stair.

You can't fight across a wall or a gate, only through a door, a gap or a breach, or up a ladder or stair.

""" + _h("Knights") + "On horseback a knight attacks with about twice the strength and moves up to 12. Lose the horse and it is a long walk. Horses never get back up, and nobody remounts."


static func _fire() -> String:
	return _h("Fire arrows") + """Archers carry three fire arrows and crossbowmen two. They can set light to thatch, shingle, trees, scrub and mantlets. Slate and stone roofs don't burn. Choose [b]Fire arrow[/b] in a shooting step to see the number you need or less on the die for each target.

""" + _table([["", "Close", "Middling", "Long"], ["Trees", "6", "5", "4"], ["Scrub, mantlet", "8", "7", "6"], ["Roof", "5", "4", "3"]]) + """
Whoever is standing there has to get out, and is wounded if there's nowhere to go.

At the start of [b]every[/b] player's turn, fires may spread to the hexes around them. Scrub burns for one such turn, trees two and roofs three. Smoke blocks sight. A burnt wood is open ground, and a burnt timber building loses its walls."""


static func _siege() -> String:
	return _h("Over the wall") + """A figure carrying a ladder can raise it against a wall in the [b]Movement[/b] step, if it has at least 2 points left and isn't wounded. Climbing costs 2 extra points.

A defender at the top can try to push the ladder down in the [b]Hand to hand[/b] step: 6 or less, or 4 or less with somebody on it, who is stunned by the fall.

""" + _h("Through the wall") + _table([["Engine", "Range", "Hits on"], ["Battering ram", "next to it", "6 or less, in the Hand to hand step"], ["Bombard", "2 to 20", "7 or less up to 10 hexes, then 5. Needs a clear shot"],
		["Trebuchet", "5 to 26", "5 or less. Shoots over everything. A miss lands next door"]]) + """
A very low roll counts as two hits. A gate or a stone wall takes 4 hits and a timber wall 2 (in the Great Assault 8, 6 and 3). A bombard loads in one turn and a trebuchet in two. On a 10, a bombard misfires.

When a wall goes, the rampart behind it comes down too, with anyone on it. The way in is then a breach."""


static func _results() -> String:
	var out := ""
	for x: Array in [["missile_foot", "Shooting at a figure on foot"], ["missile_mounted", "Shooting at a rider"], ["combat_foot", "Fighting a figure on foot"], ["combat_mounted", "Fighting a rider"]]:
		var rows := [["Die"]]
		for c in 12:
			rows[0].append("%d-1" % (c + 1))
		for i in 10:
			var row := [str(i + 1)]
			for ch: String in GameData.tables[x[0]][i]:
				row.append(ch if ch != "." else "-")
			rows.append(row)
		out += _h(x[1]) + _table(rows)
		for key: String in GameData.tables.keys[x[0]]:
			out += "[color=%s]%s[/color] %s.  " % [RUBRIC, key, GameData.tables.keys[x[0]][key]]
		out += "\n\n"
	return out


static func _controls() -> String:
	return _h("At the table") + _table([["", "Mouse and keys", "Touch", "Gamepad"],
		["Pick up, act", "Click", "Tap, and tap again to confirm", "A"], ["Put down", "Right click or Esc", "Tap empty ground", "B"],
		["Slide the view", "Drag, or WASD / arrows", "Drag", "Left stick"], ["Walk round the table", "Right-drag, or Q / E", "Twist two fingers", "Right stick, LB / RB"],
		["Lean in, lean back", "Wheel, or + / -", "Pinch", "LT / RT"], ["Whole board", "F", "Fit button", "Click right stick"], ["Down to eye level", "C", "", "Click left stick"],
		["Next figure", "Tab", "Button", "Y"], ["End the step", "Enter", "Button", "X"], ["Take back a move", "U", "Button", "Back"], ["Fire arrow", "G", "Button", "D-pad up"], ["Ladder", "L", "Button", "D-pad down"],
		["Roofs", "R", "Button", "D-pad right"], ["Battle log", "J", "Menu", "D-pad left"], ["Hurry things along", "Space or click", "Tap", "A"]])
