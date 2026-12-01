extends SceneTree
## Draws, triangles and frame time, with no vsync, standing at the start and (if there is one) down in the room.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --disable-vsync -s res://tests/perf.gd [-- --phone]

const PLACES := {"counter": Vector3(0.0, 0.0, 1.9), "counter left": Vector3(-5.0, 0.0, 1.7), "floor by the cat": Vector3(1.0, -12.0, 19.0), "floor at the back": Vector3(3.0, -12.0, 7.0)}


func _initialize() -> void:
	Engine.max_fps = 0
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	while main.act != main.Act.FREE:
		await process_frame
	for nm: String in PLACES:
		var down: bool = PLACES[nm].y < -1.0
		if down and not main.has_method("place"):
			continue
		if main.has_method("place"):
			main.place(PLACES[nm])
			main.cat.rest(1e9)
			if nm == "floor by the cat":
				main.cat.position = Vector3(1.0, -12.0, 14.0)
				main.cat._lie = 0.0
				main.cat.set_physics_process(false)
			main._snap = true
		else:
			main._spot = PLACES[nm]
		main.yaw = 0.2
		for i in 150:
			await process_frame
		var times: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 400:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		print("PERF %s: middle %.2f ms, 95%% %.2f ms, %d draws, %d triangles" % [nm, times[200], times[380],
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	print("DONE")
	quit()
