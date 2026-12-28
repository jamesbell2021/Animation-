class_name LateButtons
extends Node
## A card's buttons that do nothing until the card's been up a moment and nobody's pressed
## anything for a bit. Whoever was jumping, swinging or turning pages as it came up still is:
## one more press would have been "Try again", or the end of the credits, before it was seen.
##
##   LateButtons.hold(card, [again, title], again, 1.0)

const STILL := 0.4
## However much is pressed, they're not kept waiting longer than this past their time.
const AT_MOST := 4.0

var buttons: Array[Button] = []
## Which of them has the keyboard and the pad once they work (null: neither).
var first: Button
var after := 1.0
var _t := 0.0
var _still := 0.0

static func hold(card: Node, which: Array, first_button: Button, seconds: float) -> LateButtons:
	var n := LateButtons.new()
	n.first = first_button
	n.after = seconds
	for b: Button in which:
		b.disabled = true
		n.buttons.append(b)
	card.add_child(n)
	return n

func _input(ev: InputEvent) -> void:
	if ev.is_pressed() and not ev.is_echo():
		_still = 0.0

func _process(delta: float) -> void:
	# (A frame that took an age, the first of a new page often, is no time at all to whoever's reading.)
	var d := minf(delta, 0.1)
	_t += d
	_still += d
	if _t < after or _still < STILL and _t < after + AT_MOST:
		return
	for b in buttons:
		if is_instance_valid(b):
			b.disabled = false
	if is_instance_valid(first):
		first.grab_focus()
	queue_free()
