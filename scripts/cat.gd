extends Node3D
## The cat (models/cat.glb, tools/build_cat.py), who keeps to the floor. It naps in its bed, gets up for a stroll
## round the kitchen, and goes back to bed. On its stroll, if it sees the mouse on the open floor it stops, hops, puffs
## up its tail and stares (WARNING seconds: the warning), and only then gives chase. It loses him when he gets up off
## the floor or in somewhere it does not fit (Room.safe_at), or when it tires; then it looks puzzled, takes no notice for
## a while, and walks off to the place furthest from him. It never hunts straight after a catch: it goes back to bed.
## It finds its way with an AStarGrid2D over the floor, with the furniture grown by the room it needs round it.

signal noticed   ## it has seen him: the warning starts
signal lost      ## it has given up
signal caught    ## it has got him

enum Do { NAP, GET_UP, STROLL, PAUSE, NOTICE, CHASE, PUZZLED, POUNCE, TO_BED, LIE_DOWN }

const MODEL: PackedScene = preload("res://models/cat.glb")
const CELL := 0.5
const SIZE := 0.8            ## against its model: any bigger, and it has nowhere in this kitchen to turn round
const ROOM_NEEDED := 1.3     ## how far its middle keeps from anything (it is about 1.9 wide)
const STROLL_SPEED := 1.7
const CHASE_SPEED := 4.6     ## (he does 3.2)
const SPEED_UP := 3.6        ## how quickly it gets going, units a second each second
const WARNING := 1.4         ## seconds between noticing him and giving chase
const SIGHT := 9.0           ## how far it can see him ...
const SIGHT_SIDE := 1.1      ## ... and how far round from straight ahead, radians
const NEARBY := 3.4          ## this near, it notices him from any side
const CHASE_TIME := 8.0      ## then it is out of puff
const STUCK_TIME := 1.6      ## or this long without getting any nearer
const IGNORE_TIME := 5.0     ## after giving up it takes no notice of him
const REACH := 1.2           ## how near its nose must get
const NOSE := 2.9            ## how far its nose is ahead of its middle
const HEAD_ROOM := 3.5       ## how far ahead of its middle must be clear, for its head
const LOOK_AHEAD := 2.7      ## how far along its way it heads for: its head leads it round a corner, as a cat's does
const HEAD_UP := 2.7         ## how far up its head is
const LOW := 1.3             ## and he must be no higher than this off the floor (a jump can save him)
const BED_TOP := 0.55
## Its body as circles along its length: how far ahead of its middle, how wide, and how low and high that part reaches.
## Nothing solid may come inside them (see _keep_clear).
const BODY := [[-1.28, 0.72, 0.3, 2.9], [-1.04, 1.04, 0.3, 2.9], [-0.24, 0.96, 0.3, 2.9], [0.56, 0.92, 0.3, 2.9], [1.12, 0.92, 0.3, 3.1],
	[2.12, 1.08, 2.05, 4.5], [2.84, 0.64, 2.05, 3.7]]
const LEAP_SPEED := 4.4      ## it hops over its bed's soft rim, in and out
const LEAP := 1.25           ## and how high

var game: Node        ## main.gd
var room: Node3D      ## room.gd
var doing := Do.NAP
var warn := 0.0       ## 0 calm .. 1 it has seen him (for the warning on the screen)
var asleep_for := 14.0

var _grid := AStarGrid2D.new()
var _floor := -12.0
var _bed := Vector3.ZERO
var _bed_facing := 0.0       # which way it lies, and comes out
var _door := Vector2.ZERO    # out on the rug, where it turns to go to bed
var _places: Array[Vector2] = []
var _way: Array[Vector2] = []
var _time := 0.0             # in what it is doing
var _clock := 0.0
var _strolls := 0            # places still to visit before bed
var _speed := 0.0
var _heading := 0.0
var _ignore := 0.0
var _sated := false          # it has just had him: no hunting until it has slept
var _think := 0.0
var _boxes: Array[Array] = []   # what is solid near the floor: [x0, x1, z0, z1, y0, y1], y from the floor
var _rounds: Array[Array] = []  # and [x, z, radius, y0, y1, whether it is its own bed]
var _tries := 0
var _tail_up := 0.0          # 1 its tail held straight up, out of the way of something behind
var _jam := 0.0              # how long it has been held where it is
var _slip := 0.0             # seconds left of squeezing past something, when it can do nothing else
var slips := 0               # how many times it has had to (for the test)
var _turning := 0.0          # which way round it is turning to set off (-1 or 1)
var _boxed_in := 0.0         # how long its head has had no room to turn
var _arrived := false        # in its bed, turning round
var _best := 99.0            # the nearest it has got to him in this chase, and how long since
var _since_best := 0.0
var _gait := 0.0
var _lie := 1.0              # 1 lying down .. 0 on its feet
var _hunt := 0.0             # 0 at ease .. 1 low, tail puffed
var _leap := 0.0             # 1 in the air over the rim of its bed
var _run := 0.0              # 0 walking .. 1 running
var _pounce := 0.0
var _head_turn := 0.0
var _parts := {}
var _rest := {}


func _ready() -> void:
	var data: Dictionary = room.data
	_floor = data["floor"]
	_bed = Vector3(data["bed"][0], _floor + BED_TOP, data["bed"][2])
	for p: Array in data["cat_way"]:
		_places.append(Vector2(p[0], p[1]))
	_grid.region = Rect2i(0, 0, int((float(data["right"]) - float(data["left"])) / CELL), int((float(data["front"]) - float(data["back"])) / CELL))
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = Vector2(float(data["left"]) + CELL * 0.5, float(data["back"]) + CELL * 0.5)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for gx in _grid.region.size.x:
		for gz in _grid.region.size.y:
			var at := _grid.get_point_position(Vector2i(gx, gz))
			var shut := at.x < float(data["left"]) + ROOM_NEEDED or at.x > float(data["right"]) - ROOM_NEEDED \
					or at.y < float(data["back"]) + ROOM_NEEDED or at.y > float(data["front"]) - ROOM_NEEDED \
					or at.distance_to(Vector2(_bed.x, _bed.z)) < 3.3 + ROOM_NEEDED
			for r: Array in data["no_cat"]:
				var near := Vector2(clampf(at.x, r[0], r[1]), clampf(at.y, r[2], r[3]))
				shut = shut or at.distance_to(near) < ROOM_NEEDED
			_grid.set_point_solid(Vector2i(gx, gz), shut)
	_door = Vector2(data["cat_turn"][0], data["cat_turn"][1])
	_bed_facing = atan2(_door.x - _bed.x, _door.y - _bed.z)
	for s: Array in data["solids"]:
		if s[2] < _floor + 5.5 and s[3] > _floor + 0.3 and not (s[6] is String and s[6] == "camera"):
			_boxes.append([s[0], s[1], s[4], s[5], s[2] - _floor, s[3] - _floor])
	for r: Array in data["rounds"]:
		if r[3] < _floor + 5.5 and r[4] > _floor + 0.3:
			_rounds.append([r[0], r[1], r[2], r[3] - _floor, r[4] - _floor, is_equal_approx(r[0], _bed.x) and is_equal_approx(r[1], _bed.z)])
	var model := MODEL.instantiate()
	model.scale = Vector3.ONE * SIZE
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		game.dress(mi)
	for node: Node3D in model.find_children("Cat*", "Node3D", true, false):
		if not node is MeshInstance3D:
			_parts[String(node.name)] = node
			_rest[String(node.name)] = node.position
	_parts["open"] = model.find_children("EyeOpen*", "MeshInstance3D", true, false)
	_parts["shut"] = model.find_children("EyeShut*", "MeshInstance3D", true, false)
	rest()


## Puts it to bed (for a while, or for good in a test).
func rest(seconds := 14.0) -> void:
	position = _bed
	_heading = _bed_facing
	_lie = 1.0
	_speed = 0.0
	_way.clear()
	asleep_for = seconds
	_start(Do.NAP)


## The point above its head where the warning shows.
func above_head() -> Vector3:
	return position + Vector3(sin(_heading), 0.0, cos(_heading)) * 2.0 + Vector3(0.0, lerpf(4.9, 3.7, _lie), 0.0)


func nose() -> Vector3:
	return position + Vector3(sin(_heading), 0.0, cos(_heading)) * NOSE


## How far a point must move to be clear of its body (he cannot walk through it).
func push_out(at: Vector3) -> Vector3:
	if doing in [Do.CHASE, Do.POUNCE] or at.y > position.y + 4.0:
		return Vector3.ZERO
	var ahead := Vector3(sin(_heading), 0.0, cos(_heading))
	var along := clampf((at - position).dot(ahead), -1.5, 2.2)
	var away := at - (position + ahead * along)
	away.y = 0.0
	var gap := 1.25 - away.length()
	return away.normalized() * gap if gap > 0.0 and away.length() > 0.01 else Vector3.ZERO


func _start(what: Do) -> void:
	doing = what
	_arrived = false
	_turning = 0.0
	_boxed_in = 0.0
	_time = 0.0


func _physics_process(delta: float) -> void:
	if game.playing:
		tick(delta)


func tick(delta: float) -> void:
	var was_at := position
	var was_heading := _heading
	_time += delta
	_ignore = maxf(_ignore - delta, 0.0)
	var him: Vector3 = game.mouse_at()
	var target_speed := 0.0
	match doing:
		Do.NAP:
			position.x = move_toward(position.x, _bed.x, delta * 0.8)
			position.z = move_toward(position.z, _bed.z, delta * 0.8)
			if _time > asleep_for:
				_start(Do.GET_UP)
		Do.GET_UP:
			# a stretch, then out of bed
			if _time > 1.6:
				_sated = false
				var leaping := Vector2(position.x - _bed.x, position.z - _bed.z).length() < 6.0
				target_speed = LEAP_SPEED if leaping else STROLL_SPEED
				if leaping:
					_speed = maxf(_speed, 2.6)
				if _go_straight(_door, delta, LEAP_SPEED if leaping else STROLL_SPEED):
					_strolls = randi_range(4, 6)
					_stroll_on()
		Do.STROLL, Do.TO_BED:
			target_speed = STROLL_SPEED
			if _sees(him):
				_start(Do.NOTICE)
				_way.clear()
				noticed.emit()
			elif _follow(delta, STROLL_SPEED):
				_start(Do.LIE_DOWN if doing == Do.TO_BED else Do.PAUSE)
		Do.PAUSE:
			if _sees(him):
				_start(Do.NOTICE)
				noticed.emit()
			elif _time > 1.8:
				_strolls -= 1
				if _strolls > 0:
					_stroll_on()
				else:
					_go_to(_door, Do.TO_BED)
		Do.NOTICE:
			_turn_to(him, delta * 6.0)
			if not _can_have(him):
				_give_up()
			elif _time > WARNING:
				_best = 99.0
				_since_best = 0.0
				_think = 0.0
				_start(Do.CHASE)
		Do.CHASE:
			target_speed = CHASE_SPEED
			var far := Vector2(him.x - position.x, him.z - position.z).length()
			_since_best += delta
			if far < _best - 0.15:
				_best = far
				_since_best = 0.0
			elif _speed > CHASE_SPEED * 0.8 and _since_best > 0.6:
				_best = maxf(_best, far - 1.0)  # (he is running: only being stuck counts as getting no nearer)
			if not _can_have(him) or _time > CHASE_TIME or (_since_best > STUCK_TIME and _way.is_empty()):
				_give_up()
			else:
				_think -= delta
				if _think <= 0.0:
					_think = 0.2
					_way = _path(Vector2(him.x, him.z))
				_follow(delta, CHASE_SPEED)
				if _way.is_empty():
					_turn_to(him, delta * 6.0)
				if _has_him(him):
					_sated = true
					_start(Do.POUNCE)
					caught.emit()
		Do.POUNCE:
			if _time > 1.5:
				_go_to(_door, Do.TO_BED)
		Do.PUZZLED:
			if _time > 2.2:
				_strolls = maxi(_strolls, 2)
				var best := _places[0]
				for p in _places:
					if p.distance_to(Vector2(him.x, him.z)) > best.distance_to(Vector2(him.x, him.z)):
						best = p
				_go_to(best, Do.STROLL)
		Do.LIE_DOWN:
			# round to face the bed, a hop in, round to face the room, and down
			var in_bed := _arrived or Vector2(position.x - _bed.x, position.z - _bed.z).length() < 0.25
			var leaping := Vector2(position.x - _bed.x, position.z - _bed.z).length() < 6.4
			if not in_bed and absf(angle_difference(_heading, atan2(_bed.x - position.x, _bed.z - position.z))) < 0.15:
				target_speed = LEAP_SPEED if leaping else STROLL_SPEED
				if leaping:
					_speed = maxf(_speed, 2.6)
			var to_bed := atan2(_bed.x - position.x, _bed.z - position.z)
			if not in_bed and absf(angle_difference(_heading, to_bed)) > 0.4:
				_turn_along(to_bed, delta * 2.4)
			elif in_bed or _go_straight(Vector2(_bed.x, _bed.z), delta, LEAP_SPEED if leaping else STROLL_SPEED):
				_arrived = true
				target_speed = 0.0
				_heading += clampf(angle_difference(_heading, _bed_facing), -delta * 1.8, delta * 1.8)
			if _arrived and absf(angle_difference(_heading, _bed_facing)) < 0.02:
				asleep_for = randf_range(12.0, 18.0)
				_start(Do.NAP)
	_speed = move_toward(_speed, target_speed, SPEED_UP * delta if target_speed > _speed else 9.0 * delta)
	if not doing in [Do.STROLL, Do.TO_BED, Do.CHASE, Do.GET_UP]:
		_keep_head_clear(delta)
	_keep_clear(was_at, was_heading, delta)
	# over its bed's rim (its front paws come to it well before its middle does) and down onto the cushion
	var off_bed := Vector2(position.x - _bed.x, position.z - _bed.z).length()
	_leap = 0.0
	if doing in [Do.GET_UP, Do.LIE_DOWN]:
		_leap = smoothstep(0.02, 0.5, off_bed) * (1.0 - smoothstep(5.1, 6.3, off_bed))
	position.y = _floor + BED_TOP * (1.0 - smoothstep(1.6, 3.4, off_bed)) + LEAP * _leap


## Whether it could turn right round at a place (for the test: its stopping places must all pass).
func can_turn_at(at: Vector2) -> bool:
	for k in 24:
		if _touching(Vector3(at.x, _floor, at.y), TAU * k / 24.0).length() > 0.05:
			return false
	return true


## How far, and which way, its body would have to move to come out of what it touches most (nothing: zero).
func _touching(at: Vector3, heading: float) -> Vector2:
	var ahead := Vector2(sin(heading), cos(heading))
	var out := Vector2.ZERO
	var with_bed := not doing in [Do.GET_UP, Do.LIE_DOWN, Do.NAP]
	for part: Array in BODY:
		var c := Vector2(at.x, at.z) + ahead * float(part[0])
		var wide: float = part[1]
		for b: Array in _boxes:
			if b[4] >= part[3] or b[5] <= part[2]:
				continue
			var away := c - Vector2(clampf(c.x, b[0], b[1]), clampf(c.y, b[2], b[3]))
			var push := Vector2.ZERO
			if away.length() > 0.001:
				push = away.normalized() * maxf(wide - away.length(), 0.0)
			else:
				# its middle is inside: out by the nearest side
				var sides: Array[float] = [c.x - b[0], b[1] - c.x, c.y - b[2], b[3] - c.y]
				var k := sides.find(sides.min())
				var ways: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]
				push = ways[k] * (sides[k] + wide)
			if push.length() > out.length():
				out = push
		for r: Array in _rounds:
			if r[3] >= part[3] or r[4] <= part[2] or (r[5] and not with_bed):
				continue
			var away := c - Vector2(r[0], r[1])
			var deep := wide + float(r[2]) - away.length()
			if deep > out.length():
				out = away.normalized() * deep
	return out


## Its whole body is kept out of everything solid: whatever it touches pushes it clear, and if it would still touch
## something, the turn and then the whole step are taken back. Held for long, it finds another way.
func _keep_clear(was_at: Vector3, was_heading: float, delta: float) -> void:
	_slip = maxf(_slip - delta, 0.0)
	if _slip > 0.0:
		return
	for go in 2:
		for i in 6:
			var out := _touching(position, _heading)
			if out.length() < 0.005:
				break
			position += Vector3(out.x, 0.0, out.y)
		if _touching(position, _heading).length() < 0.02:
			break
		if go == 0:
			_heading = was_heading
			position = was_at
	if _touching(position, _heading).length() > 0.02 and _touching(was_at, was_heading).length() < 0.02:
		position = was_at
		_heading = was_heading
	var still := position.distance_to(was_at) < 0.2 * delta and absf(_heading - was_heading) < 0.2 * delta
	var going: bool = (doing in [Do.STROLL, Do.TO_BED, Do.CHASE] and not _way.is_empty()) or doing == Do.LIE_DOWN \
			or (doing == Do.GET_UP and _time > 1.7)
	_jam = _jam + delta if still and going else maxf(_jam - delta * 0.5, 0.0)
	if _jam > 1.0:
		if _tries < 2 and _turning != 0.0:
			# the other way round, along a fresh way
			_tries += 1
			_turning = -_turning
			if not _way.is_empty():
				_way = _path(_way[-1])
		else:
			_tries = 0
			_slip = 1.2
			slips += 1
		_jam = 0.0
		_boxed_in = 0.0


## Turns to follow its way: the short way round if its head has room to swing there, or else the long way round.
func _turn_along(want: float, most: float) -> void:
	var gap := angle_difference(_heading, want)
	if absf(gap) < 0.4:
		_turning = 0.0
		_boxed_in = 0.0
		_heading += clampf(gap, -most, most)
		return
	if _turning == 0.0:
		var here := _heading
		for round: float in [gap, gap - signf(gap) * TAU]:
			var clear := true
			var n := int(absf(round) / 0.2) + 1
			for k in range(1, n + 1):
				_heading = here + round * k / n
				if _head_room() < HEAD_ROOM - 0.1:
					clear = false
					break
			if clear:
				_turning = signf(round)
				break
		_heading = here
		if _turning == 0.0:
			# no room either way: it backs up until there is (or, with nowhere to back up to, turns anyway)
			var step := get_physics_process_delta_time()
			_boxed_in += step
			var back := position - Vector3(sin(here), 0.0, cos(here)) * step * 1.6
			if _boxed_in < 6.0 and not _grid.is_point_solid(_cell(Vector2(back.x, back.z))):
				position = back
				return
			_turning = signf(gap)
	_heading += _turning * most


## Turns on the spot, but never so that its head would swing into something.
func _turn_to(at: Vector3, most: float) -> void:
	var was := _heading
	var room_was := _head_room()
	_face(at, most)
	var room_now := _head_room()
	if room_now < HEAD_ROOM and room_now < room_was + 0.001:
		_heading = was


## Its head sticks out well ahead of where it stands: if a wall or some furniture is in the way of it, it draws back.
func _keep_head_clear(delta: float) -> void:
	var near := _head_room()
	if near < HEAD_ROOM:
		var back := position - Vector3(sin(_heading), 0.0, cos(_heading)) * minf(HEAD_ROOM - near, delta * 6.0)
		if doing in [Do.LIE_DOWN, Do.GET_UP, Do.NAP] or not _grid.is_point_solid(_cell(Vector2(back.x, back.z))):
			position = back


## How far ahead of its middle is clear at the height of its head (no more than HEAD_ROOM).
func _head_room() -> float:
	var ahead := Vector3(sin(_heading), 0.0, cos(_heading))
	var from := position + Vector3(0.0, HEAD_UP, 0.0)
	var near := HEAD_ROOM
	for aside: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var off := Vector3(ahead.z, 0.0, -ahead.x) * aside
		var ray := PhysicsRayQueryParameters3D.create(from + off * 0.5, from + off + ahead * HEAD_ROOM, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			near = minf(near, ((hit["position"] as Vector3) - from).dot(ahead))
	return near


func _process(delta: float) -> void:
	if not game.playing:
		return
	_clock += delta
	warn = move_toward(warn, 1.0 if doing in [Do.NOTICE, Do.CHASE] else 0.0, delta * 5.0)
	_pose(delta)


func _stroll_on() -> void:
	var to := _places[randi() % _places.size()]
	while to.distance_to(Vector2(position.x, position.z)) < 3.0:
		to = _places[randi() % _places.size()]
	_go_to(to, Do.STROLL)


func _go_to(to: Vector2, what: Do) -> void:
	_way = _path(to)
	_start(what)


func _give_up() -> void:
	_ignore = IGNORE_TIME
	_way.clear()
	_start(Do.PUZZLED)
	lost.emit()


## Whether he is somewhere it could get him.
func _can_have(him: Vector3) -> bool:
	return game.can_be_caught() and not room.safe_at(him)


func _sees(him: Vector3) -> bool:
	if _sated or _ignore > 0.0 or not _can_have(him):
		return false
	var to := Vector2(him.x - position.x, him.z - position.z)
	if to.length() > SIGHT or (to.length() > NEARBY and absf(angle_difference(_heading, atan2(to.x, to.y))) > SIGHT_SIDE):
		return false
	return _clear_line(him)


func _clear_line(him: Vector3) -> bool:
	var eyes := position + Vector3(sin(_heading), 0.0, cos(_heading)) * 1.0 + Vector3(0.0, 1.2, 0.0)
	var ray := PhysicsRayQueryParameters3D.create(eyes, him + Vector3(0.0, 0.6, 0.0), 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _has_him(him: Vector3) -> bool:
	if him.y > _floor + LOW:
		return false
	var at := Vector2(him.x, him.z)
	var tip := nose()
	var near := at.distance_to(Vector2(tip.x, tip.z)) < REACH or at.distance_to(Vector2(position.x, position.z)) < 1.4
	return near and _clear_line(him)


func _cell(at: Vector2) -> Vector2i:
	var c := Vector2i(((at - _grid.offset) / CELL).round())
	return c.clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)


## The open place nearest a point.
func _open_near(at: Vector2) -> Vector2:
	var middle := _cell(at)
	if not _grid.is_point_solid(middle):
		return _grid.get_point_position(middle)
	var best := Vector2.INF
	var best_far := INF
	for reach in range(1, 16):
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var c := middle + Vector2i(dx, dz)
				if maxi(absi(dx), absi(dz)) == reach and _grid.is_in_boundsv(c) and not _grid.is_point_solid(c):
					var far := _grid.get_point_position(c).distance_to(at)
					if far < best_far:
						best_far = far
						best = _grid.get_point_position(c)
		if best_far < INF:
			return best
	return Vector2(position.x, position.z)


## The way to the open place nearest a point, with the corners it can cut taken out.
func _path(to: Vector2) -> Array[Vector2]:
	var from := Vector2(position.x, position.z)
	var steps := _grid.get_point_path(_cell(_open_near(from)), _cell(_open_near(to)))
	var way: Array[Vector2] = []
	var at := from
	var i := 0
	while i < steps.size():
		var ahead := i
		for j in range(steps.size() - 1, i, -1):
			if _open_line(at, steps[j]):
				ahead = j
				break
		way.append(steps[ahead])
		at = steps[ahead]
		i = ahead + 1
	return way


func _open_line(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / (CELL * 0.4)) + 1
	for k in n + 1:
		if _grid.is_point_solid(_cell(a.lerp(b, float(k) / n))):
			return false
	return true


## Walks on along its way; true once its head is there. Its middle keeps to the way, which has room for its body all
## along it, and it faces a point further on, so its head is over the way too.
func _follow(delta: float, top: float) -> bool:
	var at := Vector2(position.x, position.z)
	while not _way.is_empty() and at.distance_to(_way[0]) < 0.2:
		_way.pop_front()
	if _way.is_empty() or (_way.size() == 1 and doing != Do.CHASE and doing != Do.TO_BED and at.distance_to(_way[0]) < LOOK_AHEAD * 0.9):
		_way.clear()
		return true
	var carrot := at
	var left := LOOK_AHEAD
	for p in _way:
		var gap := carrot.distance_to(p)
		if gap >= left:
			carrot = carrot.move_toward(p, left)
			break
		left -= gap
		carrot = p
	if carrot.distance_to(at) > 0.3:
		_turn_along(atan2(carrot.x - at.x, carrot.y - at.y), delta * (4.5 if top > STROLL_SPEED else 2.4))
	if _boxed_in > 0.0 and _turning == 0.0:
		return false  # (backing up)
	var off := absf(angle_difference(_heading, atan2(carrot.x - at.x, carrot.y - at.y)))
	at = at.move_toward(_way[0], minf(_speed, top) * clampf(1.4 - off, 0.0 if _turning != 0.0 and off > 0.8 else 0.1, 1.0) * delta)
	position.x = at.x
	position.z = at.y
	return false


func _go_straight(to: Vector2, delta: float, top: float) -> bool:
	var gap := to - Vector2(position.x, position.z)
	if gap.length() < 0.2:
		return true
	_face(Vector3(to.x, 0.0, to.y), delta * (4.5 if top > STROLL_SPEED else 3.0))
	# (it slows to turn, so that it does not slide along sideways)
	var turn := clampf(1.3 - absf(angle_difference(_heading, atan2(gap.x, gap.y))), 0.12, 1.0)
	var step := minf(minf(_speed, top) * turn * delta, gap.length())
	position += Vector3(gap.x, 0.0, gap.y).normalized() * step
	return false


func _face(at: Vector3, most: float) -> void:
	var want := atan2(at.x - position.x, at.z - position.z)
	_heading += clampf(angle_difference(_heading, want), -most, most)


# ---------------------------------------------------------------------------------------------- how it looks
func _pose(delta: float) -> void:
	var lying := doing == Do.NAP
	_lie = move_toward(_lie, 1.0 if lying else 0.0, delta * 1.1)
	_hunt = move_toward(_hunt, 1.0 if doing in [Do.NOTICE, Do.CHASE] else 0.0, delta * 5.0)
	_run = move_toward(_run, 1.0 if (doing == Do.CHASE and _speed > 2.4) or _leap > 0.2 else 0.0, delta * 4.0)
	_pounce = move_toward(_pounce, 1.0 if doing == Do.POUNCE and _time < 0.7 else 0.0, delta * 6.0)
	var lie := smoothstep(0.0, 1.0, _lie)
	var walk := clampf(_speed / STROLL_SPEED, 0.0, 1.0) * (1.0 - lie)
	_gait += delta * _speed / SIZE * lerpf(1.75, 1.45, _run)
	var asleep: bool = doing == Do.NAP and _lie > 0.8
	for mi: MeshInstance3D in _parts["open"]:
		mi.visible = not asleep
	for mi: MeshInstance3D in _parts["shut"]:
		mi.visible = asleep

	rotation = Vector3(0.0, _heading, 0.0)
	var breath := sin(_clock * (1.5 if asleep else 2.6))
	var stretch := 0.0
	if doing == Do.GET_UP:
		stretch = sin(clampf(_time / 1.6, 0.0, 1.0) * PI) * (1.0 - lie)
	var crouch := 0.30 * _hunt * (1.0 - _run)
	var body: Node3D = _parts["CatBody"]
	var hop := 0.0
	if doing == Do.NOTICE and _time < 0.4:
		hop = 0.9 * sin(_time / 0.4 * PI)
	var bob := 0.05 * absf(sin(_gait)) * walk * (1.0 - _run) + 0.22 * (0.5 + 0.5 * sin(_gait * 2.0)) * walk * _run
	body.position = _rest["CatBody"] + Vector3(0.0, -1.32 * lie - crouch + hop + bob + 0.02 * breath - lerpf(0.19 * sin(_gait) * sin(_gait), 0.16, _run) * walk, 0.08 * stretch - 0.3 * lie)
	body.rotation = Vector3(0.10 * sin(_gait * 2.0 + 0.8) * walk * _run + 0.16 * _pounce + 0.14 * stretch, 0.0, 0.03 * sin(_gait) * walk * (1.0 - _run))

	for nm: String in ["FL", "FR", "BL", "BR"]:
		var leg: Node3D = _parts["CatLeg" + nm]
		var front := nm[0] == "F"
		var left := nm[1] == "L"
		# walking, opposite corners go together; running, the front pair and the back pair
		var trot := _gait + (0.0 if front == left else PI)
		var gallop := _gait * 2.0 + (0.0 if front else PI * 0.85) + (0.0 if left else 0.45)
		var swing := lerpf(0.42 * sin(trot), 0.72 * sin(gallop), _run) * walk
		var lift := lerpf(maxf(-cos(trot), 0.0) * 0.16, maxf(-cos(gallop), 0.0) * 0.22, _run) * walk
		var forward := 0.0
		if front:
			forward = 0.85 * _pounce * (1.0 if left else 0.6) + 0.5 * stretch
		# (a leg that swings has to shorten or lengthen to keep its foot on the floor: felt legs can)
		var drop := 2.2 - 1.32 * lie - crouch
		var long := maxf(drop / 2.2, 0.36)  # (lying down they are tucked up under it)
		leg.position = _rest["CatLeg" + nm] + Vector3(0.0, lift, 0.0)
		leg.rotation = Vector3(-swing - forward - body.rotation.x * (1.0 - lie), 0.0, 0.0)
		if front:
			leg.position.y += 0.22 * _pounce
		leg.scale = Vector3(1.0, long, 1.0)

	var head: Node3D = _parts["CatHead"]
	var want_turn := 0.0
	var nod := 0.02 * breath
	if doing == Do.PUZZLED:
		want_turn = 0.75 * sin(_time * 3.2)
	elif doing == Do.PAUSE:
		want_turn = 0.5 * sin(_time * 1.9)
	_head_turn = lerpf(_head_turn, want_turn, minf(delta * 5.0, 1.0))
	head.position = _rest["CatHead"] + Vector3(0.0, -0.62 * lie, 0.12 * _hunt + 0.1 * lie)
	head.rotation = Vector3(nod + 0.22 * lie * (1.0 if asleep else 0.0) + 0.10 * _hunt + 0.3 * _pounce, _head_turn,
			0.16 * sin(_time * 1.6) if doing == Do.PUZZLED else 0.0)

	# its tail: carried up with a curl, straight up and puffed out when it has seen him, round its side when it sleeps
	var behind := Vector3(-sin(_heading), 0.0, -cos(_heading))
	var rump := position + behind * 1.5 + Vector3(0.0, 2.4, 0.0)
	var blocked := false
	var across := Vector3(behind.z, 0.0, -behind.x)
	for reach: Vector3 in [behind * 4.2 + Vector3(0.0, 0.4, 0.0), behind * 3.3 + Vector3(0.0, 2.6, 0.0), behind * 3.7 + across * 2.0,
			behind * 3.7 - across * 2.0, behind * 2.5 + across * 2.8, behind * 2.5 - across * 2.8]:
		var ray := PhysicsRayQueryParameters3D.create(rump, rump + reach, 1)
		blocked = blocked or not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	_tail_up = move_toward(_tail_up, 1.0 if blocked else 0.0, delta * (9.0 if blocked else 0.9))
	# lying down, it holds its tail up, curls the end of it and then brings it down round its side
	var held_up := smoothstep(0.0, 0.2, lie) * (1.0 - smoothstep(0.55, 1.0, lie))
	var tail_lift := maxf(_tail_up * (1.0 - smoothstep(0.55, 1.0, lie)), held_up)
	for k in 4:
		var settled := smoothstep(0.55, 1.0, lie) if k == 0 else smoothstep(0.1, 0.55, lie)
		var tail: Node3D = _parts["CatTail%d" % k]
		var sway := 0.12 * sin(_clock * 1.9 - k * 0.7) + 0.10 * sin(_gait - k * 0.8) * walk
		var up: float = 0.95 if k == 0 else [0.0, 0.12, -0.25, -0.35][k]
		var proud := 1.25 if k == 0 else 0.06
		var low := 0.45 if k == 0 else 0.0
		var lift_x := lerpf(lerpf(up, proud, _hunt * (1.0 - _run)), low, _run)
		lift_x = lerpf(lift_x, 1.45 if k == 0 else 0.02, tail_lift)
		var asleep_x: float = [-0.42, 0.05, 0.10, 0.10][k]
		sway *= (1.0 - 0.7 * _hunt) * (1.0 - 0.8 * tail_lift)
		tail.rotation = Vector3(lerpf(lift_x, asleep_x, settled), lerpf(sway, [1.40, 1.05, 0.50, 0.25][k] + 0.02 * breath * k, settled), 0.0)
	var puff := 1.0 + 0.55 * _hunt
	(_parts["CatTail0"] as Node3D).scale = Vector3(puff, puff, 1.0)
