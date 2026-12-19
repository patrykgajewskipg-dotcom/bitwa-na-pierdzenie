extends Node
var main
var t := 0.0
var shots := [3.0, 5.0, 7.0, 9.0, 11.0, 14.0, 17.0, 20.0]
var si := 0
func _ready():
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/t_title.png")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		main.arena_idx = int(args[0])
	main._goto(main.Mode.SELECT)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/t_%d_select.png" % main.arena_idx)
	main.bot1 = load("res://scripts/bot.gd").new()
	main.bot1.difficulty = 2
	main._start_match()
	set_process(true)
func _process(d):
	if main == null or main.mode != main.Mode.FIGHT: return
	t += d
	if si < shots.size() and t > shots[si]:
		get_viewport().get_texture().get_image().save_png("/tmp/t_%d_fight_%d.png" % [main.arena_idx, si])
		var f0 = main.fighters[0]; var f1 = main.fighters[1]
		print("t=%.1f fps=%d hp=%.0f/%.0f st=%d/%d ch=%.2f/%.2f pos=%s %s" % [t, Engine.get_frames_per_second(), f0.hp, f1.hp, f0.state, f1.state, f0.charge, f1.charge, f0.global_position, f1.global_position])
		si += 1
		if si >= shots.size(): get_tree().quit()
