extends SceneTree
## One picture of each part of the kitchen, as the game's own camera sees it with him stood there. Silent, short:
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tests/room_shots.gd -- --out=<dir>
## --only=a,b takes just those places.

const PLACES := {
	"counter": [Vector3(0.0, 0.0, 1.9), 0.2], "plank": [Vector3(2.6, -1.0, 6.0), 0.2], "table": [Vector3(4.8, -2.6, 13.0), 0.2],
	"chair": [Vector3(12.8, -6.4, 15.0), -0.6], "stove_top": [Vector3(-6.2, -1.0, 6.3), 0.6], "floor_mid": [Vector3(3.0, -12.0, 19.5), 0.2],
	"floor_back": [Vector3(3.0, -12.0, 7.0), 0.2], "floor_wall": [Vector3(5.0, -12.0, 24.8), 0.0], "floor_bed": [Vector3(-2.0, -12.0, 14.5), 1.2],
	"under_table": [Vector3(4.8, -12.0, 13.8), 0.3], "under_chair": [Vector3(12.3, -12.0, 13.5), -0.8], "tree": [Vector3(10.6, -12.0, 8.2), -0.6],
	"under_stove": [Vector3(-6.0, -12.0, 6.5), 1.0], "under_fridge": [Vector3(-6.0, -12.0, 22.5), 1.0], "mouse_hole": [Vector3(2.4, -12.0, 27.4), 3.0],
	"to_front": [Vector3(3.0, -12.0, 12.0), 3.14],
}


func _initialize() -> void:
	var out := "shots"
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tally := {}
	for nm: String in PLACES:
		if not only.is_empty() and not nm in only:
			continue
		main.act = main.Act.FREE
		main.place(PLACES[nm][0])
		main.yaw = PLACES[nm][1]
		main._focus = PLACES[nm][0] + Vector3(0.0, 2.9, 0.0)
		if main.get("cat"):
			main.cat.rest()
		for i in 70:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(nm + ".png"))
		tally[nm] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		print("SHOT ", nm, " at ", main._spot, " camera ", main._camera.position, " draws ", tally[nm])
	print("DONE")
	quit()
