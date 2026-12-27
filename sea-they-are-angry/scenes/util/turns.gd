class_name Turns
extends RefCounted
## Going over from one pose to another a joint at a time, each of them the same way round from
## start to finish.
##
## Taken the shorter way every frame, a joint with about half a turn to go changes its mind on
## the road (one pose or the other is moving, and now the other way's the shorter): a creature's
## arm, half up off the ground, was over on the far side of its body on the next frame.

var _seen := {}   # joint -> [from, to], as they were taken last time

## `k` of the way from `from` to `to`, for joint `i`. The same one of these every frame.
func between(i: int, from: Quaternion, to: Quaternion, k: float) -> Quaternion:
	var was: Array = _seen.get(i, [])
	if was.is_empty():
		if from.dot(to) < 0.0:
			to = -to
	else:
		if from.dot(was[0]) < 0.0:
			from = -from
		if to.dot(was[1]) < 0.0:
			to = -to
	_seen[i] = [from, to]
	# (All but the same: there's no way round to keep to.)
	return from.slerp(to, k) if from.dot(to) > 0.99 else from.slerpni(to, k)
