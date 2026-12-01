extends SceneTree
## The arcade's short film: three cuts of the real game (down the plank, a cookie by the mouse hole, the cat giving
## chase until he is safe), saved as pictures for ffmpeg. Silent, about 11 seconds of film:
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 960x540 --fixed-fps 30 -s res://tests/attract.gd -- --out=<dir>

var main: Node
var out := "film"
var count := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	seed(3)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.cat.rest(1e9)
	for i in 400:
		if main.act == main.Act.FREE:
			break
		await process_frame

	await cut(Vector3(0.6, 0.0, 1.7), 0.35, [Vector2(3.2, 1.7), Vector2(3.2, 12.0)], 100)
	await cut(Vector3(3.6, -12.0, 18.6), 3.3, [Vector2(3.2, 21.6), Vector2(2.4, 24.0), Vector2(2.2, 27.4)], 95)
	main.cat.position = Vector3(0.4, -12.0, 13.4)
	main.cat._heading = 0.1
	main.cat._lie = 0.0
	main.cat._sated = false
	main.cat._ignore = 0.0
	main.cat._strolls = 3
	main.cat._start(main.cat.Do.PAUSE)
	main.pitch = 0.12
	await cut(Vector3(0.9, -12.0, 20.6), 0.0, [], 62)
	main.autopilot.append(Vector2(2.4, 23.8))
	main.autopilot.append(Vector2(2.4, 27.2))
	await film(84)
	print("FILMED ", count)
	quit()


func cut(at: Vector3, yaw: float, way: Array, frames: int) -> void:
	main.autopilot.clear()
	main.act = main.Act.FREE
	main.place(at)
	main.yaw = yaw
	main._snap = true
	for p: Vector2 in way:
		main.autopilot.append(p)
	for i in 6:
		await process_frame
	await film(frames)


func film(frames: int) -> void:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("f_%04d.png" % count))
		count += 1
