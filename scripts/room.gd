extends Node3D
## The kitchen round the counter: puts models/room.glb in the game with its bulbs, candles and tree, and makes
## everything in the room (and on the counter) solid. All the places come from data/room.json and data/kitchen.json,
## written by the same Blender scripts that build the models, so what is seen and what is solid cannot drift apart.

const MODEL: PackedScene = preload("res://models/room.glb")

# physics layers
const SOLID := 1   ## he bumps into it
const BIG := 2     ## big furniture, the floor and the front wall: the camera keeps out of these everywhere
const SIDES := 4   ## the side walls: the camera keeps out of them except on the counter, where they are see-through from
                   ## behind, as they always were

const THIN := 8    ## thin things (table legs, the chair): they fade when they come between him and the camera

const BULB_ENERGY := 0.046  ## each string's real light (the lights component multiplies it by the scale)

var data := {}
var tree: Node3D
var _fading := {}  # area -> {"body", "meshes": [[mesh, its material, its see-through copy]], "now": 0 .. 1}


func _ready() -> void:
	var file := FileAccess.open("res://data/room.json", FileAccess.READ)
	data = JSON.parse_string(file.get_as_text())


func build(phone: bool, candle_energy: float) -> void:
	var model := MODEL.instantiate()
	add_child(model)
	var low := _static(SOLID)
	var big := _static(SOLID | BIG)
	var sides := _static(SOLID | SIDES)
	var camera_only := _static(BIG)
	for s: Array in data["solids"]:
		var on := low
		if s[6] is String:
			on = camera_only if s[6] == "camera" else sides
		elif s[6]:
			on = big
		elif s.size() > 7 and s[7] != "":
			on = _fade_body(model, s[7])
		add_box(on, Vector3(s[0], s[2], s[4]), Vector3(s[1], s[3], s[5]))
	for r: Array in data["rounds"]:
		add_round(_fade_body(model, r[5]) if r.size() > 5 else low, Vector3(r[0], r[3], r[1]), r[2], float(r[4]) - float(r[3]))
	for p: Dictionary in data["planks"]:
		_add_plank(big, p)

	for entry: Array in data["strings"]:
		var line: Array[Vector3] = []
		for p: Array in entry[0]:
			line.append(Vector3(p[0], p[1], p[2]))
		var off := Vector3(entry[1][0], entry[1][1], entry[1][2])
		var string := ChristmasLights.new()
		string.kind = ChristmasLights.Kind.C9
		string.size = 12.5
		string.bulb_size = 0.8
		string.spacing = 0.09
		string.unevenness = 0.5
		string.palette = ChristmasLights.Palette.CLASSIC
		string.pattern = ChristmasLights.Pattern.TWINKLE
		string.speed = 0.5
		string.wall_normal = off
		string.light_offset = off * 0.09 + Vector3(0.0, -0.06, 0.0)
		string.lights = 1
		string.light_energy = BULB_ENERGY
		string.light_range = 1.1
		string.low_detail = true
		string.seed = 40 + get_child_count()
		add_child(string)
		string.hang(line)

	for c: Array in data["candles"]:
		var candle := Candle.make(Candle.Kind[c[0]], Candle.Wax[c[1]], 12.5 * float(c[5]))
		candle.burnt = 0.2
		candle.low_detail = phone
		candle.light_energy = candle_energy
		candle.position = Vector3(c[2], c[3], c[4])
		add_child(candle)
		add_round(low, candle.position, 0.5, 2.0)

	# a Christmas tree on the floor beside the counter, short enough to stand below it, with presents at its foot: he can
	# run in under its boughs, where the cat will not follow
	var at: Array = data["tree"]
	tree = ChristmasTree.dressed(ChristmasTree.Kind.TABLETOP, ChristmasTree.Palette.CLASSIC, 12, 12.5)
	tree.height = 0.82
	tree.presents = false
	tree.real_lights = 1 if phone else 2
	tree.low_detail = true
	tree.low_dressing = true
	tree.position = Vector3(at[0], at[1], at[2])
	add_child(tree)
	add_round(low, tree.position, float((tree.footprint() as Dictionary)["radius"]), 9.0)


func _static(layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	return body


## The body of a thin thing that fades, with the meshes that go with it (named <area>_<material> by the build).
func _fade_body(model: Node, area: String) -> StaticBody3D:
	if not _fading.has(area):
		var body := _static(SOLID | THIN)
		body.set_meta("area", area)
		var meshes := []
		for mi: MeshInstance3D in model.find_children(area + "_*", "MeshInstance3D", true, false):
			meshes.append([mi, null, null])
		_fading[area] = {"body": body, "meshes": meshes, "now": 0.0}
	return _fading[area]["body"]


## Fades whatever thin thing stands between two points (the camera and the mouse), and brings back the rest.
func fade_between(from: Vector3, to: Vector3, delta: float) -> void:
	var hits := {}
	var passed: Array[RID] = []
	var space := get_world_3d().direct_space_state
	for i in 4:
		var ray := PhysicsRayQueryParameters3D.create(from, to, THIN, passed)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			break
		hits[String((hit["collider"] as Node).get_meta("area"))] = true
		passed.append(hit["rid"])
	for area: String in _fading:
		var f: Dictionary = _fading[area]
		var was: float = f["now"]
		var now := move_toward(was, 1.0 if hits.has(area) else 0.0, delta * 5.0)
		if now == was:
			continue
		f["now"] = now
		for m: Array in f["meshes"]:
			var mi: MeshInstance3D = m[0]
			if m[1] == null:
				m[1] = mi.mesh.surface_get_material(0)
				m[2] = (m[1] as BaseMaterial3D).duplicate()
				(m[2] as BaseMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if now <= 0.0:
				mi.set_surface_override_material(0, null)
			else:
				mi.set_surface_override_material(0, m[2])
				(m[2] as BaseMaterial3D).albedo_color.a = 1.0 - 0.8 * now


## A body that only he bumps into, for the things on the counter.
func low_body() -> StaticBody3D:
	return _static(SOLID)


func add_box(body: StaticBody3D, from: Vector3, to: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = to - from
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = (from + to) * 0.5
	body.add_child(holder)


func add_round(body: StaticBody3D, foot: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = foot + Vector3(0.0, height * 0.5, 0.0)
	body.add_child(holder)


func _add_plank(body: StaticBody3D, plank: Dictionary) -> void:
	var a := Vector3(plank["from"][0], plank["from"][1], plank["from"][2])
	var b := Vector3(plank["to"][0], plank["to"][1], plank["to"][2])
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var up := side.cross(along).normalized()
	var shape := BoxShape3D.new()
	shape.size = Vector3(a.distance_to(b), plank["thick"], plank["wide"])
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.transform = Transform3D(Basis(along, up, side), (a + b) * 0.5 - up * float(plank["thick"]) * 0.5)
	body.add_child(holder)


## The hiding place a point is in, or an empty dictionary.
func nook_at(at: Vector3) -> Dictionary:
	for nook: Dictionary in data["nooks"]:
		var b: Array = nook["box"]
		if at.x > b[0] and at.x < b[1] and at.y > b[2] and at.y < b[3] and at.z > b[4] and at.z < b[5]:
			return nook
	return {}


## Whether a mouse here is out of the cat's reach: up off the floor, in a hiding place, or somewhere it cannot squeeze in.
func safe_at(at: Vector3) -> bool:
	if at.y > float(data["floor"]) + 1.6 or not nook_at(at).is_empty():
		return true
	for r: Array in data["no_cat"]:
		if at.x > r[0] and at.x < r[1] and at.z > r[2] and at.z < r[3]:
			return true
	return false
