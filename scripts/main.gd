extends Node
## Bitwa na Pierdzenie – przepływ gry, sterowanie, kamera, interfejs, dźwięk.

const FighterScript := preload("res://scripts/fighter.gd")
const ArenaScript := preload("res://scripts/arena.gd")
const FxScript := preload("res://scripts/fx.gd")
const BotScript := preload("res://scripts/bot.gd")

const L_PROPS := 2
const L_FIGHTERS := 4
const L_RAGDOLL := 8

const CHARACTERS := [
	{
		"id": "grzmot", "name": "SIERŻANT GRZMOT", "title": "Ciężka artyleria jelitowa",
		"model": "res://models/Soldier.glb", "model_scale": 1.0, "height": 1.78,
		"charge_time": 1.45, "overload_time": 0.95, "power": 1.18, "resist": 1.35,
		"speed": 4.7, "jump": 7.6, "belly": 1.25, "base_belly": 0.12, "voice": "m",
		"special": "slam", "special_cd": 7.0, "special_name": "Bąk Artyleryjski",
		"special_desc": "Wyskok i potężne uderzenie gazem w podłogę – fala odrzuca wszystko dookoła.",
		"gas": Color(0.78, 0.82, 0.42), "color": Color(0.55, 0.75, 0.35),
		"stats": [0.9, 0.45, 0.9, 0.6], "fart_pitch": 0.82,
	},
	{
		"id": "halinka", "name": "HALINKA HURAGAN", "title": "Szybka jak kapusta po kiszeniu",
		"model": "res://models/Michelle.glb", "model_scale": 1.1, "height": 1.62,
		"charge_time": 0.85, "overload_time": 0.6, "power": 0.88, "resist": 0.95,
		"speed": 5.7, "jump": 8.4, "belly": 0.9, "base_belly": 0.0, "voice": "f",
		"special": "triple", "special_cd": 5.5, "special_name": "Seria z Kalosza",
		"special_desc": "Trzy błyskawiczne bąki pod rząd – ostatni najmocniejszy.",
		"gas": Color(0.92, 0.72, 0.85), "color": Color(0.95, 0.45, 0.7),
		"stats": [0.6, 0.95, 0.55, 0.85], "fart_pitch": 1.35,
	},
]

const ARENAS := [
	{"id": "restaurant", "name": "RESTAURACJA „POD ZŁOTYM BĄKIEM”"},
	{"id": "toilet", "name": "SZALET MIEJSKI NR 2"},
	{"id": "market", "name": "SUPERMARKET „SUPER SAM”"},
]
var arena_idx := 0

enum Mode { TITLE, CONTROLS, SELECT, FIGHT, RESULT }
var mode := Mode.TITLE

var world: Node3D
var arena: Node3D
var fx: Node3D
var cam: Camera3D
var fighters: Array = [null, null]
var picks := [0, 1]
var ready_flags := [false, false]
var p2_is_bot := true
var bot = null
var bot1 = null   # autotest: CPU for player 1
var wins := [0, 0]
var round_no := 1
var round_time := 90.0
var round_active := false
var round_over := false
var _ko_handled := false

# camera
var cam_yaw_off := 0.0
var cam_target := Vector3.ZERO
var cam_dist := 10.0
var shake := 0.0
var _title_t := 0.0

# input
var devices := [-1, -1]
var prev_btn := [{}, {}]
var _nav_cd := [0.0, 0.0]

# audio
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_cache := {}
var music: AudioStreamPlayer
var _impact_cd := 0.0

# ui
var ui: CanvasLayer
var font_title: FontFile
var font_ui: FontFile
var font_ui_bold: FontFile
var screens := {}
var menu_items: Array = []
var menu_index := 0
var hud := {}
var meters: Array = []

# performance scaling
var _fps_acc := 0.0
var _fps_n := 0
var quality := 2
# poziom grafiki: 0 = wysoka, 1 = bezpieczna (domyślna w przeglądarce / Xbox), 2 = minimalna
# wybór przez adres strony ?gfx=0/1/2 (strona sama przełącza na 2 po „WebGL context lost”)
var gfx := 1

# staged shader warm-up (Xbox Edge kills the GPU if one frame compiles too many shaders)
var _seen_keys := {}
var _mat_keys := {}
var _reveal_pending: Array = []
var _reveal_running := false
var _fx_warmed := false
var loading_layer: CanvasLayer
var loading_label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_audio()
	_load_fonts()
	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	cam = Camera3D.new()
	cam.fov = 50
	cam.far = 80
	world.add_child(cam)
	cam.current = true
	gfx = _read_gfx()
	if gfx >= 1:
		quality = 1
	print("[BnP] start, grafika %d" % gfx)
	_build_loading()
	_build_arena()
	print("[BnP] arena zbudowana")
	_build_ui()
	_spawn_fighters()
	print("[BnP] postacie gotowe")
	Input.joy_connection_changed.connect(func(_d, _c): _assign_devices())
	_assign_devices()
	_goto(Mode.TITLE)

# =================================================================== audio
func _setup_audio() -> void:
	for n in ["Music", "SFX"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, n)
		AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -9.0)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -8
	comp.ratio = 4
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), comp)
	for i in 20:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		sfx_pool.append(p)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)

func sfx(name: String, vol := 0.0, pitch := 1.0) -> void:
	if not sfx_cache.has(name):
		var path := "res://audio/%s.wav" % name
		if not ResourceLoader.exists(path):
			return
		sfx_cache[name] = load(path)
	var best: AudioStreamPlayer = null
	for p in sfx_pool:
		if not p.playing:
			best = p
			break
	if best == null:
		best = sfx_pool[randi() % sfx_pool.size()]
	best.stream = sfx_cache[name]
	best.volume_db = vol
	best.pitch_scale = pitch
	best.play()

func play_music(name: String) -> void:
	var s: AudioStreamOggVorbis = load("res://audio/%s.ogg" % name)
	s.loop = true
	if music.stream == s and music.playing:
		return
	music.stream = s
	music.play()

func fart_sound(power: float, f: Node) -> void:
	var squeaky: bool = f.def.voice == "f"
	var pitch: float = f.def.fart_pitch * randf_range(0.92, 1.08)
	var n: String
	if power < 0.3:
		n = "fart_short_%d" % (randi() % 3 + 1)
	elif power < 0.7:
		n = ("fart_squeak_%d" % (randi() % 2 + 1)) if squeaky and randf() < 0.6 else "fart_med_%d" % (randi() % 3 + 1)
	elif power < 1.15:
		n = "fart_squeak_long" if squeaky and randf() < 0.5 else "fart_long_%d" % (randi() % 2 + 1)
	else:
		n = "fart_mega"
	if squeaky:
		pitch *= 0.85 if n == "fart_mega" else 1.0
	sfx(n, lerpf(-6.0, 2.0, clampf(power, 0, 1)), pitch)
	if power > 1.0:
		sfx("thud_3", -4, 0.6)

# =================================================================== fonts / ui
func _font(paths: Array) -> FontFile:
	var main_f: FontFile = load(paths[0])
	var fb: Array[Font] = []
	for i in range(1, paths.size()):
		fb.append(load(paths[i]))
	main_f.fallbacks = fb
	return main_f

func _load_fonts() -> void:
	font_title = _font(["res://fonts/luckiest-guy-latin-400-normal.woff2", "res://fonts/luckiest-guy-latin-ext-400-normal.woff2"])
	font_ui = _font(["res://fonts/nunito-latin-800-normal.woff2", "res://fonts/nunito-latin-ext-800-normal.woff2"])
	font_ui_bold = _font(["res://fonts/nunito-latin-900-normal.woff2", "res://fonts/nunito-latin-ext-900-normal.woff2"])

func _label(text: String, size: int, f: Font = null, col := Color.WHITE, outline := 10) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f else font_ui)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.02))
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _panel(col := Color(0.08, 0.04, 0.03, 0.78), border := Color(0.95, 0.72, 0.3), radius := 22) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = border
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	p.add_theme_stylebox_override("panel", sb)
	return p

func _full(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	var fade := ColorRect.new()
	fade.name = "Fade"
	fade.color = Color(0, 0, 0, 1)
	_full(fade)
	# ---------------- title
	var title := _full(Control.new())
	var vign := TextureRect.new()
	_full(vign)
	vign.texture = _vignette_tex()
	vign.stretch_mode = TextureRect.STRETCH_SCALE
	title.add_child(vign)
	var logo_box := VBoxContainer.new()
	logo_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	logo_box.position = Vector2(-700, 70)
	logo_box.size = Vector2(1400, 360)
	logo_box.add_theme_constant_override("separation", -30)
	var l1 := _label("BITWA NA", 120, font_title, Color(1.0, 0.86, 0.35), 26)
	var l2 := _label("PIERDZENIE", 210, font_title, Color(0.62, 0.95, 0.35), 34)
	l2.name = "Logo2"
	var l3 := _label("Restauracja „Pod Złotym Bąkiem” zaprasza", 40, font_ui_bold, Color(1, 0.93, 0.8), 10)
	logo_box.add_child(l1)
	logo_box.add_child(l2)
	logo_box.add_child(l3)
	title.add_child(logo_box)
	var menu_box := VBoxContainer.new()
	menu_box.name = "Menu"
	menu_box.set_anchors_preset(Control.PRESET_CENTER)
	menu_box.position = Vector2(-330, 90)
	menu_box.size = Vector2(660, 360)
	menu_box.add_theme_constant_override("separation", 18)
	title.add_child(menu_box)
	var hint := _label("[A]  wybierz        [B]  wróć", 32, font_ui, Color(1, 1, 1, 0.8), 8)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-500, -90)
	hint.size = Vector2(1000, 60)
	title.add_child(hint)
	screens["title"] = title
	ui.add_child(title)
	# ---------------- controls
	var ctrl := _full(Control.new())
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	ctrl.add_child(_full(dim))
	var cp := _panel()
	cp.set_anchors_preset(Control.PRESET_CENTER)
	cp.position = Vector2(-640, -400)
	cp.size = Vector2(1280, 800)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	cv.add_child(_label("STEROWANIE", 84, font_title, Color(1, 0.85, 0.35), 18))
	var rows := [
		["Lewy analog", "ruch"], ["Prawy analog", "obrót kamery"],
		["RT (przytrzymaj)", "ładowanie bąka – puść, by strzelić"],
		["A", "skok"], ["B", "unik (przewrót, chwilowa nietykalność)"],
		["X", "zdolność specjalna"], ["Y", "prowokacja (potem szybsze ładowanie)"],
		["Menu", "pauza"],
	]
	for r in rows:
		var hb := HBoxContainer.new()
		var a := _label(r[0], 40, font_ui_bold, Color(0.65, 1.0, 0.45), 8)
		a.custom_minimum_size = Vector2(460, 56)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var b := _label("–  " + r[1], 40, font_ui, Color.WHITE, 8)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hb.add_child(a)
		hb.add_child(b)
		cv.add_child(hb)
	var tip := _label("Puść RT tuż po zapełnieniu paska (ZŁOTA STREFA) = PERFEKCYJNY bąk.\nTrzymaj za długo, a wybuchniesz sam!", 34, font_ui, Color(1, 0.9, 0.6), 8)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	cv.add_child(tip)
	cp.add_child(cv)
	ctrl.add_child(cp)
	screens["controls"] = ctrl
	ui.add_child(ctrl)
	# ---------------- select
	var sel := _full(Control.new())
	var sel_title := _label("WYBIERZ ZAWODNIKA", 92, font_title, Color(1, 0.86, 0.35), 20)
	sel_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sel_title.position = Vector2(-700, 30)
	sel_title.size = Vector2(1400, 120)
	sel.add_child(sel_title)
	for i in 2:
		var card := _panel(Color(0.07, 0.035, 0.03, 0.82), Color(0.6, 0.9, 0.4) if i == 0 else Color(0.95, 0.5, 0.75))
		card.name = "Card%d" % i
		card.position = Vector2(60 if i == 0 else 1920 - 60 - 560, 190)
		card.size = Vector2(560, 760)
		card.custom_minimum_size = Vector2(560, 760)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		var who := _label("GRACZ %d" % (i + 1), 40, font_ui_bold, Color(1, 1, 1, 0.75), 8)
		who.name = "Who"
		v.add_child(who)
		var nm := _label("", 56, font_title, Color.WHITE, 14)
		nm.name = "Name"
		v.add_child(nm)
		var tt := _label("", 28, font_ui, Color(1, 0.9, 0.7), 6)
		tt.name = "Title"
		v.add_child(tt)
		var stat_names := ["MOC", "SZYBKIE ŁADOWANIE", "ODPORNOŚĆ", "ZWINNOŚĆ"]
		for s in 4:
			var row := VBoxContainer.new()
			row.add_child(_label(stat_names[s], 26, font_ui_bold, Color(1, 1, 1, 0.85), 6))
			var bar := ProgressBar.new()
			bar.name = "Stat%d" % s
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(480, 22)
			bar.max_value = 1.0
			var bg := StyleBoxFlat.new()
			bg.bg_color = Color(0.2, 0.12, 0.1)
			bg.set_corner_radius_all(10)
			var fg := StyleBoxFlat.new()
			fg.bg_color = Color(0.95, 0.72, 0.3)
			fg.set_corner_radius_all(10)
			bar.add_theme_stylebox_override("background", bg)
			bar.add_theme_stylebox_override("fill", fg)
			row.add_child(bar)
			v.add_child(row)
		var sp := _label("", 30, font_ui_bold, Color(0.65, 1, 0.45), 8)
		sp.name = "Special"
		v.add_child(sp)
		var sd := _label("", 25, font_ui, Color(1, 1, 1, 0.9), 6)
		sd.name = "SpecialDesc"
		sd.autowrap_mode = TextServer.AUTOWRAP_WORD
		sd.custom_minimum_size = Vector2(480, 80)
		v.add_child(sd)
		var st := _label("", 38, font_title, Color(1, 0.85, 0.3), 10)
		st.name = "State"
		v.add_child(st)
		var hh := _label("", 24, font_ui, Color(1, 1, 1, 0.7), 6)
		hh.name = "Hint"
		hh.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(hh)
		card.add_child(v)
		sel.add_child(card)
	var arena_box := _panel(Color(0.07, 0.035, 0.03, 0.85), Color(0.95, 0.72, 0.3))
	arena_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	arena_box.position = Vector2(-430, -150)
	arena_box.size = Vector2(860, 110)
	arena_box.custom_minimum_size = Vector2(860, 110)
	var av := VBoxContainer.new()
	av.add_child(_label("ARENA  (góra / dół)", 26, font_ui_bold, Color(1, 1, 1, 0.75), 6))
	var al := _label("", 44, font_title, Color(1, 0.86, 0.35), 12)
	al.name = "ArenaName"
	av.add_child(al)
	arena_box.add_child(av)
	sel.add_child(arena_box)
	hud["arena_name"] = al
	screens["select"] = sel
	ui.add_child(sel)
	# ---------------- hud
	var h := _full(Control.new())
	for i in 2:
		var box := Control.new()
		box.position = Vector2(50 if i == 0 else 1920 - 50 - 760, 34)
		box.size = Vector2(760, 130)
		var nm := _label("", 44, font_title, CHARACTERS[0].color, 12)
		nm.position = Vector2(0, 0)
		nm.size = Vector2(760, 50)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(nm)
		var hpbar := HealthBar.new()
		hpbar.flip = i == 1
		hpbar.position = Vector2(0, 54)
		hpbar.size = Vector2(760, 40)
		box.add_child(hpbar)
		var pips := _label("", 36, font_ui_bold, Color(1, 0.85, 0.3), 8)
		pips.position = Vector2(0, 98)
		pips.size = Vector2(760, 40)
		pips.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(pips)
		h.add_child(box)
		hud["name%d" % i] = nm
		hud["hp%d" % i] = hpbar
		hud["pips%d" % i] = pips
	var timer := _label("90", 78, font_title, Color.WHITE, 16)
	timer.set_anchors_preset(Control.PRESET_CENTER_TOP)
	timer.position = Vector2(-100, 26)
	timer.size = Vector2(200, 100)
	h.add_child(timer)
	hud["timer"] = timer
	var big := _label("", 170, font_title, Color(1, 0.85, 0.3), 32)
	_full(big)
	h.add_child(big)
	hud["big"] = big
	var sub := _label("", 54, font_ui_bold, Color.WHITE, 12)
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.position = Vector2(-800, 110)
	sub.size = Vector2(1600, 80)
	h.add_child(sub)
	hud["sub"] = sub
	for i in 2:
		var m := ChargeMeter.new()
		m.size = Vector2(230, 70)
		m.font = font_title
		h.add_child(m)
		meters.append(m)
	screens["hud"] = h
	ui.add_child(h)
	# ---------------- overlay menu (pause / result)
	var ov := _full(Control.new())
	var od := ColorRect.new()
	od.color = Color(0, 0, 0, 0.5)
	ov.add_child(_full(od))
	var ot := _label("", 130, font_title, Color(1, 0.86, 0.35), 28)
	ot.name = "Title"
	ot.set_anchors_preset(Control.PRESET_CENTER_TOP)
	ot.position = Vector2(-900, 150)
	ot.size = Vector2(1800, 200)
	ov.add_child(ot)
	var os := _label("", 46, font_ui_bold, Color.WHITE, 10)
	os.name = "Sub"
	os.set_anchors_preset(Control.PRESET_CENTER_TOP)
	os.position = Vector2(-900, 340)
	os.size = Vector2(1800, 70)
	ov.add_child(os)
	var om := VBoxContainer.new()
	om.name = "Menu"
	om.set_anchors_preset(Control.PRESET_CENTER)
	om.position = Vector2(-330, 0)
	om.size = Vector2(660, 360)
	om.add_theme_constant_override("separation", 18)
	ov.add_child(om)
	screens["overlay"] = ov
	ui.add_child(ov)
	ui.add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 1.2)

func _vignette_tex() -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.75)])
	g.offsets = PackedFloat32Array([0.45, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	return gt

func _set_menu(container: VBoxContainer, items: Array) -> void:
	for c in container.get_children():
		c.queue_free()
	menu_items = []
	for it in items:
		var p := _panel(Color(0.1, 0.05, 0.04, 0.85), Color(0.5, 0.35, 0.2), 18)
		p.custom_minimum_size = Vector2(660, 92)
		var l := _label(it[0], 52, font_title, Color.WHITE, 12)
		p.add_child(l)
		container.add_child(p)
		menu_items.append({"panel": p, "label": l, "action": it[1]})
	menu_index = 0
	_highlight_menu()

func _highlight_menu() -> void:
	for i in menu_items.size():
		var it: Dictionary = menu_items[i]
		var sb: StyleBoxFlat = (it.panel as PanelContainer).get_theme_stylebox("panel").duplicate()
		var sel := i == menu_index
		sb.bg_color = Color(0.55, 0.32, 0.08, 0.95) if sel else Color(0.1, 0.05, 0.04, 0.85)
		sb.border_color = Color(1, 0.85, 0.35) if sel else Color(0.5, 0.35, 0.2)
		(it.panel as PanelContainer).add_theme_stylebox_override("panel", sb)
		(it.label as Label).add_theme_color_override("font_color", Color(1, 0.95, 0.6) if sel else Color(1, 1, 1, 0.85))
		(it.panel as Control).scale = Vector2.ONE * (1.06 if sel else 1.0)
		(it.panel as Control).pivot_offset = Vector2(330, 46)

# =================================================================== world
func world_root() -> Node3D:
	return world

func _build_arena() -> void:
	if arena:
		arena.queue_free()
	if fx:
		fx.queue_free()
	arena = ArenaScript.new()
	arena.kind = ARENAS[arena_idx].id
	arena.name = "Arena"
	world.add_child(arena)
	arena.prop_impact.connect(_on_prop_impact)
	fx = FxScript.new()
	fx.name = "FX"
	world.add_child(fx)
	fx.font = font_title
	fx.set_quality(1.0 if quality >= 2 else 0.6)
	_apply_gfx(arena)
	_apply_quality()
	_stage_reveal(arena)

func arena_limits() -> Vector4:
	# min x, max x, min z, max z – the camera side (+z) is kept free so the view never goes top-down
	if arena and arena.kind == "market":
		return Vector4(-9.2, 9.2, -6.4, 4.2)
	return Vector4(-10.2, 10.2, -7.2, 4.2)

func cam_yaw_basis() -> Basis:
	var f := -cam.global_transform.basis.z
	f.y = 0
	f = f.normalized()
	var r := f.cross(Vector3.UP).normalized()
	return Basis(r, Vector3.UP, -f)

func _spawn_fighters() -> void:
	for i in 2:
		if fighters[i]:
			fighters[i].queue_free()
		var f: CharacterBody3D = FighterScript.new()
		world.add_child(f)
		f.setup(CHARACTERS[picks[i]], self, i)
		f.released.connect(_on_release)
		f.exploded.connect(_on_explode)
		f.landed_slam.connect(_on_slam)
		f.damaged.connect(_on_damaged)
		fighters[i] = f
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	_place_for_select()
	for f in fighters:
		_stage_reveal(f)

func _place_for_select() -> void:
	fighters[0].reset_for_round(Vector3(-0.75, 0.05, 2.2), 0.25)
	fighters[1].reset_for_round(Vector3(0.75, 0.05, 2.2), -0.25)
	for f in fighters:
		f.freeze(true)

func _replace_fighter(i: int) -> void:
	var old = fighters[i]
	var pos: Vector3 = old.global_position
	var y: float = old.yaw
	old.queue_free()
	var f: CharacterBody3D = FighterScript.new()
	world.add_child(f)
	f.setup(CHARACTERS[picks[i]], self, i)
	f.released.connect(_on_release)
	f.exploded.connect(_on_explode)
	f.landed_slam.connect(_on_slam)
	f.damaged.connect(_on_damaged)
	fighters[i] = f
	f.reset_for_round(pos, y)
	f.freeze(true)
	_stage_reveal(f)
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	f.state = f.St.TAUNT
	f.state_t = 0.0
	fx.shockwave(pos + Vector3(0, 1, 0), 3.0, 0.05)
	fx.dust(pos, 0.5)

func text_pop(pos: Vector3, text: String, col: Color, size := 1.0) -> void:
	if fx:
		fx.text_pop(pos, text, col, size)

func dust(pos: Vector3, p: float) -> void:
	if fx:
		fx.dust(pos, p)

# =================================================================== combat events
func _on_release(f, power: float, origin: Vector3, dir: Vector3, perfect: bool) -> void:
	fx.fart_blast(origin, dir, power, f.def.gas)
	fart_sound(power, f)
	shake = minf(shake + 0.12 + 0.4 * power, 1.0)
	var hit_any := _apply_blast(f, origin, dir, power, false)
	if perfect:
		text_pop(origin + Vector3(0, 1.2, 0), "PERFEKCYJNIE!", Color(1, 0.85, 0.2), 1.1)
		sfx("bell", -6, 1.0)
	elif power > 1.1:
		text_pop(origin + Vector3(0, 1.0, 0), ["BRAAAP!", "PRRRUUUT!", "BRUUUM!"].pick_random(), Color(0.7, 1, 0.4), 1.0)
	elif power > 0.55:
		text_pop(origin + Vector3(0, 0.9, 0), ["PRRT!", "PFFFT!", "BRRT!"].pick_random(), Color(1, 1, 0.75), 0.75)
	elif power < 0.25:
		text_pop(origin + Vector3(0, 0.7, 0), ["pyk", "pff", "pip"].pick_random(), Color(1, 1, 1), 0.5)
	if hit_any and power > 0.9:
		sfx("crowd_ooh", -10, randf_range(0.9, 1.1))

func _on_explode(f, pos: Vector3) -> void:
	fx.explosion(pos, f.def.gas)
	sfx("explosion", 2, f.def.fart_pitch * 0.9 + 0.1)
	sfx("fart_mega", 0, f.def.fart_pitch * 0.8)
	sfx(f.def.voice + "_aaa", 0, 1.1)
	sfx("crowd_ooh", -4, 1.0)
	shake = 1.0
	text_pop(pos + Vector3(0, 1.6, 0), "BUUUM!", Color(1, 0.5, 0.2), 1.6)
	_apply_blast(f, pos, Vector3.UP, 1.6, true, 5.5)
	_slowmo(0.25, 0.5)

func _on_slam(f, pos: Vector3) -> void:
	fx.fart_blast(pos + Vector3(0, 0.4, 0), Vector3.DOWN, 1.0, f.def.gas)
	fx.shockwave(pos + Vector3(0, 0.5, 0), 9.0, 0.09, Color(1, 0.9, 0.5))
	fx.dust(pos, 1.4)
	sfx("fart_mega", -1, f.def.fart_pitch)
	sfx("thud_3", 0, 0.7)
	shake = minf(shake + 0.7, 1.0)
	text_pop(pos + Vector3(0, 1.4, 0), "TRZĘSIENIE ZAD-MI!", Color(1, 0.7, 0.2), 1.0)
	_apply_blast(f, pos + Vector3(0, 0.3, 0), Vector3.UP, 0.95, true, 4.2)

func _on_damaged(f, amount: float) -> void:
	var i := fighters.find(f)
	if i >= 0:
		(hud["hp%d" % i] as HealthBar).set_hp(f.hp / f.max_hp)

## Physical blast: pushes props, ragdolls and fighters inside a cone (or sphere).
func _apply_blast(src, origin: Vector3, dir: Vector3, power: float, omni: bool, radius := 0.0) -> bool:
	var R := radius if omni else 1.6 + 5.2 * power
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = R
	q.shape = sph
	q.transform = Transform3D(Basis(), origin)
	q.collision_mask = L_PROPS | L_FIGHTERS | L_RAGDOLL
	q.exclude = [src.get_rid()]
	var res := space.intersect_shape(q, 96)
	var cos_lim := cos(deg_to_rad(52))
	var hit_fighters := {}
	var hit_any := false
	var props_hit := 0
	for r in res:
		var o: Object = r.collider
		if o == null:
			continue
		var tgt_f = null
		if o.has_meta("fighter"):
			tgt_f = o.get_meta("fighter")
		elif o.has_method("receive_blast"):
			tgt_f = o
		if tgt_f != null:
			if tgt_f == src or hit_fighters.has(tgt_f):
				continue
			var c: Vector3 = tgt_f.center_pos()
			var v := c - origin
			var d := v.length()
			if d > R + 0.4:
				continue
			if not omni and d > 0.9 and v.normalized().dot(dir) < cos_lim - 0.12:
				continue
			hit_fighters[tgt_f] = true
			var fall := clampf(1.0 - d / (R + 0.4), 0.0, 1.0)
			var k := 0.35 + 0.65 * fall
			var hdir := (dir * 0.65 + v.normalized() * 0.35) if not omni else v.normalized()
			hdir.y = maxf(hdir.y, 0.05)
			hdir = hdir.normalized()
			var dmg := (5.0 + 21.0 * power) * k
			var strength := (3.5 + 12.5 * power) * k
			if tgt_f.receive_blast(hdir, strength, dmg, src):
				hit_any = true
				_hit_feedback(tgt_f, dmg)
			continue
		if o is RigidBody3D:
			var rb := o as RigidBody3D
			var v2 := rb.global_position - origin
			var d2 := v2.length()
			if not omni and d2 > 0.9 and v2.normalized().dot(dir) < cos_lim:
				continue
			var fall2 := clampf(1.0 - d2 / R, 0.0, 1.0)
			if fall2 <= 0.0:
				continue
			var pdir := (v2.normalized() * 0.45 + dir * 0.55) if not omni else v2.normalized()
			pdir = (pdir + Vector3.UP * (0.35 if not omni else 0.6)).normalized()
			var mag := 8.5 * power * pow(fall2, 0.7) * pow(rb.mass, 0.62)
			if rb.freeze:
				if mag / rb.mass < 1.5:
					continue
				rb.freeze = false
			rb.sleeping = false
			var off := Vector3(randf_range(-0.1, 0.1), randf_range(0.0, 0.2), randf_range(-0.1, 0.1))
			rb.apply_impulse(pdir * mag, off)
			props_hit += 1
	if props_hit > 3 and power > 0.6:
		sfx("clatter_%d" % (randi() % 3 + 1), -6, randf_range(0.9, 1.1))
	return hit_any

func _hit_feedback(f, dmg: float) -> void:
	shake = minf(shake + dmg / 40.0, 1.0)
	text_pop(f.head_pos(), "-%d" % int(round(dmg)), Color(1, 0.4, 0.3), 0.7)
	if dmg > 18:
		sfx(f.def.voice + "_oh", -2, randf_range(1.0, 1.15))

func _on_prop_impact(rb: RigidBody3D, speed: float) -> void:
	if _impact_cd > 0.0:
		return
	_impact_cd = 0.05
	var kind: String = rb.get_meta("kind", "wood")
	var vol := clampf(-22.0 + speed * 2.0, -22.0, -4.0)
	match kind:
		"glass":
			sfx("glass", vol, randf_range(0.85, 1.3))
		"ceramic":
			sfx("clatter_%d" % (randi() % 3 + 1), vol, randf_range(1.1, 1.4))
		"metal":
			sfx("glass", vol - 4, randf_range(0.45, 0.6))
		_:
			sfx("thud_%d" % (randi() % 3 + 1), vol, randf_range(0.9, 1.3))

func _slowmo(scale: float, real_dur: float) -> void:
	Engine.time_scale = scale
	get_tree().create_timer(real_dur, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

# =================================================================== flow
func _goto(m: Mode) -> void:
	mode = m
	for k in screens:
		screens[k].visible = false
	Engine.time_scale = 1.0
	get_tree().paused = false
	match m:
		Mode.TITLE:
			screens["title"].visible = true
			_set_menu(screens["title"].get_node("Menu"), [["WALKA 1 NA 1", "select"], ["STEROWANIE", "controls"], ["PEŁNY EKRAN", "fullscreen"]])
			play_music("music_menu")
			for f in fighters:
				if f:
					f.freeze(true)
		Mode.CONTROLS:
			screens["controls"].visible = true
		Mode.SELECT:
			screens["select"].visible = true
			ready_flags = [false, false]
			_build_arena()
			_place_for_select()
			_refresh_select()
			play_music("music_menu")
		Mode.FIGHT:
			screens["hud"].visible = true
			play_music("music_fight")
		Mode.RESULT:
			screens["hud"].visible = true
			screens["overlay"].visible = true

func _start_match() -> void:
	wins = [0, 0]
	round_no = 1
	bot = BotScript.new() if p2_is_bot else null
	_goto(Mode.FIGHT)
	_start_round()

func _start_round() -> void:
	round_over = false
	_ko_handled = false
	round_active = false
	_build_arena()
	fighters[0].reset_for_round(Vector3(-3.2, 0.05, 0.3), PI / 2)
	fighters[1].reset_for_round(Vector3(3.2, 0.05, -0.3), -PI / 2)
	for i in 2:
		fighters[i].freeze(true)
		(hud["name%d" % i] as Label).text = fighters[i].def.name + ("  (CPU)" if i == 1 and p2_is_bot else "")
		(hud["name%d" % i] as Label).add_theme_color_override("font_color", fighters[i].def.color)
		(hud["hp%d" % i] as HealthBar).reset(fighters[i].def.color)
		(hud["pips%d" % i] as Label).text = "Wygrane rundy: %d / 2" % wins[i]
	round_time = 90.0
	cam_yaw_off = 0.0
	var big: Label = hud["big"]
	var sub: Label = hud["sub"]
	big.text = "RUNDA %d" % round_no
	sub.text = ""
	big.scale = Vector2.ONE * 0.3
	big.pivot_offset = Vector2(960, 540)
	big.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(big, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.8)
	tw.tween_callback(func():
		big.text = "PIERDŹ!"
		big.scale = Vector2.ONE * 1.4
		sfx("fart_med_2", 0, 1.0)
		sfx("crowd_cheer", -8, 1.0)
		for f in fighters:
			f.freeze(false)
		round_active = true)
	tw.tween_property(big, "scale", Vector2.ONE, 0.2)
	tw.tween_interval(0.5)
	tw.tween_property(big, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func():
		big.text = ""
		big.modulate.a = 1.0)

func _check_round_end(delta: float) -> void:
	if not round_active or round_over:
		return
	round_time = maxf(round_time - delta, 0.0)
	(hud["timer"] as Label).text = str(int(ceil(round_time)))
	var ko := -1
	for i in 2:
		if fighters[i].hp <= 0.0:
			ko = i
	if ko >= 0:
		_end_round(1 - ko, "NOKAUT!")
	elif round_time <= 0.0:
		var w := 0 if fighters[0].hp >= fighters[1].hp else 1
		_end_round(w, "KONIEC CZASU!")

func _end_round(winner: int, msg: String) -> void:
	round_over = true
	round_active = false
	wins[winner] += 1
	var loser = fighters[1 - winner]
	if loser.state != loser.St.KO and not loser.ragdoll_active():
		loser.hp = 0.0
		loser.go_ragdoll(-loser.forward() * 4.0 + Vector3.UP * 4.0, 6.0, 99.0)
	_slowmo(0.3, 1.2)
	sfx("crowd_cheer", -2, 1.0)
	sfx("bell", 0, 0.8)
	var big: Label = hud["big"]
	big.text = msg
	big.scale = Vector2.ONE * 0.4
	var tw := create_tween()
	tw.tween_property(big, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	(hud["sub"] as Label).text = "Rundę wygrywa: " + fighters[winner].def.name
	(hud["pips%d" % winner] as Label).text = "Wygrane rundy: %d / 2" % wins[winner]
	var w = fighters[winner]
	get_tree().create_timer(0.6).timeout.connect(func(): if is_instance_valid(w): w.celebrate())
	get_tree().create_timer(3.2).timeout.connect(func():
		big.text = ""
		(hud["sub"] as Label).text = ""
		if wins[winner] >= 2:
			_show_result(winner)
		else:
			round_no += 1
			_start_round())

func _show_result(winner: int) -> void:
	_goto(Mode.RESULT)
	var ov: Control = screens["overlay"]
	(ov.get_node("Title") as Label).text = "ZWYCIĘSTWO!"
	(ov.get_node("Sub") as Label).text = "%s – mistrz(yni) restauracji" % fighters[winner].def.name
	_set_menu(ov.get_node("Menu"), [["REWANŻ", "rematch"], ["WYBÓR POSTACI", "select"], ["MENU GŁÓWNE", "title"]])
	sfx("crowd_cheer", 0, 1.0)

func _pause(on: bool) -> void:
	if on:
		get_tree().paused = true
		var ov: Control = screens["overlay"]
		ov.visible = true
		(ov.get_node("Title") as Label).text = "PAUZA"
		(ov.get_node("Sub") as Label).text = "Wstrzymaj oddech…"
		_set_menu(ov.get_node("Menu"), [["WZNÓW", "resume"], ["WYBÓR POSTACI", "select"], ["MENU GŁÓWNE", "title"]])
	else:
		get_tree().paused = false
		screens["overlay"].visible = false

func _do_action(a: String) -> void:
	sfx("ui_ok", -4)
	match a:
		"select":
			_goto(Mode.SELECT)
		"controls":
			_goto(Mode.CONTROLS)
		"fullscreen":
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		"title":
			_build_arena()
			_place_for_select()
			_goto(Mode.TITLE)
		"rematch":
			_start_match()
		"resume":
			_pause(false)

# =================================================================== select screen
func _refresh_select() -> void:
	var sel: Control = screens["select"]
	(hud["arena_name"] as Label).text = "<  " + ARENAS[arena_idx].name + "  >"
	for i in 2:
		var card := sel.get_node("Card%d" % i)
		var d: Dictionary = CHARACTERS[picks[i]]
		var v := card.get_child(0)
		(v.get_node("Who") as Label).text = "GRACZ 1" if i == 0 else ("GRACZ 2 – KOMPUTER" if p2_is_bot else "GRACZ 2")
		(v.get_node("Name") as Label).text = "<  " + d.name + "  >"
		(v.get_node("Name") as Label).add_theme_color_override("font_color", d.color)
		(v.get_node("Title") as Label).text = d.title
		for s in 4:
			(v.find_child("Stat%d" % s, true, false) as ProgressBar).value = d.stats[s]
		(v.get_node("Special") as Label).text = "X: " + d.special_name
		(v.get_node("SpecialDesc") as Label).text = d.special_desc
		var st: Label = v.get_node("State")
		if i == 1 and p2_is_bot:
			st.text = "GOTOWY (CPU)"
			(v.get_node("Hint") as Label).text = "Zmień postać CPU: LB / RB na padzie 1.\nDrugi gracz: naciśnij A na drugim padzie."
		else:
			st.text = "GOTOWY!" if ready_flags[i] else "[A]  ZATWIERDŹ"
			(v.get_node("Hint") as Label).text = "<  >  zmiana postaci     [B] cofnij"
		st.add_theme_color_override("font_color", Color(0.6, 1, 0.4) if (ready_flags[i] or (i == 1 and p2_is_bot)) else Color(1, 0.85, 0.3))

func _select_input(i: int, b: Dictionary) -> void:
	if i == 1 and p2_is_bot:
		return
	if i == 0 and b.nav_y != 0 and not ready_flags[0]:
		arena_idx = (arena_idx + b.nav_y + ARENAS.size()) % ARENAS.size()
		sfx("ui_move", -6)
		_build_arena()
		_place_for_select()
		_refresh_select()
	var nav: int = b.nav_x
	if not ready_flags[i] and nav != 0:
		picks[i] = (picks[i] + nav + CHARACTERS.size()) % CHARACTERS.size()
		sfx("ui_move", -6)
		_replace_fighter(i)
		_refresh_select()
	if b.a_p:
		if not ready_flags[i]:
			ready_flags[i] = true
			sfx("ui_ok", -4)
			sfx(CHARACTERS[picks[i]].voice + "_hah", -4)
			fighters[i].celebrate()
			_refresh_select()
	if b.b_p:
		if ready_flags[i]:
			ready_flags[i] = false
			_refresh_select()
		elif i == 0:
			_goto(Mode.TITLE)

# =================================================================== input
func _assign_devices() -> void:
	var pads := Input.get_connected_joypads()
	pads.sort()
	devices = [pads[0] if pads.size() > 0 else -1, pads[1] if pads.size() > 1 else -1]
	var was_bot := p2_is_bot
	p2_is_bot = devices[1] < 0
	if mode == Mode.SELECT and was_bot != p2_is_bot:
		_refresh_select()

func _read(i: int) -> Dictionary:
	var dev: int = devices[i]
	var mv := Vector2.ZERO
	var rs := Vector2.ZERO
	var rt := 0.0
	var btn := {}
	if dev >= 0:
		mv = Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		rs = Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		rt = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
		btn["a"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_A)
		btn["b"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_B)
		btn["x"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_X)
		btn["y"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_Y)
		btn["start"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_START) or Input.is_joy_button_pressed(dev, JOY_BUTTON_BACK)
		btn["lb"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER)
		btn["rb"] = Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER)
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT): mv.x = -1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT): mv.x = 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP): mv.y = -1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN): mv.y = 1
	# keyboard fallback (player 1: WASD + J/K/L/U/I, player 2: arrows + numpad)
	var K: Array = [
		[KEY_A, KEY_D, KEY_W, KEY_S, KEY_J, KEY_SPACE, KEY_L, KEY_U, KEY_I, KEY_ESCAPE, KEY_Q, KEY_E],
		[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_9, KEY_KP_7, KEY_KP_8],
	][i]
	var kx := float(Input.is_physical_key_pressed(K[1])) - float(Input.is_physical_key_pressed(K[0]))
	var ky := float(Input.is_physical_key_pressed(K[3])) - float(Input.is_physical_key_pressed(K[2]))
	if kx != 0.0 or ky != 0.0:
		mv = Vector2(kx, ky)
	if Input.is_physical_key_pressed(K[4]): rt = 1.0
	btn["a"] = btn.get("a", false) or Input.is_physical_key_pressed(K[5]) or (i == 0 and Input.is_physical_key_pressed(KEY_ENTER))
	btn["b"] = btn.get("b", false) or Input.is_physical_key_pressed(K[6]) or (i == 0 and Input.is_physical_key_pressed(KEY_BACKSPACE))
	btn["x"] = btn.get("x", false) or Input.is_physical_key_pressed(K[7])
	btn["y"] = btn.get("y", false) or Input.is_physical_key_pressed(K[8])
	btn["start"] = btn.get("start", false) or Input.is_physical_key_pressed(K[9])
	btn["lb"] = btn.get("lb", false) or Input.is_physical_key_pressed(K[10])
	btn["rb"] = btn.get("rb", false) or Input.is_physical_key_pressed(K[11])
	if mv.length() < 0.2:
		mv = Vector2.ZERO
	var out := {"move": mv, "rs": rs if rs.length() > 0.2 else Vector2.ZERO, "rt": rt}
	for k in ["a", "b", "x", "y", "start", "lb", "rb"]:
		out[k] = btn[k]
		out[k + "_p"] = btn[k] and not prev_btn[i].get(k, false)
	prev_btn[i] = btn
	# menu navigation with repeat
	out["nav_x"] = 0
	out["nav_y"] = 0
	if _nav_cd[i] > 0.0:
		_nav_cd[i] -= get_process_delta_time() / maxf(Engine.time_scale, 0.01)
	if mv.length() < 0.3:
		_nav_cd[i] = 0.0
	elif _nav_cd[i] <= 0.0:
		if absf(mv.x) > absf(mv.y):
			out["nav_x"] = int(sign(mv.x))
		else:
			out["nav_y"] = int(sign(mv.y))
		_nav_cd[i] = 0.25
	return out

func _process(delta: float) -> void:
	if loading_layer and loading_layer.visible:
		return
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	_impact_cd = maxf(_impact_cd - real_dt, 0.0)
	var b0 := _read(0)
	var b1 := _read(1)
	match mode:
		Mode.TITLE:
			_menu_nav(b0)
			_menu_nav(b1)
		Mode.CONTROLS:
			if b0.b_p or b0.a_p or b1.b_p or b1.a_p:
				_goto(Mode.TITLE)
		Mode.SELECT:
			_select_input(0, b0)
			_select_input(1, b1)
			if p2_is_bot and (b0.lb_p or b0.rb_p):
				picks[1] = (picks[1] + 1) % CHARACTERS.size()
				_replace_fighter(1)
				_refresh_select()
			if not p2_is_bot and b1.a_p and false:
				pass
			if ready_flags[0] and (ready_flags[1] or p2_is_bot):
				_start_match()
		Mode.FIGHT:
			if get_tree().paused:
				_menu_nav(b0)
				_menu_nav(b1)
				if b0.start_p or b1.start_p:
					_pause(false)
			else:
				if b0.start_p or b1.start_p:
					_pause(true)
				_fight_input(b0, b1, delta)
				_check_round_end(delta)
		Mode.RESULT:
			_menu_nav(b0)
			_menu_nav(b1)
	_update_camera(real_dt)
	_update_hud()
	_perf(real_dt)

func _menu_nav(b: Dictionary) -> void:
	if menu_items.is_empty():
		return
	if b.nav_y != 0:
		menu_index = (menu_index + b.nav_y + menu_items.size()) % menu_items.size()
		sfx("ui_move", -6)
		_highlight_menu()
	if b.a_p:
		_do_action(menu_items[menu_index].action)
	elif b.b_p and mode == Mode.FIGHT and get_tree().paused:
		_pause(false)

func _fight_input(b0: Dictionary, b1: Dictionary, delta: float) -> void:
	var cb := cam_yaw_basis()
	var ins := [b0, b1]
	for i in 2:
		var f = fighters[i]
		if i == 1 and p2_is_bot:
			f.input = bot.think(delta, f, fighters[0], cb) if round_active else {}
		elif i == 0 and bot1 != null:
			f.input = bot1.think(delta, f, fighters[1], cb) if round_active else {}
		else:
			var b: Dictionary = ins[i]
			f.input = {
				"move": b.move, "charge": b.rt > 0.35,
				"jump": b.a_p, "dodge": b.b_p, "special": b.x_p, "taunt": b.y_p,
			}
		if not round_active:
			f.input = {}
	var rs: Vector2 = b0.rs if b0.rs.length() > b1.rs.length() else b1.rs
	cam_yaw_off = clampf(cam_yaw_off + rs.x * delta * 1.8, -1.3, 1.3)

# =================================================================== camera
func _update_camera(dt: float) -> void:
	shake = maxf(shake - dt * 1.6, 0.0)
	var tgt: Vector3
	var dist: float
	var yaw: float
	var pitch: float
	match mode:
		Mode.TITLE, Mode.CONTROLS:
			_title_t += dt
			yaw = sin(_title_t * 0.12) * 0.7
			tgt = Vector3(0, 1.3, 1.6)
			dist = 6.2
			cam.fov = 50
			pitch = deg_to_rad(10)
		Mode.SELECT:
			yaw = 0.0
			tgt = Vector3(0, 1.0, 2.2)
			dist = 5.0
			pitch = deg_to_rad(8)
		_:
			var a: Vector3 = fighters[0].center_pos()
			var b: Vector3 = fighters[1].center_pos()
			tgt = (a + b) * 0.5
			tgt.y = clampf(tgt.y, 0.9, 3.0)
			var sep := Vector2(a.x - b.x, a.z - b.z).length()
			dist = clampf(5.0 + sep * 0.55, 6.5, 10.0)
			yaw = cam_yaw_off
			pitch = deg_to_rad(clampf(20.0 + sep * 0.9, 20.0, 34.0))
			cam.fov = lerpf(cam.fov, clampf(46.0 + sep * 1.6, 46.0, 70.0), clampf(dt * 2.0, 0, 1))
	cam_target = cam_target.lerp(tgt, clampf(dt * 4.0, 0, 1))
	cam_dist = lerpf(cam_dist, dist, clampf(dt * 2.5, 0, 1))
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * cam_dist
	var pos := cam_target + off
	pos.x = clampf(pos.x, -10.6, 10.6)
	pos.z = clampf(pos.z, -7.6, 7.7)
	pos.y = clampf(pos.y, 0.6, 3.3 if arena and arena.kind == "toilet" else 4.6)
	# keep the camera out of walls and columns
	var ray := PhysicsRayQueryParameters3D.create(cam_target, pos, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		pos = hit.position + (cam_target - pos).normalized() * 0.4
	var s := shake * shake
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * s * 0.35
	cam.look_at_from_position(pos + jitter, cam_target + jitter * 0.5)

# =================================================================== hud
func _update_hud() -> void:
	if mode != Mode.FIGHT and mode != Mode.RESULT:
		for m in meters:
			m.visible = false
		return
	for i in 2:
		var f = fighters[i]
		var m: ChargeMeter = meters[i]
		var show: bool = f.charging and not get_tree().paused
		m.visible = show or m.flash > 0.0
		if m.visible:
			var sp := cam.unproject_position(f.head_pos())
			var vp := get_viewport().get_visible_rect().size
			var k := 1920.0 / vp.x
			m.position = sp * k - Vector2(115, 70)
			m.charge = f.charge
			m.overload = f.overload
			m.col = f.def.color
			m.queue_redraw()
		m.flash = maxf(m.flash - get_process_delta_time(), 0.0)

# =================================================================== quality
func _read_gfx() -> int:
	if not OS.has_feature("web"):
		return 0
	var v = JavaScriptBridge.eval("(function(){try{var q=new URLSearchParams(location.search).get('gfx');if(q!==null)return parseInt(q)||0;var s=sessionStorage.getItem('bnp_gfx');return s?parseInt(s):1}catch(e){return 1}})()")
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return clampi(int(v), 0, 2)
	return 1

# lżejsze światło i cienie dla Xboxa: bez miękkich cieni, bez cieni lamp, bez mapy odbić nieba
func _apply_gfx(root: Node) -> void:
	if gfx <= 0 or root == null:
		return
	var omni_left := 3
	for n in root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l is DirectionalLight3D:
			var d := l as DirectionalLight3D
			d.shadow_enabled = gfx < 2
			d.shadow_blur = 0.0
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		else:
			l.shadow_enabled = false
			if gfx >= 2 and l is OmniLight3D:
				omni_left -= 1
				if omni_left < 0:
					l.visible = false
	for n in root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (n as WorldEnvironment).environment
		if env == null:
			continue
		var amb := Color(0.5, 0.42, 0.36)
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var ps := env.sky.sky_material as ProceduralSkyMaterial
			amb = ps.sky_horizon_color.lerp(ps.sky_top_color, 0.4)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = amb
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		if env.sky:
			env.sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.glow_enabled = false
		if gfx >= 2:
			env.fog_enabled = false
			env.adjustment_enabled = false

func _apply_quality() -> void:
	if arena == null:
		return
	for l in arena.lights:
		if l is OmniLight3D:
			l.shadow_enabled = quality >= 2 and l.light_energy > 2.0 and gfx == 0
	get_viewport().msaa_3d = Viewport.MSAA_2X if quality >= 2 else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = (1.0 if quality >= 1 else 0.8) * (0.75 if gfx >= 2 else 1.0)
	if gfx >= 1:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED

func _perf(dt: float) -> void:
	if mode != Mode.FIGHT or get_tree().paused:
		return
	_fps_acc += dt
	_fps_n += 1
	if _fps_acc >= 4.0:
		var fps := _fps_n / _fps_acc
		_fps_acc = 0.0
		_fps_n = 0
		if fps < 50.0 and quality > 0:
			quality -= 1
			_apply_quality()
			fx.set_quality(1.0 if quality >= 2 else 0.6)

# =================================================================== custom controls
class HealthBar extends Control:
	var flip := false
	var hp := 1.0
	var trail := 1.0
	var col := Color(0.5, 0.9, 0.3)
	func reset(c: Color) -> void:
		col = c
		hp = 1.0
		trail = 1.0
		queue_redraw()
	func set_hp(v: float) -> void:
		hp = clampf(v, 0, 1)
		queue_redraw()
	func _process(delta: float) -> void:
		if trail > hp:
			trail = maxf(hp, trail - delta * 0.5)
			queue_redraw()
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(-4, -4, w + 8, h + 8), Color(0.05, 0.02, 0.01, 0.85))
		draw_rect(Rect2(0, 0, w, h), Color(0.22, 0.08, 0.06))
		var tw := w * trail
		var hw := w * hp
		var hc := col.lerp(Color(1, 0.25, 0.15), clampf(1.0 - hp * 2.0, 0, 1))
		if flip:
			draw_rect(Rect2(w - tw, 0, tw, h), Color(1, 0.95, 0.85))
			draw_rect(Rect2(w - hw, 0, hw, h), hc)
			draw_rect(Rect2(w - hw, 0, hw, h * 0.35), Color(1, 1, 1, 0.25))
		else:
			draw_rect(Rect2(0, 0, tw, h), Color(1, 0.95, 0.85))
			draw_rect(Rect2(0, 0, hw, h), hc)
			draw_rect(Rect2(0, 0, hw, h * 0.35), Color(1, 1, 1, 0.25))
		draw_rect(Rect2(0, 0, w, h), Color(1, 0.85, 0.4), false, 3.0)

class ChargeMeter extends Control:
	var charge := 0.0
	var overload := 0.0
	var col := Color.WHITE
	var flash := 0.0
	var font: Font
	func _draw() -> void:
		var w := size.x
		var h := 26.0
		var y0 := 38.0
		var wc := w * 0.68
		var wg := w * 0.12
		var wr := w - wc - wg
		draw_rect(Rect2(-4, y0 - 4, w + 8, h + 8), Color(0.05, 0.02, 0.01, 0.9))
		draw_rect(Rect2(0, y0, wc, h), Color(0.18, 0.15, 0.1))
		draw_rect(Rect2(wc, y0, wg, h), Color(0.35, 0.28, 0.08))
		draw_rect(Rect2(wc + wg, y0, wr, h), Color(0.3, 0.06, 0.05))
		var fill := Color(0.55, 0.9, 0.3).lerp(Color(1, 0.9, 0.2), charge)
		draw_rect(Rect2(0, y0, wc * charge, h), fill)
		if overload > 0.0:
			var gfrac := clampf(overload / 0.38, 0, 1)
			draw_rect(Rect2(wc, y0, wg * gfrac, h), Color(1, 0.82, 0.15))
			if overload > 0.38:
				var rfrac := clampf((overload - 0.38) / 0.62, 0, 1)
				var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.04)
				draw_rect(Rect2(wc + wg, y0, wr * rfrac, h), Color(1, 0.15 * pulse, 0.08))
		draw_rect(Rect2(0, y0, w, h), Color(1, 0.9, 0.6), false, 2.0)
		draw_line(Vector2(wc, y0 - 6), Vector2(wc, y0 + h + 6), Color.WHITE, 3)
		var txt := ""
		var tc := Color.WHITE
		if overload > 0.38:
			txt = "PRZEŁADOWANIE!"
			tc = Color(1, 0.3, 0.2)
		elif overload > 0.0:
			txt = "PUŚĆ TERAZ!"
			tc = Color(1, 0.9, 0.2)
		elif charge >= 0.5:
			txt = "ŁADUJĘ…"
			tc = Color(0.85, 1, 0.6)
		if txt != "" and font:
			var fs := 34
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var p := Vector2((w - ts.x) / 2, 30)
			draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0.05, 0.02, 0.01))
			draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)

# =================================================================== shader warm-up
func _build_loading() -> void:
	loading_layer = CanvasLayer.new()
	loading_layer.layer = 100
	loading_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(loading_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.03, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(bg)
	loading_label = Label.new()
	loading_label.text = "Przygotowanie grafiki…"
	loading_label.add_theme_font_size_override("font_size", 56)
	loading_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(loading_label)
	loading_layer.visible = false

func _mat_key(m: Material) -> String:
	if m == null:
		return "-"
	var id := m.get_instance_id()
	if _mat_keys.has(id):
		return _mat_keys[id]
	var k := m.get_class()
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		k += str(sh.get_instance_id() if sh else 0)
	else:
		for p in m.get_property_list():
			var t: int = p.type
			if t == TYPE_BOOL or t == TYPE_INT:
				k += str(m.get(p.name))
			elif t == TYPE_OBJECT and String(p.hint_string).contains("Texture"):
				k += "T" if m.get(p.name) != null else "_"
	if m.next_pass:
		k += ">" + _mat_key(m.next_pass)
	_mat_keys[id] = k
	return k

func _geo_key(g: GeometryInstance3D) -> String:
	var k := g.get_class()
	if g.material_override:
		k += "|" + _mat_key(g.material_override)
	elif g is MeshInstance3D and (g as MeshInstance3D).mesh:
		var mi := g as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			k += "|" + _mat_key(mi.get_active_material(i))
		if mi.skin != null or mi.get_parent() is Skeleton3D:
			k += "|skin"
	elif g is CPUParticles3D and (g as CPUParticles3D).mesh:
		var pm := (g as CPUParticles3D).mesh
		for i in pm.get_surface_count():
			k += "|" + _mat_key(pm.surface_get_material(i))
	return k

func _collect_geo(n: Node, out: Array) -> void:
	if n is GeometryInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_geo(c, out)

func _stage_reveal(root: Node) -> void:
	if root == null:
		return
	var geos: Array = []
	_collect_geo(root, geos)
	for g in geos:
		if not (g as GeometryInstance3D).visible:
			continue
		var k := _geo_key(g)
		if _seen_keys.has(k):
			continue
		g.visible = false
		_reveal_pending.append([g, k])
	if not _reveal_pending.is_empty() and not _reveal_running:
		_run_reveal()

func _run_reveal() -> void:
	_reveal_running = true
	loading_layer.visible = true
	var done := 0
	await get_tree().process_frame
	while not _reveal_pending.is_empty():
		var key: String = _reveal_pending[0][1]
		var rest: Array = []
		var n := 0
		for e in _reveal_pending:
			if e[1] == key or _seen_keys.has(e[1]):
				if is_instance_valid(e[0]):
					(e[0] as GeometryInstance3D).visible = true
				n += 1
			else:
				rest.append(e)
		_seen_keys[key] = true
		_reveal_pending = rest
		done += 1
		loading_label.text = "Przygotowanie grafiki…  %d%%" % int(100.0 * done / (done + _count_new_keys()))
		print("[BnP] shader %d: %s (%d obiektów)" % [done, key.substr(0, 60), n])
		await get_tree().process_frame
		await get_tree().process_frame
	if not _fx_warmed:
		_fx_warmed = true
		await _warm_fx()
	loading_layer.visible = false
	_reveal_running = false
	print("[BnP] grafika gotowa")
	if not _reveal_pending.is_empty():
		_run_reveal()

func _count_new_keys() -> int:
	var ks := {}
	for e in _reveal_pending:
		ks[e[1]] = true
	return ks.size()

func _warm_fx() -> void:
	if fx == null or cam == null:
		return
	print("[BnP] efekty")
	var p := cam.global_position - cam.global_transform.basis.z * 4.0
	var steps := [
		func(): fx.dust(p, 1.0),
		func(): fx.fart_blast(p, -cam.global_transform.basis.z, 0.5, Color(0.6, 0.8, 0.3)),
		func(): fx.shockwave(p, 2.0, 0.06),
		func(): fx.text_pop(p, "!", Color.WHITE),
		func(): fx.explosion(p, Color(0.6, 0.8, 0.3)),
	]
	for st in steps:
		st.call()
		for i in 4:
			await get_tree().process_frame
	await get_tree().create_timer(1.6).timeout
	for c in fx.get_children():
		if c is Node3D:
			(c as Node3D).visible = false
