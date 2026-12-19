extends CharacterBody3D
## Zawodnik: ruch, ładowanie, podmuch, przeładowanie, eksplozja, ragdoll.

const L_WORLD := 1
const L_PROPS := 2
const L_FIGHTERS := 4

const RagdollScript := preload("res://scripts/ragdoll.gd")
const PoseFxScript := preload("res://scripts/pose_fx.gd")
const Retarget := preload("res://scripts/retarget.gd")
const KK_CLIPS := {"Jump_Start": false, "Jump_Idle": true, "Jump_Land": false, "Hit_A": false, "Hit_B": false, "Lie_StandUp": false, "Cheer": true, "Dodge_Forward": false, "Interact": false}
static var _kk_cache := {}

enum St { NORMAL, STAGGER, RAGDOLL, DODGE, TAUNT, KO, FROZEN, GETUP, CELEBRATE }

signal released(f, power: float, origin: Vector3, dir: Vector3, perfect: bool)
signal exploded(f, pos: Vector3)
signal special_used(f, kind: String)
signal damaged(f, amount: float)
signal landed_slam(f, pos: Vector3)

var def: Dictionary
var game: Node
var index := 0
var opponent: Node = null

# stats
var max_hp := 100.0
var hp := 100.0
var charge_time := 1.2
var overload_time := 0.8
var power_mult := 1.0
var resist := 1.0
var move_speed := 5.0
var jump_speed := 7.5
var belly_factor := 1.0
var base_belly := 0.0

# state
var state := St.NORMAL
var state_t := 0.0
var yaw := 0.0
var charging := false
var charge := 0.0
var overload := 0.0
var cooldown := 0.0
var dodge_cd := 0.0
var special_cd := 0.0
var taunt_buff := 0.0
var invuln := 0.0
var slam_pending := false
var triple_left := 0
var triple_t := 0.0
var dodge_dir := Vector3.ZERO
var ko_time := 0.0
var input := {}
var _last_charge_in := false

# visual smoothed params read by pose_fx
var vis_charge := 0.0
var vis_overload := 0.0
var vis_taunt := 0.0
var vis_air := 0.0
var vis_jolt := 0.0
var vis_stagger := 0.0

var model: Node3D
var pivot: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var ragdoll
var posefx
var _cur_anim := ""
var _hit_anim := "Hit_A"
var _air_t := 0.0
var _land_t := 0.0
var _getup_len := 1.4
var _charge_snd: AudioStreamPlayer
var _gurgle_snd: AudioStreamPlayer
var _alarm_snd: AudioStreamPlayer
var _vapor: CPUParticles3D
var _steam: CPUParticles3D
var _danger_light: OmniLight3D
var _shadow_blob: MeshInstance3D

static var _shared_anims := {}
static var _src_rest := {}

func setup(d: Dictionary, g: Node, idx: int) -> void:
	def = d
	game = g
	index = idx
	charge_time = d.charge_time
	overload_time = d.overload_time
	power_mult = d.power
	resist = d.resist
	move_speed = d.speed
	jump_speed = d.jump
	belly_factor = d.belly
	base_belly = d.get("base_belly", 0.0)
	max_hp = 100.0
	hp = max_hp
	collision_layer = L_FIGHTERS
	collision_mask = L_WORLD | L_PROPS | L_FIGHTERS
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = d.height
	cs.shape = cap
	cs.position.y = d.height / 2.0
	add_child(cs)
	pivot = Node3D.new()
	add_child(pivot)
	_load_model()
	_make_fx_nodes()

func _load_model() -> void:
	model = (load(def.model) as PackedScene).instantiate()
	_strip(model)
	pivot.add_child(model)
	model.scale = Vector3.ONE * def.model_scale
	skel = _find(model, "Skeleton3D") as Skeleton3D
	anim = _find(model, "AnimationPlayer") as AnimationPlayer
	for mi in _all(model, "MeshInstance3D"):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_install_animations()
	posefx = PoseFxScript.new()
	posefx.fighter = self
	skel.add_child(posefx)
	ragdoll = RagdollScript.new()
	skel.add_child(ragdoll)
	ragdoll.hard_impact.connect(_on_ragdoll_impact)
	_play("Idle")

func _strip(n: Node) -> void:
	for c in n.get_children():
		if c is Camera3D or c is Light3D:
			n.remove_child(c)
			c.queue_free()
		else:
			_strip(c)

func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null

func _all(n: Node, cls: String, out: Array = []) -> Array:
	if n.get_class() == cls:
		out.append(n)
	for c in n.get_children():
		_all(c, cls, out)
	return out

## Animations come from the Soldier rig and are retargeted (rest-relative) to any Mixamo rig.
func _install_animations() -> void:
	if _shared_anims.is_empty():
		var src: Node = (load("res://models/Soldier.glb") as PackedScene).instantiate()
		var sap := _find(src, "AnimationPlayer") as AnimationPlayer
		var ssk := _find(src, "Skeleton3D") as Skeleton3D
		for i in ssk.get_bone_count():
			_src_rest[ssk.get_bone_name(i)] = ssk.get_bone_rest(i)
		for n in ["Idle", "Run", "Walk"]:
			_shared_anims[n] = sap.get_animation(n)
		src.free()
	var lib := AnimationLibrary.new()
	for n in _shared_anims:
		lib.add_animation(n, _retarget(_shared_anims[n]))
	# extra motion-captured style clips (KayKit, CC0) retargeted onto this skeleton
	if not _kk_cache.has(def.id):
		var rx := model.global_transform.affine_inverse() * skel.global_transform
		var path := "Character/Skeleton3D"
		var kk := {}
		for clip in KK_CLIPS:
			var a: Animation = Retarget.bake(clip, skel, rx, path, KK_CLIPS[clip])
			if a:
				kk[clip] = a
		_kk_cache[def.id] = kk
	for clip in _kk_cache[def.id]:
		lib.add_animation(clip, _kk_cache[def.id][clip])
	anim.add_animation_library("fx", lib)

func _retarget(src: Animation) -> Animation:
	var a: Animation = src.duplicate(true)
	a.loop_mode = Animation.LOOP_LINEAR
	for t in range(a.get_track_count() - 1, -1, -1):
		var path := a.track_get_path(t)
		var bone := String(path.get_concatenated_subnames())
		var bi := skel.find_bone(bone)
		var typ := a.track_get_type(t)
		if bi < 0 or not _src_rest.has(bone):
			a.remove_track(t)
			continue
		if typ == Animation.TYPE_ROTATION_3D:
			var sr: Quaternion = (_src_rest[bone] as Transform3D).basis.get_rotation_quaternion()
			var dr: Quaternion = skel.get_bone_rest(bi).basis.get_rotation_quaternion()
			for k in a.track_get_key_count(t):
				var q: Quaternion = a.track_get_key_value(t, k)
				a.track_set_key_value(t, k, (dr * (sr.inverse() * q)).normalized())
		elif typ == Animation.TYPE_POSITION_3D and bone == "mixamorig_Hips":
			var so: Vector3 = (_src_rest[bone] as Transform3D).origin
			var dt: Transform3D = skel.get_bone_rest(bi)
			var sr2: Basis = (_src_rest[bone] as Transform3D).basis
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				# express offset in source hips-rest frame, re-apply in target frame
				var local_off: Vector3 = sr2.inverse() * (v - so)
				a.track_set_key_value(t, k, dt.origin + dt.basis.orthonormalized() * local_off * 0.9)
		else:
			a.remove_track(t)
	return a

func _play(n: String, blend := 0.2, speed := 1.0, restart := false) -> void:
	anim.speed_scale = speed
	if _cur_anim == n and not restart:
		return
	if not anim.has_animation("fx/" + n):
		n = "Idle"
	_cur_anim = n
	anim.play("fx/" + n, blend)
	if restart:
		anim.seek(0.0, true)

func _make_fx_nodes() -> void:
	var puff := load("res://textures/fx/puff.png")
	_vapor = CPUParticles3D.new()
	_vapor.emitting = false
	_vapor.amount = 24
	_vapor.lifetime = 0.9
	_vapor.local_coords = false
	_vapor.mesh = _billboard_quad(puff, Color(0.85, 0.9, 0.55, 0.35), 0.25)
	_vapor.direction = Vector3(0, 0.3, -1)
	_vapor.spread = 35
	_vapor.initial_velocity_min = 0.3
	_vapor.initial_velocity_max = 1.0
	_vapor.gravity = Vector3(0, 0.4, 0)
	_vapor.scale_amount_min = 0.4
	_vapor.scale_amount_max = 1.2
	_vapor.scale_amount_curve = _curve([0.0, 0.3, 1.0], [0.2, 1.0, 1.6])
	_vapor.color_ramp = _alpha_ramp()
	_vapor.position = Vector3(0, def.height * 0.5, -0.22)
	pivot.add_child(_vapor)
	_steam = CPUParticles3D.new()
	_steam.emitting = false
	_steam.amount = 30
	_steam.lifetime = 0.8
	_steam.local_coords = false
	_steam.mesh = _billboard_quad(puff, Color(1, 1, 1, 0.55), 0.18)
	_steam.direction = Vector3(0, 1, 0)
	_steam.spread = 25
	_steam.initial_velocity_min = 1.5
	_steam.initial_velocity_max = 2.8
	_steam.gravity = Vector3.ZERO
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam.emission_sphere_radius = 0.12
	_steam.scale_amount_curve = _curve([0.0, 1.0], [0.4, 2.0])
	_steam.color_ramp = _alpha_ramp()
	_steam.position = Vector3(0, def.height * 0.97, 0.0)
	pivot.add_child(_steam)
	_danger_light = OmniLight3D.new()
	_danger_light.light_color = Color(1.0, 0.25, 0.1)
	_danger_light.light_energy = 0.0
	_danger_light.omni_range = 3.0
	_danger_light.position = Vector3(0, 1.0, 0)
	add_child(_danger_light)
	_charge_snd = _loop_player("charge")
	_gurgle_snd = _loop_player("gurgle")
	_alarm_snd = _loop_player("overload")

func _loop_player(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamWAV = (load("res://audio/%s.wav" % n) as AudioStreamWAV).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate) - 1
	p.stream = s
	p.bus = "SFX"
	p.volume_db = -60
	add_child(p)
	return p

static func _billboard_quad(t: Texture2D, col: Color, size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	return q

static func _curve(xs: Array, ys: Array) -> Curve:
	var c := Curve.new()
	c.max_value = 3.0
	for i in xs.size():
		c.add_point(Vector2(xs[i], ys[i]))
	return c

static func _alpha_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.15, Color(1, 1, 1, 1))
	g.add_point(0.6, Color(1, 1, 1, 0.6))
	return g

# ------------------------------------------------------------------ helpers
func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func butt_pos() -> Vector3:
	return global_position + Vector3(0, def.height * 0.48, 0) - forward() * 0.28

func center_pos() -> Vector3:
	if ragdoll_active() and ragdoll.torso_body():
		return ragdoll.torso_body().global_position
	return global_position + Vector3(0, def.height * 0.55, 0)

func head_pos() -> Vector3:
	if ragdoll_active() and ragdoll.parts.size() > 2:
		return ragdoll.parts[2].rb.global_position + Vector3(0, 0.4, 0)
	return global_position + Vector3(0, def.height + 0.35, 0)

func ragdoll_active() -> bool:
	return ragdoll != null and ragdoll.simulating

func is_down() -> bool:
	return state == St.RAGDOLL or state == St.KO

func can_act() -> bool:
	return state == St.NORMAL or state == St.TAUNT

func charge_ratio() -> float:
	return charge

# ------------------------------------------------------------------ main loop
func _physics_process(delta: float) -> void:
	if state == St.FROZEN:
		_update_visuals(delta)
		return
	state_t += delta
	cooldown = maxf(cooldown - delta, 0.0)
	dodge_cd = maxf(dodge_cd - delta, 0.0)
	special_cd = maxf(special_cd - delta, 0.0)
	invuln = maxf(invuln - delta, 0.0)
	taunt_buff = maxf(taunt_buff - delta, 0.0)
	var mv: Vector2 = input.get("move", Vector2.ZERO)
	var want_charge: bool = input.get("charge", false)

	match state:
		St.RAGDOLL, St.KO:
			_ragdoll_follow(delta)
			_update_visuals(delta)
			return
		St.STAGGER:
			if state_t > 0.55 and is_on_floor():
				state = St.NORMAL
		St.GETUP:
			velocity.x = 0
			velocity.z = 0
			if state_t >= _getup_len:
				state = St.NORMAL
				invuln = 0.4
		St.CELEBRATE:
			velocity.x = move_toward(velocity.x, 0, 20 * delta)
			velocity.z = move_toward(velocity.z, 0, 20 * delta)
		St.DODGE:
			velocity.x = dodge_dir.x * 11.0 * (1.0 - state_t / 0.38)
			velocity.z = dodge_dir.z * 11.0 * (1.0 - state_t / 0.38)
			if state_t >= 0.4:
				state = St.NORMAL
		St.TAUNT:
			if state_t > 1.3 or mv.length() > 0.5:
				state = St.NORMAL
				taunt_buff = 6.0
				game.text_pop(head_pos(), "+GAZ!", Color(0.6, 1, 0.3), 0.8)

	# ----- facing & movement
	var cam_basis: Basis = game.cam_yaw_basis()
	var wish := (cam_basis.x * mv.x + cam_basis.z * mv.y)
	wish.y = 0
	if wish.length() > 1.0:
		wish = wish.normalized()
	var spd := move_speed
	if charging:
		spd *= 0.38 if overload <= 0.0 else 0.15
	if state == St.NORMAL:
		var target_v := wish * spd
		var accel := 30.0 if is_on_floor() else 8.0
		velocity.x = move_toward(velocity.x, target_v.x, accel * delta)
		velocity.z = move_toward(velocity.z, target_v.z, accel * delta)
		var face_target := yaw
		if charging and opponent and not opponent.is_down():
			var away: Vector3 = global_position - opponent.global_position
			face_target = atan2(away.x, away.z)
		elif charging and opponent:
			var away2: Vector3 = global_position - opponent.center_pos()
			face_target = atan2(away2.x, away2.z)
		elif wish.length() > 0.15:
			face_target = atan2(wish.x, wish.z)
		yaw = lerp_angle(yaw, face_target, clampf(delta * (14.0 if not charging else 9.0), 0, 1))
	elif state == St.STAGGER:
		velocity.x = move_toward(velocity.x, 0, 12 * delta)
		velocity.z = move_toward(velocity.z, 0, 12 * delta)

	if not is_on_floor():
		velocity.y -= 22.0 * delta
	elif velocity.y < 0:
		velocity.y = -0.5

	# ----- actions
	if can_act():
		if input.get("jump", false) and is_on_floor():
			velocity.y = jump_speed
			_air_t = 0.0
			_play("Jump_Start", 0.08, 1.4, true)
			game.sfx("jump", -6, randf_range(0.9, 1.15))
			if state == St.TAUNT:
				state = St.NORMAL
		if input.get("dodge", false) and dodge_cd <= 0.0 and is_on_floor():
			_start_dodge(wish)
		elif input.get("special", false) and special_cd <= 0.0 and not charging:
			_special()
		elif input.get("taunt", false) and state == St.NORMAL and not charging and is_on_floor():
			state = St.TAUNT
			state_t = 0.0
			game.sfx(def.voice + "_hah", -2, randf_range(0.95, 1.1))
			game.sfx("fart_squeak_1", -10, 1.4)

	# ----- charging logic
	if state == St.NORMAL:
		if want_charge and cooldown <= 0.0 and triple_left == 0:
			if not charging:
				charging = true
				charge = 0.0
				overload = 0.0
			var rate := 1.0 / charge_time * (1.35 if taunt_buff > 0.0 else 1.0)
			if charge < 1.0:
				charge = minf(charge + rate * delta, 1.0)
			else:
				overload += delta / overload_time
				if overload >= 1.0:
					_explode()
		elif charging and not want_charge:
			_release()
	elif charging:
		_cancel_charge()

	# triple puff special
	if triple_left > 0:
		triple_t -= delta
		if triple_t <= 0.0:
			triple_left -= 1
			triple_t = 0.2
			var p := 0.38 if triple_left > 0 else 0.62
			if opponent:
				var away3: Vector3 = global_position - opponent.global_position
				yaw = atan2(away3.x, away3.z)
			_do_release(p, false, true)

	var was_air := not is_on_floor()
	move_and_slide()
	_push_props()
	if slam_pending and is_on_floor() and state_t > 0.25:
		slam_pending = false
		landed_slam.emit(self, global_position)
	if was_air and is_on_floor() and velocity.y <= 0.0 and state == St.NORMAL:
		pass
	_clamp_to_room()
	_update_visuals(delta)
	_update_audio(delta)
	_last_charge_in = want_charge

func _clamp_to_room() -> void:
	var lim: Vector4 = game.arena_limits()
	global_position.x = clampf(global_position.x, lim.x, lim.y)
	global_position.z = clampf(global_position.z, lim.z, lim.w)
	if global_position.y < -2.0:
		global_position = Vector3(0, 1, 0)
		velocity = Vector3.ZERO

func _push_props() -> void:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var o := col.get_collider()
		if o is RigidBody3D:
			var rb := o as RigidBody3D
			var dir := -col.get_normal()
			dir.y = 0.0
			rb.apply_impulse(dir.normalized() * clampf(velocity.length(), 0, 6) * 0.6, col.get_position() - rb.global_position)

func _start_dodge(wish: Vector3) -> void:
	_cancel_charge()
	state = St.DODGE
	state_t = 0.0
	dodge_cd = 0.75
	invuln = 0.35
	dodge_dir = wish.normalized() if wish.length() > 0.2 else -forward()
	yaw = atan2(dodge_dir.x, dodge_dir.z)
	game.sfx("whoosh", -4, randf_range(0.9, 1.2))

func _special() -> void:
	special_cd = def.special_cd
	match def.special:
		"slam":
			velocity.y = 10.5
			slam_pending = true
			state_t = 0.0
			game.sfx(def.voice + "_aaa", -3, 1.0)
			game.text_pop(head_pos(), "BĄK ARTYLERYJSKI!", Color(1, 0.75, 0.2), 0.9)
			special_used.emit(self, "slam")
		"triple":
			triple_left = 3
			triple_t = 0.0
			game.text_pop(head_pos(), "SERIA Z KALOSZA!", Color(1, 0.5, 0.8), 0.9)
			special_used.emit(self, "triple")

func _cancel_charge() -> void:
	charging = false
	charge = 0.0
	overload = 0.0

func _release() -> void:
	var p: float
	var perfect := false
	if overload > 0.0:
		if overload < 0.38:
			perfect = true
			p = 1.35
		else:
			p = 1.15 + overload * 0.15
	else:
		p = maxf(charge, 0.12)
	_do_release(p, perfect, false)
	charging = false
	charge = 0.0
	overload = 0.0
	cooldown = 0.22 + p * 0.25

func _do_release(p: float, perfect: bool, quick: bool) -> void:
	var dir := -forward()
	var power := p * power_mult
	vis_jolt = 1.0
	# recoil: the fart propels the farter forward like a jet
	var push := forward() * (2.5 + 6.5 * p) + Vector3.UP * (0.8 + 2.5 * p)
	if not is_on_floor():
		push.y += 2.5 * p
	velocity += push
	released.emit(self, power, butt_pos(), dir, perfect)

func _explode() -> void:
	charging = false
	charge = 0.0
	overload = 0.0
	var pos := center_pos()
	exploded.emit(self, pos)
	take_damage(28.0, true)
	var v := Vector3(randf_range(-2, 2), 13.0, randf_range(-2, 2)) - forward() * 3.0
	go_ragdoll(v, 14.0, 2.4)

# ------------------------------------------------------------------ getting hit
func receive_blast(dir: Vector3, strength: float, damage: float, from: Node) -> bool:
	if state == St.KO:
		if ragdoll_active():
			ragdoll.push(dir * strength * 0.6)
		return false
	if invuln > 0.0:
		if state == St.DODGE:
			game.text_pop(head_pos(), "UNIK!", Color(0.6, 0.9, 1.0), 0.7)
		return false
	take_damage(damage)
	var s := strength / resist
	if ragdoll_active():
		ragdoll.push(dir * s * 0.7 + Vector3.UP * s * 0.25)
		return true
	_cancel_charge()
	if s > 6.5 or hp <= 0.0:
		go_ragdoll(dir * s + Vector3.UP * (2.5 + s * 0.35), 7.0, 1.3 + clampf(s / 14.0, 0, 1.4))
	else:
		state = St.STAGGER
		state_t = 0.0
		velocity = dir * s * 1.1 + Vector3.UP * 2.0
		game.sfx(def.voice + "_ugh", -4, randf_range(0.95, 1.1))
		_hit_anim = "Hit_A" if randf() < 0.5 else "Hit_B"
		_play(_hit_anim, 0.05, 1.3, true)
	return true

func take_damage(amount: float, self_inflicted := false) -> void:
	if state == St.KO:
		return
	hp = maxf(hp - amount, 0.0)
	damaged.emit(self, amount)
	if hp <= 0.0:
		ko_time = 0.0

func go_ragdoll(v: Vector3, spin: float, down_time: float) -> void:
	_cancel_charge()
	slam_pending = false
	triple_left = 0
	pivot.rotation = Vector3.ZERO
	state = St.KO if hp <= 0.0 else St.RAGDOLL
	state_t = 0.0
	ko_time = down_time
	collision_layer = 0
	collision_mask = L_WORLD
	velocity = Vector3.ZERO
	# make sure current pose is evaluated before capturing bones
	ragdoll.start(skel, game.world_root(), v, spin)
	for part in ragdoll.parts:
		(part.rb as Node).set_meta("fighter", self)
	game.sfx(def.voice + "_oh", -2, randf_range(0.95, 1.08))

func _on_ragdoll_impact(sp: float, pos: Vector3) -> void:
	game.sfx("thud_%d" % (randi() % 3 + 1), clampf(-14 + sp, -14, 0), randf_range(0.85, 1.1))
	if sp > 7.0 and state != St.KO:
		take_damage(minf((sp - 7.0) * 1.2, 8.0))
	if sp > 5.0:
		game.dust(pos, clampf(sp / 12.0, 0.2, 1.0))

func _ragdoll_follow(delta: float) -> void:
	var hb: RigidBody3D = ragdoll.hips_body()
	if hb == null:
		return
	var hp_pos := hb.global_position
	global_position = Vector3(hp_pos.x, maxf(hp_pos.y - 1.0, 0.0), hp_pos.z)
	if state == St.KO:
		return
	if state_t > ko_time and ragdoll.average_speed() < 1.2:
		_get_up()
	elif state_t > ko_time + 3.0:
		_get_up()

func _get_up() -> void:
	var hb: RigidBody3D = ragdoll.hips_body()
	var tb: RigidBody3D = ragdoll.torso_body()
	var p := hb.global_position
	var face_up := tb.global_transform.basis.z.y if tb else 0.0
	var tor_dir: Vector3 = (tb.global_position - hb.global_position) if tb else Vector3.FORWARD
	tor_dir.y = 0
	ragdoll.stop()
	global_position = Vector3(p.x, 0.05, p.z)
	var lim: Vector4 = game.arena_limits()
	global_position.x = clampf(global_position.x, lim.x, lim.y)
	global_position.z = clampf(global_position.z, lim.z, lim.w)
	collision_layer = L_FIGHTERS
	collision_mask = L_WORLD | L_PROPS | L_FIGHTERS
	velocity = Vector3.ZERO
	# the Lie_StandUp clip starts lying on the back with the head towards model +X
	if tor_dir.length() > 0.1:
		yaw = atan2(-tor_dir.z, tor_dir.x)
	pivot.rotation = Vector3.ZERO
	pivot.position = Vector3.ZERO
	state = St.GETUP
	state_t = 0.0
	_getup_len = 2.33 / 1.7
	_play("Lie_StandUp", 0.0, 1.7, true)
	invuln = _getup_len + 0.4
	game.sfx(def.voice + "_ugh", -6, 0.9)

func reset_for_round(pos: Vector3, face_yaw: float) -> void:
	if ragdoll_active():
		ragdoll.stop()
	hp = max_hp
	state = St.NORMAL
	state_t = 0.0
	charging = false
	charge = 0.0
	overload = 0.0
	cooldown = 0.0
	special_cd = 1.0
	dodge_cd = 0.0
	taunt_buff = 0.0
	slam_pending = false
	triple_left = 0
	collision_layer = L_FIGHTERS
	collision_mask = L_WORLD | L_PROPS | L_FIGHTERS
	global_position = pos
	velocity = Vector3.ZERO
	yaw = face_yaw
	pivot.rotation = Vector3.ZERO
	pivot.position = Vector3.ZERO
	vis_charge = 0.0
	vis_overload = 0.0
	_cur_anim = ""
	_play("Idle", 0.0)

func celebrate() -> void:
	if state == St.KO or ragdoll_active():
		return
	_cancel_charge()
	state = St.CELEBRATE
	state_t = 0.0
	_play("Cheer", 0.25, 1.0, true)
	game.sfx(def.voice + "_hah", -2, 1.0)

func freeze(on: bool) -> void:
	if on:
		_cancel_charge()
		state = St.FROZEN
	elif state == St.FROZEN:
		state = St.NORMAL

# ------------------------------------------------------------------ visuals & audio
func _update_visuals(delta: float) -> void:
	pivot.rotation.y = yaw
	var k := clampf(delta * 10.0, 0, 1)
	vis_charge = lerpf(vis_charge, charge if charging else 0.0, k)
	vis_overload = lerpf(vis_overload, overload if charging else 0.0, clampf(delta * 14.0, 0, 1))
	vis_taunt = lerpf(vis_taunt, 1.0 if state == St.TAUNT else 0.0, k)
	vis_air = 0.0
	vis_jolt = maxf(vis_jolt - delta * 3.5, 0.0)
	vis_stagger = 0.0
	if state == St.RAGDOLL or state == St.KO:
		if _vapor.emitting:
			_vapor.emitting = false
		_steam.emitting = false
		_danger_light.light_energy = 0.0
		return
	# animation selection
	var hs := Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		if _air_t > 0.35 and state == St.NORMAL:
			_land_t = 0.25
			game.dust(global_position, 0.25)
		_air_t = 0.0
	else:
		_air_t += delta
	_land_t = maxf(_land_t - delta, 0.0)
	match state:
		St.GETUP:
			pass
		St.STAGGER:
			pass
		St.DODGE:
			_play("Dodge_Forward", 0.05, 1.0)
		St.CELEBRATE:
			_play("Cheer", 0.25)
		St.FROZEN:
			if _cur_anim != "Cheer" and _cur_anim != "Interact":
				_play("Idle", 0.3)
		_:
			if not is_on_floor() and _air_t > 0.12:
				if _cur_anim != "Jump_Start" or _air_t > 0.3:
					_play("Jump_Idle", 0.15)
			elif _land_t > 0.0 and not charging:
				_play("Jump_Land", 0.05, 1.5)
			elif state == St.TAUNT or charging:
				_play("Idle", 0.25, 1.0 + vis_overload * 2.0)
			elif hs > 3.2:
				_play("Run", 0.2, clampf(hs / 5.5, 0.7, 1.4))
			elif hs > 0.4:
				_play("Walk", 0.25, clampf(hs / 2.0, 0.6, 1.5))
			else:
				_play("Idle", 0.3)
	_vapor.emitting = charging and charge > 0.25
	_steam.emitting = charging and overload > 0.25
	_danger_light.light_energy = (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)) * overload * 3.0 if charging else 0.0
	# overload shake of the whole body
	if charging and overload > 0.0:
		pivot.position = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * overload * 0.05
	elif state != St.RAGDOLL:
		pivot.position.x = 0
		pivot.position.z = 0

func _update_audio(delta: float) -> void:
	var c_target := -60.0
	var g_target := -60.0
	var a_target := -60.0
	if charging:
		c_target = lerpf(-22.0, -9.0, charge)
		g_target = lerpf(-18.0, -6.0, charge)
		_charge_snd.pitch_scale = (0.55 + charge * 0.5 + overload * 0.5) * (1.25 if def.voice == "f" else 0.9)
		_gurgle_snd.pitch_scale = 0.8 + overload * 0.8
		if overload > 0.0:
			a_target = lerpf(-14.0, -3.0, overload)
			_alarm_snd.pitch_scale = 0.9 + overload * 0.5
	for pair in [[_charge_snd, c_target], [_gurgle_snd, g_target], [_alarm_snd, a_target]]:
		var p: AudioStreamPlayer = pair[0]
		var tgt: float = pair[1]
		if tgt > -59.0 and not p.playing:
			p.play()
		p.volume_db = move_toward(p.volume_db, tgt, delta * 140.0)
		if p.volume_db <= -59.0 and p.playing:
			p.stop()
