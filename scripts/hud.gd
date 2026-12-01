extends Control
## The controls drawn on the screen: the walking stick bottom left, the jump button and the interact button
## bottom right. It only draws and measures; scripts/main.gd sorts the touches.
## The interact button shows what it would do where he stands: a mug beside his mug (go home), a split walnut
## beside the nutcracker (crack it), his candy anywhere else (toss it). At the top is how many star cookies he has found
## of how many there are. When the cat has seen him a warning shows over its head, or at the edge of the screen on the
## side it is if it is out of view: amber while it stares, red once it gives chase. The picture closes to a circle and
## opens again when he goes back to his mug. Sizes follow the screen (a phone held upright first): nothing here is in fixed pixels.

var game: Node  # main.gd
var _bump := 0.0  # the cookie jumps when the count goes up
var _found := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unit() -> float:
	return minf(size.x, size.y) * 0.11


func _stick_centre() -> Vector2:
	return Vector2(_unit() * 2.0, size.y - _unit() * 2.2)


func _stick_reach() -> float:
	return _unit() * 1.25


func _buttons() -> Dictionary:
	var u := _unit()
	return {
		"jump": [Vector2(size.x - u * 1.7, size.y - u * 2.7), u * 0.95],
		"interact": [Vector2(size.x - u * 3.7, size.y - u * 1.5), u * 0.82],
	}


## The name of the button under a point, or "".
func button_at(at: Vector2) -> String:
	var all := _buttons()
	for nm: String in all:
		if at.distance_to(all[nm][0]) < all[nm][1] * 1.2:
			return nm
	return ""


func on_stick(at: Vector2) -> bool:
	return at.distance_to(_stick_centre()) < _stick_reach() * 2.0


## The stick's push for a touch at a point: x right, y up the screen, no longer than 1.
func stick_from(at: Vector2) -> Vector2:
	var v := (at - _stick_centre()) / _stick_reach()
	return Vector2(v.x, -v.y).limit_length(1.0)


## A five-pointed star with soft points.
func _star(at: Vector2, out: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 40:
		var a := TAU * i / 40.0
		points.append(at + Vector2(sin(a), -cos(a)) * out * (0.58 + 0.42 * pow(0.5 + 0.5 * cos(5.0 * a), 1.3)))
	return points


func _draw_count(u: float) -> void:
	if game.cookies.found > _found:
		_bump = 1.0
	_found = game.cookies.found
	_bump = maxf(_bump - get_process_delta_time() * 2.5, 0.0)
	var font := ThemeDB.fallback_font
	var tall := int(u * 0.62)
	var text := "%d/%d" % [game.cookies.found, game.cookies.total()]
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	var r := u * 0.42
	var left := size.x * 0.5 - (wide + r * 2.5) * 0.5
	var y := u * 0.95
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.15, 0.10, 0.10, 0.55)
	pill.set_corner_radius_all(int(u * 0.6))
	draw_style_box(pill, Rect2(left - u * 0.3, y - u * 0.58, wide + r * 2.5 + u * 0.6, u * 1.16))
	var at := Vector2(left + r, y)
	var grown := r * (1.0 + 0.7 * sin(_bump * PI))
	draw_colored_polygon(_star(at, grown), Color(0.72, 0.42, 0.18))
	var icing := _star(at, grown * 0.78)
	icing.append(icing[0])
	draw_polyline(icing, Color(0.99, 0.97, 0.92), u * 0.05, true)
	draw_circle(at, grown * 0.2, Color(0.88, 0.09, 0.10))
	draw_string(font, Vector2(left + r * 2.5, y + tall * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, Color(0.97, 0.96, 0.94))


func _draw_warning(u: float) -> void:
	var warn: float = game.cat.warn
	if warn <= 0.0:
		return
	var camera: Camera3D = game.get_viewport().get_camera_3d()
	var point: Vector3 = game.cat.above_head()
	var r := u * 0.62 * (1.0 + 0.12 * sin(Time.get_ticks_msec() * 0.018)) * warn
	var edge := Vector2(u * 0.9, u * 2.2)
	var inside := Rect2(edge, size - edge - Vector2(u * 0.9, u * 4.6))
	var at := camera.unproject_position(point)
	if camera.is_position_behind(point):
		# behind the camera: at the foot of the view, on its side
		var aside := camera.global_transform.basis.x.dot(point - camera.global_position)
		at = Vector2(size.x * 0.5 + signf(aside) * size.x, inside.end.y)
	at = at.clamp(inside.position, inside.end)
	var colour := Color(0.95, 0.62, 0.12, warn) if game.cat.doing == game.cat.Do.NOTICE else Color(0.86, 0.10, 0.12, warn)
	# a cat's head, with the mark on it
	for s: float in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([at + Vector2(s * r * 0.95, -r * 0.25), at + Vector2(s * r * 0.85, -r * 1.4), at + Vector2(s * r * 0.2, -r * 0.9)]), colour)
	draw_circle(at, r, colour)
	draw_arc(at, r, 0.0, TAU, 40, Color(1, 1, 1, 0.85 * warn), u * 0.05, true)
	draw_rect(Rect2(at.x - r * 0.13, at.y - r * 0.62, r * 0.26, r * 0.78), Color(1, 1, 1, warn))
	draw_circle(at + Vector2(0.0, r * 0.46), r * 0.17, Color(1, 1, 1, warn))


func _draw_curtain() -> void:
	var shut: float = game.curtain
	if shut <= 0.0:
		return
	var night := Color(0.05, 0.03, 0.04)
	if shut >= 1.0:
		draw_rect(Rect2(Vector2.ZERO, size), night)
		return
	var whole := size.length()
	var hole := whole * 0.55 * pow(1.0 - shut, 1.5)
	draw_arc(size * 0.5, hole + whole * 0.5, 0.0, TAU, 72, night, whole)


func _draw() -> void:
	if game == null:
		return
	var u := _unit()
	_draw_controls(u)
	_draw_count(u)
	_draw_warning(u)
	_draw_curtain()


func _draw_controls(u: float) -> void:
	var live: bool = game.can_act()
	var fade := 1.0 if live else 0.35
	var white := Color(0.97, 0.96, 0.94, fade)
	# the stick: a ring and a knob
	var c := _stick_centre()
	var reach := _stick_reach()
	draw_circle(c, reach, Color(1, 1, 1, 0.10 * fade))
	draw_arc(c, reach, 0.0, TAU, 48, Color(1, 1, 1, 0.55 * fade), u * 0.06, true)
	var push: Vector2 = game.stick
	draw_circle(c + Vector2(push.x, -push.y) * reach, reach * 0.42, Color(1, 1, 1, 0.75 * fade))
	# four small arrows on the ring say what it is for
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI / 2.0)
		var tip := c + d * reach * 0.86
		var side := d.orthogonal() * u * 0.13
		draw_colored_polygon(PackedVector2Array([tip, tip - d * u * 0.2 + side, tip - d * u * 0.2 - side]), Color(1, 1, 1, 0.5 * fade))

	var all := _buttons()
	# the jump button: a fat arrow up off a little ground line with dust at its foot
	var b: Vector2 = all["jump"][0]
	var r: float = all["jump"][1]
	draw_circle(b, r, Color(0.15, 0.10, 0.10, 0.55 * fade))
	draw_arc(b, r, 0.0, TAU, 48, Color(1, 1, 1, 0.7 * fade), u * 0.06, true)
	draw_colored_polygon(PackedVector2Array([b + Vector2(0, -r * 0.62), b + Vector2(-r * 0.46, -r * 0.08), b + Vector2(-r * 0.18, -r * 0.08),
		b + Vector2(-r * 0.18, r * 0.36), b + Vector2(r * 0.18, r * 0.36), b + Vector2(r * 0.18, -r * 0.08), b + Vector2(r * 0.46, -r * 0.08)]), white)
	for s: float in [-1.0, 1.0]:
		draw_circle(b + Vector2(s * r * 0.42, r * 0.48), r * 0.11, Color(1, 1, 1, 0.6 * fade))
		draw_circle(b + Vector2(s * r * 0.24, r * 0.56), r * 0.08, Color(1, 1, 1, 0.6 * fade))

	# the interact button: what he would do here
	b = all["interact"][0]
	r = all["interact"][1]
	draw_circle(b, r, Color(0.15, 0.10, 0.10, 0.55 * fade))
	draw_arc(b, r, 0.0, TAU, 48, Color(1, 1, 1, 0.7 * fade), u * 0.06, true)
	if String(game.what_interact()) == "crack":
		# a walnut, split
		var shell := Color(0.62, 0.42, 0.22, fade)
		draw_circle(b + Vector2(-r * 0.2, r * 0.05), r * 0.36, shell)
		draw_circle(b + Vector2(r * 0.2, r * 0.05), r * 0.36, shell)
		draw_line(b + Vector2(0, -r * 0.42), b + Vector2(-r * 0.08, -r * 0.1), white, r * 0.09)
		draw_line(b + Vector2(-r * 0.08, -r * 0.1), b + Vector2(r * 0.08, r * 0.15), white, r * 0.09)
		draw_line(b + Vector2(r * 0.08, r * 0.15), b + Vector2(0, r * 0.46), white, r * 0.09)
	elif String(game.what_interact()) == "home":
		# his mug
		var brown := Color(0.50, 0.30, 0.16, fade)
		draw_arc(b + Vector2(r * 0.34, r * 0.12), r * 0.22, -PI / 2.0, PI / 2.0, 16, brown, r * 0.11, true)
		draw_rect(Rect2(b.x - r * 0.42, b.y - r * 0.22, r * 0.76, r * 0.68), brown)
		draw_circle(b + Vector2(-r * 0.2, -r * 0.24), r * 0.2, white)
		draw_circle(b + Vector2(0.02 * r, -r * 0.32), r * 0.22, white)
		draw_circle(b + Vector2(r * 0.2, -r * 0.24), r * 0.18, white)
	else:
		# his candy
		var red := Color(0.86, 0.10, 0.12, fade)
		var w := r * 0.42
		var h := r * 0.30
		draw_set_transform(b, -0.35, Vector2.ONE)
		draw_rect(Rect2(-w, -h, w * 2.0, h * 2.0), red)
		for k in 3:
			var x0 := -w * 0.75 + k * w * 0.55
			draw_colored_polygon(PackedVector2Array([Vector2(x0, h), Vector2(x0 + w * 0.22, h), Vector2(x0 + w * 0.5, -h), Vector2(x0 + w * 0.28, -h)]), white)
		for s: float in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([Vector2(s * w, 0.0), Vector2(s * (w + r * 0.36), -h * 1.25), Vector2(s * (w + r * 0.36), h * 1.25)]), red)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
