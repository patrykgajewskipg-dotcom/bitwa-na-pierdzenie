extends RefCounted
## Przenoszenie animacji z riga KayKit (CC0) na szkielet Mixamo.
## Działa w przestrzeni globalnej: delta = G_anim * G_ref^-1 nakładana na pozę T celu.

const MAP := {
	"hips": "mixamorig_Hips", "spine": "mixamorig_Spine", "chest": "mixamorig_Spine2",
	"head": "mixamorig_Head",
	"upperarm.l": "mixamorig_LeftArm", "lowerarm.l": "mixamorig_LeftForeArm", "wrist.l": "mixamorig_LeftHand",
	"upperarm.r": "mixamorig_RightArm", "lowerarm.r": "mixamorig_RightForeArm", "wrist.r": "mixamorig_RightHand",
	"upperleg.l": "mixamorig_LeftUpLeg", "lowerleg.l": "mixamorig_LeftLeg", "foot.l": "mixamorig_LeftFoot", "toes.l": "mixamorig_LeftToeBase",
	"upperleg.r": "mixamorig_RightUpLeg", "lowerleg.r": "mixamorig_RightLeg", "foot.r": "mixamorig_RightFoot", "toes.r": "mixamorig_RightToeBase",
}

static var _src_scene: Node
static var _src_skel: Skeleton3D
static var _src_player: AnimationPlayer
static var _src_root_xf: Transform3D
static var _src_ref: Dictionary   # bone idx -> global (root space) rest-reference transform

static func _ensure_source() -> void:
	if _src_scene:
		return
	_src_scene = (load("res://models/anim_lib.glb") as PackedScene).instantiate()
	_src_skel = _find(_src_scene, "Skeleton3D")
	_src_player = _find(_src_scene, "AnimationPlayer")
	_src_root_xf = _path_xf(_src_skel)
	var tpose := _src_player.get_animation("T-Pose")
	_src_ref = _globals(_src_skel, tpose, 0.0, _src_root_xf)

static func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null

## Transform of a node relative to the scene root (works outside the tree).
static func _path_xf(n: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur := n
	while cur and cur.get_parent() != null:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

static func _track_map(anim: Animation, skel: Skeleton3D) -> Dictionary:
	var m := {}
	for t in anim.get_track_count():
		var bone := String(anim.track_get_path(t).get_concatenated_subnames())
		var bi := skel.find_bone(bone)
		if bi < 0:
			continue
		if not m.has(bi):
			m[bi] = {}
		match anim.track_get_type(t):
			Animation.TYPE_ROTATION_3D: m[bi]["r"] = t
			Animation.TYPE_POSITION_3D: m[bi]["p"] = t
	return m

## Root-space global transforms for every bone at time t.
static func _globals(skel: Skeleton3D, anim: Animation, t: float, root_xf: Transform3D, tm: Dictionary = {}) -> Dictionary:
	if tm.is_empty():
		tm = _track_map(anim, skel)
	var out := {}
	for i in skel.get_bone_count():
		var rest := skel.get_bone_rest(i)
		var q := rest.basis.get_rotation_quaternion()
		var p := rest.origin
		var s := rest.basis.get_scale()
		if tm.has(i):
			if tm[i].has("r"):
				q = anim.rotation_track_interpolate(tm[i]["r"], t)
			if tm[i].has("p"):
				p = anim.position_track_interpolate(tm[i]["p"], t)
		var local := Transform3D(Basis(q).scaled(s), p)
		var par := skel.get_bone_parent(i)
		out[i] = (out[par] if par >= 0 else root_xf) * local
	return out

## Bake a KayKit clip onto the target Mixamo skeleton (target_root_xf: skeleton relative to model root).
static func bake(clip: String, tgt: Skeleton3D, tgt_root_xf: Transform3D, skel_path: String, loop := false, fps := 30.0, hips_y_scale := 1.0) -> Animation:
	_ensure_source()
	var src: Animation = _src_player.get_animation(clip)
	if src == null:
		return null
	var tm := _track_map(src, _src_skel)
	# target T-pose globals (rest)
	var tg_rest := {}
	for i in tgt.get_bone_count():
		var par := tgt.get_bone_parent(i)
		tg_rest[i] = (tg_rest[par] if par >= 0 else tgt_root_xf) * tgt.get_bone_rest(i)
	var smap := {}   # target idx -> source idx
	for sname in MAP:
		var si := _src_skel.find_bone(sname)
		var ti := tgt.find_bone(MAP[sname])
		if si >= 0 and ti >= 0:
			smap[ti] = si
	var s_hips := _src_skel.find_bone("hips")
	var t_hips := tgt.find_bone("mixamorig_Hips")
	var src_h: float = (_src_ref[s_hips] as Transform3D).origin.y
	var tgt_h: float = (tg_rest[t_hips] as Transform3D).origin.y
	var ratio := tgt_h / maxf(src_h, 0.001)
	var out := Animation.new()
	out.length = src.length
	out.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var rot_tracks := {}
	for ti in tgt.get_bone_count():
		var bn := tgt.get_bone_name(ti)
		if not smap.has(ti) and not (bn in ["mixamorig_Spine1", "mixamorig_Neck", "mixamorig_LeftShoulder", "mixamorig_RightShoulder"]):
			continue
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath(skel_path + ":" + tgt.get_bone_name(ti)))
		rot_tracks[ti] = tr
	var pos_track := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_track, NodePath(skel_path + ":" + tgt.get_bone_name(t_hips)))
	var inv_root := tgt_root_xf.affine_inverse()
	var n := int(ceil(src.length * fps)) + 1
	for k in n:
		var t := minf(k / fps, src.length)
		var sg := _globals(_src_skel, src, t, _src_root_xf, tm)
		var tg := {}
		for ti in tgt.get_bone_count():
			var par := tgt.get_bone_parent(ti)
			var pg: Basis = (tg[par] as Transform3D).basis.orthonormalized() if par >= 0 else tgt_root_xf.basis.orthonormalized()
			var gb: Basis
			if smap.has(ti):
				var si: int = smap[ti]
				var d: Basis = (sg[si] as Transform3D).basis.orthonormalized() * (_src_ref[si] as Transform3D).basis.orthonormalized().inverse()
				gb = d * (tg_rest[ti] as Transform3D).basis.orthonormalized()
			else:
				gb = pg * tgt.get_bone_rest(ti).basis.orthonormalized()
			tg[ti] = Transform3D(gb, Vector3.ZERO)
			if rot_tracks.has(ti):
				var lq := (pg.inverse() * gb).get_rotation_quaternion()
				out.rotation_track_insert_key(rot_tracks[ti], t, lq)
		# hips translation (root space delta, scaled to target leg length)
		var delta: Vector3 = (sg[s_hips] as Transform3D).origin - (_src_ref[s_hips] as Transform3D).origin
		delta *= ratio
		delta.y *= hips_y_scale
		var want: Vector3 = (tg_rest[t_hips] as Transform3D).origin + delta
		var par_h := tgt.get_bone_parent(t_hips)
		var local_p: Vector3
		if par_h >= 0:
			local_p = (tg_rest[par_h] as Transform3D).affine_inverse() * want
		else:
			local_p = inv_root * want
		out.position_track_insert_key(pos_track, t, local_p)
	return out

static func _has_mapped_ancestor(skel: Skeleton3D, i: int, smap: Dictionary) -> bool:
	var p := skel.get_bone_parent(i)
	while p >= 0:
		if smap.has(p):
			return true
		p = skel.get_bone_parent(p)
	return false
