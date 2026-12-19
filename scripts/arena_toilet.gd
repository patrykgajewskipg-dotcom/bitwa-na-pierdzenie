extends RefCounted
## Arena: Publiczna toaleta „Szalet Miejski nr 2” – kafelki, kabiny z wahadłowymi drzwiami, pisuary, papier.

const H := 3.6

static func _walls(a, hgt: float, lower, upper, lower_h: float) -> void:
	var hw: float = a.ROOM_W / 2.0
	var hd: float = a.ROOM_D / 2.0
	for w in [[Vector3(0, 0, -hd), 0.0, a.ROOM_W], [Vector3(0, 0, hd), PI, a.ROOM_W], [Vector3(-hw, 0, 0), PI / 2, a.ROOM_D], [Vector3(hw, 0, 0), -PI / 2, a.ROOM_D]]:
		var p: Vector3 = w[0]
		var ry: float = w[1]
		var length: float = w[2]
		var inward := Vector3(0, 0, 1).rotated(Vector3.UP, ry)
		a._static_box(Vector3(length, lower_h, 0.3), p - inward * 0.15 + Vector3(0, lower_h / 2, 0), lower, ry)
		a._static_box(Vector3(length, hgt - lower_h, 0.3), p - inward * 0.15 + Vector3(0, lower_h + (hgt - lower_h) / 2, 0), upper, ry)
		a._static_box(Vector3(length, 0.05, 0.05), p + inward * 0.02 + Vector3(0, lower_h, 0), a.mat("steel"), ry, false)

static func build(a) -> void:
	var hw: float = a.ROOM_W / 2.0
	var hd: float = a.ROOM_D / 2.0
	# floor & ceiling
	var floor_mi = a._plane(Vector2(a.ROOM_W, a.ROOM_D), Vector3.ZERO, Vector3.ZERO, a.mat("tile_floor"))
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
	_walls(a, H, a.mat("tile_wall"), a.mat("paint_white"), 2.3)
	# floor drain
	var drain := MeshInstance3D.new()
	drain.mesh = a._cyl(0.15, 0.15, 0.01, 20)
	drain.material_override = a.mat("steel")
	drain.position = Vector3(0, 0.005, 0)
	a.add_child(drain)
	# --- stalls along the back wall
	var n := 7
	var sw := 1.55
	var depth := 1.8
	var x0 := -n * sw / 2.0
	var front_z := -hd + depth
	for i in n + 1:
		var px := x0 + i * sw
		a._static_box(Vector3(0.05, 2.0, depth), Vector3(px, 1.15, -hd + depth / 2), a.mat("laminate"))
		a._static_box(Vector3(0.06, 0.15, 0.06), Vector3(px, 0.075, front_z - 0.05), a.mat("steel"), 0, false)
	a._static_box(Vector3(n * sw, 0.06, 0.06), Vector3(0, 2.18, front_z), a.mat("steel"), 0, false)
	for i in n:
		var cx := x0 + (i + 0.5) * sw
		_toilet(a, Vector3(cx, 0, -hd + 0.45))
		_door(a, Vector3(x0 + i * sw + 0.04, 0, front_z), sw - 0.08, i == 3)
		# paper holder + roll
		a._static_box(Vector3(0.14, 0.1, 0.12), Vector3(cx + 0.55, 0.75, -hd + 0.9), a.mat("steel"), PI / 2, false)
	# --- urinals on the left wall
	for i in 5:
		var z := -2.5 + i * 1.1
		_urinal(a, Vector3(-hw + 0.02, 0, z))
		if i < 4:
			a._static_box(Vector3(0.5, 0.9, 0.04), Vector3(-hw + 0.3, 1.05, z + 0.55), a.mat("laminate"))
	# --- sinks on the right wall
	a._static_box(Vector3(0.6, 0.12, 6.0), Vector3(hw - 0.3, 0.86, 0.5), a.mat("concrete"))
	a._static_box(Vector3(0.5, 0.8, 6.0), Vector3(hw - 0.35, 0.4, 0.5), a.mat("laminate"))
	a._static_box(Vector3(0.03, 1.1, 5.8), Vector3(hw - 0.03, 1.65, 0.5), a.mat("mirror"), 0, false)
	for i in 4:
		var z := -1.6 + i * 1.4
		var basin := MeshInstance3D.new()
		basin.mesh = a._cyl(0.22, 0.16, 0.12, 24)
		basin.material_override = a.mat("ceramic")
		basin.position = Vector3(hw - 0.32, 0.96, z)
		a.add_child(basin)
		a._static_box(Vector3(0.18, 0.04, 0.04), Vector3(hw - 0.5, 1.12, z), a.mat("chrome"), 0, false)
		a._static_box(Vector3(0.04, 0.16, 0.04), Vector3(hw - 0.58, 1.04, z), a.mat("chrome"), 0, false)
		var soap = a._rigid(0.4, Vector3(hw - 0.5, 0.92, z + 0.4))
		soap.set_meta("kind", "metal")
		a._add_mesh(soap, a._cyl(0.035, 0.035, 0.16, 12), a.mat("blue_plastic"), Vector3(0, 0.08, 0))
		a._add_mesh(soap, a._cyl(0.012, 0.012, 0.05, 8), a.mat("chrome"), Vector3(0, 0.185, 0))
		var ssh := CylinderShape3D.new()
		ssh.radius = 0.035
		ssh.height = 0.2
		a._add_shape(soap, ssh, Vector3(0, 0.1, 0))
	# hand dryers
	for z in [-3.6, 4.2]:
		a._static_box(Vector3(0.22, 0.3, 0.3), Vector3(hw - 0.12, 1.3, z), a.mat("steel"), 0, false)
	# entrance sign
	var sign := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 0.8)
	sign.mesh = q
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = a.tex("sign_wc.jpg")
	sm.emission_enabled = true
	sm.emission_texture = a.tex("sign_wc.jpg")
	sm.emission_energy_multiplier = 0.6
	sign.material_override = sm
	sign.position = Vector3(0, 2.75, hd - 0.02)
	sign.rotation.y = PI
	a.add_child(sign)
	# --- dynamic props
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	# toilet paper pyramid (the fight centrepiece!)
	var levels := 4
	for l in levels:
		for k in levels - l:
			for m in levels - l:
				var p := Vector3(-7.0 + (k + l * 0.5) * 0.125, 0.056 + l * 0.111, 2.8 + (m + l * 0.5) * 0.125)
				_paper_roll(a, p)
	for i in 10:
		_paper_roll(a, Vector3(rng.randf_range(-8, 8), 0.06, rng.randf_range(-3, 5)))
	for p in [Vector3(6.5, 0, 4.0), Vector3(-5.0, 0, -4.4), Vector3(8.6, 0, -3.5)]:
		_bin(a, p)
	_bucket(a, Vector3(5.5, 0, -4.2))
	for p in [Vector3(-3.0, 0, 3.5), Vector3(3.5, 0, -2.4)]:
		_wet_sign(a, p, rng.randf() * TAU)
	for i in 3:
		_plunger(a, Vector3(-9.6 + i * 0.3, 0, 5.4))
	for i in 6:
		_box(a, Vector3(8.8 + (i % 2) * 0.62, 0.21 + (i / 2) * 0.42, 6.6), Vector3(0.6, 0.42, 0.5))
	# --- lighting: cold fluorescent
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.9, 0.95, 1.0)
	sun.light_energy = 0.55
	sun.rotation = Vector3(deg_to_rad(-75), deg_to_rad(15), 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 30.0
	a.add_child(sun)
	a.lights.append(sun)
	var spots := [Vector3(-6, 0, -1), Vector3(0, 0, -1), Vector3(6, 0, -1), Vector3(-6, 0, 4), Vector3(0, 0, 4), Vector3(6, 0, 4)]
	for i in spots.size():
		var sp: Vector3 = spots[i]
		var tube_mat: StandardMaterial3D = a.mat("lamp_cool")
		if i == 4:
			tube_mat = (a.mat("lamp_cool") as StandardMaterial3D).duplicate()
		a._static_box(Vector3(1.4, 0.06, 0.25), Vector3(sp.x, H - 0.04, sp.z), tube_mat, 0, false)
		var ol := OmniLight3D.new()
		ol.position = Vector3(sp.x, H - 0.4, sp.z)
		ol.light_color = Color(0.85, 0.93, 1.0)
		ol.light_energy = 1.3
		ol.omni_range = 7.0
		ol.shadow_enabled = (i == 1)
		a.add_child(ol)
		a.lights.append(ol)
		if i == 4:
			a._flicker.append([ol, 1.3, tube_mat])

static func _toilet(a, p: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = a.L_WORLD
	sb.position = p
	a.add_child(sb)
	a._add_mesh(sb, a._cyl(0.2, 0.15, 0.4, 24), a.mat("ceramic"), Vector3(0, 0.2, 0.15))
	var seat := TorusMesh.new()
	seat.inner_radius = 0.13
	seat.outer_radius = 0.22
	a._add_mesh(sb, seat, a.mat("ceramic"), Vector3(0, 0.42, 0.15))
	var tank := BoxMesh.new()
	tank.size = Vector3(0.42, 0.38, 0.18)
	a._add_mesh(sb, tank, a.mat("ceramic"), Vector3(0, 0.62, -0.08))
	var btn := BoxMesh.new()
	btn.size = Vector3(0.1, 0.02, 0.06)
	a._add_mesh(sb, btn, a.mat("chrome"), Vector3(0, 0.82, -0.08))
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.44, 0.82, 0.6)
	a._add_shape(sb, sh, Vector3(0, 0.41, 0.05))

static func _door(a, hinge_pos: Vector3, width: float, ajar: bool) -> void:
	var d = a._rigid(9.0, hinge_pos + Vector3(width / 2, 1.15, 0))
	d.set_meta("kind", "wood")
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 1.75, 0.035)
	a._add_mesh(d, bm, a.mat("laminate"))
	var lock := BoxMesh.new()
	lock.size = Vector3(0.06, 0.04, 0.05)
	a._add_mesh(d, lock, a.mat("chrome"), Vector3(width / 2 - 0.1, 0.05, 0.03))
	var sh := BoxShape3D.new()
	sh.size = bm.size
	a._add_shape(d, sh)
	d.angular_damp = 1.5
	d.can_sleep = true
	var anchor := StaticBody3D.new()
	anchor.collision_layer = 0
	anchor.position = hinge_pos + Vector3(0, 1.15, 0)
	a.add_child(anchor)
	var j := HingeJoint3D.new()
	a.add_child(j)
	j.global_transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), hinge_pos + Vector3(0, 1.15, 0))
	j.node_a = anchor.get_path()
	j.node_b = d.get_path()
	j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-100))
	j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(100))
	if ajar:
		d.rotation.y = 0.0

static func _urinal(a, p: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = a.L_WORLD
	sb.position = p
	a.add_child(sb)
	var body := CapsuleMesh.new()
	body.radius = 0.2
	body.height = 0.75
	a._add_mesh(sb, body, a.mat("ceramic"), Vector3(0.18, 0.85, 0)).scale = Vector3(0.8, 1, 1)
	a._add_mesh(sb, a._cyl(0.015, 0.015, 0.5, 8), a.mat("chrome"), Vector3(0.05, 1.45, 0))
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.36, 0.8, 0.42)
	a._add_shape(sb, sh, Vector3(0.18, 0.85, 0))

static func _paper_roll(a, p: Vector3) -> void:
	var r = a._rigid(0.12, p)
	r.set_meta("kind", "paper")
	a._add_mesh(r, a._cyl(0.06, 0.06, 0.11, 16), a.mat("paper"), Vector3.ZERO)
	a._add_mesh(r, a._cyl(0.022, 0.022, 0.112, 10), a.mat("cardboard"), Vector3.ZERO)
	var sh := CylinderShape3D.new()
	sh.radius = 0.06
	sh.height = 0.11
	a._add_shape(r, sh)
	r.continuous_cd = false

static func _bin(a, p: Vector3) -> void:
	var b = a._rigid(4.0, p)
	b.set_meta("kind", "metal")
	a._add_mesh(b, a._cyl(0.2, 0.17, 0.6, 20), a.mat("steel"), Vector3(0, 0.3, 0))
	a._add_mesh(b, a._cyl(0.205, 0.205, 0.03, 20), a.mat("steel_dark"), Vector3(0, 0.6, 0))
	var paper := SphereMesh.new()
	paper.radius = 0.12
	paper.height = 0.2
	a._add_mesh(b, paper, a.mat("paper"), Vector3(0.05, 0.62, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.2
	sh.height = 0.62
	a._add_shape(b, sh, Vector3(0, 0.31, 0))

static func _bucket(a, p: Vector3) -> void:
	var b = a._rigid(5.0, p)
	b.set_meta("kind", "metal")
	a._add_mesh(b, a._cyl(0.25, 0.2, 0.36, 20), a.mat("yellow_plastic"), Vector3(0, 0.18, 0))
	a._add_mesh(b, a._cyl(0.02, 0.02, 1.3, 8), a.mat("wood_light"), Vector3(0.08, 0.7, 0), Vector3(0, 0, 0.15))
	var sh := CylinderShape3D.new()
	sh.radius = 0.25
	sh.height = 0.36
	a._add_shape(b, sh, Vector3(0, 0.18, 0))

static func _wet_sign(a, p: Vector3, ry: float) -> void:
	var s = a._rigid(0.8, p)
	s.set_meta("kind", "metal")
	s.rotation.y = ry
	var panel := BoxMesh.new()
	panel.size = Vector3(0.3, 0.62, 0.015)
	a._add_mesh(s, panel, a.mat("yellow_plastic"), Vector3(0, 0.3, 0.1), Vector3(-0.3, 0, 0))
	a._add_mesh(s, panel, a.mat("yellow_plastic"), Vector3(0, 0.3, -0.1), Vector3(0.3, 0, 0))
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.3, 0.62, 0.36)
	a._add_shape(s, sh, Vector3(0, 0.31, 0))

static func _plunger(a, p: Vector3) -> void:
	var pl = a._rigid(0.6, p)
	pl.set_meta("kind", "wood")
	a._add_mesh(pl, a._cyl(0.04, 0.07, 0.08, 14), a.mat("red_plastic"), Vector3(0, 0.04, 0))
	a._add_mesh(pl, a._cyl(0.013, 0.013, 0.6, 8), a.mat("wood_light"), Vector3(0, 0.38, 0))
	var sh := CylinderShape3D.new()
	sh.radius = 0.06
	sh.height = 0.68
	a._add_shape(pl, sh, Vector3(0, 0.34, 0))

static func _box(a, p: Vector3, size: Vector3) -> void:
	var b = a._rigid(2.0, p - Vector3(0, size.y / 2, 0))
	b.set_meta("kind", "wood")
	var bm := BoxMesh.new()
	bm.size = size
	a._add_mesh(b, bm, a.mat("cardboard"), Vector3(0, size.y / 2, 0))
	var sh := BoxShape3D.new()
	sh.size = size
	a._add_shape(b, sh, Vector3(0, size.y / 2, 0))
