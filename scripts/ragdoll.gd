extends SkeletonModifier3D
## Fizyczny ragdoll: kapsuły RigidBody połączone stawami, które sterują kośćmi szkieletu.

const L_WORLD := 1
const L_PROPS := 2
const L_RAGDOLL := 8

# bone, child-bone (end of segment), radius, mass, parent-def-index
const DEFS := [
	["mixamorig_Hips", "mixamorig_Spine1", 0.15, 12.0, -1],
	["mixamorig_Spine1", "mixamorig_Neck", 0.16, 12.0, 0],
	["mixamorig_Head", "", 0.12, 5.0, 1],
	["mixamorig_LeftArm", "mixamorig_LeftForeArm", 0.06, 2.5, 1],
	["mixamorig_LeftForeArm", "mixamorig_LeftHand", 0.05, 1.8, 3],
	["mixamorig_RightArm", "mixamorig_RightForeArm", 0.06, 2.5, 1],
	["mixamorig_RightForeArm", "mixamorig_RightHand", 0.05, 1.8, 5],
	["mixamorig_LeftUpLeg", "mixamorig_LeftLeg", 0.085, 6.0, 0],
	["mixamorig_LeftLeg", "mixamorig_LeftFoot", 0.065, 4.0, 7],
	["mixamorig_RightUpLeg", "mixamorig_RightLeg", 0.085, 6.0, 0],
	["mixamorig_RightLeg", "mixamorig_RightFoot", 0.065, 4.0, 9],
]

var simulating := false
var parts: Array = []   # [{idx, rb, offset}]
var joints: Array = []
var world: Node3D
signal hard_impact(speed: float, pos: Vector3)

func _bone_world(skel: Skeleton3D, idx: int) -> Transform3D:
	return skel.global_transform * skel.get_bone_global_pose(idx)

func start(skel: Skeleton3D, world_parent: Node3D, velocity: Vector3, spin := 6.0) -> void:
	stop()
	world = world_parent
	simulating = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var prev_bodies: Array = []
	for d in DEFS:
		var idx := skel.find_bone(d[0])
		if idx < 0:
			prev_bodies.append(null)
			continue
		var a: Vector3 = _bone_world(skel, idx).origin
		var b: Vector3
		if d[1] == "":
			var bt := _bone_world(skel, idx)
			b = a + bt.basis.y.normalized() * 0.24
		else:
			b = _bone_world(skel, skel.find_bone(d[1])).origin
		var seg := b - a
		var length := maxf(seg.length(), 0.05)
		var rb := RigidBody3D.new()
		rb.mass = d[3]
		rb.collision_layer = L_RAGDOLL
		rb.collision_mask = L_WORLD | L_PROPS
		rb.linear_damp = 0.1
		rb.angular_damp = 1.2
		rb.continuous_cd = true
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.25
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = d[2]
		cap.height = maxf(length + d[2] * 0.6, d[2] * 2.0 + 0.01)
		cs.shape = cap
		rb.add_child(cs)
		world.add_child(rb)
		var y_axis := seg / length
		var x_axis := y_axis.cross(Vector3.FORWARD)
		if x_axis.length() < 0.1:
			x_axis = y_axis.cross(Vector3.RIGHT)
		x_axis = x_axis.normalized()
		var z_axis := x_axis.cross(y_axis).normalized()
		rb.global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5)
		var offset := rb.global_transform.affine_inverse() * _bone_world(skel, idx)
		rb.linear_velocity = velocity * rng.randf_range(0.85, 1.15)
		rb.angular_velocity = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * spin
		if parts.size() == 0:
			rb.contact_monitor = true
			rb.max_contacts_reported = 2
			rb.body_entered.connect(_on_hit.bind(rb))
		parts.append({"idx": idx, "rb": rb, "offset": offset})
		prev_bodies.append(rb)
		var pi: int = d[4]
		if pi >= 0 and prev_bodies[pi] != null:
			var j := ConeTwistJoint3D.new()
			world.add_child(j)
			j.global_position = a
			j.node_a = (prev_bodies[pi] as Node).get_path()
			j.node_b = rb.get_path()
			j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(55))
			j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(25))
			j.exclude_nodes_from_collision = true
			joints.append(j)

func _on_hit(_other: Node, rb: RigidBody3D) -> void:
	var sp := rb.linear_velocity.length()
	if sp > 4.0:
		hard_impact.emit(sp, rb.global_position)

func stop() -> void:
	for j in joints:
		if is_instance_valid(j):
			j.queue_free()
	for p in parts:
		if is_instance_valid(p.rb):
			p.rb.queue_free()
	joints.clear()
	parts.clear()
	simulating = false

func hips_body() -> RigidBody3D:
	return parts[0].rb if parts.size() > 0 else null

func torso_body() -> RigidBody3D:
	return parts[1].rb if parts.size() > 1 else null

func average_speed() -> float:
	if parts.is_empty():
		return 0.0
	var s := 0.0
	for p in parts:
		s += (p.rb as RigidBody3D).linear_velocity.length()
	return s / parts.size()

func push(impulse_per_kg: Vector3, origin := Vector3.ZERO, falloff_r := 0.0) -> void:
	for p in parts:
		var rb: RigidBody3D = p.rb
		var k := 1.0
		if falloff_r > 0.0:
			k = clampf(1.0 - rb.global_position.distance_to(origin) / falloff_r, 0.2, 1.0)
		rb.apply_central_impulse(impulse_per_kg * rb.mass * k)

func _process_modification() -> void:
	if not simulating or parts.is_empty():
		return
	var skel := get_skeleton()
	if skel == null:
		return
	var inv := skel.global_transform.affine_inverse()
	for p in parts:
		var rb: RigidBody3D = p.rb
		if not is_instance_valid(rb):
			continue
		var w: Transform3D = rb.global_transform * p.offset
		skel.set_bone_global_pose(p.idx, inv * w)
