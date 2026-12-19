extends Node3D
## Arena: "Restauracja Pod Złotym Bąkiem" – elegancka restauracja z fizycznymi rekwizytami.

const L_WORLD := 1
const L_PROPS := 2
const L_FIGHTERS := 4
const L_RAGDOLL := 8

const ROOM_W := 22.0   # x
const ROOM_D := 16.0   # z
const ROOM_H := 5.2

var props: Array[RigidBody3D] = []
var spawn_points := [Vector3(-3.2, 0.1, 0.6), Vector3(3.2, 0.1, -0.6)]
var fight_half := Vector2(9.5, 6.5)
var lights: Array[Light3D] = []
var _mats := {}
var _model_cache := {}

var kind := "restaurant"
const ArenaToilet := preload("res://scripts/arena_toilet.gd")
const ArenaMarket := preload("res://scripts/arena_market.gd")
var _flicker: Array = []

func _ready() -> void:
	match kind:
		"toilet":
			_build_environment(Color(0.55, 0.65, 0.7), Color(0.25, 0.3, 0.32), 0.45, 0.004)
			ArenaToilet.build(self)
		"market":
			_build_environment(Color(0.8, 0.82, 0.85), Color(0.45, 0.45, 0.42), 0.55, 0.002)
			ArenaMarket.build(self)
		_:
			_build_environment()
			_build_room()
			_build_lighting()
			_build_furniture()
	# solid ceiling so nobody gets launched out of the room
	var ceil_h := {"toilet": 3.6, "market": 5.0}.get(kind, ROOM_H) as float
	var cb := StaticBody3D.new()
	cb.collision_layer = L_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(ROOM_W + 2, 1.0, ROOM_D + 2)
	cs.shape = sh
	cb.position = Vector3(0, ceil_h + 0.5, 0)
	cb.add_child(cs)
	add_child(cb)

func _process(_d: float) -> void:
	for f in _flicker:
		var l: Light3D = f[0]
		var base: float = f[1]
		var on := randf() > 0.06 or fmod(Time.get_ticks_msec() * 0.001, 4.0) < 3.0
		l.light_energy = base if on else base * 0.15
		if f.size() > 2:
			(f[2] as StandardMaterial3D).emission_energy_multiplier = 3.0 if on else 0.3

# ---------------------------------------------------------------- materials
func tex(path: String) -> Texture2D:
	return load("res://textures/" + path) as Texture2D

func mat(name: String) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	match name:
		"marble":
			m.albedo_texture = tex("marble_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("marble_normal.png")
			m.normal_scale = 0.6
			m.roughness_texture = tex("marble_orm.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.roughness = 1.0
			m.metallic_specular = 0.7
			m.uv1_scale = Vector3(ROOM_W / 2.4, ROOM_D / 2.4, 1)
		"wall":
			m.albedo_texture = tex("wall_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("wall_normal.png")
			m.roughness_texture = tex("wall_orm.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.uv1_scale = Vector3(6, 1.6, 1)
		"wood":
			m.albedo_texture = tex("hardwood2_diffuse.jpg")
			m.albedo_color = Color(0.62, 0.42, 0.3)
			m.normal_enabled = true
			m.normal_texture = tex("hardwood2_normal.png")
			m.normal_scale = 0.8
			m.roughness_texture = tex("hardwood2_roughness.jpg")
			m.roughness = 0.75
			m.uv1_scale = Vector3(4, 1, 1)
		"wood_table":
			m.albedo_texture = tex("hardwood2_diffuse.jpg")
			m.albedo_color = Color(0.5, 0.32, 0.22)
			m.normal_enabled = true
			m.normal_texture = tex("hardwood2_normal.png")
			m.roughness_texture = tex("hardwood2_roughness.jpg")
			m.roughness = 0.55
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.6, 0.6, 0.6)
		"wood_dark":
			m.albedo_texture = tex("hardwood2_diffuse.jpg")
			m.albedo_color = Color(0.32, 0.2, 0.14)
			m.normal_enabled = true
			m.normal_texture = tex("hardwood2_normal.png")
			m.roughness_texture = tex("hardwood2_roughness.jpg")
			m.roughness = 0.5
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
		"linen":
			m.albedo_texture = tex("linen_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("linen_normal.png")
			m.normal_scale = 0.7
			m.roughness = 0.92
			m.uv1_scale = Vector3(3, 2, 1)
		"brick":
			m.albedo_texture = tex("brick_diffuse.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("brick_normal.png")
			m.roughness = 0.9
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		"concrete":
			m.albedo_texture = tex("concrete_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("concrete_normal.png")
			m.roughness = 0.85
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.3, 0.3, 0.3)
		"marble_white":
			m.albedo_texture = tex("marble_white_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("marble_normal.png")
			m.normal_scale = 0.2
			m.roughness = 0.18
			m.uv1_scale = Vector3(1, 3, 1)
		"tile_wall":
			m.albedo_texture = tex("tile_wall_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("tile_wall_normal.png")
			m.roughness_texture = tex("tile_wall_orm.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.metallic_specular = 0.8
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.75, 0.75, 0.75)
		"tile_floor":
			m.albedo_texture = tex("tile_floor_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("tile_floor_normal.png")
			m.roughness_texture = tex("tile_floor_orm.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.uv1_scale = Vector3(ROOM_W / 1.6, ROOM_D / 1.6, 1)
		"vinyl":
			m.albedo_texture = tex("vinyl_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("vinyl_normal.png")
			m.roughness = 0.25
			m.metallic_specular = 0.6
			m.uv1_scale = Vector3(ROOM_W / 1.2, ROOM_D / 1.2, 1)
		"paint_white":
			m.albedo_color = Color(0.9, 0.9, 0.88)
			m.normal_enabled = true
			m.normal_texture = tex("concrete_normal.png")
			m.normal_scale = 0.25
			m.roughness = 0.85
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.3, 0.3, 0.3)
		"laminate":
			m.albedo_color = Color(0.42, 0.55, 0.62)
			m.roughness = 0.4
			m.normal_enabled = true
			m.normal_texture = tex("concrete_normal.png")
			m.normal_scale = 0.15
			m.uv1_triplanar = true
		"steel":
			m.albedo_color = Color(0.75, 0.76, 0.78)
			m.metallic = 1.0
			m.roughness = 0.32
			m.normal_enabled = true
			m.normal_texture = tex("brushed_normal.png")
			m.normal_scale = 0.4
			m.uv1_triplanar = true
		"steel_dark":
			m.albedo_color = Color(0.3, 0.32, 0.35)
			m.metallic = 0.9
			m.roughness = 0.45
		"mirror":
			m.albedo_color = Color(0.85, 0.9, 0.92)
			m.metallic = 1.0
			m.roughness = 0.04
		"yellow_plastic":
			m.albedo_color = Color(1.0, 0.78, 0.05)
			m.roughness = 0.35
		"red_plastic":
			m.albedo_color = Color(0.8, 0.08, 0.06)
			m.roughness = 0.3
		"blue_plastic":
			m.albedo_color = Color(0.1, 0.3, 0.8)
			m.roughness = 0.35
		"paper":
			m.albedo_color = Color(0.97, 0.97, 0.95)
			m.roughness = 0.95
			m.normal_enabled = true
			m.normal_texture = tex("linen_normal.png")
			m.normal_scale = 0.4
		"cardboard":
			m.albedo_color = Color(0.68, 0.5, 0.3)
			m.roughness = 0.9
			m.normal_enabled = true
			m.normal_texture = tex("concrete_normal.png")
			m.normal_scale = 0.3
			m.uv1_triplanar = true
		"labels":
			m.albedo_texture = tex("labels_atlas.jpg")
			m.roughness = 0.45
		"melon":
			m.albedo_texture = tex("melon_albedo.jpg")
			m.roughness = 0.4
		"lamp_cool":
			m.albedo_color = Color(0.9, 0.95, 1.0)
			m.emission_enabled = true
			m.emission = Color(0.85, 0.93, 1.0)
			m.emission_energy_multiplier = 3.0
		"rubber_black":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.roughness = 0.7
		"wood_light":
			m.albedo_texture = tex("hardwood2_diffuse.jpg")
			m.albedo_color = Color(0.95, 0.85, 0.7)
			m.normal_enabled = true
			m.normal_texture = tex("hardwood2_normal.png")
			m.roughness = 0.7
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.7, 0.7, 0.7)
		"gold":
			m.albedo_color = Color(1.0, 0.78, 0.38)
			m.metallic = 1.0
			m.roughness = 0.28
		"brass_dark":
			m.albedo_color = Color(0.55, 0.42, 0.22)
			m.metallic = 1.0
			m.roughness = 0.4
		"chrome":
			m.albedo_color = Color(0.9, 0.9, 0.92)
			m.metallic = 1.0
			m.roughness = 0.12
		"ceramic":
			m.albedo_color = Color(0.96, 0.95, 0.92)
			m.roughness = 0.12
			m.metallic_specular = 0.8
		"glass":
			m.albedo_color = Color(0.85, 0.95, 1.0, 0.22)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.03
			m.metallic_specular = 1.0
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"wine":
			m.albedo_color = Color(0.12, 0.25, 0.12, 0.85)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic_specular = 1.0
		"wax":
			m.albedo_color = Color(0.97, 0.94, 0.86)
			m.roughness = 0.55
		"flame":
			m.albedo_color = Color(1.0, 0.75, 0.35)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.6, 0.2)
			m.emission_energy_multiplier = 6.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"velvet_red":
			m.albedo_color = Color(0.45, 0.05, 0.08)
			m.roughness = 0.85
			m.rim_enabled = true
			m.rim = 0.6
			m.rim_tint = 0.7
		"carpet":
			m.albedo_texture = tex("carpet_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = tex("carpet_normal.png")
			m.normal_scale = 0.8
			m.roughness = 1.0
			m.metallic_specular = 0.2
			m.uv1_scale = Vector3(1, 1, 1)
		"ceiling":
			m.albedo_color = Color(0.93, 0.9, 0.84)
			m.normal_enabled = true
			m.normal_texture = tex("concrete_normal.png")
			m.normal_scale = 0.3
			m.roughness = 0.9
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.25, 0.25, 0.25)
		"painting_frame":
			m.albedo_color = Color(0.85, 0.62, 0.25)
			m.metallic = 1.0
			m.roughness = 0.35
		"lamp_glow":
			m.albedo_color = Color(1, 0.85, 0.6)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.8, 0.55)
			m.emission_energy_multiplier = 4.0
		"bread":
			m.albedo_color = Color(0.78, 0.5, 0.22)
			m.roughness = 0.8
			m.normal_enabled = true
			m.normal_texture = tex("concrete_normal.png")
			m.uv1_triplanar = true
		"food_red":
			m.albedo_color = Color(0.75, 0.15, 0.08)
			m.roughness = 0.35
		"leaf":
			m.albedo_color = Color(0.2, 0.42, 0.15)
			m.roughness = 0.6
	_mats[name] = m
	return m

# ---------------------------------------------------------------- environment
func _build_environment(horizon := Color(0.9, 0.6, 0.35), top := Color(0.18, 0.12, 0.08), amb := 0.35, fog := 0.008) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = top
	psky.sky_horizon_color = horizon
	psky.ground_horizon_color = Color(0.5, 0.3, 0.2)
	psky.ground_bottom_color = Color(0.12, 0.06, 0.05)
	psky.sky_energy_multiplier = 0.9
	psky.ground_energy_multiplier = 0.6
	psky.sun_angle_max = 0.0
	sky.sky_material = psky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.015, 0.012)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = amb
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.35, 0.25, 0.18)
	env.fog_density = fog
	if kind != "restaurant":
		env.fog_light_color = horizon * 0.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08
	we.environment = env
	add_child(we)

# ---------------------------------------------------------------- room
func _static_box(size: Vector3, pos: Vector3, material: Material, rot_y := 0.0, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if pos.y > ROOM_H - 1.0 or size.y > ROOM_H - 0.5:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation.y = rot_y
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = L_WORLD
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	add_child(mi)
	return mi

func _plane(size: Vector2, pos: Vector3, rot: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _build_room() -> void:
	# floor
	var floor_mi := _plane(Vector2(ROOM_W, ROOM_D), Vector3.ZERO, Vector3.ZERO, mat("marble"))
	var fb := StaticBody3D.new()
	fb.collision_layer = L_WORLD
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(ROOM_W + 4, 1, ROOM_D + 4)
	fcs.shape = fsh
	fcs.position.y = -0.5
	fb.add_child(fcs)
	floor_mi.add_child(fb)
	# carpet runner under the fight centre
	var carpet := _plane(Vector2(14, 3.2), Vector3(0, 0.006, 0), Vector3.ZERO, mat("carpet"))
	carpet.name = "Carpet"
	var gold_trim := mat("gold")
	for s in [-1, 1]:
		_static_box(Vector3(14, 0.012, 0.08), Vector3(0, 0.01, s * 1.6), gold_trim, 0, false)
	# ceiling
	_plane(Vector2(ROOM_W, ROOM_D), Vector3(0, ROOM_H, 0), Vector3(PI, 0, 0), mat("ceiling"))
	# coffered beams
	for i in range(-4, 5):
		_static_box(Vector3(0.35, 0.4, ROOM_D), Vector3(i * 2.6, ROOM_H - 0.2, 0), mat("wood_dark"), 0, false)
	for j in range(-2, 3):
		_static_box(Vector3(ROOM_W, 0.32, 0.3), Vector3(0, ROOM_H - 0.16, j * 3.2), mat("wood_dark"), 0, false)
	# walls: upper damask, lower wainscot, gold rail, skirting
	var hw := ROOM_W / 2.0
	var hd := ROOM_D / 2.0
	var walls := [
		[Vector3(0, 0, -hd), 0.0, ROOM_W],
		[Vector3(0, 0, hd), PI, ROOM_W],
		[Vector3(-hw, 0, 0), PI / 2, ROOM_D],
		[Vector3(hw, 0, 0), -PI / 2, ROOM_D],
	]
	for w in walls:
		var p: Vector3 = w[0]
		var ry: float = w[1]
		var length: float = w[2]
		var inward := Vector3(0, 0, 1).rotated(Vector3.UP, ry)
		_static_box(Vector3(length, ROOM_H, 0.3), p - inward * 0.15 + Vector3(0, ROOM_H / 2, 0), mat("wall"), ry)
		_static_box(Vector3(length, 1.15, 0.06), p + inward * 0.03 + Vector3(0, 0.575, 0), mat("wood"), ry, false)
		_static_box(Vector3(length, 0.07, 0.1), p + inward * 0.06 + Vector3(0, 1.17, 0), mat("gold"), ry, false)
		_static_box(Vector3(length, 0.14, 0.1), p + inward * 0.07 + Vector3(0, 0.07, 0), mat("wood_dark"), ry, false)
		_static_box(Vector3(length, 0.18, 0.12), p + inward * 0.06 + Vector3(0, ROOM_H - 0.09, 0), mat("gold"), ry, false)
	# columns with brass capitals
	for cx in [-hw + 0.5, hw - 0.5]:
		for cz in [-hd + 0.5, hd - 0.5, 0.0]:
			_column(Vector3(cx, 0, cz))
	for cx in [-5.5, 5.5]:
		_column(Vector3(cx, 0, -hd + 0.5))
		_column(Vector3(cx, 0, hd - 0.5))
	# paintings
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(4):
		_painting(Vector3(-8.25 + i * 5.5, 2.75, -hd + 0.08), 0.0, rng)
		_painting(Vector3(-8.25 + i * 5.5, 2.75, hd - 0.08), PI, rng)
	# bar counter on the right wall
	_bar(Vector3(hw - 1.2, 0, 0))
	# entrance doors on left wall
	_static_box(Vector3(0.12, 3.2, 2.4), Vector3(-hw + 0.08, 1.6, 0), mat("wood_dark"), 0, false)
	_static_box(Vector3(0.14, 3.35, 0.12), Vector3(-hw + 0.1, 1.67, 1.25), mat("gold"), 0, false)
	_static_box(Vector3(0.14, 3.35, 0.12), Vector3(-hw + 0.1, 1.67, -1.25), mat("gold"), 0, false)
	_static_box(Vector3(0.14, 0.12, 2.6), Vector3(-hw + 0.1, 3.3, 0), mat("gold"), 0, false)

func _column(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.28
	cm.height = ROOM_H
	cm.radial_segments = 24
	mi.mesh = cm
	mi.material_override = mat("marble_white")
	mi.position = p + Vector3(0, ROOM_H / 2, 0)
	add_child(mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = L_WORLD
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.3
	sh.height = ROOM_H
	cs.shape = sh
	sb.add_child(cs)
	mi.add_child(sb)
	for y in [0.12, ROOM_H - 0.35]:
		var cap := MeshInstance3D.new()
		var cb := CylinderMesh.new()
		cb.top_radius = 0.36
		cb.bottom_radius = 0.4
		cb.height = 0.24
		cb.radial_segments = 24
		cap.mesh = cb
		cap.material_override = mat("gold")
		cap.position = p + Vector3(0, y, 0)
		add_child(cap)

func _painting(p: Vector3, ry: float, rng: RandomNumberGenerator) -> void:
	var frame := _static_box(Vector3(2.1, 1.5, 0.08), p, mat("painting_frame"), ry, false)
	var canvas := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.8, 1.2)
	canvas.mesh = qm
	var cm := StandardMaterial3D.new()
	cm.albedo_texture = tex("painting_%d.jpg" % (rng.randi() % 4))
	cm.normal_enabled = true
	cm.normal_texture = tex("linen_normal.png")
	cm.uv1_scale = Vector3(1, 1, 1)
	cm.roughness = 0.7
	canvas.material_override = cm
	canvas.position = Vector3(0, 0, 0.045)
	frame.add_child(canvas)

func _bar(p: Vector3) -> void:
	# counter
	_static_box(Vector3(1.0, 1.1, 9.0), p + Vector3(0, 0.55, 0), mat("wood_dark"))
	_static_box(Vector3(1.15, 0.07, 9.15), p + Vector3(0, 1.135, 0), mat("marble_white"), 0, false)
	_static_box(Vector3(0.05, 0.05, 9.0), p + Vector3(-0.56, 0.25, 0), mat("gold"), 0, false)
	# back shelves with bottles
	for sy in [1.5, 2.1, 2.7]:
		_static_box(Vector3(0.35, 0.05, 8.0), Vector3(ROOM_W / 2 - 0.3, sy, 0), mat("wood_dark"), 0, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for sy in [1.5, 2.1, 2.7]:
		for i in range(14):
			var z := -3.6 + i * 0.55 + rng.randf_range(-0.05, 0.05)
			var b := _bottle(Vector3(ROOM_W / 2 - 0.3, sy + 0.025, z), rng)
			b.freeze = true   # bottles on shelves only wake when hit hard
			b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			b.set_meta("wake_on_blast", true)
	# bottles & glasses on counter (dynamic)
	for i in range(10):
		var z := -4.0 + i * 0.85
		if i % 2 == 0:
			_bottle(p + Vector3(0.1, 1.18, z), rng)
		else:
			_glass(p + Vector3(0.0, 1.18, z))

# ---------------------------------------------------------------- lighting
func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.light_energy = 0.7
	sun.rotation = Vector3(deg_to_rad(-70), deg_to_rad(20), 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 32.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	lights.append(sun)
	# chandeliers: warm omni lights with emissive bulbs
	var positions := [Vector3(-5.5, 4.0, -2.8), Vector3(5.5, 4.0, -2.8), Vector3(-5.5, 4.0, 2.8), Vector3(5.5, 4.0, 2.8), Vector3(0, 4.1, 0)]
	for i in positions.size():
		var pos: Vector3 = positions[i]
		_chandelier(pos)
		var ol := OmniLight3D.new()
		ol.position = pos + Vector3(0, -0.5, 0)
		ol.light_color = Color(1.0, 0.72, 0.42)
		ol.light_energy = 2.2 if i == 4 else 1.4
		ol.omni_range = 9.5
		ol.omni_attenuation = 1.3
		ol.shadow_enabled = (i == 4)
		add_child(ol)
		lights.append(ol)
	# cool fill from the "window" side for colour contrast
	var fill := SpotLight3D.new()
	fill.position = Vector3(0, 4.5, 7.6)
	fill.rotation = Vector3(deg_to_rad(-40), 0, 0)
	fill.light_color = Color(0.55, 0.7, 1.0)
	fill.light_energy = 1.2
	fill.spot_range = 16
	fill.spot_angle = 50
	add_child(fill)

func _chandelier(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	root.set_meta("noshadow", true)
	var chain := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.02
	cm.height = ROOM_H - pos.y
	chain.mesh = cm
	chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chain.material_override = mat("gold")
	chain.position.y = cm.height / 2
	root.add_child(chain)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.62
	tm.rings = 32
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = mat("gold")
	root.add_child(ring)
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.06
	bulb_mesh.height = 0.12
	for k in 8:
		var a := TAU * k / 8.0
		var b := MeshInstance3D.new()
		b.mesh = bulb_mesh
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.material_override = mat("lamp_glow")
		b.position = Vector3(cos(a) * 0.585, 0.1, sin(a) * 0.585)
		root.add_child(b)
	var center := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.42
	center.mesh = sm
	center.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	center.material_override = mat("glass")
	center.position.y = -0.1
	root.add_child(center)

# ---------------------------------------------------------------- furniture & props
func _rigid(mass: float, pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.mass = mass
	rb.collision_layer = L_PROPS
	rb.collision_mask = L_WORLD | L_PROPS | L_FIGHTERS | L_RAGDOLL
	rb.position = pos
	rb.can_sleep = true
	rb.continuous_cd = mass < 1.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.15
	rb.physics_material_override = pm
	rb.contact_monitor = true
	rb.max_contacts_reported = 2
	rb.body_entered.connect(_on_prop_hit.bind(rb))
	add_child(rb)
	rb.sleeping = true
	props.append(rb)
	return rb

signal prop_impact(body: RigidBody3D, speed: float)

func _on_prop_hit(_other: Node, rb: RigidBody3D) -> void:
	var sp := rb.linear_velocity.length()
	if sp > 2.5:
		prop_impact.emit(rb, sp)

func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _add_shape(parent: CollisionObject3D, shape: Shape3D, pos := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	parent.add_child(cs)

func _cyl(r_top: float, r_bot: float, h: float, seg := 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

func _table(pos: Vector3, rng: RandomNumberGenerator) -> void:
	var t := _rigid(28.0, pos)
	t.set_meta("kind", "table")
	_add_mesh(t, _cyl(0.62, 0.62, 0.05, 32), mat("wood_table"), Vector3(0, 0.76, 0))
	# tablecloth drape
	_add_mesh(t, _cyl(0.68, 0.76, 0.32, 40), mat("linen"), Vector3(0, 0.63, 0))
	_add_mesh(t, _cyl(0.69, 0.69, 0.012, 40), mat("linen"), Vector3(0, 0.79, 0))
	_add_mesh(t, _cyl(0.06, 0.06, 0.5, 12), mat("brass_dark"), Vector3(0, 0.3, 0))
	_add_mesh(t, _cyl(0.05, 0.32, 0.06, 24), mat("brass_dark"), Vector3(0, 0.03, 0))
	var top := CylinderShape3D.new()
	top.radius = 0.7
	top.height = 0.34
	_add_shape(t, top, Vector3(0, 0.63, 0))
	var leg := CylinderShape3D.new()
	leg.radius = 0.32
	leg.height = 0.46
	_add_shape(t, leg, Vector3(0, 0.23, 0))
	t.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	t.center_of_mass = Vector3(0, 0.35, 0)
	# place settings
	var top_y := pos.y + 0.80
	for k in 3:
		var a := TAU * k / 3.0 + rng.randf() * 0.3
		var d := Vector3(cos(a), 0, sin(a))
		_plate(pos + d * 0.42 + Vector3(0, 0.81, 0))
		_glass(pos + d * 0.3 + d.cross(Vector3.UP) * 0.18 + Vector3(0, top_y - pos.y + 0.005, 0))
	if rng.randf() < 0.6:
		_bottle(pos + Vector3(0.05, 0.81, -0.05), rng)
	_candle(pos + Vector3(-0.1, 0.81, 0.1))

func _plate(pos: Vector3) -> void:
	var p := _rigid(0.35, pos)
	p.set_meta("kind", "ceramic")
	_add_mesh(p, _cyl(0.14, 0.09, 0.025, 28), mat("ceramic"), Vector3(0, 0.0125, 0))
	_add_mesh(p, _cyl(0.142, 0.142, 0.004, 28), mat("gold"), Vector3(0, 0.026, 0))
	# food: a comically large meatball / bread roll
	if randf() < 0.5:
		var s := SphereMesh.new()
		s.radius = 0.05
		s.height = 0.08
		_add_mesh(p, s, mat("food_red" if randf() < 0.5 else "bread"), Vector3(0, 0.055, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.14
	sh.height = 0.03
	_add_shape(p, sh, Vector3(0, 0.015, 0))

func _glass(pos: Vector3) -> void:
	var g := _rigid(0.2, pos)
	g.set_meta("kind", "glass")
	_add_mesh(g, _cyl(0.045, 0.025, 0.11, 16), mat("glass"), Vector3(0, 0.155, 0))
	_add_mesh(g, _cyl(0.006, 0.006, 0.09, 8), mat("glass"), Vector3(0, 0.055, 0))
	_add_mesh(g, _cyl(0.035, 0.035, 0.006, 16), mat("glass"), Vector3(0, 0.003, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.04
	sh.height = 0.21
	_add_shape(g, sh, Vector3(0, 0.105, 0))

func _bottle(pos: Vector3, rng: RandomNumberGenerator) -> RigidBody3D:
	var b := _rigid(0.9, pos)
	b.set_meta("kind", "glass")
	var m := mat("wine")
	if rng.randf() < 0.4:
		var m2 := (m.duplicate() as StandardMaterial3D)
		m2.albedo_color = Color(0.45, 0.22, 0.05, 0.85)
		m = m2
	_add_mesh(b, _cyl(0.04, 0.04, 0.2, 16), m, Vector3(0, 0.1, 0))
	_add_mesh(b, _cyl(0.014, 0.04, 0.06, 16), m, Vector3(0, 0.23, 0))
	_add_mesh(b, _cyl(0.014, 0.014, 0.07, 10), m, Vector3(0, 0.295, 0))
	_add_mesh(b, _cyl(0.016, 0.016, 0.03, 10), mat("gold"), Vector3(0, 0.32, 0))
	_add_mesh(b, _cyl(0.041, 0.041, 0.07, 16), mat("linen"), Vector3(0, 0.09, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.042
	sh.height = 0.33
	_add_shape(b, sh, Vector3(0, 0.165, 0))
	return b

func _candle(pos: Vector3) -> void:
	var c := _rigid(0.5, pos)
	c.set_meta("kind", "metal")
	_add_mesh(c, _cyl(0.05, 0.07, 0.03, 16), mat("gold"), Vector3(0, 0.015, 0))
	_add_mesh(c, _cyl(0.012, 0.02, 0.14, 10), mat("gold"), Vector3(0, 0.1, 0))
	_add_mesh(c, _cyl(0.018, 0.018, 0.12, 12), mat("wax"), Vector3(0, 0.23, 0))
	var fl := SphereMesh.new()
	fl.radius = 0.012
	fl.height = 0.04
	_add_mesh(c, fl, mat("flame"), Vector3(0, 0.31, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.05
	sh.height = 0.31
	_add_shape(c, sh, Vector3(0, 0.155, 0))

func _load_model(path: String) -> Node3D:
	if not _model_cache.has(path):
		_model_cache[path] = load(path)
	var inst: Node3D = (_model_cache[path] as PackedScene).instantiate()
	_strip(inst)
	return inst

func _strip(n: Node) -> void:
	for c in n.get_children():
		if c is Camera3D or c is Light3D:
			c.queue_free()
			n.remove_child(c)
		else:
			_strip(c)

func _aabb_of(n: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while stack.size() > 0:
		var c: Node = stack.pop_back()
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var xf: Transform3D = (n as Node3D).global_transform.affine_inverse() * mi.global_transform
			var bb: AABB = xf * mi.get_aabb()
			out = bb if first else out.merge(bb)
			first = false
		for ch in c.get_children():
			stack.append(ch)
	return out

## Wraps a glTF model in a rigid body scaled to a target height with a box collider.
func _model_prop(path: String, pos: Vector3, rot_y: float, target_h: float, mass: float, kind: String, dynamic := true) -> Node3D:
	var model := _load_model(path)
	var holder: Node3D
	if dynamic:
		holder = _rigid(mass, pos)
		holder.set_meta("kind", kind)
	else:
		holder = StaticBody3D.new()
		(holder as StaticBody3D).collision_layer = L_WORLD
		holder.position = pos
		add_child(holder)
	holder.rotation.y = rot_y
	holder.add_child(model)
	var bb := _aabb_of(model)
	var s: float = target_h / maxf(bb.size.y, 0.001)
	model.scale = Vector3.ONE * s
	model.position = Vector3(-(bb.position.x + bb.size.x / 2) * s, -bb.position.y * s, -(bb.position.z + bb.size.z / 2) * s)
	var shape := BoxShape3D.new()
	shape.size = bb.size * s * Vector3(0.92, 1.0, 0.92)
	_add_shape(holder as CollisionObject3D, shape, Vector3(0, shape.size.y / 2, 0))
	if holder is RigidBody3D:
		var rb := holder as RigidBody3D
		rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		rb.center_of_mass = Vector3(0, shape.size.y * 0.4, 0)
	return holder

func _build_furniture() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var table_spots := [
		Vector3(-7.2, 0, -4.6), Vector3(-2.4, 0, -5.4), Vector3(2.4, 0, -5.4), Vector3(7.0, 0, -4.6),
		Vector3(-7.2, 0, 4.6), Vector3(-2.4, 0, 5.4), Vector3(2.4, 0, 5.4),
	]
	for tp in table_spots:
		_table(tp, rng)
		var n := 2
		for k in n:
			var a := TAU * k / n + rng.randf_range(-0.3, 0.3) + PI / 2
			var cp: Vector3 = tp + Vector3(cos(a), 0, sin(a)) * 1.32
			_model_prop("res://models/ChairDamaskPurplegold.glb", cp, -a - PI / 2 + PI, 1.05, 7.0, "wood")
	# lounge sofas along back wall
	_model_prop("res://models/GlamVelvetSofa.glb", Vector3(-5.0, 0, -7.2), 0.0, 0.85, 60.0, "fabric")
	_model_prop("res://models/GlamVelvetSofa.glb", Vector3(5.0, 0, 7.2), PI, 0.85, 60.0, "fabric")
	# armchairs
	_model_prop("res://models/SheenChair.glb", Vector3(-9.6, 0, -2.6), PI / 2, 0.95, 14.0, "fabric")
	_model_prop("res://models/SheenChair.glb", Vector3(-9.6, 0, 2.6), PI / 2, 0.95, 14.0, "fabric")
	# potted plants in corners
	for c in [Vector3(-10.2, 0, -7.0), Vector3(-10.2, 0, 7.0), Vector3(9.2, 0, -7.0), Vector3(9.2, 0, 7.0)]:
		_model_prop("res://models/DiffuseTransmissionPlant.glb", c, rng.randf() * TAU, 1.6, 18.0, "plant")
	# barn lamps on the bar counter
	for z in [-3.0, 3.0]:
		_model_prop("res://models/AnisotropyBarnLamp.glb", Vector3(ROOM_W / 2 - 1.15, 1.17, z), -PI / 2, 0.45, 3.0, "metal")
	# extra loose chairs near the fight zone for chain reactions
	for i in 3:
		var p := Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-2.8, 2.8))
		if abs(p.x) < 4.5:
			p.x = sign(p.x + 0.01) * 5.5
		_model_prop("res://models/ChairDamaskPurplegold.glb", p, rng.randf() * TAU, 1.05, 7.0, "wood")

func reset_props_sleep() -> void:
	for p in props:
		p.sleeping = true
