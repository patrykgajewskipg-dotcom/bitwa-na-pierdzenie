extends SkeletonModifier3D
## Proceduralne nakładki na animację: napinanie brzucha, drżenie, prowokacja, poza w locie.

var fighter: Node   # Fighter
var _bones := {}
var _t := 0.0
var _noise := FastNoiseLite.new()

func _ready() -> void:
	_noise.frequency = 2.5
	_noise.seed = randi()

func _b(name: String) -> int:
	if not _bones.has(name):
		_bones[name] = get_skeleton().find_bone("mixamorig_" + name)
	return _bones[name]

func _rot(name: String, axis: Vector3, angle: float) -> void:
	var i := _b(name)
	if i < 0 or absf(angle) < 0.0001:
		return
	var skel := get_skeleton()
	skel.set_bone_pose_rotation(i, skel.get_bone_pose_rotation(i) * Quaternion(axis, angle))

func _scale(name: String, s: Vector3) -> void:
	var i := _b(name)
	if i < 0:
		return
	get_skeleton().set_bone_pose_scale(i, s)

func _n(off: float) -> float:
	return _noise.get_noise_2d(_t * 12.0, off)

func _process_modification() -> void:
	if fighter == null or fighter.ragdoll_active():
		return
	var dt := get_process_delta_time() if is_inside_tree() else 0.016
	_t += dt
	var c: float = fighter.vis_charge      # 0..1 smoothed charge
	var o: float = fighter.vis_overload    # 0..1 smoothed overload
	var tw: float = fighter.vis_taunt      # 0..1
	var air: float = fighter.vis_air       # 0..1
	var jolt: float = fighter.vis_jolt     # 0..1 decays after release
	var stag: float = fighter.vis_stagger  # 0..1
	var belly_k: float = fighter.belly_factor

	# --- belly & butt inflation (bone scale on hips/spine with counter scale on children)
	var infl := c * 0.18 + o * 0.55 + jolt * -0.05
	infl = maxf(infl, 0.0) * belly_k
	var sh: float = 1.0 + infl * 0.55 + fighter.base_belly * 0.25
	var sb: float = 1.0 + infl + fighter.base_belly
	_scale("Hips", Vector3(sh, 1.0, sh))
	_scale("LeftUpLeg", Vector3(1.0 / sh, 1.0, 1.0 / sh))
	_scale("RightUpLeg", Vector3(1.0 / sh, 1.0, 1.0 / sh))
	_scale("Spine", Vector3(sb / sh, 1.0, sb / sh))
	_scale("Spine1", Vector3(1.0 / sb, 1.0, 1.0 / sb))

	# --- charging stance: bend forward, butt out, arms braced
	var bend := c * 0.42 + o * 0.15 + tw * 0.55
	_rot("Hips", Vector3.RIGHT, -bend * 0.35 - jolt * 0.25)
	_rot("Spine", Vector3.RIGHT, bend * 0.45)
	_rot("Spine1", Vector3.RIGHT, bend * 0.35 - o * 0.15)
	_rot("LeftArm", Vector3.FORWARD, -c * 0.5)
	_rot("RightArm", Vector3.FORWARD, c * 0.5)
	_rot("LeftForeArm", Vector3.UP, c * 0.6)
	_rot("RightForeArm", Vector3.UP, -c * 0.6)
	_rot("LeftUpLeg", Vector3.RIGHT, -c * 0.35)
	_rot("RightUpLeg", Vector3.RIGHT, -c * 0.35)
	_rot("LeftLeg", Vector3.RIGHT, c * 0.55)
	_rot("RightLeg", Vector3.RIGHT, c * 0.55)

	# --- uncontrollable trembling while overloaded
	var shake := c * c * 0.05 + o * 0.22 + o * o * 0.2
	if shake > 0.001:
		_rot("Spine2", Vector3.RIGHT, _n(1) * shake)
		_rot("Spine2", Vector3.FORWARD, _n(2) * shake)
		_rot("Head", Vector3.UP, _n(3) * shake * 1.5)
		_rot("Head", Vector3.RIGHT, _n(4) * shake - o * 0.35)
		_rot("LeftArm", Vector3.RIGHT, _n(5) * shake * 2.0)
		_rot("RightArm", Vector3.RIGHT, _n(6) * shake * 2.0)
		_rot("LeftLeg", Vector3.RIGHT, absf(_n(7)) * shake)
		_rot("RightLeg", Vector3.RIGHT, absf(_n(8)) * shake)

	# --- taunt: butt wiggle and slap
	if tw > 0.01:
		var w := sin(_t * 16.0) * 0.45 * tw
		_rot("Hips", Vector3.UP, w)
		_rot("Spine1", Vector3.UP, -w * 0.8)
		_rot("Head", Vector3.UP, 1.1 * tw)
		_rot("RightArm", Vector3.FORWARD, 0.9 * tw)
		_rot("RightForeArm", Vector3.UP, (-0.6 + sin(_t * 16.0) * 0.5) * tw)

	# --- airborne: tuck legs, flail arms
	if air > 0.01:
		_rot("LeftUpLeg", Vector3.RIGHT, -0.7 * air)
		_rot("RightUpLeg", Vector3.RIGHT, -0.5 * air)
		_rot("LeftLeg", Vector3.RIGHT, 1.1 * air)
		_rot("RightLeg", Vector3.RIGHT, 0.9 * air)
		_rot("LeftArm", Vector3.FORWARD, (-0.9 + sin(_t * 20.0) * 0.3) * air)
		_rot("RightArm", Vector3.FORWARD, (0.9 + sin(_t * 20.0 + 1.0) * 0.3) * air)

	# --- stagger: knocked back upper body
	if stag > 0.01:
		_rot("Spine", Vector3.RIGHT, -0.5 * stag)
		_rot("Head", Vector3.RIGHT, -0.4 * stag)
		_rot("LeftArm", Vector3.FORWARD, -1.0 * stag)
		_rot("RightArm", Vector3.FORWARD, 1.0 * stag)
