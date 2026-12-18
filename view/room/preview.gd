extends Node3D
## Standalone room preview. Usage (windowed):
##   godot --path . res://view/room/preview.tscn --resolution 1920x1080 -- shot=out.png yaw=0 pitch=0 wait=1.5 react=hurt
const Room = preload("res://view/room.gd")
var room
var cam: Camera3D
var args := {}
var frames := 0
var time_wait := 2.0
var fps_log: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	room = Room.new()
	room.name = "Room"
	add_child(room)
	room.build()
	cam = Camera3D.new()
	cam.fov = Room.CAMERA_FOV
	cam.near = 0.1
	cam.far = 80.0
	add_child(cam)
	var yaw := deg_to_rad(float(args.get("yaw", "0")))
	var pitch := deg_to_rad(float(args.get("pitch", "0")))
	var base := Transform3D(Basis.IDENTITY, Room.CAMERA_POS).looking_at(Room.CAMERA_TARGET, Vector3.UP)
	cam.global_transform = Transform3D(base.basis * Basis.from_euler(Vector3(pitch, yaw, 0)), base.origin)
	cam.current = true
	time_wait = float(args.get("wait", "2.0"))
	if args.has("q") and room.has_method("set_quality"):
		room.set_quality(int(args["q"]))
	if args.has("proj"):
		for p in [Vector3(-2, 0, 0.72), Vector3(2, 0, 0.72), Vector3(-2, 0, -1.95), Vector3(2, 0, -1.95), Vector3(0, 0, -5.4)]:
			print("PROJ ", p, cam.unproject_position(p) * (2576.0 / 1920.0))
	var env: Environment = room.env_node.environment
	if args.has("nofog"):
		env.volumetric_fog_enabled = false
	if args.has("nossao"):
		env.ssao_enabled = false
	if args.has("noglow"):
		env.glow_enabled = false
	if args.has("noshadow"):
		room.get_node("KeyLight").shadow_enabled = false
	if args.has("novig"):
		pass
	if args.has("react"):
		room.react(args["react"])
	if args.has("opp"):
		room.set_opponent(args["opp"])
	if args.has("glow"):
		for l in 4:
			room.set_lane_glow(0, l, Color(1.0, 0.8, 0.3), 1.5)
		room.set_lane_glow(1, 1, Color(0.4, 1.0, 0.6), 2.0)
	if args.has("cam"):
		var v: PackedStringArray = args["cam"].split(",")
		cam.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
		cam.look_at(Vector3(float(v[3]), float(v[4]), float(v[5])))
		if args.has("fov"):
			cam.fov = float(args["fov"])
	if args.has("figs"):
		for l in 4:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.28
			cm.bottom_radius = 0.34
			cm.height = 0.9
			mi.mesh = cm
			mi.position = Vector3(Room.LANE_X[l], 0.45, Room.ROW_Z[0] if l % 2 == 0 else Room.ROW_Z[1])
			add_child(mi)
	if args.has("cards"):
		for row in [0, 1]:
			for l in 4:
				var q: PackedVector3Array = room.lane_quad(row, l)
				var arr := []
				arr.resize(Mesh.ARRAY_MAX)
				arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([q[0], q[1], q[2], q[0], q[2], q[3]])
				arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
				arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				var mi := MeshInstance3D.new()
				mi.mesh = am
				var mt := StandardMaterial3D.new()
				mt.albedo_color = Color(0.86, 0.78, 0.56)
				mt.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.material_override = mt
				mi.position = Vector3(0, 0.026, 0)
				add_child(mi)
		print("LANES ", room.lane_center(0, 1), room.lane_scale(0, 1), room.lane_center(1, 2), room.lane_scale(1, 2), room.queue_center(2))
	if args.has("title"):
		room.set_title_mode(true)
		cam.fov = Room.TITLE_CAMERA_FOV
		cam.global_transform = room.title_camera_transform(float(args["title"]))
	if args.has("wolf"):
		var g: PackedScene = load("res://assets/models/soi.glb")
		for spec in [[0, 1], [1, 2]]:
			var n: Node3D = g.instantiate()
			add_child(n)
			var bb := AABB()
			var first := true
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var a: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
				bb = a if first else bb.merge(a)
				first = false
			var sc := 0.9 / maxf(bb.size.x, bb.size.z)
			n.scale = Vector3.ONE * sc
			sc *= room.lane_scale(spec[0], spec[1])
			n.scale = Vector3.ONE * sc
			var lc: Vector3 = room.lane_center(spec[0], spec[1])
			n.position = Vector3(lc.x, -bb.position.y * sc + 0.03, lc.z) - Vector3((bb.position.x + bb.size.x * 0.5) * sc, 0, (bb.position.z + bb.size.z * 0.5) * sc)
	if args.has("table"):
		cam.global_position = Vector3(0, 7, 1)
		cam.look_at(Vector3(0, 0, -1))

func _process(delta: float) -> void:
	frames += 1
	if args.has("bench"):
		if frames == 1:
			Engine.max_fps = 0
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if frames > 120:
			fps_log.append(delta)
		if frames == 520:
			var s := 0.0
			for d in fps_log:
				s += d
			var ri := RenderingServer
			print("BENCH avg fps ", fps_log.size() / s, " avg ms ", s / fps_log.size() * 1000.0, " worst frame ms ", fps_log.max() * 1000.0,
				" prims ", ri.get_rendering_info(ri.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " calls ", ri.get_rendering_info(ri.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				" texMB ", ri.get_rendering_info(ri.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, " method ", RenderingServer.get_current_rendering_method(), " gpu ", RenderingServer.get_video_adapter_name())
			get_tree().quit()
		return
	fps_log.append(delta)
	if args.has("shot") and Time.get_ticks_msec() > time_wait * 1000.0 and frames > 30:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(args["shot"])
		var s := 0.0
		for d in fps_log.slice(maxi(0, fps_log.size() - 60)):
			s += d
		print("SHOT ", args["shot"], " avg fps last60: ", 60.0 / s)
		get_tree().quit()
