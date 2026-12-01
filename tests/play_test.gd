extends SceneTree
## Plays the whole game by his real moves and checks the cat. Headless, faster than real time:
##   godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/play_test.gd
## 1 every cookie, then the happy dance and a fresh start from the mug; 2 the cat sees him, warns, chases and catches him
## (he keeps his cookies and pops out of his mug); 3 he gets away into every hiding place; 4 it leaves him alone in his
## mug and up high; 5 a long run of strolls and chases, measuring that its real, posed body keeps
## out of everything, its own bed included.
## --only=3 runs one part. Moves with a third number are jumps.

const TOUR := [
	["counter", [Vector3(-2.0, 1.9, 0), Vector3(-4.9, 1.7, 0), Vector3(-4.6, 2.3, 0), Vector3(-5.2, 4.4, 0), Vector3(-6.4, 5.2, 0),
		Vector3(-4.6, 4.2, 0), Vector3(-4.4, 2.0, 1), Vector3(0.0, 1.9, 0), Vector3(5.5, 1.7, 0), Vector3(7.9, 1.4, 0), Vector3(8.45, 0.3, 0),
		Vector3(9.6, -0.2, 0), Vector3(10.2, -0.1, 0), Vector3(9.6, -0.2, 0), Vector3(8.45, 0.3, 0), Vector3(7.9, 1.4, 0), Vector3(5.5, 1.7, 0)]],
	["plank and table", [Vector3(3.2, 1.6, 0), Vector3(3.2, 12.0, 0), Vector3(4.2, 13.4, 0), Vector3(6.0, 14.6, 1), Vector3(6.2, 15.0, 1), Vector3(8.2, 15.2, 0),
		Vector3(8.3, 15.9, 0)]],
	["chair", [Vector3(8.2, 12.6, 0), Vector3(13.1, 12.6, 0), Vector3(13.1, 14.8, 0), Vector3(11.4, 15.2, 0), Vector3(11.4, 24.2, 0)]],
	["front of the room", [Vector3(14.1, 24.2, 0), Vector3(9.0, 24.4, 0), Vector3(3.2, 22.0, 0), Vector3(2.4, 24.0, 0), Vector3(2.2, 27.5, 0), Vector3(2.4, 24.0, 0),
		Vector3(-2.0, 22.8, 0), Vector3(-6.4, 22.6, 0), Vector3(-1.6, 22.6, 0)]],
	["back of the room", [Vector3(-1.6, 6.6, 0), Vector3(-6.4, 6.6, 0), Vector3(-1.6, 6.6, 0), Vector3(3.8, 5.4, 0), Vector3(4.8, 8.6, 0), Vector3(4.8, 13.6, 0),
		Vector3(9.6, 13.5, 0), Vector3(12.2, 13.5, 0), Vector3(9.6, 13.5, 0), Vector3(9.6, 9.4, 0), Vector3(13.2, 9.2, 0)]],
]

## where he starts, where the cat starts, and the way to safety
const ESCAPES := [
	["mouse hole", Vector2(2.4, 22.4), Vector2(2.4, 15.2), [Vector3(2.4, 27.2, 0)]],
	["under the fridge", Vector2(-1.4, 22.0), Vector2(5.0, 20.4), [Vector3(-6.0, 22.4, 0)]],
	["under the stove", Vector2(-1.2, 6.8), Vector2(5.4, 6.6), [Vector3(-6.0, 6.6, 0)]],
	["under the chair", Vector2(9.3, 13.4), Vector2(8.0, 7.4), [Vector3(12.2, 13.5, 0)]],
	["under the tree", Vector2(8.6, 8.6), Vector2(1.6, 7.0), [Vector3(11.2, 8.1, 0)]],
	["under the table", Vector2(5.4, 19.6), Vector2(-0.6, 21.6), [Vector3(5.4, 13.8, 0)]],
	["up the plank", Vector2(8.6, 23.8), Vector2(2.6, 20.6), [Vector3(11.4, 24.1, 0), Vector3(11.4, 20.0, 0)]],
]

var main: Node
var cat: Node
var bad := 0
var catches := 0
var now := 0.0


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	seed(11)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if main.get("cat") == null:
		print("FAILED: the game did not start (see the script errors above)")
		quit(1)
		return
	cat = main.cat
	cat.caught.connect(func() -> void: catches += 1)
	cat.rest(1e9)
	await until_free()
	if only in ["", "1"]:
		await all_cookies()
	if only in ["", "2"]:
		await a_catch()
	if only in ["", "3"]:
		await escapes()
	if only in ["", "4"]:
		await left_alone()
	if only in ["", "5"]:
		await long_run()
	print("FAILED %d" % bad if bad else "PASSED")
	quit(1 if bad else 0)


func tick() -> void:
	await physics_frame
	now += 1.0 / 60.0


func until_free() -> void:
	var waited := 0
	while main.act != main.Act.FREE and waited < 900:
		await tick()
		waited += 1


func all_cookies() -> void:
	print("-- 1 every cookie")
	for leg: Array in TOUR:
		await go(leg[1], leg[0])
		print("       %d of %d" % [main.cookies.found, main.cookies.total()])
	var missed: Array = main.cookies.left()
	check("found every cookie%s" % ("" if missed.is_empty() else ", missed %s" % [missed]), missed.is_empty())
	var waited := 0
	while main.act != main.Act.PARTY and waited < 120:
		await tick()
		waited += 1
	check("he dances when he has them all", main.act == main.Act.PARTY)
	check("the cat cannot get him while he does", not main.can_be_caught())
	waited = 0
	while main.act != main.Act.POP and waited < 600:
		await tick()
		waited += 1
	check("then he starts again in his mug with none found", main.act == main.Act.POP and main.cookies.found == 0 and main.cookies.left().size() == main.cookies.total())
	await until_free()
	check("and is out on the counter again, at %s" % main._now, absf(main._now.y) < 0.1 and main.curtain < 0.01)


func a_catch() -> void:
	print("-- 2 a catch")
	main.cookies.look_for(main.cookies.left()[0])
	var had: int = main.cookies.found
	for side: Array in [["ahead", 0.0], ["close behind it", PI]]:
		catches = 0
		main.place(Vector3(3.0, -12.0, 20.4))
		put_cat(Vector2(3.0, 23.0) if side[1] > 1.0 else Vector2(-1.0, 13.4), PI * 0.0 if side[1] > 1.0 else 0.5)
		var t := await wait_for([cat.Do.NOTICE], 6.0)
		check("sees him, %s (%.1f s)" % [side[0], t], cat.doing == cat.Do.NOTICE)
		check("shows the warning", true if await shows_warning() else false)
		t = await wait_for([cat.Do.CHASE], 3.0)
		check("warns him first (%.2f s more before the chase)" % t, cat.doing == cat.Do.CHASE and catches == 0 and cat.WARNING >= 1.2)
		t = await wait_for([cat.Do.POUNCE], 8.0)
		check("catches him if he stands still (%.1f s into the chase)" % t, catches == 1 and main.act == main.Act.CAUGHT)
		await until_pop()
		check("he is back in his mug with his cookies (%d)" % main.cookies.found, main.act == main.Act.POP and main.cookies.found == had)
		for i in 3:
			await process_frame
		check("the camera is on the mug as the picture opens (its aim is %.1f away, it is at %s)" % [main._focus.distance_to(Vector3(0.0, 2.9, 0.0)), main._camera.position],
				main._focus.distance_to(Vector3(0.0, 2.9, 0.0)) < 1.5 and main._camera.position.y > 2.0)
		await until_free()
		check("out on the counter, at %s; the cat is %s" % [main._now, cat.Do.keys()[cat.doing]], absf(main._now.y) < 0.1)
		# straight back down to it: it has had its fun and does not hunt until it has slept
		main.place(Vector3(cat.position.x + 4.0, -12.0, cat.position.z) + Vector3(0.0, 0.0, 2.0))
		for i in 240:
			await tick()
		check("no hunting straight after a catch", catches == 1 and not cat.doing in [cat.Do.NOTICE, cat.Do.CHASE])
		main.place(main.HOP_SPOT)


func escapes() -> void:
	print("-- 3 getting away")
	for e: Array in ESCAPES:
		catches = 0
		main.place(Vector3(e[1].x, -12.0, e[1].y))
		var to: Vector2 = e[1] - e[2]
		put_cat(e[2], atan2(to.x, to.y))
		await wait_for([cat.Do.NOTICE], 4.0)
		check("%s: it sees him from %.1f away" % [e[0], to.length()], cat.doing == cat.Do.NOTICE)
		# he sees the warning and takes most of a second to turn and run
		for i in 50:
			await tick()
		await go(e[3], "%s: he runs for it" % e[0])
		var t := await wait_for([cat.Do.PUZZLED, cat.Do.STROLL], 10.0)
		check("%s: it gives up (%.1f s after he got there), no catch" % [e[0], t], catches == 0 and cat.doing in [cat.Do.PUZZLED, cat.Do.STROLL])
		await wait_for([cat.Do.STROLL], 4.0)
		var goal: Vector2 = cat._way[-1] if not cat._way.is_empty() else Vector2(cat.position.x, cat.position.z)
		check("%s: and goes off, %.1f away from him" % [e[0], goal.distance_to(Vector2(main._now.x, main._now.z))], goal.distance_to(Vector2(main._now.x, main._now.z)) > 7.0)


func left_alone() -> void:
	print("-- 4 where it leaves him alone")
	for spot: Array in [["the counter", main.HOP_SPOT], ["the table", Vector3(4.8, -2.6, 13.0)], ["the chair", Vector3(13.2, -5.6, 14.8)],
			["the mouse hole", Vector3(2.4, -12.0, 27.2)]]:
		catches = 0
		main.place(spot[1])
		put_cat(Vector2(4.8, 20.4), 0.0)
		var hunted := false
		for i in 300:
			await tick()
			hunted = hunted or cat.doing in [cat.Do.NOTICE, cat.Do.CHASE]
		check("on/in %s" % spot[0], not hunted and catches == 0)
	# caught right by a wall: he is not knocked into it, and the camera stays in the room
	main.place(Vector3(5.0, -12.0, 25.5))
	cat.position = Vector3(5.0, -12.0, 22.6)
	for i in 90:
		await tick()
	main._on_caught()
	var furthest := 0.0
	while main.act == main.Act.CAUGHT:
		await tick()
		if main.act == main.Act.CAUGHT:
			furthest = maxf(furthest, maxf(main._mouse.position.z, main._camera.position.z))
	check("caught by the wall, he and the camera stay in the room (z %.2f of 26)" % furthest, furthest > 20.0 and furthest < 25.95)
	await until_free()
	main.place(main.HOP_SPOT)
	main._on_caught()
	check("not while he is caught or popping out of his mug", not main.can_be_caught())
	await until_pop()
	check("nor then", not main.can_be_caught())
	await until_free()


func long_run() -> void:
	print("-- 5 five minutes of the cat, with him popping up all over the floor")
	_gather()
	var worst := {}   # what it was doing -> [how deep, where]
	var over := 0
	var looks := 0
	var seen := {}
	var stuck := 0.0
	var longest := 0.0
	var last: Vector3 = cat.position
	cat.rest(1.0)
	var spots := [Vector2(3.0, 20.4), Vector2(-1.5, 11.0), Vector2(6.0, 6.5), Vector2(8.4, 18.5), Vector2(0.4, 14.0),
			Vector2(9.3, 10.0), Vector2(-1.5, 23.5), Vector2(8.0, 24.6)]
	for i in 60 * 300:
		await tick()
		if main.act == main.Act.FREE and i % 600 == 0:
			var s: Vector2 = spots[(i / 600) % spots.size()]
			if Vector2(cat.position.x, cat.position.z).distance_to(s) > 5.0:
				main.place(Vector3(s.x, -12.0, s.y))
		var what: String = cat.Do.keys()[cat.doing]
		seen[what] = int(seen.get(what, 0)) + 1
		if cat.doing in [cat.Do.STROLL, cat.Do.TO_BED]:
			stuck = 0.0 if last.distance_to(cat.position) > 0.002 else stuck + 1.0 / 60.0
			longest = maxf(longest, stuck)
		last = cat.position
		if i % 5 == 0:
			looks += 1
			var by := _deepest()
			if by[0] > 0.1:
				over += 1
			if not worst.has(what) or by[0] > worst[what][0]:
				worst[what] = by
	for p: Vector2 in cat._places + [cat._door]:
		cat.doing = cat.Do.STROLL
		check("it has room to turn right round at %s" % p, cat.can_turn_at(cat._open_near(p)))
	print("       ", seen)
	var most := 0.0
	for what: String in worst:
		print("       %s: at most %.2f in (%s)" % [what, worst[what][0], worst[what][1]])
		most = maxf(most, worst[what][0])
	print("       more than 0.1 in at %d of %d looks; squeezed past something %d times" % [over, looks, cat.slips])
	check("its real body, legs, head and tail keep out of everything (worst %.2f)" % most, most < 0.15)
	check("it never gets stuck (longest standstill on a stroll %.1f s)" % longest, longest < 3.0)
	for what: String in ["NAP", "GET_UP", "STROLL", "NOTICE", "CHASE", "LIE_DOWN"]:
		check("it did %s" % what, seen.has(what))


var _points: Array[Array] = []  # [mesh, some of its corners]


## Some of the corners of every part of the cat (not its thread-thin whiskers).
func _gather() -> void:
	for mi: MeshInstance3D in cat.find_children("*", "MeshInstance3D", true, false):
		if mi.get_parent() is MeshInstance3D or String(mi.name).begins_with("CatWhisker"):
			continue
		var corners: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var some := PackedVector3Array()
		for k in range(0, corners.size(), maxi(1, corners.size() / 90)):
			some.append(corners[k])
		_points.append([mi, some])


## The deepest any of those corners is inside anything solid, or in the bed's rim (its own shape, from build_room.py).
func _deepest() -> Array:
	var deep := 0.0
	var where := ""
	var data: Dictionary = main._room.data
	var f: float = data["floor"]
	var cat_at := "cat at %.1f %.1f %.1f facing %.2f" % [cat.position.x, cat.position.y, cat.position.z, cat._heading]
	for entry: Array in _points:
		var mi: MeshInstance3D = entry[0]
		if not mi.is_visible_in_tree():
			continue
		var place: Transform3D = mi.global_transform
		for c: Vector3 in entry[1]:
			var p := place * c
			for s: Array in data["solids"]:
				if s[6] is String and s[6] == "camera":
					continue
				if p.x > s[0] and p.x < s[1] and p.y > s[2] and p.y < s[3] and p.z > s[4] and p.z < s[5]:
					var into: float = [p.x - s[0], s[1] - p.x, p.y - s[2], s[3] - p.y, p.z - s[4], s[5] - p.z].min()
					if s[3] == f:
						into -= 0.12  # (the floor: a paw may press into it a little)
					if into > deep:
						deep = into
						where = "%s in box x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f, %s" % [mi.name, s[0], s[1], s[2], s[3], s[4], s[5], cat_at]
			for r: Array in data["rounds"]:
				var out := Vector2(p.x - r[0], p.z - r[1]).length()
				if is_equal_approx(r[0], cat._bed.x) and is_equal_approx(r[1], cat._bed.z):
					var rim := 0.0
					for step: Array in [[2.30, 2.35, 0.4, 0.8], [2.35, 2.6, 0.8, 1.05], [2.6, 2.95, 1.05, 0.95], [2.95, 3.1, 0.95, 0.55]]:
						if out >= step[0] and out < step[1]:
							rim = lerpf(step[2], step[3], (out - float(step[0])) / (float(step[1]) - float(step[0])))
					var under := minf(f + rim - p.y, minf(out - 2.3, 3.1 - out)) if rim > 0.0 else 0.0
					if under > deep:
						deep = under
						where = "%s in the rim of its bed, %s" % [mi.name, cat_at]
				elif p.y > r[3] and p.y < r[4] and float(r[2]) - out > deep:
					deep = float(r[2]) - out
					where = "%s in the round thing at %.1f %.1f, %s" % [mi.name, r[0], r[1], cat_at]
	return [deep, where]


func put_cat(at: Vector2, heading: float) -> void:
	cat.position = Vector3(at.x, cat._floor, at.y)
	cat._heading = heading
	cat._sated = false
	cat._ignore = 0.0
	cat._speed = 0.0
	cat._strolls = 3
	cat._way.clear()
	cat._start(cat.Do.PAUSE)


func wait_for(states: Array, seconds: float) -> float:
	var t := 0.0
	while not cat.doing in states and t < seconds:
		await tick()
		t += 1.0 / 60.0
	return t


func shows_warning() -> bool:
	for i in 30:
		await tick()
		if cat.warn > 0.9:
			return true
	return false


func until_pop() -> void:
	var waited := 0
	while main.act != main.Act.POP and waited < 400:
		await tick()
		waited += 1


func go(way: Array, what: String) -> void:
	var ticks := 0
	for p: Vector3 in way:
		main.autopilot.clear()
		main.autopilot.append(Vector2(p.x, p.y))
		var here := 0
		while not main.autopilot.is_empty() and here < 60 * 14:
			await tick()
			here += 1
			if main.act == main.Act.PARTY:
				main.autopilot.clear()
				check("%s, and that was the last cookie" % what, true)
				return
			if p.z > 0.5 and here in [3, 70, 140]:
				main.jump()
		ticks += here
		if not main.autopilot.is_empty():
			check("%s: stuck at %s on the way to %s (act %s)" % [what, main._now, p, main.Act.keys()[main.act]], false)
			main.autopilot.clear()
			return
	check("%s in %.1f s" % [what, ticks / 60.0], true)


func check(what: String, ok: bool) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		bad += 1
