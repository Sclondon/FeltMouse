extends SceneTree
## Pictures of the game being played: cookies, the count, the cat asleep, its warning on the screen and off it, the chase,
## a catch, the dance and the closing picture. Silent, short:
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tests/game_shots.gd -- --out=<dir>

var main: Node
var cat: Node
var out := "shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	cat = main.cat
	cat.rest(1e9)
	await wait(0.6)
	await shot("pop")
	while main.act != main.Act.FREE:
		await process_frame
	await wait(1.0)
	await shot("start")
	await stand(Vector3(-0.6, -12.0, 12.6), 0.9)
	await shot("asleep")
	await stand(Vector3(3.0, -12.0, 21.0), 3.3)
	await shot("cookie")
	main.place(Vector3(3.2, -12.0, 21.6))
	await wait(0.22)
	await shot("found")
	await stand(Vector3(0.5, -12.0, 20.4), 0.0)
	put_cat(Vector2(-1.0, 11.5), 0.15)
	await until(cat.Do.NOTICE)
	await wait(0.6)
	await shot("notice")
	await until(cat.Do.CHASE)
	await wait(0.7)
	await shot("chase")
	await until(cat.Do.POUNCE)
	await wait(0.25)
	await shot("caught")
	await wait(0.65)
	await shot("closing")
	while main.act != main.Act.FREE:
		await process_frame
	await stand(Vector3(0.5, -12.0, 12.5), 0.0)
	put_cat(Vector2(2.4, 20.4), PI)
	await until(cat.Do.NOTICE)
	await wait(0.5)
	await shot("notice_behind")
	cat.rest(1e9)
	await stand(main.HOP_SPOT, 0.2)
	for at: Vector3 in main.cookies.left():
		main.cookies.look_for(at)
	await wait(1.15)
	await shot("dance")
	await wait(2.1)
	await shot("toss")
	print("DONE")
	quit()


func stand(at: Vector3, yaw: float) -> void:
	main.act = main.Act.FREE
	main.place(at)
	main.yaw = yaw
	main._snap = true
	await wait(1.0)


func put_cat(at: Vector2, heading: float) -> void:
	cat.position = Vector3(at.x, cat._floor, at.y)
	cat._heading = heading
	cat._sated = false
	cat._ignore = 0.0
	cat._lie = 0.0
	cat._strolls = 3
	cat._way.clear()
	cat._start(cat.Do.PAUSE)


func until(state: int) -> void:
	for i in 900:
		if cat.doing == state:
			return
		await process_frame
	print("NEVER ", cat.Do.keys()[state])


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(nm + ".png"))
	print("SHOT ", nm, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
