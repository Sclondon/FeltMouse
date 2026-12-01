extends MultiMeshInstance3D
## The star cookies to collect (models/cookie.glb, tools/build_cat.py), turning slowly a little way off the ground so
## they cannot be taken for the round ones on the plate. All of them are one draw. Their places are in data/room.json.

signal eaten(at: Vector3)

const MODEL: PackedScene = preload("res://models/cookie.glb")
const FLOAT := 0.72     ## how far up a cookie's middle hangs
const REACH := 0.95     ## how near his middle has to come
const POP := 0.4        ## seconds it takes to go

var found := 0
var _at: Array[Vector3] = []
var _gone: Array[float] = []  # -1 still there, or seconds since he got it
var _clock := 0.0


func build(places: Array) -> void:
	var scene := MODEL.instantiate()
	var source: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var dough: StandardMaterial3D = source.mesh.surface_get_material(0).duplicate()
	# (baked a touch bright, so one is seen in a dark corner; it lights nothing)
	dough.emission_enabled = true
	dough.emission_texture = dough.albedo_texture
	dough.emission = Color.BLACK
	dough.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	dough.emission_energy_multiplier = 0.45
	material_override = dough
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source.mesh
	multimesh.instance_count = places.size()
	scene.free()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-12.0, -13.0, -6.0), Vector3(30.0, 18.0, 40.0))
	for p: Array in places:
		_at.append(Vector3(p[0], float(p[1]) + FLOAT, p[2]))
		_gone.append(-1.0)
	_show(0.0)


func total() -> int:
	return _at.size()


## Where the ones still to find are.
func left() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in _at.size():
		if _gone[i] < 0.0:
			out.append(_at[i])
	return out


func reset() -> void:
	found = 0
	_gone.fill(-1.0)


## Takes any cookie he is touching. at: the middle of him.
func look_for(at: Vector3) -> void:
	for i in _at.size():
		if _gone[i] < 0.0 and at.distance_to(_at[i]) < REACH:
			_gone[i] = 0.0
			found += 1
			eaten.emit(_at[i])


func step(delta: float) -> void:
	_clock += delta
	_show(delta)


func _show(delta: float) -> void:
	for i in _at.size():
		var size := 1.0
		var up := 0.07 * sin(_clock * 2.0 + i * 1.3)
		var spin := _clock * 1.4 + i
		if _gone[i] >= 0.0:
			# it jumps up, spins and is gone
			_gone[i] += delta
			var u := clampf(_gone[i] / POP, 0.0, 1.0)
			size = (1.0 + 0.5 * sin(u * PI)) * (1.0 - u * u)
			up += 0.9 * u
			spin += u * 9.0
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, spin).scaled(Vector3.ONE * maxf(size, 0.0001)), _at[i] + Vector3(0.0, up, 0.0)))
