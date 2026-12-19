extends Node
var fx
var f := 0
var tests := ["cloud", "core", "linger", "ring", "dust", "explosion"]
var i := 0
func _ready():
	var a = load("res://scripts/arena.gd").new(); a.kind = "market"; add_child(a)
	fx = load("res://scripts/fx.gd").new(); add_child(fx)
	fx.font = load("res://fonts/luckiest-guy-latin-400-normal.woff2")
	var c := Camera3D.new(); add_child(c); c.current = true
	c.look_at_from_position(Vector3(0, 3, 5), Vector3(0, 0.5, 0))
func _process(_d):
	f += 1
	if f % 30 == 1:
		for ch in fx.get_children(): ch.queue_free()
		var t = tests[i]
		if t == "explosion":
			fx.debug_only = ""
			fx.explosion(Vector3(0, 1, 0), Color(0.92, 0.72, 0.85))
		else:
			fx.debug_only = t
			fx.fart_blast(Vector3(0, 1, 0), Vector3(1, 0, 0), 1.35, Color(0.92, 0.72, 0.85))
	if f % 30 == 10:
		get_viewport().get_texture().get_image().save_png("/tmp/fx_%s.png" % tests[i])
		i += 1
		if i >= tests.size(): get_tree().quit()
