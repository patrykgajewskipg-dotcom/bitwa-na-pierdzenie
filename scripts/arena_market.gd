extends RefCounted
## Arena: Supermarket „Super Sam” – regały pełne fasoli i grochu, piramida puszek, wózki, arbuzy.

const H := 5.0
const ToiletA := preload("res://scripts/arena_toilet.gd")

static func build(a) -> void:
	var hw: float = a.ROOM_W / 2.0
	var hd: float = a.ROOM_D / 2.0
	var floor_mi = a._plane(Vector2(a.ROOM_W, a.ROOM_D), Vector3.ZERO, Vector3.ZERO, a.mat("vinyl"))
	var fb := StaticBody3D.new()
	fb.collision_layer = a.L_WORLD
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(a.ROOM_W + 4, 1, a.ROOM_D + 4)
	fcs.shape = fsh
	fcs.position.y = -0.5
	fb.add_child(fcs)
	floor_mi.add_child(fb)
	a._plane(Vector2(a.ROOM_W, a.ROOM_D), Vector3(0, H, 0), Vector3(PI, 0, 0), a.mat("paint_white"))
	var band: StandardMaterial3D = (a.mat("red_plastic") as StandardMaterial3D).duplicate()
	band.roughness = 0.6
	ToiletA._walls(a, H, a.mat("paint_white"), a.mat("paint_white"), 1.0)
	for w in [[Vector3(0, 0, -hd), 0.0, a.ROOM_W], [Vector3(0, 0, hd), PI, a.ROOM_W], [Vector3(-hw, 0, 0), PI / 2, a.ROOM_D], [Vector3(hw, 0, 0), -PI / 2, a.ROOM_D]]:
		var inward := Vector3(0, 0, 1).rotated(Vector3.UP, w[1])
		a._static_box(Vector3(w[2], 0.5, 0.04), (w[0] as Vector3) + inward * 0.02 + Vector3(0, 3.2, 0), band, w[1], false)
	# store sign on the back wall
	var sign := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(6.0, 1.5)
	sign.mesh = q
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = a.tex("sign_market.jpg")
	sm.emission_enabled = true
	sm.emission_texture = a.tex("sign_market.jpg")
	sm.emission_energy_multiplier = 0.5
	sign.material_override = sm
	sign.position = Vector3(0, 4.1, -hd + 0.05)
	a.add_child(sign)
	# ceiling grid of light panels
	for ix in range(-3, 4):
		for iz in range(-2, 3):
			a._static_box(Vector3(1.2, 0.05, 0.6), Vector3(ix * 3.0, H - 0.03, iz * 3.0), a.mat("lamp_cool"), 0, false)
	# --- shelving: back aisle facing the fight (products = rigid bodies)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	_shelf_unit(a, Vector3(-4.6, 0, -hd + 0.55), 8.0, 0.0, rng, "boxes")
	_shelf_unit(a, Vector3(4.6, 0, -hd + 0.55), 8.0, 0.0, rng, "cans")
	_shelf_unit(a, Vector3(-hw + 0.55, 0, 1.0), 9.0, PI / 2, rng, "boxes")
	# can pyramid centrepiece
	var lv := 5
	for l in lv:
		for k in lv - l:
			_can(a, Vector3(-3.2 + (k + l * 0.5) * 0.15, 0.0 + l * 0.2, 3.2), rng.randi() % 16)
	# watermelon crate
	var crate_p := Vector3(5.5, 0, 3.6)
	a._static_box(Vector3(1.4, 0.5, 1.0), crate_p + Vector3(0, 0.25, 0), a.mat("wood_light"))
	for i in 7:
		var m = a._rigid(4.0, crate_p + Vector3(-0.45 + (i % 4) * 0.3, 0.68 + (i / 4) * 0.25, -0.15 + (i / 4) * 0.3))
		m.set_meta("kind", "fruit")
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.3
		a._add_mesh(m, sp, a.mat("melon"))
		var sh := SphereShape3D.new()
		sh.radius = 0.15
		a._add_shape(m, sh)
	# shopping carts
	for c in [[Vector3(-6.5, 0, 2.0), 0.4], [Vector3(2.5, 0, -3.4), -0.8], [Vector3(7.8, 0, 0.5), 2.0]]:
		_cart(a, c[0], c[1])
	# pallet of cardboard boxes
	a._static_box(Vector3(1.2, 0.14, 1.0), Vector3(-7.5, 0.07, -3.0), a.mat("wood_light"))
	for i in 8:
		ToiletA._box(a, Vector3(-7.8 + (i % 2) * 0.6, 0.14 + 0.2 + (i / 4) * 0.4, -3.25 + ((i / 2) % 2) * 0.5), Vector3(0.56, 0.4, 0.46))
	# checkout on the right
	a._static_box(Vector3(0.9, 0.9, 3.5), Vector3(hw - 1.6, 0.45, -0.5), a.mat("laminate"))
	a._static_box(Vector3(0.6, 0.02, 3.3), Vector3(hw - 1.6, 0.91, -0.5), a.mat("rubber_black"), 0, false)
	a._static_box(Vector3(0.4, 0.35, 0.3), Vector3(hw - 1.4, 1.1, 0.9), a.mat("steel_dark"), 0, false)
	for i in 4:
		_product(a, Vector3(hw - 1.6, 0.92, -1.6 + i * 0.5), rng.randi() % 16, Vector3(0.22, 0.28, 0.12))
	# freezer chest on the left back
	a._static_box(Vector3(2.4, 0.85, 1.0), Vector3(-hw + 2.2, 0.425, -4.0), a.mat("paint_white"))
	a._static_box(Vector3(2.3, 0.04, 0.9), Vector3(-hw + 2.2, 0.87, -4.0), a.mat("glass"), 0, false)
	# --- lighting
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.98, 0.94)
	sun.light_energy = 0.8
	sun.rotation = Vector3(deg_to_rad(-72), deg_to_rad(-25), 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 30.0
	a.add_child(sun)
	a.lights.append(sun)
	for p in [Vector3(-6, 4.2, -2), Vector3(0, 4.2, -2), Vector3(6, 4.2, -2), Vector3(-4, 4.2, 4), Vector3(4, 4.2, 4)]:
		var ol := OmniLight3D.new()
		ol.position = p
		ol.light_color = Color(1.0, 0.97, 0.92)
		ol.light_energy = 1.1
		ol.omni_range = 9.0
		a.add_child(ol)
		a.lights.append(ol)

static func _shelf_unit(a, p: Vector3, length: float, ry: float, rng: RandomNumberGenerator, fill: String) -> void:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = ry
	a.add_child(root)
	var sb := StaticBody3D.new()
	sb.collision_layer = a.L_WORLD
	root.add_child(sb)
	var depth := 0.6
	var levels := [0.15, 0.75, 1.35, 1.95]
	for y in levels:
		var bm := BoxMesh.new()
		bm.size = Vector3(length, 0.04, depth)
		a._add_mesh(sb, bm, a.mat("steel"), Vector3(0, y, 0))
		var sh := BoxShape3D.new()
		sh.size = bm.size
		a._add_shape(sb, sh, Vector3(0, y, 0))
		var lip := BoxMesh.new()
		lip.size = Vector3(length, 0.06, 0.02)
		a._add_mesh(sb, lip, a.mat("red_plastic"), Vector3(0, y + 0.01, depth / 2))
	var back := BoxMesh.new()
	back.size = Vector3(length, 2.4, 0.04)
	a._add_mesh(sb, back, a.mat("steel_dark"), Vector3(0, 1.2, -depth / 2))
	var bsh := BoxShape3D.new()
	bsh.size = back.size
	a._add_shape(sb, bsh, Vector3(0, 1.2, -depth / 2))
	for x in [-length / 2, length / 2]:
		var up := BoxMesh.new()
		up.size = Vector3(0.06, 2.4, depth)
		a._add_mesh(sb, up, a.mat("steel_dark"), Vector3(x, 1.2, 0))
	for li in range(3):
		var y: float = levels[li] + 0.02
		var n := int(length / (0.45 if fill == "boxes" else 0.3)) - 1
		for i in n:
			var lx: float = -length / 2 + 0.2 + i * (length - 0.4) / max(n - 1, 1)
			var wp: Vector3 = root.global_transform * Vector3(lx, y, 0.12)
			if fill == "boxes":
				var pb = _product(a, wp, (i / 3 + li * 5) % 16, Vector3(0.22, 0.3 + rng.randf() * 0.06, 0.12))
				pb.rotation.y = ry + rng.randf_range(-0.05, 0.05)
			else:
				_can(a, wp, (i / 4 + li * 3) % 16)

static func _product(a, p: Vector3, label: int, size: Vector3):
	var b = a._rigid(0.5, p)
	b.set_meta("kind", "box")
	var bm := BoxMesh.new()
	bm.size = size
	var col: Color = [Color(0.8, 0.35, 0.15), Color(0.2, 0.6, 0.25), Color(0.45, 0.6, 0.25), Color(0.85, 0.5, 0.3), Color(0.6, 0.25, 0.1), Color(0.8, 0.5, 0.15), Color(0.3, 0.6, 0.85), Color(0.9, 0.8, 0.55), Color(0.8, 0.1, 0.1), Color(0.85, 0.85, 0.8), Color(0.15, 0.5, 0.2), Color(0.6, 0.1, 0.1), Color(0.95, 0.8, 0.25), Color(0.55, 0.3, 0.12), Color(0.75, 0.25, 0.5), Color(0.9, 0.7, 0.2)][label]
	var m: StandardMaterial3D = a._mats.get("prod_%d" % label)
	if m == null:
		m = StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.5
		a._mats["prod_%d" % label] = m
		var lm := StandardMaterial3D.new()
		lm.albedo_texture = a.tex("labels_atlas.jpg")
		lm.uv1_scale = Vector3(0.25, 0.25, 1)
		lm.uv1_offset = Vector3((label % 4) * 0.25, (label / 4) * 0.25, 0)
		lm.roughness = 0.4
		a._mats["lab_%d" % label] = lm
	a._add_mesh(b, bm, m, Vector3(0, size.y / 2, 0))
	var face := QuadMesh.new()
	face.size = Vector2(size.x * 0.96, size.y * 0.96)
	a._add_mesh(b, face, a._mats["lab_%d" % label], Vector3(0, size.y / 2, size.z / 2 + 0.002))
	var sh := BoxShape3D.new()
	sh.size = size
	a._add_shape(b, sh, Vector3(0, size.y / 2, 0))
	return b

static func _can(a, p: Vector3, label: int) -> void:
	var c = a._rigid(0.4, p)
	c.set_meta("kind", "metal")
	a._add_mesh(c, a._cyl(0.06, 0.06, 0.18, 14), a.mat("steel"), Vector3(0, 0.09, 0))
	if not a._mats.has("can_%d" % label):
		var m := StandardMaterial3D.new()
		m.albedo_color = [Color(0.85, 0.15, 0.1), Color(0.15, 0.55, 0.2), Color(0.95, 0.75, 0.1), Color(0.15, 0.3, 0.75)][label % 4]
		m.roughness = 0.3
		m.metallic = 0.3
		a._mats["can_%d" % label] = m
	a._add_mesh(c, a._cyl(0.062, 0.062, 0.12, 14), a._mats["can_%d" % label], Vector3(0, 0.09, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.06
	sh.height = 0.18
	a._add_shape(c, sh, Vector3(0, 0.09, 0))
	c.continuous_cd = false

static func _cart(a, p: Vector3, ry: float) -> void:
	var c = a._rigid(14.0, p)
	c.set_meta("kind", "metal")
	c.rotation.y = ry
	var wire = a.mat("chrome")
	# basket made of thin bars
	for i in 6:
		var bar := BoxMesh.new()
		bar.size = Vector3(0.02, 0.45, 0.02)
		a._add_mesh(c, bar, wire, Vector3(-0.28 + i * 0.112, 0.75, 0.45))
		a._add_mesh(c, bar, wire, Vector3(-0.28 + i * 0.112, 0.75, -0.45))
	for i in 8:
		var bar2 := BoxMesh.new()
		bar2.size = Vector3(0.02, 0.45, 0.02)
		a._add_mesh(c, bar2, wire, Vector3(0.3, 0.75, -0.45 + i * 0.128))
		a._add_mesh(c, bar2, wire, Vector3(-0.3, 0.75, -0.45 + i * 0.128))
	var plate := BoxMesh.new()
	plate.size = Vector3(0.6, 0.02, 0.9)
	a._add_mesh(c, plate, wire, Vector3(0, 0.53, 0))
	var rim_x := BoxMesh.new()
	rim_x.size = Vector3(0.64, 0.025, 0.025)
	var rim_z := BoxMesh.new()
	rim_z.size = Vector3(0.025, 0.025, 0.94)
	a._add_mesh(c, rim_x, wire, Vector3(0, 0.97, 0.46))
	a._add_mesh(c, rim_x, wire, Vector3(0, 0.97, -0.46))
	a._add_mesh(c, rim_z, wire, Vector3(0.31, 0.97, 0))
	a._add_mesh(c, rim_z, wire, Vector3(-0.31, 0.97, 0))
	var handle := BoxMesh.new()
	handle.size = Vector3(0.55, 0.04, 0.04)
	a._add_mesh(c, handle, a.mat("red_plastic"), Vector3(0, 1.05, -0.55))
	var frame := BoxMesh.new()
	frame.size = Vector3(0.5, 0.03, 0.85)
	a._add_mesh(c, frame, wire, Vector3(0, 0.18, 0))
	for wx in [-0.24, 0.24]:
		for wz in [-0.38, 0.38]:
			a._add_mesh(c, a._cyl(0.05, 0.05, 0.04, 12), a.mat("rubber_black"), Vector3(wx, 0.05, wz), Vector3(0, 0, PI / 2))
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.62, 0.55, 0.95)
	a._add_shape(c, sh, Vector3(0, 0.75, 0))
	var sh2 := BoxShape3D.new()
	sh2.size = Vector3(0.5, 0.2, 0.85)
	a._add_shape(c, sh2, Vector3(0, 0.12, 0))
	c.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	c.center_of_mass = Vector3(0, 0.3, 0)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.15
	pm.bounce = 0.1
	c.physics_material_override = pm
