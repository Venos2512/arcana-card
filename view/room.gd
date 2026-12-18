extends Node3D
## Den of the T3-C painting built as a camera-projection relief matte: the approved painting is the texture of
## layered 3D meshes (far shell, root masses, side tables, charms, mushrooms, the shade in parts, candles) and of
## a freestanding plank table. Layer textures are cut/inpainted by tools/room/plate/*.py into assets/room/plate.
## Public API used by game_view.gd: build(), set_opponent(portrait), react(kind), get_node("DeckPile"),
## set_lane_glow(side, lane, color, strength), clear_lane_glow().

const PLATE_DIR := "res://assets/room/plate/"
const SH_PLATE = preload("res://view/room/plate.gdshader")
const SH_PLATE_OPAQUE = preload("res://view/room/plate_opaque.gdshader")
const MESH_DIR := "res://assets/room/"
const SH_INLAY = preload("res://view/room/inlay.gdshader")

# ---- layout (world, table top is y = 0). Lane constants are identical to game_view.gd.
const LANE_X := [-2.0, -0.675, 0.675, 2.0]
const ROW_Z := {0: 0.72, 1: -1.95}
const QUEUE_Z := -3.85
const TABLE_TOP_Y := 0.0
const TABLE_HALF_W := 3.9
const TABLE_Z_FAR := -6.17
const TABLE_Z_NEAR := 3.6

const CAMERA_POS := Vector3(0.0, 1.8, 4.5)
const CAMERA_TARGET := Vector3(0.0, 0.255, -0.255)
const CAMERA_FOV := 56.0
# Play camera (suggested for the battle view): a little higher and tilted down a bit more than the painting's camera, so the far row is
# taller on screen (1080p: far card 84 -> 105 px, near card 168 -> 192 px); the painting still holds and the shade stays visible from the antlers down.
# Higher than ~2.7 m the table geometry starts to separate from the painted table on the shell behind it.
const CAMERA_PLAY_POS := Vector3(0.0, 2.4, 4.6)       # 0.6 m higher, 4 degrees more pitch than the painting camera
const CAMERA_PLAY_TARGET := Vector3(0.0, 0.0, -1.34)
const CAMERA_PLAY_FOV := 56.0
const PLATE_W := 2720.0
const PLATE_H := 1530.0

const TEAL := Color(0.31, 0.88, 0.69)
const EYE_YELLOW := Color(0.78, 0.9, 0.2)
const LOOK_YAW_MAX := 14.0      # degrees; recommended look-around limits (the plate extension fades to dark beyond them)
const LOOK_PITCH_UP := 4.0
const LOOK_PITCH_DOWN := 5.0
const CARD_REF := Vector2(0.95, 1.425)   # legacy card size that lane_scale() is relative to
const EYES_PX := [Vector2(1332, 260), Vector2(1388, 259)]
const BONE_RECT := Rect2(1261, 203, 164, 226)

var plate_dir := PLATE_DIR
var candles: Array = []        # {flame, halo, light, base, phase, speed, size}
var env_node: WorldEnvironment
var time := 0.0
var eye_energy := 1.0
var eye_target := 1.0
var eye_squint := 0.0
var eye_color := TEAL
var eye_color_base := TEAL
var droop := 0.0
var hurt_kick := 0.0
var battle2 := false
var look_yaw := 0.0
var look_pitch := 0.0
var layers := {}               # name -> {node, meta, mat}
var sway: Array = []
var lane_mats := {}            # Vector2i(side, lane) -> ShaderMaterial
var lane_state := {}
var mush_layers: Array = []
var opp_eye_fills: Array = []
var opp_eye_glows: Array = []
var opp_lids: Array = []
var opp_bone: MeshInstance3D
var opp_light: OmniLight3D
var key_light: DirectionalLight3D
var fill_light: OmniLight3D
var mush_lights: Array = []
var em_all: Array = []         # {node, amount, kind}
var cpu_spores: CPUParticles3D
var quality := -1
var add_gain := 1.0            # additive sprites blend in sRGB space in the compatibility renderer (much weaker over dark paint): compensated here
var _flame_tex_cache: Texture2D
var _glow_tex_cache: Texture2D
var _glow_tex_add_cache: Texture2D
var _cb := {}

# ------------------------------------------------------------------ projection helpers

func _basis() -> Dictionary:
	if _cb.is_empty():
		var f := (CAMERA_TARGET - CAMERA_POS).normalized()
		var r := f.cross(Vector3.UP).normalized()
		var u := r.cross(f)
		_cb = {"f": f, "r": r, "u": u, "focal": (PLATE_H * 0.5) / tan(deg_to_rad(CAMERA_FOV * 0.5))}
	return _cb

func ray_px(px: float, py: float) -> Vector3:
	var b := _basis()
	var k: float = b["focal"]
	return (b["f"] + b["r"] * ((px - PLATE_W * 0.5) / k) + b["u"] * ((PLATE_H * 0.5 - py) / k))

func world_at(px: float, py: float, z: float) -> Vector3:
	## world point on the painting-camera ray through plate pixel (px, py) at depth plane world-z = z
	var d := ray_px(px, py)
	return CAMERA_POS + d * ((z - CAMERA_POS.z) / d.z)

func px_to_world_size(px: float, z: float) -> float:
	return px * (CAMERA_POS.z - z) / float(_basis()["focal"]) * 1.0

func _plate_mat(meta: Dictionary, tex: Texture2D, opaque := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_PLATE_OPAQUE if opaque else SH_PLATE
	var b := _basis()
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("rect", Vector4(meta["x0"], meta["y0"], meta["w"], meta["h"]))
	m.set_shader_parameter("cam_pos", CAMERA_POS)
	m.set_shader_parameter("cam_r", b["r"])
	m.set_shader_parameter("cam_u", b["u"])
	m.set_shader_parameter("cam_f", b["f"])
	m.set_shader_parameter("focal", b["focal"])
	return m

func _layer(name_: String, meta: Dictionary, parent: Node3D = null) -> Node3D:
	## meshes are baked offline (tools/room/bake_meshes.gd); layers without one (the bone mask) get a single flat quad
	var tex: Texture2D = load(plate_dir + meta["file"])
	var mesh: Mesh
	if meta.has("mesh"):
		mesh = load(MESH_DIR + String(meta["mesh"]))
	else:
		mesh = _flat_mesh(meta)
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	var mat := _plate_mat(meta, tex, bool(meta.get("opaque", false)))
	if name_.begins_with("far"):
		mat.set_shader_parameter("dark_edge", 1.0)
	mat.render_priority = clampi(int(round(float(meta["z"]) * 4.0)), -128, 127) if not bool(meta.get("opaque", false)) else 0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var holder := Node3D.new()
	holder.name = name_ + "_n"
	holder.add_child(mi)
	(parent if parent != null else self).add_child(holder)
	layers[name_] = {"node": holder, "meta": meta, "mat": mat, "mesh": mi}
	return holder

func _flat_mesh(meta: Dictionary) -> Mesh:
	var x0: float = meta["x0"]
	var y0: float = meta["y0"]
	var w: float = meta["w"]
	var h: float = meta["h"]
	var z: float = meta["z"]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([world_at(x0, y0, z), world_at(x0 + w, y0, z), world_at(x0, y0 + h, z), world_at(x0 + w, y0 + h, z)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _rot_about(n: Node3D, pivot: Vector3, euler: Vector3, scale := Vector3.ONE) -> void:
	var bs := Basis.from_euler(euler).scaled(scale)
	n.transform = Transform3D(bs, pivot - bs * pivot)

# ------------------------------------------------------------------ lanes follow the painted frames

var _frames := {}              # side -> Array of 4 quads (Array of Vector2 (x, z)); side 0 = near row, 1 = far row
const LANE_INSET := 0.035      # card margin inside the painted opening, metres

func _load_frames() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plate_dir + "frames.json"))
	for k in d:
		var arr := []
		for q in d[k]:
			var pts := []
			for p in q:
				pts.append(Vector2(p[0], p[1]))
			arr.append(pts)
		_frames[int(k)] = arr

func lane_quad(side: int, lane: int) -> PackedVector3Array:
	## 4 world points on the table (y = 0): far-left, far-right, near-right, near-left; the painted opening inset by LANE_INSET.
	var q: Array = _frames[side][lane]
	var c := Vector2.ZERO
	for p in q:
		c += p
	c /= 4.0
	var out := PackedVector3Array()
	for p in q:
		var v: Vector2 = p + (c - p).normalized() * LANE_INSET
		out.append(Vector3(v.x, 0.0, v.y))
	return out

func lane_center(side: int, lane: int) -> Vector3:
	var q := lane_quad(side, lane)
	return (q[0] + q[1] + q[2] + q[3]) * 0.25

func lane_size(side: int, lane: int) -> Vector2:
	## (mean width, mean length) of the inset opening in metres
	var q := lane_quad(side, lane)
	return Vector2((q[0].distance_to(q[1]) + q[3].distance_to(q[2])) * 0.5, (q[0].distance_to(q[3]) + q[1].distance_to(q[2])) * 0.5)

func lane_scale(side: int, lane: int) -> float:
	## figurine scale: 1.0 = what suited the legacy 0.95 x 1.425 card; smaller for narrower openings
	var sz := lane_size(side, lane)
	return clampf(minf(sz.x / CARD_REF.x, sz.y / CARD_REF.y) * 1.05, 0.4, 1.6)

func queue_center(lane: int) -> Vector3:
	## spot on the far table edge behind each far frame
	var c := lane_center(1, lane)
	return Vector3(c.x, 0.0, -5.6)

# ------------------------------------------------------------------ title screen preset

const TITLE_CAMERA_POS := Vector3(0.0, 1.95, 4.7)
const TITLE_CAMERA_TARGET := Vector3(0.0, 0.45, -0.3)
const TITLE_CAMERA_FOV := 54.0
const TITLE_LOGO_RECT := Rect2(0.22, 0.66, 0.56, 0.26)   # normalised screen rect over calm planks (no props, no motion)
var title_mode := false

func set_title_mode(on: bool) -> void:
	## calm shade, no reaction flares, slow camera drift via title_camera_transform(); logo goes in TITLE_LOGO_RECT
	title_mode = on
	if on:
		react("calm")

func title_camera_transform(t: float) -> Transform3D:
	## slow drift: +-0.3 m sideways, +-0.06 m up, +-0.8 degrees of yaw; period of minutes, never snaps
	var off := Vector3(sin(t * 0.09) * 0.3, sin(t * 0.063) * 0.06, sin(t * 0.05) * 0.1)
	var tg := TITLE_CAMERA_TARGET + Vector3(sin(t * 0.07) * 0.14, 0.0, 0.0)
	return Transform3D(Basis.IDENTITY, TITLE_CAMERA_POS + off).looking_at(tg, Vector3.UP)

# ------------------------------------------------------------------ build

func build() -> void:
	add_gain = 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 1.7
	_load_frames()
	_environment()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plate_dir + "layers.json"))
	for m in info["layers"]:
		_layer(String(m["name"]), m)
	_table()
	_inlays()
	_opponent_parts()
	_charms()
	_candles()
	var pile := Node3D.new()
	pile.name = "DeckPile"
	pile.position = Vector3(4.3, 0.0, 1.3)
	add_child(pile)
	_lights()
	_particles()
	set_opponent("portrait_1")
	set_quality(default_quality())

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.6, 0.6)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.0
	env.glow_bloom = 0.0
	env.glow_intensity = 0.8
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.5)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env_node = WorldEnvironment.new()
	env_node.name = "Env"
	env_node.environment = env
	add_child(env_node)

# ------------------------------------------------------------------ table

func _table() -> void:
	add_child(preload("res://assets/room/table.glb").instantiate())

func _inlays() -> void:
	for side in [0, 1]:
		for lane in 4:
			var q: Array = _frames[side][lane]
			var c := Vector2.ZERO
			var mn := Vector2(1e9, 1e9)
			var mx := Vector2(-1e9, -1e9)
			for p in q:
				c += p
				mn = mn.min(p)
				mx = mx.max(p)
			c /= 4.0
			var m := ShaderMaterial.new()
			m.shader = SH_INLAY
			for i in 4:
				var a: Vector2 = q[i]
				var b: Vector2 = q[(i + 1) % 4]
				var n := (b - a).orthogonal().normalized()
				if n.dot(a - c) < 0.0:
					n = -n
				m.set_shader_parameter("e%d" % i, Vector3(n.x, n.y, n.dot(a)))
			m.set_shader_parameter("glow_amount", 0.0)
			m.set_shader_parameter("add_gain", 1.0 + (add_gain - 1.0) * 0.4)
			var qm := PlaneMesh.new()
			qm.size = (mx - mn) + Vector2(0.6, 0.6)
			var mi := MeshInstance3D.new()
			mi.name = "inlay_%d_%d" % [side, lane]
			mi.mesh = qm
			mi.position = Vector3((mn.x + mx.x) * 0.5, 0.012, (mn.y + mx.y) * 0.5)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			lane_mats[Vector2i(side, lane)] = m

# ------------------------------------------------------------------ textures

func _flame_tex() -> Texture2D:
	if _flame_tex_cache:
		return _flame_tex_cache
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.97, 0.75, 1.0))
	g.add_point(0.4, Color(1.0, 0.86, 0.35, 0.9))
	g.set_color(g.get_point_count() - 1, Color(1.0, 0.72, 0.15, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.62)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 128
	gt.height = 256
	_flame_tex_cache = gt
	return gt

func _glow_tex(add := false) -> Texture2D:
	## add = true: texture for additive sprites; in the compatibility renderer blending happens in sRGB space, so the falloff is gamma-encoded to look the same
	if add and add_gain > 1.0:
		if _glow_tex_add_cache == null:
			var gc := Gradient.new()
			gc.offsets = PackedFloat32Array([0.0])
			gc.colors = PackedColorArray([Color(1, 1, 1, 1)])
			for o in [0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 0.94, 0.97, 0.99]:
				gc.add_point(o, Color(1, 1, 1, pow(1.0 - o, 0.45) * clampf((1.0 - o) / 0.3, 0.0, 1.0)))
			var gtc := GradientTexture2D.new()
			gtc.gradient = gc
			gtc.fill = GradientTexture2D.FILL_RADIAL
			gtc.fill_from = Vector2(0.5, 0.5)
			gtc.fill_to = Vector2(0.5, 0.0)
			gtc.width = 64
			gtc.height = 64
			_glow_tex_add_cache = gtc
		return _glow_tex_add_cache
	if _glow_tex_cache:
		return _glow_tex_cache
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 64
	gt.height = 64
	_glow_tex_cache = gt
	return gt

func _sprite(name_: String, parent: Node3D, px: Vector2, z: float, size_px: Vector2, tex: Texture2D, col: Color, add: bool, pivot_top := false) -> MeshInstance3D:
	var sz := Vector2(px_to_world_size(size_px.x, z), px_to_world_size(size_px.y, z))
	var qm := QuadMesh.new()
	qm.size = sz
	if pivot_top:
		qm.center_offset = Vector3(0, -sz.y * 0.5, 0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.albedo_color = col
	m.disable_receive_shadows = true
	m.no_depth_test = false
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = qm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = Vector3.ZERO
	mi.position = world_at(px.x, px.y - (0.0), z) - parent.global_position if parent.is_inside_tree() else world_at(px.x, px.y, z)
	return mi

# ------------------------------------------------------------------ opponent

func _opponent_parts() -> void:
	var head: Node3D = layers["opp_head"]["node"]
	var zh: float = float(layers["opp_head"]["meta"]["z"]) + 0.12
	for i in 2:
		var p: Vector2 = EYES_PX[i]
		var glow := _sprite("eye_glow%d" % i, head, p, zh + 0.4, Vector2(64, 44), _glow_tex(true), Color(1, 1, 1, 0), true)
		var fill := _sprite("eye_fill%d" % i, head, p, zh + 0.41, Vector2(50, 30), _glow_tex(), Color(EYE_YELLOW, 0.0), false)
		var lid := _sprite("eye_lid%d" % i, head, p + Vector2(0, -15), zh + 0.42, Vector2(48, 30), null, Color(0.03, 0.04, 0.05, 1.0), false, true)
		lid.scale = Vector3(1, 0.0, 1)
		lid.visible = false
		opp_eye_glows.append(glow)
		opp_eye_fills.append(fill)
		opp_lids.append(lid)
	# the cracked beaked bone mask of the second shade (cut from T3-A.png)
	var meta := {"file": "bone.png", "x0": BONE_RECT.position.x, "y0": BONE_RECT.position.y, "w": int(BONE_RECT.size.x), "h": int(BONE_RECT.size.y), "z": zh + 0.05, "amp": 0.04}
	_layer("bone", meta, head)
	opp_bone = layers["bone"]["mesh"]
	(layers["bone"]["mat"] as ShaderMaterial).set_shader_parameter("tint", Color(0.62, 0.68, 0.66, 1.0))
	layers["bone"]["node"].visible = false
	# teal light thrown by the eyes onto the table and cards
	opp_light = OmniLight3D.new()
	opp_light.name = "EyeLight"
	opp_light.light_color = TEAL
	opp_light.light_energy = 0.0
	opp_light.omni_range = 7.0
	opp_light.position = world_at(1352, 300, zh) + Vector3(0, -0.3, 0.8)
	opp_light.light_cull_mask = 1
	add_child(opp_light)

func set_opponent(portrait: String) -> void:
	battle2 = portrait.ends_with("2")
	eye_color_base = EYE_YELLOW if battle2 else TEAL
	eye_color = eye_color_base
	if layers.has("bone"):
		layers["bone"]["node"].visible = battle2
	if opp_light:
		opp_light.light_color = eye_color_base

func react(kind: String) -> void:
	match kind:
		"hurt":
			eye_energy = 5.0
			hurt_kick = 1.0
			eye_squint = 0.2
		"angry":
			eye_energy = 3.2
			eye_squint = 0.55
			eye_color = eye_color_base.lerp(Color(1.0, 0.45, 0.25), 0.6)
		"arrive":
			eye_energy = 2.4
			eye_squint = 0.0
			eye_color = eye_color_base
		"lose":
			eye_target = 0.0
			eye_energy = 1.0
			droop = 1.0
		_:
			eye_target = 1.0
			eye_color = eye_color_base
			eye_squint = 0.0
			droop = 0.0

func set_lane_glow(side: int, lane: int, color: Color, strength: float) -> void:
	## strength 0 returns the lane to its resting inlay; 1 is a clear glow (HDR, blooms).
	var k := Vector2i(side, lane)
	if strength <= 0.01:
		lane_state.erase(k)
	else:
		lane_state[k] = {"color": color, "strength": 0.14 + strength * 1.6}

func clear_lane_glow() -> void:
	lane_state.clear()

# ------------------------------------------------------------------ charms / candles

func _charms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for nm in ["ankh", "dream", "maskR"]:
		var l: Dictionary = layers[nm]
		var m: Dictionary = l["meta"]
		var pivot := world_at(float(m["x0"]) + float(m["w"]) * 0.5, float(m["y0"]) + 3.0, float(m["z"]))
		sway.append({"node": l["node"], "pivot": pivot, "phase": rng.randf() * 6.0, "amp": 0.035 if nm != "maskR" else 0.05, "speed": rng.randf_range(0.7, 1.1)})
	mush_layers = [layers["mushL"], layers["mushR"]]

func _candles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var defs := [
		{"px": Vector2(915, 392), "layer": "sideL", "size": 0.9, "light": false},
		{"px": Vector2(958, 352), "layer": "sideL", "size": 1.0, "light": true},
		{"px": Vector2(1730, 342), "layer": "sideR", "size": 0.9, "light": false},
		{"px": Vector2(1770, 357), "layer": "sideR", "size": 1.0, "light": true},
		{"px": Vector2(2020, 428), "layer": "candleB", "size": 1.9, "light": true},
		{"px": Vector2(2105, 512), "layer": "candleS", "size": 1.4, "light": true},
	]
	for d in defs:
		var l: Dictionary = layers[d["layer"]]
		var z: float = float(l["meta"]["z"]) + 0.1
		var holder: Node3D = l["node"]
		var sz: float = d["size"]
		var flame := _sprite("flame", holder, d["px"], z, Vector2(18, 38) * sz, _flame_tex(), Color(1.2, 1.05, 0.6, 0.4), true)
		flame.position.y += px_to_world_size(10.0 * sz, z)
		var halo := _sprite("halo", holder, d["px"], z, Vector2(150, 150) * sz, _glow_tex(true), Color(1.0, 0.82, 0.38, 0.0), true)
		var li: OmniLight3D = null
		if d["light"]:
			li = OmniLight3D.new()
			li.light_color = Color(1.0, 0.8, 0.45)
			li.light_energy = 0.35 * sz
			li.omni_range = 4.2
			li.omni_attenuation = 1.6
			li.position = world_at(d["px"].x, d["px"].y, z) + Vector3(0, 0.15, 0.5)
			add_child(li)
		candles.append({"flame": flame, "halo": halo, "light": li, "base": li.light_energy if li else 0.0, "phase": rng.randf() * 10.0, "speed": rng.randf_range(0.8, 1.5), "size": sz, "pos": world_at(d["px"].x, d["px"].y, z)})

# ------------------------------------------------------------------ lights

func _lights() -> void:
	# warm key from above-front: shadow caster (figurines and cards throw shadows on the painted planks)
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color(1.0, 0.88, 0.7)
	key_light.light_energy = 1.1
	key_light.rotation_degrees = Vector3(-38, -32, 0)
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.03
	key_light.shadow_normal_bias = 1.0
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 12.0
	key_light.light_cull_mask = 1 | 2
	add_child(key_light)
	var fill := OmniLight3D.new()
	fill.name = "FillLight"
	fill.light_color = Color(1.0, 0.8, 0.6)
	fill.light_energy = 0.45
	fill.omni_range = 14.0
	fill.position = Vector3(0, 4.0, 1.5)
	fill.light_cull_mask = 1
	add_child(fill)
	fill_light = fill
	# teal light from the two mushroom clusters onto the cards
	for p in [Vector2(380, 380), Vector2(2385, 460)]:
		var li := OmniLight3D.new()
		li.light_color = TEAL
		li.light_energy = 0.7
		li.omni_range = 6.0
		li.position = world_at(p.x, p.y, -6.0) + Vector3(0, 0.0, 2.0)
		li.light_cull_mask = 1
		add_child(li)
		mush_lights.append(li)

func _particle_mat(col: Color, tex: Texture2D, add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.albedo_texture = tex
	m.disable_receive_shadows = true
	return m

func _emitter(name_: String, amount: int, life: float, box: Vector3, pos: Vector3, vel_min: float, vel_max: float, dir: Vector3, size: float, col: Color, ramp: Gradient, add: bool, grav: Vector3, turb: float) -> GPUParticles3D:
	var em := GPUParticles3D.new()
	em.name = name_
	em.amount = amount
	em.lifetime = life
	em.preprocess = life
	em.visibility_aabb = AABB(pos - box - Vector3(2, 2, 2), box * 2.0 + Vector3(4, 8, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = dir
	pm.spread = 35.0
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = grav
	pm.turbulence_enabled = turb > 0.0
	pm.turbulence_noise_strength = turb
	pm.turbulence_noise_scale = 1.4
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	em.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _particle_mat(col, _glow_tex(add), add)
	em.draw_pass_1 = q
	em.position = pos
	add_child(em)
	em_all.append({"node": em, "amount": amount, "kind": name_})
	return em

func _ramp(c0: Color, c1: Color, mid_alpha: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(c0.r, c0.g, c0.b, 0.0))
	g.add_point(0.25, Color(c0.r, c0.g, c0.b, mid_alpha))
	g.set_color(g.get_point_count() - 1, Color(c1.r, c1.g, c1.b, 0.0))
	return g

func _particles() -> void:
	# teal spores drifting up across the room and around the mushrooms
	_emitter("Spores", 55, 12.0, Vector3(8.5, 3.0, 5.5), Vector3(0, 2.0, -3.5), 0.03, 0.12, Vector3(0, 1, 0), 0.055, Color(0.4, 1.1, 0.9, 1.0), _ramp(TEAL, TEAL, 0.7), true, Vector3(0, 0.01, 0), 0.25)
	for p in [Vector2(380, 380), Vector2(2385, 460)]:
		var wp := world_at(p.x, p.y, -6.0)
		_emitter("SporesM", 20, 7.0, Vector3(0.9, 0.5, 0.6), wp, 0.1, 0.3, Vector3(0, 1, 0), 0.07, Color(0.6, 1.8, 1.4, 1.0), _ramp(TEAL, TEAL, 1.0), true, Vector3(0, 0.02, 0), 0.4)
	_emitter("Mist", 16, 16.0, Vector3(8.0, 0.4, 4.0), Vector3(0, 0.5, -6.0), 0.02, 0.08, Vector3(1, 0.1, 0), 5.5, Color(0.35, 0.28, 0.55, 0.5), _ramp(Color(0.4, 0.3, 0.65), Color(0.4, 0.3, 0.65), 0.12), false, Vector3.ZERO, 0.1)
	for c in candles:
		if c["light"] != null:
			var em := _emitter("Embers", 12, 3.5, Vector3(0.04, 0.02, 0.04), c["pos"] + Vector3(0, 0.2, 0.1), 0.25, 0.6, Vector3(0, 1, 0), 0.03, Color(2.0, 1.2, 0.5, 1.0), _ramp(Color(1.0, 0.7, 0.3), Color(1.0, 0.25, 0.0), 1.0), true, Vector3(0, 0.05, 0), 0.5)

# ------------------------------------------------------------------ quality

func default_quality() -> int:
	## web / mobile / compatibility renderer -> 0; everything else -> 2
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return 0
	return 2 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0

func has_dynamic_shadows() -> bool:
	## false at quality 0: the engine should draw blob shadows under figurines / cards instead
	return quality >= 1

func set_quality(level: int) -> void:
	## 0 web / iPad: no dynamic shadow, no shadow-catcher pass, no glow pass, 2 lights, 15 CPU spores, no mist/embers, no MSAA.
	## 1: key-light shadow (small map), glow, 4 lights, GPU particles reduced.  2: everything.
	## The painting itself (layers and halo sprites) is identical at every level.
	level = clampi(level, 0, 2)
	if level == quality:
		return
	quality = level
	var env: Environment = env_node.environment
	env.glow_enabled = level >= 1
	key_light.shadow_enabled = level >= 1
	if level >= 1:
		RenderingServer.directional_shadow_atlas_set_size(2048 if level == 1 else 4096, true)
	if fill_light:
		fill_light.visible = true
	for li in mush_lights:
		li.visible = level >= 2
	if opp_light:
		opp_light.visible = level >= 1
	var big := 0
	for c in candles:
		if c["light"] != null:
			big += 1
			c["light"].visible = level >= 2 or (level == 1 and big >= 3)
	for e in em_all:
		var n: GPUParticles3D = e["node"]
		var on := true
		var amt: int = e["amount"]
		match String(e["kind"]):
			"Spores":
				on = level >= 1
				amt = 28 if level == 1 else 55
			"SporesM":
				on = level >= 1
				amt = 10 if level == 1 else 20
			"Mist":
				on = level >= 2
			"Embers":
				on = level >= 1
				amt = 6 if level == 1 else 12
		n.emitting = on
		n.visible = on
		if on and n.amount != amt:
			n.amount = amt
	if level == 0:
		_make_cpu_spores()
	if cpu_spores:
		cpu_spores.visible = level == 0
		cpu_spores.emitting = level == 0
	if is_inside_tree():
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if level == 0 else Viewport.MSAA_2X

func _make_cpu_spores() -> void:
	if cpu_spores:
		return
	var p := CPUParticles3D.new()
	p.name = "SporesCPU"
	p.amount = 15
	p.lifetime = 12.0
	p.preprocess = 12.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(8.5, 3.0, 5.5)
	p.direction = Vector3(0, 1, 0)
	p.spread = 35.0
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.12
	p.gravity = Vector3(0, 0.01, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color_ramp = _ramp(TEAL, TEAL, 0.7)
	var q := QuadMesh.new()
	q.size = Vector2(0.055, 0.055)
	q.material = _particle_mat(Color(0.4, 1.1, 0.9, 1.0), _glow_tex(true), true)
	p.mesh = q
	p.position = Vector3(0, 2.0, -3.5)
	p.visibility_aabb = AABB(Vector3(-12, -6, -10), Vector3(24, 12, 20))
	add_child(p)
	cpu_spores = p

# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	time += delta
	for c in candles:
		var f: float = 0.85 + 0.15 * sin(time * 9.0 * c["speed"] + c["phase"]) + 0.1 * sin(time * 23.0 + c["phase"] * 3.0) + 0.05 * sin(time * 41.0 + c["phase"])
		if c["light"] != null:
			c["light"].light_energy = c["base"] * f
		var fl: MeshInstance3D = c["flame"]
		fl.scale = Vector3(0.92 + 0.1 * f, 0.85 + 0.35 * (f - 0.7), 1.0)
		(fl.material_override as StandardMaterial3D).albedo_color.a = (0.2 + 0.25 * f) * (1.0 if add_gain <= 1.0 else 0.7)
		var h: MeshInstance3D = c["halo"]
		(h.material_override as StandardMaterial3D).albedo_color.a = (0.05 + 0.07 * f) * add_gain
	var i := 0
	for l in mush_layers:
		(l["mat"] as ShaderMaterial).set_shader_parameter("bright", 1.0 + 0.12 * (0.5 + 0.5 * sin(time * 1.3 + i * 1.9)))
		i += 1
	for s in sway:
		var t: float = time * s["speed"] + s["phase"]
		_rot_about(s["node"], s["pivot"], Vector3(sin(t * 0.8) * s["amp"] * 0.4, sin(t * 0.6) * s["amp"] * 0.5, sin(t) * s["amp"]))
	_opponent(delta)
	for k in lane_mats:
		var st = lane_state.get(k, null)
		var m: ShaderMaterial = lane_mats[k]
		var target := 0.16 if (k.x == 0 and k.y != 2) else 0.0   # near frames 1, 2, 4 lack the painted green inlay
		var col := Color(0.55, 0.8, 0.3)
		if st != null:
			target = st["strength"] * (0.85 + 0.15 * sin(time * 3.0 + k.x * 2 + k.y))
			col = st["color"]
		var cur: float = m.get_shader_parameter("glow_amount")
		m.set_shader_parameter("glow_amount", lerpf(cur, target, minf(1.0, delta * 10.0)))
		m.set_shader_parameter("glow_color", col)

func _opponent(delta: float) -> void:
	eye_energy = lerpf(eye_energy, eye_target, minf(1.0, delta * 1.6))
	eye_squint = lerpf(eye_squint, 0.0 if droop < 0.5 else 0.3, minf(1.0, delta * 1.2))
	if eye_target > 0.0:
		eye_color = eye_color.lerp(eye_color_base, minf(1.0, delta * 0.7))
	hurt_kick = lerpf(hurt_kick, 0.0, minf(1.0, delta * 5.0))
	if title_mode:
		eye_energy = minf(eye_energy, 1.0)
		hurt_kick = 0.0
	var pulse := 0.8 + 0.2 * sin(time * 2.1)
	var alive := eye_target > 0.0
	var lid_amt := clampf(eye_squint + (0.0 if alive else 0.8), 0.0, 1.0)
	var glow_a := clampf((eye_energy - 1.0) * 0.1, 0.0, 0.5) if alive else 0.0
	for k in opp_eye_glows.size():
		(opp_eye_glows[k].material_override as StandardMaterial3D).albedo_color = Color(eye_color.r * 1.4, eye_color.g * 1.4, eye_color.b * 1.4, glow_a)
		var fm: StandardMaterial3D = opp_eye_fills[k].material_override
		fm.albedo_color = Color(eye_color.r * 1.15, eye_color.g * 1.15, eye_color.b * 1.0, (0.95 if battle2 else clampf((eye_energy - 1.0) * 0.08, 0.0, 0.3)) if alive else 0.0)
		opp_lids[k].visible = lid_amt > 0.02
		opp_lids[k].scale = Vector3(1, lid_amt, 1)
	if opp_light:
		opp_light.light_energy = (0.15 + 0.35 * eye_energy * pulse) if alive else 0.0
	var br := sin(time * 1.15)
	var torso: Node3D = layers["opp_torso"]["node"]
	var head: Node3D = layers["opp_head"]["node"]
	var zt: float = layers["opp_torso"]["meta"]["z"]
	var pb := world_at(1360, 560, zt)
	var bs := Basis.IDENTITY.scaled(Vector3(1.0 + br * 0.005, 1.0 + br * 0.012, 1.0 + br * 0.005))
	var off := Vector3(0, -droop * 0.18, hurt_kick * -0.08)
	var ttf := Transform3D(bs, pb - bs * pb + off)
	torso.transform = ttf
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var ty := 0.0
	var tp := 0.0
	var neck := world_at(1335, 340, float(layers["opp_head"]["meta"]["z"]))
	if cam != null:
		var d: Vector3 = cam.global_position - neck
		ty = clampf(atan2(d.x, d.z) * 0.8, -0.3, 0.3)
		tp = clampf(-atan2(d.y - 1.2, Vector2(d.x, d.z).length()) * 0.2, -0.1, 0.15)
	look_yaw = lerpf(look_yaw, ty, minf(1.0, delta * 2.0))
	look_pitch = lerpf(look_pitch, tp, minf(1.0, delta * 2.0))
	var e := Vector3(look_pitch + droop * 0.3 + br * 0.006 + hurt_kick * -0.1, look_yaw + sin(time * 0.37) * 0.03, sin(time * 0.5) * 0.015 + (0.05 if eye_squint > 0.4 else 0.0) - look_yaw * 0.1)
	var hb := Basis.from_euler(e)
	head.transform = ttf * Transform3D(hb, neck - hb * neck)
