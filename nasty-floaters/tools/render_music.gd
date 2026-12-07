extends SceneTree
## Saves the in-game shanty to a .wav so you can listen to it outside the game:
##   godot --headless --path . -s tools/render_music.gd -- audio/shanty.wav
##   godot --headless --path . -s tools/render_music.gd -- audio/festive.wav --festive
## (Takes a few minutes: GDScript is slow at sample-by-sample work. The game loads the result.)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://shanty.wav"
	var m = load("res://scripts/music.gd").new()
	var t0 := Time.get_ticks_msec()
	var s: AudioStreamWAV = m.build_festive() if "--festive" in args else m.build_stream()
	var peak := 0
	for i in range(0, s.data.size(), 2):
		peak = maxi(peak, absi(s.data.decode_s16(i)))
	print("built %.1f s of music in %d ms, peak %d / 32767" % [s.data.size() / 2.0 / s.mix_rate, Time.get_ticks_msec() - t0, peak])
	s.save_to_wav(out)
	print("saved ", out)
	m.free()
	quit()
