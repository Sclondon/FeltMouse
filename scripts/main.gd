extends Node3D
## Mouse in the House: a little felt mouse who lives in a mug of cocoa in a kitchen decorated for Christmas.
## He pops out of the foam, hops down, and the player walks him about the counter, down the planks to the table, the
## chair and the floor, and back, finding the cookies (scripts/cookies.gd) and keeping away from the cat (scripts/cat.gd).
## He is a CharacterBody3D among fixed shapes (scripts/room.gd). The moving is done in _physics_process; everything
## that is only looks is done in step(), from his place between two physics ticks.
## Models: models/mouse.glb (tools/build_mouse.py) and models/kitchen.glb (tools/build_kitchen.py), with
## data/kitchen.json saying where he can walk. The mouse's material names say how each part is dressed:
## felt_* and fleece_* get the felt shader and shells of fuzz, fibre_* are the loose strings and loops (the
## same shader, no shells), bead_* is shiny plastic, thread_* plain thread.

const FELT: Shader = preload("res://shaders/felt.gdshader")
const MODEL: PackedScene = preload("res://models/mouse.glb")
const KITCHEN: PackedScene = preload("res://models/kitchen.glb")
const Hud := preload("res://scripts/hud.gd")
const Room := preload("res://scripts/room.gd")
const Cat := preload("res://scripts/cat.gd")
const Cookies := preload("res://scripts/cookies.gd")
const SHELLS := 14  ## layers of fuzz on a computer
const SHELLS_PHONE := 8  ## fewer on a phone in a browser, where every layer is drawn over the last

## Fuzz by material name: length off the skin (model units; the mug is 1 wide), fibres per unit,
## how tall the ordinary fuzz stands (0..1 of the length), the share of long loose fibres.
const LOOKS := {
	"felt_white": {"fuzz_length": 0.016, "fibre_density": 420.0, "fuzz_fill": 0.6, "stray": 0.03},
	"felt_brown": {"fuzz_length": 0.034, "fibre_density": 340.0, "fuzz_fill": 0.45, "stray": 0.10},
	"felt_red": {"fuzz_length": 0.014, "fibre_density": 420.0, "fuzz_fill": 0.6, "stray": 0.03},
	"felt_pink": {"fuzz_length": 0.006, "fibre_density": 520.0, "fuzz_fill": 0.7, "stray": 0.0},
	"felt_candy_red": {"fuzz_length": 0.005, "fibre_density": 520.0, "fuzz_fill": 0.7, "stray": 0.0},
	"felt_candy_white": {"fuzz_length": 0.005, "fibre_density": 520.0, "fuzz_fill": 0.7, "stray": 0.0},
	"felt_wafer": {"fuzz_length": 0.012, "fibre_density": 420.0, "fuzz_fill": 0.5, "stray": 0.05},
	"felt_black": {"fuzz_length": 0.010, "fibre_density": 520.0, "fuzz_fill": 0.8, "stray": 0.0},
	"fleece_white": {"fuzz_length": 0.020, "fibre_density": 300.0, "fuzz_fill": 0.8, "stray": 0.01},
	"felt_cat": {"fuzz_length": 0.055, "fibre_density": 190.0, "fuzz_fill": 0.55, "stray": 0.05},
}
const CAT_SHELLS := 6        ## the cat is big on the screen: it makes do with fewer layers of fuzz
const CAT_SHELLS_PHONE := 3

## What he is doing.
enum Act { POP, HOP_DOWN, FREE, TOSS, HOP_UP, SIT, CAUGHT, PARTY }

## The times of his set pieces, in seconds on one clock: under the foam, burst out, fall, land (POP runs
## 0 .. T_READY); lift and toss the candy (TOSS runs T_TOSS .. T_SINK); sit down into the foam, sit, duck
## under (SIT runs T_SINK .. T_END).
const T_POP := 1.6
const T_PEAK := 2.0
const T_LAND := 2.35
const T_READY := 2.95
const T_TOSS := 6.35    ## arms start up
const T_THROW := 6.8    ## the candy leaves his hands
const T_CATCH := 7.6
const T_LOWER := 7.85   ## arms start down
const T_SINK := 8.6
const T_SAT := 9.4
const T_DUCK := 10.5
const T_GONE := 11.0
const T_END := 11.6
const FEET := 0.38        ## how far his soles are below... above MouseRoot: he stands on y when MouseRoot is at y - FEET
const FOAM_TOP := 0.80    ## the top of the cocoa's foam
const SEATED := 0.0       ## MouseRoot's height sitting waist-deep in the foam, as in the photo
const PEAK := 0.8         ## the top of his jump out of the foam
const UNDER := -0.04      ## under the foam, shrunk to SMALL so that he fits inside the mug
const SMALL := 0.45
const ARMS_UP := 1.6      ## how far the arms swing to hold the candy over his head, radians
const TOSS_HEIGHT := 0.5  ## how high the candy flies above his raised hands
const ARMS_STRETCH := 1.0  ## how much longer the arms get as they straighten upward
const ARMS_HANG := 0.5     ## how far down and back the arms hang when his hands are empty, radians
const WALK_SPEED := 3.2   ## units a second (the mug is 1 wide)
const STEPS_SLOW := 1.9    ## steps a second creeping along
const STEPS_FAST := 3.1    ## steps a second flat out
const BODY := 0.3        ## how much room he needs round him
const JUMP_SPEED := 6.6    ## how fast he leaves the ground: with GRAVITY, a jump about 1.35 high (he is 1.2 tall)
const GRAVITY := 16.0
const TALL := 1.2          ## his height, for bumping into things
const STEP_UP := 0.27      ## low enough to walk up onto without a jump (the cookie plate, the end of a plank)
const LEDGE := 2.6         ## he will not walk off a drop deeper than this (he can still jump off it)
const COYOTE := 0.1        ## seconds after walking off an edge when a jump still counts
const FALL_MAX := 18.0
const MUG_REACH := 2.3     ## how near his mug the interact button means "go home"
const HOP_SPOT := Vector3(0.0, 0.0, 1.9)  ## where he lands on the counter, in front of the mug
const LIGHT_STRING_ENERGY := 0.03  ## each swag's one real light (the lights component multiplies it by the scale)
const TREE_HEIGHT := 0.29  ## the little tree's height in real metres (it must clear the cabinets above it)
const HOUSE_SIZE := 10.5  ## the gingerbread house: this game's units to one of its metres (12.5 is life size; a little under, to fit by the mug)
const NUTCRACKER_SIZE := 7.5  ## the nutcracker: this game's units to one of his metres (12.5 is life size, 47 cm; he must fit under the cabinets)
const NUT_REACH := 2.2       ## how near the nutcracker the interact button means "crack the walnut"
const SNIFF_TIME := 1.8     ## how long a sniff of the air lasts, seconds
const CANDLE_ENERGY := 0.36  ## how strong a candle's light is (the candle component's own measure; its default is 0.4)
## The candles besides the holly pillar: kind, wax, where its foot is, size against life, light against CANDLE_ENERGY.
var MORE_CANDLES := [
	[Candle.Kind.TAPER, Candle.Wax.RED, Vector3(-8.5, 0.0, 1.7), 0.75, 1.0],
	[Candle.Kind.TEALIGHT, Candle.Wax.WHITE, Vector3(6.9, 2.32, -3.42), 0.8, 0.55],
]

const CAUGHT_TIME := 1.15   ## the cat bats him up in the air, and the picture closes on him
const PARTY_HOPS := 2.4     ## when he has every cookie: three hops and a turn, ...
const PARTY_TIME := 5.4     ## ... a toss of his candy, and the picture closes
const CURTAIN := 0.55       ## how long the picture takes to close, and to open again
const REOPEN := 1.0         ## when he starts again from his mug, the show takes up from here

## How he is posed at one moment.
class Pose:
	var pos := Vector3.ZERO  # MouseRoot
	var size := 1.0
	var squash := 1.0   # under 1 is squashed flat, over 1 stretched tall
	var kick := 0.0     # both legs swung forward (+) or trailing back (-), radians
	var stride := 0.0   # legs scissored for walking: left forward (+), right forward (-)
	var face := 0.0     # which way he faces: 0 toward the room
	var roll := 0.0     # the waddle
	var tilt := 0.0     # leaning forward into a walk
	var bounce := 0.0   # how much his tail bobs with his steps
	var fling := 0.0    # empty arms thrown up (-) from where they hang
	var lift_left := 0.0   # each leg picked up as it comes forward
	var lift_right := 0.0
	var arm_swing := 0.0   # empty arms swinging, left forward (+)
	var tail_wag := 0.0    # the tail swung aside by his steps
	var head_yaw := 0.0    # his head turned left (+) or right
	var head_pitch := 0.0  # and tipped up (+) or down
	var raise := 0.0    # arms: 0 down holding the candy in front, 1 up over his head
	var flight := -1.0  # the candy in the air: 0 thrown .. 1 caught (-1 it is in his hands)
	var seen := true
	var stir := 0.22    # the foam is never quite still
	var swell := 0.0    # the middle of the foam heaved up or pressed down
	var ring := 0.0     # a splash ring's height
	var ring_at := 0.0  # and how far out it has run

var yaw := 0.2
var pitch := 0.3
var distance := 13.0
var playing := true  ## false: a test steps the game itself (step)
var act := Act.POP
var clock := 0.0     ## the set pieces' clock
var stick := Vector2.ZERO  ## the walking stick, x right, y up the screen
var autopilot: Array[Vector2] = []  ## places (x, z) to walk to by himself, for films and tests
var _spot := Vector3.ZERO  ## where his feet are on the counter (FREE, TOSS), or the hop's ends
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO
var _hop := 0.0
var _face := 0.0
var _phase := 0.0   # walking: half a turn of this is one step
var _moving := 0.0  # 0 standing .. 1 walking, eased
var _time := 0.0
var _focus := Vector3(0.0, 1.1, 0.0)
var _walk := {"left": -10.0, "right": 10.0, "front": 2.9, "back": -2.7, "obstacles": []}
var cat: Cat
var cookies: Cookies
var curtain := 0.0         ## 0 the whole picture .. 1 closed (drawn by the hud)
var _curtain_to := 0.0
var _cheer := 0.0          # 1 as he finds a cookie, fading: his arms go up
var _snap := false         # the camera goes straight to him, unseen behind the closed picture
var _snap_next := false    # and again the frame after (he is only drawn in his new place from then)
var _flung := Vector3.ZERO # which way the cat bats him
var _ding: AudioStreamPlayer
var _mew: AudioStreamPlayer
var _room: Room
var _body: CharacterBody3D
var _was := Vector3.ZERO   # his place at the last two physics ticks: he is drawn between them
var _now := Vector3.ZERO
var _want := Vector2.ZERO  # which way he is being walked, in the world (x, z)
var _off_ground := 0.0     # seconds since he last stood on something
var _nook := {}            # the hiding place he is in
var _nook_in := 0.0        # 0 the camera follows him .. 1 it looks into his hiding place
var _steer_yaw := 0.0      # the view his stick goes by: held while the camera swings round by itself
var _steer_held := false
var _steer_stick := Vector2.ZERO
var _dragged := 10.0       # seconds since the player last turned the view
var _camera_ball := SphereShape3D.new()
var _reach := 13.0         # how far back the camera is, once kept out of the furniture
var _tip := 0.0            # how much it tips down over him when there is no room behind
var _materials := {}
var _foam: Array[ShaderMaterial] = []
var _shells := SHELLS
var _camera: Camera3D
var _hud: Control
var _mouse: Node3D
var _legs: Array[Node3D] = []
var _tail: Node3D
var _tail_rest: Basis
var _arms: Array[Node3D] = []  # left, right
var _arms_rest: Vector3
var _hold := 1.0  # 1 the candy is in his hands, 0 it is tucked away and his arms hang free
var _candy: Node3D
var _candy_rest: Vector3
var _stick_touch := -1
var _look_touches := {}
var _pinch := 0.0
var _on_ground := true
var _rise := 0.0    # how fast he is going up (jumping) or down
var _trail := 0.0   # seconds of dust still to leave in the air behind a jump
var _landed := 0.0  # 1 as he lands, fading: the squash
var _lean := 0.0    # leaning into a turn
var _face_was := 0.0
var _leg_rest: Array[Vector3] = []
var _head: Node3D
var _head_yaw := 0.0
var _head_pitch := 0.0
var _look_left := 1.0      # seconds until he picks something new to look at
var _look_some := false    # he is looking at something
var _look_camera := false  # ... at the player
var _look_point := Vector3.ZERO
var _sights: Array[Vector3] = []  # the things on the counter worth a look
var _idle_time := 0.0
var _sniff := 0.0          # seconds of a sniff still to go
var _sniff_due := 3.0      # idle seconds before the next one
var _dust: CloudPuffs
var _tree: Node3D
var _house: Node3D
var _nutcracker: Node3D


func _ready() -> void:
	if OS.has_feature("web_android") or OS.has_feature("web_ios") or "--phone" in OS.get_cmdline_user_args():
		_shells = SHELLS_PHONE
	_build_stage()
	_build_body()
	var model := MODEL.instantiate()
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		dress(mi)
	_mouse = model.find_child("MouseRoot", true, false)
	_legs = [model.find_child("LegPivotL", true, false), model.find_child("LegPivotR", true, false)]
	_tail = model.find_child("TailPivot", true, false)
	_tail_rest = _tail.basis
	_leg_rest = [_legs[0].position, _legs[1].position]
	_head = model.find_child("HeadPivot", true, false)
	_arms = [model.find_child("ArmPivotL", true, false), model.find_child("ArmPivotR", true, false)]
	_arms_rest = _arms[0].position
	_candy = model.find_child("CandyPivot", true, false)
	_candy_rest = _candy.position
	# his dust: GameCommon's cloud puffs (Ringtail's foot dust), pale as flour, a ring at each step, jump and landing
	_dust = CloudPuffs.new()
	_dust.colour = Color(0.96, 0.94, 0.90)
	_dust.blobs = 70
	_dust.life = 0.5
	add_child(_dust)
	cookies = Cookies.new()
	add_child(cookies)
	cookies.build(_room.data["cookies"])
	cookies.eaten.connect(_on_cookie)
	cat = Cat.new()
	cat.game = self
	cat.room = _room
	add_child(cat)
	cat.noticed.connect(func() -> void: _mew.play())
	cat.caught.connect(_on_caught)
	_ding = _sound("cookie", -13.0)
	_mew = _sound("mew", -12.0)
	_hud = Hud.new()
	_hud.game = self
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_hud)
	step(0.0)


# ---------------------------------------------------------------------------------------------- dressing
func dress(mi: MeshInstance3D) -> void:
	var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
	if src == null:
		return
	var kind := String(src.resource_name)
	var foam := mi.name.begins_with("Cream") or mi.name == "FibresCream"
	if kind.begins_with("fibre"):
		# the loose strings and loops, hair-thin, so they throw no shadow
		mi.set_surface_override_material(0, _felt(kind, src.albedo_color, 0, foam))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	if not LOOKS.has(kind):
		if kind.begins_with("bead"):
			src.roughness = 0.12
			src.metallic_specular = 0.8
		else:
			src.roughness = 1.0
		return
	var shells := _shells
	if kind == "felt_cat":
		shells = CAT_SHELLS_PHONE if _shells == SHELLS_PHONE else CAT_SHELLS
	mi.set_surface_override_material(0, _felt(kind, src.albedo_color, 0, foam, shells, src.albedo_texture))
	for i in range(1, shells + 1):
		var shell := MeshInstance3D.new()
		shell.mesh = mi.mesh
		shell.material_override = _felt(kind, src.albedo_color, i, foam, shells, src.albedo_texture)
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(shell)


func _felt(kind: String, colour: Color, shell: int, foam: bool, shells := SHELLS, paint: Texture2D = null) -> ShaderMaterial:
	var key := "%s/%d/%s" % [kind, shell, foam]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = FELT
	m.set_shader_parameter("tint", colour)
	m.set_shader_parameter("layer", float(shell) / shells)
	if paint:
		m.set_shader_parameter("paint", paint)
	if LOOKS.has(kind):
		var look: Dictionary = LOOKS[kind]
		for k: String in look:
			m.set_shader_parameter(k, look[k])
	else:
		m.set_shader_parameter("fuzz_length", 0.0)
		m.set_shader_parameter("mottle", 0.0)
	_materials[key] = m
	if foam:
		_foam.append(m)
	return m


## Detail pictures laid over the kitchen's plain-coloured materials, so nothing is flat (a storybook made of
## paper, felt and glazed clay). Material name starts with -> [picture, repeats to a unit, bump picture, bump].
## Anything not listed is painted paper. The pictures are textures/*.png, made by tools/build_kitchen.py.
const DETAIL := {
	"pine": ["felt", 0.8, "felt_n", 1.0], "berry": ["felt", 1.4, "felt_n", 0.5], "soil": ["felt", 1.0, "felt_n", 1.0],
	"orange": ["felt", 1.6, "felt_n", 0.35], "wire": ["felt", 1.0, "felt_n", 0.5],
	"trunk": ["grain", 1.0, "felt_n", 0.6], "pin_wood": ["grain", 0.5, "paper_n", 0.4],
	"ceramic": ["glaze", 0.4, "paper_n", 0.12], "kettle": ["glaze", 0.4, "paper_n", 0.12],
	"plate": ["glaze", 0.4, "paper_n", 0.12], "steel": ["glaze", 0.4, "paper_n", 0.1], "glow_": ["glaze", 0.9, "paper_n", 0.0],
	"icing": ["sugar", 1.1, "felt_n", 0.45], "gumdrop": ["sugar", 2.2, "felt_n", 0.6], "flour": ["sugar", 1.0, "felt_n", 0.5],
	"cookie": ["sugar", 1.6, "felt_n", 0.8], "gingerbread": ["felt", 0.9, "felt_n", 0.7], "choc": ["glaze", 1.0, "paper_n", 0.2],
	"wrap_red": ["dots", 1.3, "paper_n", 0.3], "wrap_green": ["stripes", 1.0, "paper_n", 0.3],
	"wrap_gold": ["dots", 2.4, "paper_n", 0.3], "wax": ["glaze", 0.8, "paper_n", 0.25],
	"enamel": ["glaze", 0.25, "paper_n", 0.15], "bowl": ["glaze", 0.4, "paper_n", 0.12], "brass": ["glaze", 0.6, "paper_n", 0.1],
	"wood_": ["grain", 0.35, "felt_n", 0.35], "cloth_": ["felt", 0.8, "felt_n", 1.0],
}
const DETAIL_PLAIN := ["paper", 0.3, "paper_n", 0.8]

var _pictures := {}


func _picture(nm: String) -> Texture2D:
	if not _pictures.has(nm):
		# (through an Image, to give it mipmaps: seen small, a fine picture would otherwise crawl)
		var img := (load("res://textures/%s.png" % nm) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.generate_mipmaps()
		_pictures[nm] = ImageTexture.create_from_image(img)
	return _pictures[nm]


## A white picture that is see-through where textures/<nm>.png is black (a sheet of sprites kept as plain greys).
func _cut_out(nm: String) -> Texture2D:
	var grey := (load("res://textures/%s.png" % nm) as Texture2D).get_image()
	if grey.is_compressed():
		grey.decompress()
	var cut := Image.create(grey.get_width(), grey.get_height(), false, Image.FORMAT_RGBA8)
	for py in grey.get_height():
		for px in grey.get_width():
			cut.set_pixel(px, py, Color(1.0, 1.0, 1.0, grey.get_pixel(px, py).r))
	cut.generate_mipmaps()
	return ImageTexture.create_from_image(cut)


func _texture_kitchen(kitchen: Node) -> void:
	var done := {}
	for mi: MeshInstance3D in kitchen.find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if m == null or done.has(m):
			continue
		done[m] = true
		var nm := String(m.resource_name)
		if nm == "glass":
			# the candy cane jar is clear glass
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.85, 0.95, 1.0, 0.22)
			m.roughness = 0.04
			m.metallic_specular = 0.9
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		if nm == "night_outside":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # the night lights itself
			m.albedo_color = Color(0.8, 0.8, 0.8)
			continue
		if nm == "window_frost":
			# ice where textures/frost_cover.png is white, clear glass where it is black
			var cover := (load("res://textures/frost_cover.png") as Texture2D).get_image()
			if cover.is_compressed():
				cover.decompress()
			var ice := Image.create(cover.get_width(), cover.get_height(), false, Image.FORMAT_RGBA8)
			for py in cover.get_height():
				for px in cover.get_width():
					var c := cover.get_pixel(px, py).r
					ice.set_pixel(px, py, Color(0.74 + 0.2 * c, 0.84 + 0.12 * c, 0.97, c))
			ice.generate_mipmaps()
			m.albedo_texture = ImageTexture.create_from_image(ice)
			m.albedo_color = Color.WHITE
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.emission_enabled = true  # the ice catches the room's light
			m.emission = Color(0.10, 0.13, 0.20)
			continue
		if m.albedo_texture != null:
			continue  # wood, tiles, candy canes: they have pictures of their own
		var look: Array = DETAIL_PLAIN
		for key: String in DETAIL:
			if nm.begins_with(key):
				look = DETAIL[key]
				break
		m.albedo_texture = _picture(look[0])
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * float(look[1])
		if float(look[3]) > 0.0:
			m.normal_enabled = true
			m.normal_texture = _picture(look[2])
			m.normal_scale = float(look[3])
		if not nm.begins_with("glow_"):
			m.albedo_color = m.albedo_color.lightened(0.12)  # (the picture is greys under white: make up some of it)


func _build_stage() -> void:
	var phone := OS.has_feature("web_android") or OS.has_feature("web_ios") or "--phone" in OS.get_cmdline_user_args()
	var file := FileAccess.open("res://data/kitchen.json", FileAccess.READ)
	if file:
		_walk = JSON.parse_string(file.get_as_text())

	# A cosy Christmas night ("needs to feel more cozy Christmas night rather than bright blast", the user): the room
	# itself is nearly dark; the light is the string of bulbs, the candle, the tree's star and a low warm glow.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.012, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.55, 0.85)
	env.ambient_light_energy = 0.045
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if not phone:
		env.glow_enabled = true
		env.glow_intensity = 0.55
		env.glow_bloom = 0.04
		env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# The overhead light is off ("the overhead light should be off", the user): the node is kept, dark, for anyone who
	# wants it back. Shadows now come from the candle and the strings of bulbs.
	var lamp := DirectionalLight3D.new()
	lamp.light_color = Color(1.0, 0.80, 0.58)
	lamp.light_energy = 0.0
	lamp.visible = false
	lamp.shadow_enabled = false
	lamp.directional_shadow_max_distance = 34.0
	lamp.rotation = Vector3(deg_to_rad(-52.0), deg_to_rad(28.0), 0.0)
	add_child(lamp)

	var kitchen := KITCHEN.instantiate()
	add_child(kitchen)
	_room = Room.new()
	add_child(_room)
	_room.build(phone, CANDLE_ENERGY)
	_texture_kitchen(kitchen)
	_texture_kitchen(_room.get_child(0))
	# a real light at each lamp the model marks (Lamp_glow_<colour>_...), in the colour of its bulb
	var glows := {}
	for mi: MeshInstance3D in kitchen.find_children("*", "MeshInstance3D", true, false):
		var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if mat and String(mat.resource_name).begins_with("glow_"):
			glows[String(mat.resource_name)] = mat.albedo_color
	for mark: Node3D in kitchen.find_children("Lamp_*", "Node3D", true, false):
		var colour := Color(1.0, 0.8, 0.5)
		for nm: String in glows:
			if String(mark.name).contains(nm):
				colour = glows[nm]
		var flame := String(mark.name).contains("flame")
		var light := OmniLight3D.new()
		light.light_color = colour.lerp(Color(1.0, 0.85, 0.6), 0.25)
		light.light_energy = 2.1 if flame else 1.15
		light.omni_range = 11.0 if flame else 7.5
		light.omni_attenuation = 1.4
		light.position = mark.position
		kitchen.add_child(light)
	# (No room glow: "The light should be coming from the christmas light and candles", the user. Every light in the
	# room now sits on a bulb string, the tree's string or a candle flame; the gingerbread windows glow painted.)

	# the garland's needles: GameCommon's pine tree fronds grown along each swag of its rope
	if _walk.has("garland"):
		var pine := PineTree.new()
		pine.fullness = 0.6
		pine.sprigs = 2
		pine.droop = 0.5
		pine.needles_inner = Color(0.14, 0.38, 0.22)  # (lighter than a tree out of doors: the room is dark)
		pine.needles_outer = Color(0.30, 0.62, 0.34)
		pine.tips = Color(0.55, 0.80, 0.45)
		var swag := 0
		for points: Array in _walk["garland"]:
			var line: Array[Vector3] = []
			for p: Array in points:
				line.append(Vector3(p[0], p[1], p[2]))
			pine.seed = 11 + swag
			var boughs := pine.garland_instance(line, 0.66, 12.0, 0.7)
			(boughs.material_override as ShaderMaterial).set_shader_parameter("sway", 0.006)  # indoors: barely a stir
			add_child(boughs)
			swag += 1

	# the garland's lights: GameCommon's Christmas lights, big C9 bulbs hung along each swag's loose string
	for points: Array in _walk.get("light_strings", []):
		var line: Array[Vector3] = []
		for p: Array in points:
			line.append(Vector3(p[0], p[1], p[2]))
		var string := ChristmasLights.new()
		string.kind = ChristmasLights.Kind.C9
		string.size = 12.5  # this game's units to a real metre (1 unit is 8 cm)
		string.bulb_size = 0.8
		string.spacing = 0.075
		string.unevenness = 0.55
		string.palette = ChristmasLights.Palette.CLASSIC
		string.pattern = ChristmasLights.Pattern.TWINKLE
		string.speed = 0.5
		string.wall_normal = Vector3(0.0, 0.0, 1.0)
		string.light_offset = Vector3(0.0, -0.04, 0.035)
		string.lights = 1 if phone else 2
		string.light_energy = LIGHT_STRING_ENERGY
		string.light_range = 0.5
		string.low_detail = phone
		string.seed = 3 + get_child_count()
		add_child(string)
		string.hang(line)
		if not phone:
			for bulb_light: OmniLight3D in string.find_children("*", "OmniLight3D", true, false):
				bulb_light.shadow_enabled = true

	# the candle: GameCommon's candle, a cream pillar ringed with holly, part burnt down, with its own flickering light
	if _walk.has("candle"):
		var at: Array = _walk["candle"]
		var candle := Candle.make(Candle.Kind.HOLLY, Candle.Wax.CREAM, 12.5)  # (12.5 of this game's units to a metre)
		candle.burnt = 0.25
		candle.low_detail = phone
		candle.light_shadows = not phone
		candle.light_energy = CANDLE_ENERGY
		candle.position = Vector3(at[0], at[1], at[2])
		add_child(candle)
	# two more candles, so the ends of the room have a flame of their own: a taper in a brass chamberstick at the left
	# end of the counter, and a tea light on the window sill
	for more: Array in MORE_CANDLES:
		var flame := Candle.make(more[0], more[1], 12.5 * float(more[3]))
		flame.burnt = 0.2
		flame.low_detail = phone
		flame.light_shadows = not phone and more[0] == Candle.Kind.TAPER
		flame.light_energy = CANDLE_ENERGY * float(more[4])
		flame.position = more[2]
		add_child(flame)
		if (more[2] as Vector3).y < 0.1:
			(_walk["obstacles"] as Array).append([more[2].x, more[2].z, 0.55, 9.0])

	# the presents: a small heap from GameCommon's presents, smaller than life so they sit by the nutcracker like toys;
	# each one on the counter becomes a thing he walks round or jumps onto
	if _walk.has("presents"):
		var spot: Array = _walk["presents"]
		var heap := Present.pile(4, Present.Palette.CLASSIC, 5, 7.0)
		heap.low_detail = phone
		heap.position = Vector3(spot[0], spot[1], spot[2])
		add_child(heap)
		for mark: Dictionary in heap.footprints():
			var middle: Vector3 = mark["centre"]
			var half: Vector2 = mark["half"]
			var reach: float = mark["radius"] if mark["round"] else (half.x + half.y) * 0.5
			(_walk["obstacles"] as Array).append([middle.x, middle.z, reach, float(mark["height"])])

	# the little Christmas tree: GameCommon's tabletop tree in its pot, dressed with a string of small bulbs, ornaments
	# and a star, short enough to stand under the cabinets; its pot is something he walks round, its boughs he walks under
	if _walk.has("tree"):
		var foot: Array = _walk["tree"]
		var tree := ChristmasTree.dressed(ChristmasTree.Kind.TABLETOP, ChristmasTree.Palette.CLASSIC, 7, 12.5)
		tree.height = TREE_HEIGHT
		tree.presents = false  # (the presents are in their own heap along the counter)
		tree.real_lights = 1
		tree.low_dressing = phone
		tree.position = Vector3(foot[0], foot[1], foot[2])
		add_child(tree)
		var pot: Dictionary = tree.footprint()
		(_walk["obstacles"] as Array).append([foot[0], foot[2], float(pot["radius"]), 9.0])
		_tree = tree

	# the gingerbread house: GameCommon's cottage, its windows glowing; he can stand in its doorway
	if _walk.has("house"):
		var plot: Array = _walk["house"]
		var house := GingerbreadHouse.new()
		house.kind = GingerbreadHouse.Kind.COTTAGE
		house.size = HOUSE_SIZE
		house.seed = 7
		house.low_detail = phone
		house.collision = true
		house.position = Vector3(plot[0], plot[1], plot[2])
		house.rotation.y = deg_to_rad(plot[3])
		add_child(house)
		_house = house

	# the nutcracker: GameCommon's soldier, smaller than life to stand under the cabinets, a walnut in his jaw; beside
	# him the interact button has him crack it
	if _walk.has("nutcracker"):
		var post: Array = _walk["nutcracker"]
		var nut := Nutcracker.make(Nutcracker.Kind.SOLDIER, Nutcracker.Palette.CLASSIC, NUTCRACKER_SIZE, 7)
		nut.holds = Nutcracker.Holds.WALNUT
		nut.low_detail = phone
		nut.position = Vector3(post[0], post[1], post[2])
		nut.rotation.y = deg_to_rad(post[3])
		add_child(nut)
		var stands: Dictionary = nut.footprint()
		(_walk["obstacles"] as Array).append([post[0], post[2], float(stands["radius"]) * 0.8, 9.0])
		_nutcracker = nut

	# a snow storm blowing past outside the window, between the glass and the painted night
	if _walk.has("window"):
		var w: Dictionary = _walk["window"]
		var snow := CPUParticles3D.new()
		snow.amount = 140 if phone else 340
		snow.lifetime = 2.4
		snow.preprocess = 3.0
		snow.local_coords = true
		snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		snow.emission_box_extents = Vector3(w["wide"] * 0.5 + 3.0, 0.3, (w["glass"] - w["night"]) * 0.2)
		snow.position = Vector3(w["x"] + 2.6, w["y"] + w["tall"] * 0.5 + 1.2, w["glass"] * 0.42 + w["night"] * 0.58)
		snow.direction = Vector3(-0.6, -1.0, 0.0)
		snow.spread = 3.0  # (kept narrow: a wide cone sends flakes through the wall into the room)
		snow.initial_velocity_min = 2.6
		snow.initial_velocity_max = 4.4
		snow.gravity = Vector3(-1.8, -1.2, 0.0)
		snow.scale_amount_min = 0.5
		snow.scale_amount_max = 1.5
		var flake := QuadMesh.new()
		flake.size = Vector2(0.19, 0.19)
		var white := StandardMaterial3D.new()
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		white.albedo_color = Color(0.86, 0.90, 1.0)
		white.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		white.billboard_keep_scale = true
		# each flake is one of four pictures on textures/snowflakes.png (soft, a six-armed star, a barbed star, a clump),
		# turned its own way ("The snowflakes should have sprites not just be squares", the user)
		white.albedo_texture = _cut_out("snowflakes")
		white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		white.particles_anim_h_frames = 2
		white.particles_anim_v_frames = 2
		white.particles_anim_loop = false
		white.render_priority = -1  # (drawn before the frosted panes they are seen through)
		snow.anim_offset_min = 0.0
		snow.anim_offset_max = 1.0
		snow.angle_min = 0.0
		snow.angle_max = 360.0
		snow.angular_velocity_min = -90.0
		snow.angular_velocity_max = 90.0
		flake.material = white
		snow.mesh = flake
		add_child(snow)

	# the things he might look at: whatever stands on the counter, the window, the candle's flame, the tree's top
	for o: Array in _walk["obstacles"]:
		_sights.append(Vector3(o[0], minf(float(o[3]) if o.size() > 3 else 2.0, 3.0) * 0.7, o[1]))
	if _walk.has("window"):
		_sights.append(Vector3(_walk["window"]["x"], _walk["window"]["y"], _walk["window"]["glass"]))
	if _walk.has("candle"):
		_sights.append(Vector3(_walk["candle"][0], 1.4, _walk["candle"][2]))
	if _walk.has("tree"):
		_sights.append(Vector3(_walk["tree"][0], 4.6, _walk["tree"][2]))
	if _walk.has("house"):
		_sights.append(Vector3(_walk["house"][0], 1.2, _walk["house"][2]))
	if _walk.has("presents"):
		_sights.append(Vector3(_walk["presents"][0], 0.8, _walk["presents"][2]))

	_camera_ball.radius = 0.3
	_camera = Camera3D.new()
	_camera.fov = 41.0
	add_child(_camera)


# ---------------------------------------------------------------------------------------------- the game
## His body, and the counter made solid: its top, its ends and the things on it (the room's own things are done by
## scripts/room.gd). The things' places are the circles and boxes of data/kitchen.json, as before.
func _build_body() -> void:
	var low := _room.low_body()
	_room.add_box(low, Vector3(-10.4, -0.6, -4.0), Vector3(16.4, 0.0, 2.9))
	_room.add_box(low, Vector3(-10.4, -0.6, -5.0), Vector3(16.4, 9.0, float(_walk["back"]) - BODY))
	_room.add_box(low, Vector3(-10.4, 0.0, -4.0), Vector3(float(_walk["left"]) - BODY, 9.0, 2.9))
	_room.add_box(low, Vector3(float(_walk["right"]) + BODY, 0.0, -4.0), Vector3(16.4, 9.0, 2.9))
	for b: Array in _walk.get("boxes", []):
		_room.add_box(low, Vector3(b[0], 0.0, b[1]), Vector3(b[2], 9.0, b[3]))
	for o: Array in _walk["obstacles"]:
		_room.add_round(low, Vector3(o[0], 0.0, o[1]), o[2], o[3] if o.size() > 3 else 9.0)
	_body = CharacterBody3D.new()
	_body.collision_layer = 0
	_body.collision_mask = Room.SOLID
	_body.floor_max_angle = deg_to_rad(50.0)
	_body.floor_snap_length = 0.3
	var shape := CapsuleShape3D.new()
	shape.radius = BODY
	shape.height = TALL
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = Vector3(0.0, TALL * 0.5, 0.0)
	_body.add_child(holder)
	add_child(_body)


## Puts him down somewhere, at rest.
func place(at: Vector3) -> void:
	_body.position = at
	_body.velocity = Vector3.ZERO
	_body.force_update_transform()
	_was = at
	_now = at
	_spot = at
	_on_ground = true
	_rise = 0.0
	_off_ground = 0.0


func _process(delta: float) -> void:
	if playing:
		step(delta)


func _physics_process(delta: float) -> void:
	if playing and act == Act.FREE:
		_move(delta)


## One frame of the game.
func step(delta: float) -> void:
	_time += delta
	var p := Pose.new()
	match act:
		Act.POP:
			clock += delta
			_show_pose(p, clock)
			if clock >= T_READY:
				_start_hop(Vector3(0.0, FOAM_TOP, 0.0), HOP_SPOT, Act.HOP_DOWN)
		Act.HOP_DOWN, Act.HOP_UP:
			_hop = minf(_hop + delta / (0.6 if act == Act.HOP_DOWN else 0.8), 1.0)
			var at := _hop_from.lerp(_hop_to, _hop)
			at.y += (0.9 if act == Act.HOP_DOWN else 1.6) * 4.0 * _hop * (1.0 - _hop)
			p.pos = at - Vector3(0.0, FEET, 0.0)
			p.kick = 0.6 * sin(_hop * PI)
			p.squash = 1.0 + 0.1 * sin(_hop * PI)
			_face = lerp_angle(_face, 0.0, minf(delta * 8.0, 1.0))
			p.face = _face
			if _hop >= 1.0:
				place(_hop_to)
				_landed = 1.0
				_dust.ring(_spot, 7, 1.2, 0.22)
				if act == Act.HOP_DOWN:
					act = Act.FREE
				else:
					act = Act.SIT
					clock = T_SINK
		Act.FREE:
			_walk_about(p, delta)
			cookies.look_for(_spot + Vector3(0.0, 0.6, 0.0))
			if cookies.found == cookies.total() and _on_ground and cat.doing != Cat.Do.POUNCE:
				act = Act.PARTY
				clock = 0.0
				_moving = 0.0
		Act.CAUGHT:
			# harmless: batted up in the air, turning over, as the picture closes; then out of his mug he pops
			clock += delta
			var u := clock / CAUGHT_TIME
			p.pos = _spot + _flung * u + Vector3(0.0, 4.0 * 2.2 * u * (1.0 - u) - FEET, 0.0)
			p.face = _face + u * 7.0
			p.squash = 1.0 + 0.2 * sin(u * 14.0)
			p.kick = 0.7 * sin(u * 16.0)
			p.fling = -1.4
			if clock > CAUGHT_TIME - CURTAIN:
				_curtain_to = 1.0
			if curtain >= 1.0:
				_start_again()
		Act.PARTY:
			clock += delta
			p.pos = _spot - Vector3(0.0, FEET, 0.0)
			p.face = _face
			if clock < PARTY_HOPS:
				var hop := fposmod(clock / PARTY_HOPS * 3.0, 1.0)
				if int(clock / PARTY_HOPS * 3.0) != int((clock - delta) / PARTY_HOPS * 3.0) or clock <= delta:
					_dust.ring(_spot, 8, 1.4, 0.24)
				p.pos.y += 1.1 * 4.0 * hop * (1.0 - hop)
				p.face = _face + TAU * smoothstep(0.0, 1.0, clock / PARTY_HOPS)
				p.squash = 1.0 + 0.14 * sin(hop * PI) - 0.12 * smoothstep(0.85, 1.0, hop)
				p.kick = 0.5 * sin(hop * PI)
			else:
				_toss_pose(p, T_TOSS + clock - PARTY_HOPS)
			if clock > PARTY_TIME - CURTAIN:
				_curtain_to = 1.0
			if curtain >= 1.0:
				cookies.reset()
				_start_again()
		Act.TOSS:
			if _hold >= 0.99:  # (first he brings the candy out)
				clock += delta
			p.pos = _spot - Vector3(0.0, FEET, 0.0)
			p.face = _face
			_toss_pose(p, clock)
			if clock >= T_SINK:
				act = Act.FREE
		Act.SIT:
			clock += delta
			_show_pose(p, clock)
			if clock >= T_END:
				act = Act.POP
				clock = 0.0
	# the candy is in his hands in the mug, when he tosses it and on the way home; walking about, it is tucked away
	# ("The mouse shouldnt carry the candy around all the time", the user)
	var holding := not act in [Act.FREE, Act.HOP_DOWN, Act.CAUGHT]
	_hold = move_toward(_hold, 1.0 if holding else 0.0, delta * 3.5)
	curtain = move_toward(curtain, _curtain_to, delta / CURTAIN)
	_cheer = maxf(_cheer - delta * 1.8, 0.0)
	cookies.step(delta)
	_head_look(p, delta)
	_apply(p)
	_place_camera(delta)
	_hud.queue_redraw()


func _sound(named: String, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load("res://sounds/%s.wav" % named)
	player.volume_db = volume
	add_child(player)
	return player


## Where the cat should look for him.
func mouse_at() -> Vector3:
	return _now


## The cat can only get him while he is out walking: never in his mug, popping out of it or celebrating.
func can_be_caught() -> bool:
	return act == Act.FREE or act == Act.TOSS


func _on_cookie(at: Vector3) -> void:
	_cheer = 1.0
	_ding.play()
	_dust.ring(at - Vector3(0.0, 0.3, 0.0), 6, 1.0, 0.16)


func _on_caught() -> void:
	autopilot.clear()
	_spot = _now
	_flung = (_spot - cat.position) * Vector3(1.0, 0.0, 1.0)
	_flung = _flung.normalized() if _flung.length() > 0.1 else Vector3.BACK
	# as far as there is room for, so he is never batted into a wall or the furniture
	_flung *= maxf(_clear(_spot + Vector3.UP * 0.7, _flung * 2.8, Room.SOLID) - 0.6, 0.0)
	_dust.ring(_spot, 9, 1.6, 0.26)
	_on_ground = true
	act = Act.CAUGHT
	clock = 0.0


## Back in his mug, behind the closed picture, about to pop out. The cookies he has found stay found.
func _start_again() -> void:
	place(Vector3.ZERO)
	act = Act.POP
	clock = REOPEN
	_moving = 0.0
	_face = 0.0
	yaw = 0.2
	pitch = 0.3
	_snap = true
	_snap_next = true
	_curtain_to = 0.0


func _start_hop(from: Vector3, to: Vector3, next: Act) -> void:
	_hop_from = from
	_hop_to = to
	_hop = 0.0
	act = next


## The jump button: a hop off a ring of dust. He can land on low things (the rolling pin, the presents, the
## cookie plate), and landing on the cocoa's foam takes him home.
func jump() -> void:
	if act == Act.FREE and (_on_ground or _off_ground < COYOTE) and _rise <= 0.01:
		_rise = JUMP_SPEED
		_body.velocity.y = JUMP_SPEED
		_on_ground = false
		_off_ground = COYOTE
		_trail = 0.3
		_dust.ring(_spot, 6, 1.1, 0.2)


## The interact button: beside his mug it sends him home; anywhere else he brings out his candy and tosses it.
func interact() -> void:
	match what_interact():
		"home":
			go_home()
		"crack":
			if act == Act.FREE:
				_nutcracker.crack()
		_:
			toss()


## What the interact button would do just now ("home", "crack" or "toss"): the button shows it.
func what_interact() -> String:
	if _nutcracker and _spot.distance_to(_nutcracker.position) < NUT_REACH:
		return "crack"
	return "home" if Vector2(_spot.x, _spot.z).length() < MUG_REACH and absf(_spot.y) < 0.1 else "toss"


## He lifts his candy, tosses it and catches it.
func toss() -> void:
	if act == Act.FREE and _on_ground:
		act = Act.TOSS
		clock = T_TOSS
		_moving = 0.0


## One long hop back onto the foam, then down into it.
func go_home() -> void:
	if act == Act.FREE and _on_ground:
		autopilot.clear()
		_start_hop(_spot, Vector3(0.0, FOAM_TOP, 0.0), Act.HOP_UP)


func can_act() -> bool:
	return act == Act.FREE


## One physics tick of walking, jumping and falling.
func _move(delta: float) -> void:
	_want = Vector2.ZERO  # x right, y toward the front wall
	if not autopilot.is_empty():
		var to := autopilot[0] - Vector2(_now.x, _now.z)
		if to.length() < 0.15:
			autopilot.pop_front()
		else:
			_want = to.normalized()
	else:
		var push := _stick_push()
		# the stick is as the camera sees it: up the screen is away from the camera
		var view := _steer(push)
		_want = Vector2(push.x * cos(view) - push.y * sin(view), -push.x * sin(view) - push.y * cos(view))
	if _want.length() < 0.08:
		_want = Vector2.ZERO
	var step := _keep_off_ledges(_want) * WALK_SPEED
	_rise = maxf(_rise - GRAVITY * delta, -FALL_MAX) if not _on_ground else 0.0
	_body.velocity = Vector3(step.x, _rise, step.y)
	var was_on_ground := _on_ground
	_body.move_and_slide()
	if was_on_ground and _body.is_on_wall() and step.length() > 0.1:
		_step_up(step)
	_rise = _body.velocity.y
	_on_ground = _body.is_on_floor() and (was_on_ground or _rise <= 0.01)
	_off_ground = 0.0 if _on_ground else _off_ground + delta
	if _on_ground:
		_rise = 0.0
	var aside := cat.push_out(_body.position)
	if aside != Vector3.ZERO:
		_body.move_and_collide(aside)
	_was = _now
	_now = _body.position
	if _on_ground and not was_on_ground:
		_landed = 1.0
		_dust.ring(_now, 7, 1.2, 0.22)
		if absf(_now.y - FOAM_TOP) < 0.06 and Vector2(_now.x, _now.z).length() < 0.8:
			# onto his own mug: down into the foam he goes
			act = Act.SIT
			clock = T_SINK
			place(Vector3(0.0, FOAM_TOP, 0.0))
	if _now.y < float(_room.data["floor"]) - 3.0:
		place(HOP_SPOT)  # (nothing should let him out of the room, but he must never be lost)


## What the stick and the keys are asking for: x right, y up the screen.
func _stick_push() -> Vector2:
	var push := stick
	push.x += float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	push.y += float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	return push.limit_length(1.0)


## Which way round the view is, for the stick. While the camera swings round by itself to look into a hiding place, it
## stays as it was until the stick is let go or turned, so a steady push keeps him going straight.
func _steer(push: Vector2) -> float:
	if _steer_held and (push.length() < 0.08 or absf(push.angle_to(_steer_stick)) > 0.6):
		_steer_held = false
	if not _steer_held:
		_steer_yaw = yaw
	return _steer_yaw


## He stops at the edge of a long drop, or goes along it; only a jump takes him over.
func _keep_off_ledges(want: Vector2) -> Vector2:
	if not _on_ground or want == Vector2.ZERO:
		return want
	for way: Vector2 in [want, Vector2(want.x, 0.0), Vector2(0.0, want.y)]:
		if way.length() < 0.05:
			continue
		var ahead := way.normalized() * 0.4
		var from := _now + Vector3(ahead.x, 0.5, ahead.y)
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (LEDGE + 0.5), Room.SOLID)
		ray.hit_from_inside = true
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return way
	return Vector2.ZERO


## Up onto a low edge he has walked into (a plate, the end of a plank).
func _step_up(step: Vector2) -> void:
	var up := Vector3(0.0, STEP_UP, 0.0)
	var on := Vector3(step.x, 0.0, step.y).normalized() * 0.1
	var from := _body.global_transform
	if _body.test_move(from, up) or _body.test_move(from.translated(up), on):
		return
	_body.position += up + on
	_body.move_and_collide(-up)


func _walk_about(p: Pose, delta: float) -> void:
	_spot = _was.lerp(_now, Engine.get_physics_interpolation_fraction())
	var want := _want
	var speed := want.length()
	if speed > 0.08:
		_face = lerp_angle(_face, atan2(want.x, want.y), minf(delta * 7.0, 1.0))
		_moving = minf(_moving + delta * 4.5, 1.0)
		if _on_ground:
			var step_was := int(floor(_phase / PI))
			# (his steps keep their own time: a few a second, a little quicker flat out, however fast he covers ground:
			# "the animation is way too fast when running", the user)
			_phase += PI * lerpf(STEPS_SLOW, STEPS_FAST, speed) * delta
			if int(floor(_phase / PI)) != step_was and _moving > 0.6:
				# a foot comes down: a few little puffs round it, kicked back a bit
				var side := Vector3(cos(_face), 0.0, -sin(_face)) * (0.12 if step_was % 2 == 0 else -0.12)
				_dust.ring(_spot + side - Vector3(want.x, 0.0, want.y) * 0.1, 3, 0.55, 0.13)
	else:
		_moving = maxf(_moving - delta * 3.5, 0.0)
	if not _on_ground:
		_trail -= delta
		if _trail > 0.0:
			_dust.puff(_spot + Vector3(randf_range(-0.12, 0.12), 0.05, randf_range(-0.12, 0.12)), Vector3(0.0, -0.3, 0.0), 0.16)
	_landed = maxf(_landed - delta * 4.5, 0.0)

	# How he looks doing it. Nothing moves on the same beat as anything else, which is what keeps it from looking like
	# clockwork ("his walking animation way too robotic", the user): the body's bob is a smooth wave and its squash
	# trails it, his hips sway after his feet, his shoulders turn against them, his arms swing late and his tail later
	# still, each leg lifts as it comes forward and swings forward quicker than it pushes back, and no two steps are
	# quite the same length. In the air: stretched, legs trailing, arms thrown up.
	var beat := _phase + 0.3 * sin(_phase)
	var step_no := floorf(_phase / PI)
	var vary := 0.88 + 0.24 * fposmod(sin(step_no * 12.9898) * 43758.5453, 1.0)
	_lean = lerpf(_lean, clampf(angle_difference(_face_was, _face) / maxf(delta, 0.001) * 0.035, -0.22, 0.22), minf(delta * 6.0, 1.0))
	_face_was = _face
	p.face = _face + 0.10 * sin(_phase - 0.3) * _moving
	p.stride = 0.5 * sin(beat) * _moving * vary
	p.lift_left = 0.07 * maxf(cos(beat), 0.0) * _moving
	p.lift_right = 0.07 * maxf(-cos(beat), 0.0) * _moving
	p.roll = 0.07 * sin(_phase - 0.6) * _moving - _lean
	p.tilt = (0.13 + 0.035 * sin(_phase * 2.0 + 0.5)) * _moving
	p.squash = 1.0 + 0.05 * sin(_phase * 2.0 - 1.0) * _moving
	p.arm_swing = 0.42 * sin(_phase - 0.7) * _moving
	p.tail_wag = 0.35 * sin(_phase - 1.4) * _moving
	p.bounce = 0.6 * _moving
	var lift := 0.075 * (0.5 - 0.5 * cos(_phase * 2.0)) * _moving + 0.008 * sin(_time * 3.0) * (1.0 - _moving)
	if not _on_ground:
		var up := clampf(_rise / JUMP_SPEED, -1.0, 1.0)
		p.squash = 1.0 + 0.16 * absf(up)
		p.kick = -0.55 * up
		p.stride = 0.25 * sin(_time * 14.0) * (1.0 - absf(up))
		p.fling = -0.5 - 1.0 * maxf(up, 0.0)
		p.tilt = 0.12
		lift = 0.0
	p.fling -= 1.5 * _cheer
	p.squash *= 1.0 - 0.26 * _landed * _landed + 0.08 * sin(_cheer * 12.0) * _cheer
	p.pos = _spot + Vector3(0.0, lift - FEET * p.squash, 0.0)  # (his feet stay put however he is squashed)


## The set pieces in the mug: popping out (0 .. T_READY) and sitting back in (T_SINK .. T_END).
func _show_pose(p: Pose, t: float) -> void:
	var lift := UNDER
	var stand := FOAM_TOP - FEET
	p.size = SMALL
	if t < T_POP:
		# under the foam: it bubbles harder and heaves up in the middle
		p.seen = false
		var u := t / T_POP
		p.stir += 0.8 * smoothstep(0.1, 1.0, u)
		p.swell = 0.09 * u * u * u
	elif t < T_PEAK:
		var u := (t - T_POP) / (T_PEAK - T_POP)
		lift = lerpf(UNDER, PEAK, 1.0 - (1.0 - u) * (1.0 - u))
		p.size = lerpf(SMALL, 1.0, smoothstep(0.0, 0.5, u))
		p.squash = 1.0 + 0.16 * sin(u * PI)
		p.kick = -0.5 * sin(u * PI)
		p.stir = 1.0
		p.swell = 0.09 * (1.0 - u)
	elif t < T_LAND:
		var u := (t - T_PEAK) / (T_LAND - T_PEAK)
		lift = lerpf(PEAK, stand, u * u)
		p.size = 1.0
		p.kick = 0.7 * sin(u * PI)
		p.stir = 0.8
	elif t < T_READY:
		var u := (t - T_LAND) / (T_READY - T_LAND)
		lift = stand
		p.size = 1.0
		p.squash = 1.0 - 0.2 * sin(u * PI) * (1.0 - u) + 0.05 * sin(u * TAU) * u
		p.stir = lerpf(0.8, 0.3, u)
		p.swell = -0.05 * (1.0 - 0.5 * u)
	elif t < T_SAT:
		var u := smoothstep(0.0, 1.0, (t - T_SINK) / (T_SAT - T_SINK))
		lift = lerpf(stand, SEATED, u)
		p.size = 1.0
		p.stir = 0.22 + 0.4 * sin(u * PI)
		p.swell = -0.025 * (1.0 - u)
	elif t < T_DUCK:
		# sitting waist-deep in the foam, as in the photo
		lift = SEATED + 0.008 * sin((t - T_SAT) * 4.0)
		p.size = 1.0
	elif t < T_GONE:
		var u := (t - T_DUCK) / (T_GONE - T_DUCK)
		lift = lerpf(SEATED, UNDER, u * u)
		p.size = lerpf(1.0, SMALL, u * u)
		p.stir = 0.5
	else:
		p.seen = false
		p.stir = 0.5 - 0.28 * (t - T_GONE) / (T_END - T_GONE)
	p.pos = Vector3(0.0, lift, 0.0)
	# splash rings run outward from where he bursts out, where he lands and where he ducks under
	for burst: Array in [[T_POP + 0.05, 0.07], [T_LAND, 0.04], [T_GONE - 0.1, 0.035]]:
		var age: float = t - burst[0]
		if age > 0.0 and age < 0.9:
			p.ring = burst[1] * (1.0 - age / 0.9)
			p.ring_at = 0.12 + age * 0.62


## The candy: up over his head, thrown, turning over once in the air, caught, brought down (T_TOSS .. T_SINK).
func _toss_pose(p: Pose, t: float) -> void:
	if t < T_THROW:
		var u := (t - T_TOSS) / (T_THROW - T_TOSS)
		p.raise = lerpf(-0.07 * sin(u * PI), 1.0, u * u * (3.0 - 2.0 * u))
		p.squash = 1.0 - 0.05 * sin(u * PI) + 0.06 * u
	elif t < T_CATCH:
		p.flight = (t - T_THROW) / (T_CATCH - T_THROW)
		p.raise = 1.0 - 0.14 * sin(p.flight * PI)
		p.squash = 1.06 - 0.06 * smoothstep(0.0, 0.3, p.flight)
	elif t < T_LOWER:
		var u := (t - T_CATCH) / (T_LOWER - T_CATCH)
		p.raise = 1.0 - 0.12 * sin(u * PI)
		p.squash = 1.0 - 0.07 * sin(u * PI)
	else:
		var u := clampf((t - T_LOWER) / 0.5, 0.0, 1.0)
		p.raise = 1.0 - smoothstep(0.0, 1.0, u)


## Where his head points, and what he does when left alone ("he needs an idle, sniff the air, and he should look
## at things", the user). Every few seconds he picks something to look at: a thing on the counter near him (ahead of
## him if he is walking), now and then the player, now and then nothing. Standing still he breathes, shifts his
## weight, turns to face what he is looking at if it is too far round, and every so often lifts his nose and sniffs.
func _head_look(p: Pose, delta: float) -> void:
	var idle := act == Act.FREE and _on_ground and _moving < 0.05
	_idle_time = _idle_time + delta if idle else 0.0
	var head := p.pos + Vector3(0.0, 1.15, 0.0)

	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = randf_range(1.6, 4.2)
		var pick := randf()
		_look_camera = pick < 0.16
		_look_some = _look_camera
		if pick >= 0.28:
			var best := -1.0
			for sight: Vector3 in _sights:
				var to := sight - head
				var far := Vector2(to.x, to.z).length()
				if far > 10.0 or far < 0.6:
					continue
				var round := absf(angle_difference(p.face, atan2(to.x, to.z)))
				if _moving > 0.3 and round > 1.2:
					continue
				var score := randf() * 0.7 + 1.0 / (1.0 + far * 0.3) - round * 0.08
				if score > best:
					best = score
					_look_point = sight
					_look_some = true

	# the cat up and about nearby is worth more than anything else
	if cat.doing != Cat.Do.NAP and act == Act.FREE and head.distance_to(cat.position) < 11.0:
		_look_point = cat.position + Vector3(0.0, 3.6, 0.0)
		_look_some = true
		_look_camera = false
	var want_yaw := 0.0
	var want_pitch := 0.0
	if _look_some and p.seen:
		var at: Vector3 = _camera.position if _look_camera else _look_point
		var to := at - head
		want_yaw = angle_difference(p.face, atan2(to.x, to.z))
		want_pitch = atan2(to.y, Vector2(to.x, to.z).length())
		if idle and absf(want_yaw) > 0.95:
			# too far round to look at over his shoulder: he shuffles round to face it
			_face += signf(want_yaw) * minf(absf(want_yaw) - 0.9, delta * 2.2)

	# sniffing the air: nose up, a run of quick little bobs, stretched a touch taller
	if idle and _idle_time > _sniff_due:
		_sniff = SNIFF_TIME
		_sniff_due = _idle_time + randf_range(4.5, 9.0)
	if not idle:
		_sniff = 0.0
		_sniff_due = randf_range(2.0, 4.5)
	var sniffing := 0.0
	if _sniff > 0.0:
		_sniff -= delta
		var through := 1.0 - _sniff / SNIFF_TIME
		sniffing = smoothstep(0.0, 0.18, through) * (1.0 - smoothstep(0.8, 1.0, through))
		want_pitch = lerpf(want_pitch, 0.55, sniffing)
		want_pitch += 0.07 * sin(_time * 26.0) * sniffing
		want_yaw += 0.06 * sin(_time * 3.1) * sniffing
		p.squash *= 1.0 + 0.035 * sniffing
		p.tilt -= 0.07 * sniffing

	if idle:
		# breathing and a slow shift of weight from foot to foot
		p.squash *= 1.0 + 0.014 * sin(_time * 2.3)
		p.roll += 0.03 * sin(_time * 0.8)
	_head_yaw = lerpf(_head_yaw, clampf(want_yaw, -1.05, 1.05), minf(delta * 5.0, 1.0))
	_head_pitch = lerpf(_head_pitch, clampf(want_pitch, -0.45, 0.62), minf(delta * 6.0, 1.0))
	p.head_yaw = _head_yaw
	p.head_pitch = _head_pitch


func _apply(p: Pose) -> void:
	_mouse.visible = p.seen
	_mouse.position = p.pos
	var wide := p.size / sqrt(p.squash)
	_mouse.basis = (Basis(Vector3.UP, p.face) * Basis(Vector3.RIGHT, p.tilt) * Basis(Vector3.BACK, p.roll)).scaled_local(Vector3(wide, p.size * p.squash, wide))
	_legs[0].rotation = Vector3(p.kick - p.stride, 0.0, 0.0)
	_legs[1].rotation = Vector3(p.kick + p.stride, 0.0, 0.0)
	_legs[0].position = _leg_rest[0] + Vector3.UP * p.lift_left
	_legs[1].position = _leg_rest[1] + Vector3.UP * p.lift_right
	_head.basis = Basis(Vector3.UP, p.head_yaw) * Basis(Vector3.RIGHT, -p.head_pitch)
	_tail.basis = Basis(Vector3.UP, 0.2 * sin(_time * 2.3) + 0.07 * sin(_time * 5.1) + p.tail_wag) * Basis(Vector3.RIGHT, -0.5 * p.kick + 0.35 * p.bounce * sin(_phase * 2.0)) * _tail_rest

	# his arms swing up as one from the shoulders, and the candy goes with his hands until it is thrown
	# (the bowed wire straightens as it goes up, and his shoulders shrug: that is what gets the candy clear of his nose
	# and above his head on such short arms)
	var lift_angle := -p.raise * ARMS_UP
	var swing := Basis(Vector3.RIGHT, lift_angle)
	var reach := 1.0 + ARMS_STRETCH * smoothstep(0.0, 0.45, p.raise)
	var stretch := Basis.from_scale(Vector3(1.0, reach, reach))
	var shrug := Vector3.UP * (0.08 * clampf(p.raise, 0.0, 1.0))
	var ease := smoothstep(0.0, 1.0, _hold)
	for i in 2:
		# without the candy each arm hangs lower and swings against the leg on its side
		var hang := ARMS_HANG + p.fling + (1.0 if i == 0 else -1.0) * p.arm_swing
		_arms[i].position = _arms_rest + shrug
		_arms[i].basis = Basis(Vector3.RIGHT, lerpf(hang, lift_angle, ease)) * stretch
	var held := _arms_rest + shrug + swing * stretch * (_candy_rest - _arms_rest)
	var grown := Vector3.ONE * maxf(ease, 0.001)  # it pops out as he brings it round, and away again
	_candy.visible = _hold > 0.02
	if p.flight < 0.0:
		_candy.position = held
		_candy.basis = swing.scaled_local(grown)
	else:
		_candy.position = held + Vector3.UP * (4.0 * TOSS_HEIGHT * p.flight * (1.0 - p.flight))
		_candy.basis = (swing * Basis(Vector3.RIGHT, -TAU * p.flight)).scaled_local(grown)

	for m in _foam:
		m.set_shader_parameter("foam_clock", _time)
		m.set_shader_parameter("foam_stir", p.stir)
		m.set_shader_parameter("foam_swell", p.swell)
		m.set_shader_parameter("foam_ring", p.ring)
		m.set_shader_parameter("foam_ring_at", p.ring_at)


## The camera. On the counter it is as it always was: the player turns it a little either way, and the side walls are
## see-through from behind. Down in the room it can go right round, turns gently after him as he walks sideways, and
## is kept out of the furniture and walls; with no room behind him it tips up to look down over him. In a hiding place
## it looks in from outside.
func _place_camera(delta: float) -> void:
	if act == Act.CAUGHT:
		return  # (it keeps still while the picture closes)
	_dragged += delta
	var on_counter := _spot.y > -0.6 and _spot.z < 3.0
	var walking := act == Act.FREE
	var now_in := _room.nook_at(_spot) if walking else {}
	if now_in.is_empty() != _nook.is_empty() and delta > 0.0:
		_steer_held = true
		_steer_stick = _stick_push()
	if not now_in.is_empty():
		_nook = now_in
		yaw = lerp_angle(yaw, float(_nook["yaw"]), minf(delta * 3.0, 1.0))
	elif on_counter:
		yaw = wrapf(yaw, -PI, PI)
		yaw = lerpf(yaw, clampf(yaw, -0.8, 0.8), minf(delta * 3.0, 1.0) if delta > 0.0 else 1.0)
	elif walking and not _steer_held and _dragged > 1.0:
		yaw -= _stick_push().x * 1.15 * delta
	_nook_in = move_toward(_nook_in, 0.0 if now_in.is_empty() else 1.0, delta * 2.2)

	if _snap:
		delta = 0.0
		_snap = _snap_next
		_snap_next = false
		_tip = 0.0
		_nook_in = 0.0
		_nook = {}
	var ease := minf(delta * 5.0, 1.0) if delta > 0.0 else 1.0
	var mask := Room.BIG if on_counter else Room.BIG | Room.SIDES
	var head := Vector3(_mouse.position.x, _mouse.position.y + 0.9, _mouse.position.z)
	var lift := _clear(head, Vector3.UP * 2.0, Room.BIG)
	_focus = _focus.lerp(head + Vector3.UP * lift, ease)
	var room := _clear(_focus, _out(pitch + _tip) * distance, mask)
	# no room behind him: tip up until there is
	var want_tip := 0.0
	if not on_counter and now_in.is_empty():
		for tip: float in [0.0, 0.25, 0.5, 0.75, 1.0, 1.15]:
			want_tip = tip
			if _clear(_focus, _out(pitch + tip) * distance, mask) > minf(distance, 6.0):
				break
	_tip = lerpf(_tip, want_tip, minf(delta * 2.0, 1.0))
	_reach = minf(room, lerpf(_reach, room, minf(delta * 4.0, 1.0) if delta > 0.0 else 1.0))
	var at := _focus + _out(pitch + _tip) * _reach
	var look := _focus
	if _nook_in > 0.0 and not _nook.is_empty():
		var into := smoothstep(0.0, 1.0, _nook_in)
		var eye: Array = _nook["eye"]
		var outside := Vector3(eye[0], eye[1], eye[2])
		var between := at.lerp(outside, into)
		if into < 1.0 and _clear(head, between - head, Room.BIG) < head.distance_to(between) - 0.05:
			# the swing from one to the other would go through something: a straight cut instead
			if not now_in.is_empty():
				at = outside
				look = head
		else:
			at = between
			look = look.lerp(head, into)
	elif _nook_in <= 0.0:
		_nook = {}
	_camera.position = at
	_camera.look_at(look)
	_room.fade_between(at, head, delta)


func _out(tip: float) -> Vector3:
	var up := clampf(tip, 0.02, 1.45)
	return Vector3(sin(yaw) * cos(up), sin(up), cos(yaw) * cos(up))


## How far a ball about the size of the camera can go along a line before it meets something.
func _clear(from: Vector3, by: Vector3, mask: int) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _camera_ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = by
	query.collision_mask = mask
	return by.length() * get_world_3d().direct_space_state.cast_motion(query)[0]


# ---------------------------------------------------------------------------------------------- touch and keys
## Every touch is sorted here by where it starts: on a button, on the stick, or anywhere else to look about.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			var button: String = _hud.button_at(event.position)
			if button == "jump":
				jump()
			elif button == "interact":
				interact()
			elif _stick_touch < 0 and _hud.on_stick(event.position):
				_stick_touch = event.index
				stick = _hud.stick_from(event.position)
			else:
				_look_touches[event.index] = event.position
		else:
			if event.index == _stick_touch:
				_stick_touch = -1
				stick = Vector2.ZERO
			_look_touches.erase(event.index)
		_pinch = 0.0
	elif event is InputEventScreenDrag:
		if event.index == _stick_touch:
			stick = _hud.stick_from(event.position)
		elif _look_touches.has(event.index):
			_look_touches[event.index] = event.position
			if _look_touches.size() >= 2:
				var pts: Array = _look_touches.values()
				var gap: float = (pts[0] as Vector2).distance_to(pts[1])
				if _pinch > 0.0 and gap > 0.0:
					distance = clampf(distance * _pinch / gap, 4.0, 20.0)
				_pinch = gap
			else:
				yaw -= event.relative.x * 0.006  # (on the counter, _place_camera brings it back from inside the cabinets)
				_dragged = 0.0
				pitch = clampf(pitch + event.relative.y * 0.005, 0.12, 1.2)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance * 0.92, 4.0, 20.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance / 0.92, 4.0, 20.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			jump()
		elif event.keycode == KEY_E or event.keycode == KEY_ENTER:
			interact()
