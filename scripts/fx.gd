extends Node3D
## Efekty wizualne: chmury gazu, fale uderzeniowe ze zniekształceniem powietrza, kurz, błyski, napisy.

var puff_tex: Texture2D
var dot_tex: Texture2D
var ring_tex: Texture2D
var font: Font
var _shock_shader: Shader
var _quality := 1.0
var debug_only := ""

func _ready() -> void:
	puff_tex = load("res://textures/fx/puff.png")
	dot_tex = load("res://textures/fx/dot.png")
	ring_tex = load("res://textures/fx/ring.png")
	_shock_shader = Shader.new()
	_shock_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float progress = 0.0;
uniform float strength = 0.06;
uniform vec4 tint : source_color = vec4(1.0, 0.95, 0.7, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz),0,0,0), vec4(0,length(MODEL_MATRIX[1].xyz),0,0), vec4(0,0,1,0), vec4(0,0,0,1));
}
void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float w = 0.10 + 0.12 * progress;
	float ring = smoothstep(w, 0.0, abs(r - progress));
	float inner = smoothstep(progress, 0.0, r) * 0.25;
	float fade = (1.0 - progress);
	float k = (ring + inner) * fade * clamp(strength * 9.0, 0.25, 1.0);
	ALBEDO = tint.rgb * k;
	ALPHA = k;
}
"""

func set_quality(q: float) -> void:
	_quality = q

func _mat(tex: Texture2D, col: Color, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	return m

func _quad(size: float, m: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	return q

func _one_shot(p: CPUParticles3D, life: float) -> void:
	if debug_only != "" and p.get_meta("dbg", "") != debug_only:
		p.free()
		return
	p.one_shot = true
	if p.explosiveness < 0.6:
		p.explosiveness = 0.85
	p.emitting = true
	add_child(p)
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

func _grad(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	return g

func _curve(pts: Array) -> Curve:
	var c := Curve.new()
	c.max_value = 4.0
	for p in pts:
		c.add_point(p)
	return c

## Main fart blast: directional gas cloud + dense core + shockwave + floor dust.
func fart_blast(origin: Vector3, dir: Vector3, power: float, tint: Color) -> void:
	var p := clampf(power, 0.1, 1.6)
	var cloud := CPUParticles3D.new()
	cloud.amount = int((14 + 50 * p) * _quality)
	cloud.lifetime = 1.3 + p * 1.2
	cloud.mesh = _quad(0.5 + p * 0.5, _mat(puff_tex, Color(1, 1, 1, 1)))
	cloud.direction = dir.normalized() + Vector3(0, 0.15, 0)
	cloud.spread = 22 + p * 12
	cloud.initial_velocity_min = 2.0 + 6.0 * p
	cloud.initial_velocity_max = 4.0 + 12.0 * p
	cloud.damping_min = 4.0 + 4.0 * p
	cloud.damping_max = 8.0 + 6.0 * p
	cloud.gravity = Vector3(0, 0.35, 0)
	cloud.scale_amount_min = 0.6
	cloud.scale_amount_max = 1.4
	cloud.scale_amount_curve = _curve([Vector2(0, 0.3), Vector2(0.25, 1.2), Vector2(1, 2.6)])
	cloud.angle_min = 0
	cloud.angle_max = 360
	cloud.angular_velocity_min = -40
	cloud.angular_velocity_max = 40
	var t2 := tint.darkened(0.25)
	cloud.color_ramp = _grad([Color(tint, 0.0), Color(tint, 0.75), Color(t2, 0.45), Color(t2, 0.0)], [0.0, 0.08, 0.5, 1.0])
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	cloud.emission_sphere_radius = 0.12
	cloud.position = origin
	cloud.set_meta("dbg", "cloud")
	_one_shot(cloud, cloud.lifetime)
	# bright compressed-air core / streaks
	var core := CPUParticles3D.new()
	core.amount = int((8 + 20 * p) * _quality)
	core.lifetime = 0.35
	core.mesh = _quad(0.18 + 0.2 * p, _mat(dot_tex, Color(1, 1, 0.85, 1), true))
	core.direction = dir
	core.spread = 18
	core.initial_velocity_min = 8 + 10 * p
	core.initial_velocity_max = 14 + 16 * p
	core.damping_min = 20
	core.damping_max = 30
	core.gravity = Vector3.ZERO
	core.color_ramp = _grad([Color(1, 0.95, 0.7, 0.9), Color(0.9, 1, 0.6, 0.0)], [0.0, 1.0])
	core.position = origin
	core.set_meta("dbg", "core")
	_one_shot(core, core.lifetime)
	# air distortion
	if p > 0.25:
		shockwave(origin + dir * (0.4 + p * 0.6), 1.5 + p * 4.0, 0.035 + 0.04 * p, tint)
	# floor dust kicked by the blast
	if p > 0.35 and origin.y < 1.6:
		dust(Vector3(origin.x, 0.05, origin.z) + dir * 0.8, p, dir)
	# lingering stink (slow, wide, long-lived)
	var linger := CPUParticles3D.new()
	linger.amount = int((6 + 10 * p) * _quality)
	linger.lifetime = 3.5
	linger.mesh = _quad(0.9 + 0.8 * p, _mat(puff_tex, Color(1, 1, 1, 1)))
	linger.direction = dir
	linger.spread = 40
	linger.initial_velocity_min = 0.5
	linger.initial_velocity_max = 2.0 + p * 2.0
	linger.damping_min = 1.0
	linger.damping_max = 2.0
	linger.gravity = Vector3(0, 0.08, 0)
	linger.scale_amount_min = 0.8
	linger.scale_amount_max = 1.3
	linger.angle_max = 360
	linger.scale_amount_curve = _curve([Vector2(0, 0.5), Vector2(1, 2.2)])
	linger.color_ramp = _grad([Color(tint, 0.0), Color(tint, 0.28), Color(tint.darkened(0.2), 0.0)], [0.0, 0.2, 1.0])
	linger.position = origin + dir * (0.5 + p)
	linger.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	linger.emission_sphere_radius = 0.3
	linger.set_meta("dbg", "linger")
	linger.explosiveness = 0.5
	_one_shot(linger, 3.5)

func shockwave(pos: Vector3, size: float, strength: float, tint := Color(1, 0.95, 0.7)) -> void:
	if debug_only != "" and debug_only != "ring":
		return
	# expanding air ring (additive sprite)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var rm2 := StandardMaterial3D.new()
	rm2.albedo_texture = ring_tex
	rm2.albedo_color = Color(tint, clampf(strength * 8.0, 0.3, 0.9))
	rm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm2.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm2.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = rm2
	mi.mesh = q
	mi.position = pos
	mi.scale = Vector3.ONE * 0.3
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(rm2, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(mi.queue_free)
	# flat ground ring
	if pos.y < 2.0:
		var ring := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(1, 1)
		var rm := StandardMaterial3D.new()
		rm.albedo_texture = ring_tex
		rm.albedo_color = Color(tint, 0.55)
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pm.material = rm
		ring.mesh = pm
		ring.position = Vector3(pos.x, 0.03, pos.z)
		ring.scale = Vector3.ONE * 0.3
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		var tr := create_tween().set_parallel(true)
		tr.tween_property(ring, "scale", Vector3.ONE * size * 1.3, 0.5).set_ease(Tween.EASE_OUT)
		tr.tween_property(rm, "albedo_color:a", 0.0, 0.5)
		tr.chain().tween_callback(ring.queue_free)

func dust(pos: Vector3, power: float, dir := Vector3.ZERO) -> void:
	var p := clampf(power, 0.1, 1.5)
	var d := CPUParticles3D.new()
	d.amount = int((10 + 26 * p) * _quality)
	d.lifetime = 1.2 + p
	d.mesh = _quad(0.35 + 0.35 * p, _mat(puff_tex, Color(1, 1, 1, 1)))
	d.direction = Vector3(dir.x, 0.25, dir.z) if dir != Vector3.ZERO else Vector3(0, 0.3, 0)
	d.spread = 180 if dir == Vector3.ZERO else 70
	d.flatness = 0.7
	d.initial_velocity_min = 1.5 + 2.5 * p
	d.initial_velocity_max = 3.0 + 6.0 * p
	d.damping_min = 3
	d.damping_max = 6
	d.gravity = Vector3(0, 0.2, 0)
	d.scale_amount_curve = _curve([Vector2(0, 0.4), Vector2(1, 2.0)])
	d.color_ramp = _grad([Color(0.75, 0.68, 0.58, 0.0), Color(0.75, 0.68, 0.58, 0.55), Color(0.6, 0.55, 0.5, 0.0)], [0.0, 0.1, 1.0])
	d.position = pos
	d.set_meta("dbg", "dust")
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	d.emission_sphere_radius = 0.2
	_one_shot(d, d.lifetime)

func explosion(pos: Vector3, tint: Color) -> void:
	# flash light
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.35)
	l.light_energy = 9.0
	l.omni_range = 12.0
	l.position = pos + Vector3(0, 0.5, 0)
	add_child(l)
	var tl := create_tween()
	tl.tween_property(l, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_OUT)
	tl.tween_callback(l.queue_free)
	# fireball-ish gas core (additive)
	var fire := CPUParticles3D.new()
	fire.amount = int(40 * _quality)
	fire.lifetime = 0.7
	fire.mesh = _quad(1.0, _mat(puff_tex, Color(1, 1, 1, 1), true))
	fire.direction = Vector3.UP
	fire.spread = 180
	fire.initial_velocity_min = 4
	fire.initial_velocity_max = 10
	fire.damping_min = 8
	fire.damping_max = 14
	fire.gravity = Vector3(0, 2, 0)
	fire.scale_amount_curve = _curve([Vector2(0, 0.6), Vector2(1, 2.4)])
	fire.color_ramp = _grad([Color(1, 0.95, 0.6, 1), Color(1, 0.6, 0.2, 0.8), Color(0.6, 0.5, 0.2, 0.0)], [0.0, 0.3, 1.0])
	fire.position = pos
	_one_shot(fire, 0.7)
	# big stink mushroom
	var cloud := CPUParticles3D.new()
	cloud.amount = int(70 * _quality)
	cloud.lifetime = 3.2
	cloud.mesh = _quad(1.3, _mat(puff_tex, Color(1, 1, 1, 1)))
	cloud.direction = Vector3.UP
	cloud.spread = 180
	cloud.initial_velocity_min = 3
	cloud.initial_velocity_max = 9
	cloud.damping_min = 3
	cloud.damping_max = 5
	cloud.gravity = Vector3(0, 0.9, 0)
	cloud.angle_max = 360
	cloud.scale_amount_curve = _curve([Vector2(0, 0.5), Vector2(0.3, 1.6), Vector2(1, 3.0)])
	cloud.color_ramp = _grad([Color(tint, 0.0), Color(tint, 0.85), Color(tint.darkened(0.35), 0.5), Color(tint.darkened(0.5), 0.0)], [0.0, 0.05, 0.5, 1.0])
	cloud.position = pos
	_one_shot(cloud, 3.2)
	shockwave(pos, 12.0, 0.12, Color(1, 0.8, 0.4))
	dust(Vector3(pos.x, 0.1, pos.z), 1.5)

func text_pop(pos: Vector3, text: String, col: Color, size := 1.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 120
	l.pixel_size = 0.0035 * size
	l.modulate = col
	l.outline_modulate = Color(0.08, 0.04, 0.02)
	l.outline_size = 28
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.render_priority = 10
	l.outline_render_priority = 9
	l.position = pos
	l.scale = Vector3.ONE * 0.2
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.15, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector3.ONE, 0.08)
	tw.parallel().tween_property(l, "position:y", pos.y + 0.6, 1.1)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
