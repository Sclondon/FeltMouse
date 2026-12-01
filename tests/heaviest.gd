extends SceneTree
## Finds the heaviest view he can reach: looks all the way round from places all over the room, the cat put in view,
## then times the views with the most draws and the most triangles. With no vsync, and -- --phone for the phone settings:
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --disable-vsync -s res://tests/heaviest.gd -- --phone

const UP := [Vector3(0, 0, 1.9), Vector3(-5, 0, 1.7), Vector3(5.5, 0, 1.7), Vector3(10.2, 0, -0.1), Vector3(13.5, 0, 2.2)]
const ROOM := [Vector3(3.2, -1.2, 6.7), Vector3(4.8, -2.6, 13.0), Vector3(8.0, -2.6, 16.0), Vector3(13.2, -5.6, 14.8), Vector3(-5.5, -1.0, 6.5),
	Vector3(11.4, -8.5, 19.2), Vector3(3, -12, 7), Vector3(9, -12, 7), Vector3(-1.5, -12, 7), Vector3(-0.2, -12, 13.8), Vector3(1, -12, 20.5),
	Vector3(8.5, -12, 20.5), Vector3(14, -12, 22), Vector3(5, -12, 24.6), Vector3(14, -12, 17.5), Vector3(10, -12, 9.6), Vector3(4.8, -12, 13.8)]

var main: Node
var new_game := false


func _initialize() -> void:
	Engine.max_fps = 0
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	while main.act != main.Act.FREE:
		await process_frame
	new_game = main.has_method("place")
	var views := []
	for at: Vector3 in UP + (ROOM if new_game else []):
		var yaws := [-0.8, -0.4, 0.0, 0.4, 0.8] if at.y > -0.1 else [0.0, PI * 0.25, PI * 0.5, PI * 0.75, PI, -PI * 0.75, -PI * 0.5, -PI * 0.25]
		for yaw: float in yaws:
			await look(at, yaw)
			for i in 12:
				await process_frame
			views.append([draws(), tris(), at, yaw])
	print("LOOKED at %d views" % views.size())
	var times := []
	views.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var pick := [views[0], views[1]]
	views.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	pick += [views[0], views[1]]
	var floor_views := views.filter(func(v: Array) -> bool: return v[2].y < -11.0)
	if not floor_views.is_empty():
		pick += [floor_views[0], floor_views[1]]
	for v: Array in pick:
		await look(v[2], v[3])
		for i in 90:
			await process_frame
		var best := []
		var last := Time.get_ticks_usec()
		for i in 500:
			await process_frame
			var now := Time.get_ticks_usec()
			best.append((now - last) / 1000.0)
			last = now
		best.sort()
		times.append(best[250])
		print("VIEW from %s turned %.2f: %d draws, %d triangles, middle frame %.2f ms, quickest tenth %.2f ms" % [v[2], v[3], draws(), tris(), best[250], best[50]])
	print("DONE")
	quit()


func draws() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func tris() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))


func look(at: Vector3, yaw: float) -> void:
	if new_game:
		main.place(at)
		main._dragged = 0.0
		main._snap = true
		var cat: Node3D = main.cat
		cat.set_physics_process(false)
		cat.doing = cat.Do.STROLL
		cat._lie = 0.0
		# the cat stands in the open nearest to a little way in front of the camera
		var ahead := Vector2(at.x - sin(yaw) * 4.5, at.z - cos(yaw) * 4.5)
		var spot: Vector2 = cat._open_near(ahead)
		cat.position = Vector3(spot.x, -12.0, spot.y)
		cat._heading = yaw
	else:
		main._spot = at
		main._focus = at + Vector3(0.0, 2.9, 0.0)
	main.yaw = yaw
	await process_frame
