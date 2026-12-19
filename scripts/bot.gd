extends RefCounted
## Komputerowy przeciwnik: podchodzi, odwraca się tyłem, ładuje i strzela, robi uniki.

var difficulty := 1   # 0 easy, 1 normal, 2 hard
var _target_charge := 0.8
var _think_t := 0.0
var _strafe := 1.0
var _hold := false
var _rng := RandomNumberGenerator.new()
var _taunt_cd := 4.0

func _init() -> void:
	_rng.randomize()
	_new_target()

func _new_target() -> void:
	match difficulty:
		0: _target_charge = _rng.randf_range(0.35, 0.9)
		1: _target_charge = _rng.randf_range(0.55, 1.12)
		_: _target_charge = _rng.randf_range(0.85, 1.18)
	# values > 1.0 mean: hold into the overload zone (risky, but can be "perfect")

func think(delta: float, me: Node, foe: Node, cam_basis: Basis) -> Dictionary:
	var out := {"move": Vector2.ZERO, "charge": false, "jump": false, "dodge": false, "special": false, "taunt": false}
	if foe == null:
		return out
	_think_t -= delta
	_taunt_cd -= delta
	var to: Vector3 = foe.global_position - me.global_position
	to.y = 0
	var dist := to.length()
	var dirw := to.normalized() if dist > 0.01 else Vector3.FORWARD
	if foe.is_down():
		# opponent on the floor: maybe taunt, else line up a juggle shot
		if _taunt_cd <= 0.0 and dist > 3.0 and _rng.randf() < 0.02:
			out.taunt = true
			_taunt_cd = 8.0
			return out
	# convert world dir to stick space
	var desired := Vector3.ZERO
	if dist > 4.2:
		desired = dirw
	elif dist < 1.8:
		desired = -dirw
	else:
		desired = dirw.cross(Vector3.UP) * _strafe * 0.5
	if _think_t <= 0.0:
		_think_t = _rng.randf_range(0.6, 1.4)
		_strafe = -_strafe if _rng.randf() < 0.4 else _strafe
	# charging decision
	var in_range := dist < 5.5
	if me.charging:
		_hold = true
		var lvl: float = me.charge + me.overload * 0.3
		if lvl >= _target_charge or (me.overload > 0.75):
			_hold = false
			_new_target()
		if dist > 7.5 and me.overload <= 0.0:
			_hold = false
	elif in_range and me.cooldown <= 0.0 and not foe.is_down() or (foe.is_down() and dist < 4.0 and me.cooldown <= 0.0):
		_hold = _rng.randf() < (0.04 + 0.03 * difficulty) * 60.0 * delta
	out.charge = _hold
	# dodge incoming big charge
	if foe.charging and foe.charge > 0.7 and dist < 4.5 and me.dodge_cd <= 0.0 and not me.charging:
		if _rng.randf() < (0.01 + 0.015 * difficulty) * 60.0 * delta:
			out.dodge = true
			desired = dirw.cross(Vector3.UP) * _strafe
	# special
	if me.special_cd <= 0.0 and dist < 3.6 and not me.charging and _rng.randf() < 0.01 * 60.0 * delta:
		out.special = true
	if me.is_on_floor() and _rng.randf() < 0.002 * 60.0 * delta:
		out.jump = true
	var mv := Vector2(desired.dot(cam_basis.x), desired.dot(cam_basis.z))
	out.move = mv.limit_length(1.0)
	return out
