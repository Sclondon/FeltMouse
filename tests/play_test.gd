extends SceneTree
## Plays the whole game by his real moves and checks the cat. Headless, faster than real time:
##   godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/play_test.gd
## 1 every cookie, then the happy dance and a fresh start from the mug; 2 the cat sees him, warns, chases and catches him
## (he keeps his cookies and pops out of his mug); 3 he gets away into every hiding place; 4 it leaves him alone in his
## mug and up high; 5 a long run of strolls and chases, measuring that its body keeps out of the furniture.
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
var bed_brush := 0.0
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
	main.place(main.HOP_SPOT)
	main._on_caught()
	check("not while he is caught or popping out of his mug", not main.can_be_caught())
	await until_pop()
	check("nor then", not main.can_be_caught())
	await until_free()


func long_run() -> void:
	print("-- 5 five minutes of the cat, with him popping up all over the floor")
	var worst := 0.0
	var worst_at := ""
	var seen := {}
	var stuck := 0.0
	var longest := 0.0
	var into := false
	var ticks_in := 0
	var last: Vector3 = cat.position
	cat.rest(1.0)
	var spots := [Vector2(3.0, 20.4), Vector2(-1.5, 12.5), Vector2(6.0, 6.5), Vector2(8.4, 18.5), Vector2(0.4, 14.0), Vector2(9.3, 10.0), Vector2(-1.5, 23.5), Vector2(8.0, 24.6)]
	for i in 60 * 300:
		await tick()
		if main.act == main.Act.FREE and i % 600 == 0:
			var s: Vector2 = spots[(i / 600) % spots.size()]
			if Vector2(cat.position.x, cat.position.z).distance_to(s) > 5.0:
				main.place(Vector3(s.x, -12.0, s.y))
		seen[cat.Do.keys()[cat.doing]] = int(seen.get(cat.Do.keys()[cat.doing], 0)) + 1
		if cat.doing in [cat.Do.STROLL, cat.Do.TO_BED]:
			stuck = 0.0 if last.distance_to(cat.position) > 0.002 else stuck + 1.0 / 60.0
			longest = maxf(longest, stuck)
		last = cat.position
		if not cat.doing in [cat.Do.NAP, cat.Do.GET_UP, cat.Do.LIE_DOWN]:
			var by := overlap()
			if by[0] > 0.3 and not into:
				print("       into %.2f: %s; cat at %s heading %.2f speed %.1f, turning %s, way %s" % [by[0], by[1], cat.position, cat._heading, cat._speed, cat._turning, cat._way])
			into = by[0] > 0.3
			if into:
				ticks_in += 1
			if by[0] > worst:
				worst = by[0]
				worst_at = by[1]
	print("       ", seen)
	print("       %.1f s of 300 more than 0.3 into something" % (ticks_in / 60.0))
	check("its body keeps out of the furniture (worst %.2f %s)" % [worst, worst_at], worst < 0.4)
	print("       (and at most %.2f into the soft rim of its own bed)" % bed_brush)
	check("it never gets stuck (longest standstill on a stroll %.1f s)" % longest, longest < 3.0)
	check("it has slept, strolled and chased", seen.has("NAP") and seen.has("STROLL") and seen.has("CHASE"))


## How far any part of its body (a line of circles from its rump to its nose) is into anything solid it could touch.
func overlap() -> Array:
	var worst := 0.0
	var where := ""
	var ahead := Vector2(sin(cat._heading), cos(cat._heading))
	var data: Dictionary = main._room.data
	var f: float = data["floor"]
	for part: Array in [[-1.7, 0.85, 0.3], [-0.8, 1.1, 0.3], [0.2, 1.1, 0.3], [1.2, 1.0, 0.3], [2.0, 0.6, 0.3], [2.8, 1.2, 2.6], [3.6, 0.5, 2.6]]:
		var at := Vector2(cat.position.x, cat.position.z) + ahead * float(part[0])
		for s: Array in data["solids"]:
			if s[2] >= f + 4.9 or s[3] <= f + float(part[2]):
				continue
			var near := Vector2(clampf(at.x, s[0], s[1]), clampf(at.y, s[4], s[5]))
			var into: float = float(part[1]) - at.distance_to(near)
			if into > worst:
				worst = into
				where = "at %s, box x %s..%s z %s..%s, part %s, %s" % [at, s[0], s[1], s[4], s[5], part[0], cat.Do.keys()[cat.doing]]
		for r: Array in data["rounds"]:
			if r[3] >= f + 4.9 or r[4] <= f + float(part[2]):
				continue
			if is_equal_approx(r[0], cat._bed.x) and is_equal_approx(r[1], cat._bed.z):
				# its own soft bed: its back paws brush the rim as it sets off
				bed_brush = maxf(bed_brush, float(part[1]) + float(r[2]) - at.distance_to(Vector2(r[0], r[1])))
				continue
			var into: float = float(part[1]) + float(r[2]) - at.distance_to(Vector2(r[0], r[1]))
			if into > worst:
				worst = into
				where = "at %s, round %s %s, part %s, %s" % [at, r[0], r[1], part[0], cat.Do.keys()[cat.doing]]
	return [worst, where]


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
