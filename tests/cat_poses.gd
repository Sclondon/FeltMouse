extends SceneTree
## The cat's poses from the front, the side, the back and above, one row a pose, under a plain light (which is only here,
## not in the game), to look for parts cutting into one another. Silent, short:
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 450x380 -s res://tests/cat_poses.gd -- --out=<dir>

const POSES := ["nap", "stand", "walk_a", "walk_b", "notice_hop", "notice", "run_a", "run_b", "pounce", "puzzled", "stretch"]


func _initialize() -> void:
	var out := "cat_poses"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.playing = false
	main._hud.visible = false
	var cat = main.cat
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.9, 0.5, 0.0)
	light.light_energy = 1.3
	main.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(0.3, 2.6, 0.0)
	fill.light_energy = 0.7
	main.add_child(fill)
	light.layers = 3
	fill.layers = 3
	var camera := Camera3D.new()
	camera.fov = 30.0
	main.add_child(camera)
	# only the cat, its bed and the floor are drawn
	camera.cull_mask = 2
	for mi: GeometryInstance3D in cat.find_children("*", "GeometryInstance3D", true, false):
		mi.layers = 3
	for pattern: String in ["bed_*", "floor*"]:
		for mi: GeometryInstance3D in main._room.find_children(pattern, "MeshInstance3D", true, false):
			mi.layers = 3
	var sheets := {}
	for nm: String in POSES:
		_set_pose(cat, nm)
		for i in 60:  # let everything eased settle
			_hold(cat, nm)
			cat._pose(1.0 / 30.0)
		_hold(cat, nm)
		cat._pose(0.0001)
		var middle: Vector3 = cat.position + Vector3(0.0, 2.2, 0.0)
		var ahead := Vector3(sin(cat._heading), 0.0, cos(cat._heading))
		var side := Vector3(ahead.z, 0.0, -ahead.x)
		var shots: Array[Image] = []
		for from: Vector3 in [ahead + Vector3.UP * 0.2, side + Vector3.UP * 0.15, -ahead + Vector3.UP * 0.3, Vector3.UP + ahead * 0.02]:
			camera.position = middle + from.normalized() * 17.0
			camera.look_at(middle, Vector3.UP if absf(from.normalized().y) < 0.9 else ahead)
			camera.make_current()
			await process_frame
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
		var w := shots[0].get_width()
		var h := shots[0].get_height()
		var row := Image.create(w * 4, h, false, shots[0].get_format())
		for k in 4:
			row.blit_rect(shots[k], Rect2i(0, 0, w, h), Vector2i(w * k, 0))
		row.save_png(out.path_join(nm + ".png"))
		sheets[nm] = true
		print("POSE ", nm)
	print("DONE")
	quit()


func _set_pose(cat: Node3D, nm: String) -> void:
	cat.position = cat._bed if nm in ["nap"] else Vector3(0.5, cat._floor, 20.5)
	cat._heading = 0.6
	cat._gait = 0.0
	_hold(cat, nm)


## Keeps what drives the pose still while the eased parts settle.
func _hold(cat: Node3D, nm: String) -> void:
	cat._speed = 0.0
	match nm:
		"nap":
			cat.doing = cat.Do.NAP
		"stand":
			cat.doing = cat.Do.STROLL
		"walk_a", "walk_b":
			cat.doing = cat.Do.STROLL
			cat._speed = cat.STROLL_SPEED
			cat._gait = PI * 0.5 if nm == "walk_a" else PI
		"notice_hop", "notice":
			cat.doing = cat.Do.NOTICE
			cat._time = 0.2 if nm == "notice_hop" else 1.0
		"run_a", "run_b":
			cat.doing = cat.Do.CHASE
			cat._speed = cat.CHASE_SPEED
			cat._gait = PI * 0.25 if nm == "run_a" else PI * 0.75
		"pounce":
			cat.doing = cat.Do.POUNCE
			cat._time = 0.4
		"puzzled":
			cat.doing = cat.Do.PUZZLED
			cat._time = 0.5
		"stretch":
			cat.doing = cat.Do.GET_UP
			cat._time = 0.8
