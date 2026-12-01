extends SceneTree
## Walks the whole house by his real moves (walking and jumping through his body, no teleporting): out of the mug, down
## the planks to the floor, into every hiding place, and back up to the counter. Headless, faster than real time:
##   godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/walk_test.gd

const DOWN := [Vector2(3.2, 1.6), Vector2(3.2, 12.0), Vector2(7.0, 12.6), Vector2(13.1, 12.6), Vector2(13.0, 14.6),
	Vector2(11.4, 15.4), Vector2(11.4, 24.0)]
const HIDING := [
	["mouse hole", [Vector2(6.0, 23.6), Vector2(2.4, 23.5), Vector2(2.4, 27.6)]],
	["under the fridge", [Vector2(2.4, 23.0), Vector2(-6.0, 22.6)]],
	["under the stove", [Vector2(-1.5, 22.6), Vector2(-1.5, 6.5), Vector2(-6.2, 6.5)]],
	["under the table", [Vector2(-1.5, 6.5), Vector2(4.6, 8.5), Vector2(4.8, 13.8)]],
	["under the chair", [Vector2(9.6, 13.5), Vector2(12.3, 13.5)]],
	["under the tree", [Vector2(9.7, 13.5), Vector2(9.7, 8.9), Vector2(11.0, 8.4)]],
]
const UP := [Vector2(9.7, 8.9), Vector2(9.7, 18.0), Vector2(9.7, 24.2), Vector2(11.4, 24.2), Vector2(11.4, 15.0),
	Vector2(13.0, 14.6), Vector2(13.1, 12.6), Vector2(7.6, 12.6), Vector2(3.2, 12.2), Vector2(3.2, 1.2)]

var main: Node
var bad := 0
var camera_in := 0


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if main.get("cat") == null:
		print("FAILED: the game did not start (see the script errors above)")
		quit(1)
		return
	if main.get("cat"):
		main.cat.rest(1e9)
	var waited := 0
	while main.act != main.Act.FREE and waited < 600:
		await physics_frame
		waited += 1
	await go(DOWN, "down the planks")
	check("on the floor", absf(main._now.y + 12.0) < 0.1)
	for spot: Array in HIDING:
		await go(spot[1], spot[0])
		print("       nook ", not main._nook.is_empty(), ", safe ", main._room.safe_at(main._now), ", camera ", main._camera.position)
	await go(UP, "back up the planks")
	check("back on the counter", absf(main._now.y) < 0.1)
	# he must not walk off the counter, but can jump off it
	await go([Vector2(-1.2, 1.5)], "to the edge")
	main.autopilot.append(Vector2(-1.2, 8.0))
	for i in 120:
		await physics_frame
	check("stops at the counter's edge, at %s" % main._now, absf(main._now.y) < 0.1 and main._now.z < 3.2)
	main.jump()
	for i in 200:
		await physics_frame
	check("jumps off it to the floor, at %s" % main._now, absf(main._now.y + 12.0) < 0.1)
	check("the camera was never inside anything down in the room (%d times)" % camera_in, camera_in == 0)
	print("FAILED %d" % bad if bad else "PASSED")
	quit(1 if bad else 0)


func go(way: Array, what: String) -> void:
	main.autopilot.clear()
	for p: Vector2 in way:
		main.autopilot.append(p)
	var ticks := 0
	while not main.autopilot.is_empty() and ticks < 60 * 25:
		await physics_frame
		if main._camera.position.y < -1.0:
			for s: Array in main._room.data["solids"]:
				var c: Vector3 = main._camera.position
				if (s[6] is String or s[6]) and c.x > s[0] and c.x < s[1] and c.y > s[2] and c.y < s[3] and c.z > s[4] and c.z < s[5]:
					camera_in += 1
		ticks += 1
	var left: String = "" if main.autopilot.is_empty() else ", still wanting %s" % main.autopilot[0]
	check("%s in %.1f s, at %s%s" % [what, ticks / 60.0, main._now, left], main.autopilot.is_empty())


func check(what: String, ok: bool) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		bad += 1
