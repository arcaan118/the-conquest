extends Node2D
## THE CONQUEST — لعبة استراتيجية حربية تاريخية لحظية 2.5D أيزومتريك.
## كل الرسم برمجي (بدون أصول خارجية) ليعمل بخفة على جوالات أندرويد ضعيفة.
## المحاكاة على مستوى التشكيلات، والجنود تمثيل بصري خفيف.

const WORLD_W := 2600.0
const WORLD_H := 1800.0
const ISO_X := 0.8660254
const SAVE_PATH := "user://the_conquest_save.cfg"

const TYPE_NAMES := {
	"infantry": "مشاة", "spear": "رمّاحة", "archer": "رماة",
	"cavalry": "خيالة", "reserve": "احتياط",
}
const TYPE_STATS := {
	# atk: ضرر أساسي, def: دفاع, speed: وحدة/ث, range: مدى, morale: معنويات ابتدائية
	"infantry": {"atk": 1.00, "def": 1.00, "speed": 62.0, "range": 95.0, "morale": 72.0},
	"spear":    {"atk": 0.85, "def": 1.25, "speed": 56.0, "range": 105.0, "morale": 74.0},
	"archer":   {"atk": 0.90, "def": 0.65, "speed": 60.0, "range": 360.0, "morale": 62.0},
	"cavalry":  {"atk": 1.35, "def": 0.85, "speed": 138.0, "range": 100.0, "morale": 76.0},
	"reserve":  {"atk": 0.95, "def": 1.05, "speed": 64.0, "range": 95.0, "morale": 70.0},
}
const FORMATION_NAMES := {
	"line": "خط", "shield": "جدار دروع", "spear": "تشكيل رماح",
	"archer": "تشكيل رماة", "square": "مربع دفاعي", "loose": "منتشر",
	"wedge": "إسفين خيالة",
}
const ENV_NAMES := {
	"desert": "صحراء", "pass": "ممر جبلي", "plains": "سهول مفتوحة", "fort": "ساحة محصّنة",
}
const DIFF_NAMES := {"easy": "سهل", "normal": "عادي", "hard": "صعب"}
const QUALITY_NAMES := {"auto": "تلقائي", "low": "منخفض", "medium": "متوسط", "high": "عالٍ"}

const SCENARIOS := [
	{"name": "المناوشة الأولى", "env": "plains", "objective": "defeat", "difficulty": "easy",
		"size": 200, "desc": "اشتباك تمهيدي في سهول مفتوحة. اهزم الجيش البيزنطي أو اجبره على الفرار."},
	{"name": "رمال الحدود", "env": "desert", "objective": "defeat", "difficulty": "normal",
		"size": 240, "desc": "معركة في صحراء حدودية. استغل المرتفعات الرملية واحمِ رماتك من الخيالة."},
	{"name": "حماية الممر", "env": "pass", "objective": "defend", "difficulty": "normal",
		"size": 240, "desc": "احمِ نقطة الممر الجبلي حتى ينتهي الوقت. الممر الضيق يقيّد التشكيلات الكبيرة."},
	{"name": "أسوار الحصن", "env": "fort", "objective": "capture", "difficulty": "hard",
		"size": 300, "desc": "تقدّم نحو الساحة المحصّنة واحتل منطقة البوابة. الأسوار تمنح المدافعين أفضلية."},
	{"name": "الصمود الأخير", "env": "desert", "objective": "survive", "difficulty": "hard",
		"size": 300, "desc": "اصمد حتى تصل التعزيزات. حافظ على معنويات جيشك واحمِ القائد."},
]

var settings := {
	"quality": "auto", "music": 0.5, "sfx": 0.8,
	"army_size": 240, "difficulty": "normal", "env": "desert",
}
var campaign_unlocked := 1
var campaign_done: Array = []

var screen := "menu" # menu / battle / end
var paused := false
var game_speed := 1.0
var battle_time := 0.0
var battle_over := false
var objective := "defeat"
var objective_timer := 0.0
var capture_progress := 0.0
var scenario_index := -1
var training_mode := false
var training_step := 0

var formations: Array = []
var arrows: Array = []
var particles: Array = []
var hills: Array = []       # {pos, radius}
var blockers: Array = []    # Rect2 في إحداثيات العالم
var decorations: Array = [] # {pos, kind, seed}
var objective_zone := Vector2.ZERO
var commander := {"pos": Vector2(500, 900), "hp": 100.0, "alive": true}
var selected_ids: Array = []
var next_id := 1
var ai_timer := 0.0
var notify_queue: Array = []
var notify_timer := 0.0
var stats := {"player_lost": 0.0, "enemy_lost": 0.0}
var rng := RandomNumberGenerator.new()

var cam := Vector2.ZERO # مركز الكاميرا في فضاء الأيزومتريك
var zoom := 0.55
var touches := {}
var drag_start := Vector2.ZERO
var drag_current := Vector2.ZERO
var dragging := false
var box_selecting := false
var pinch_dist := 0.0
var mouse_down := false
var mouse_moved := false

var ui_layer: CanvasLayer
var screens := {}
var hud := {}
var audio_players: Array = []
var music_player: AudioStreamPlayer
var sounds := {}
var fps_smooth := 60.0
var quality_level := 1 # 0 منخفض، 1 متوسط، 2 عالٍ


func _ready() -> void:
	rng.randomize()
	load_save()
	apply_quality()
	build_audio()
	build_ui()
	show_screen("menu")
	cam = world_to_iso(Vector2(WORLD_W * 0.5, WORLD_H * 0.5))


# ---------------------------------------------------------------- الحفظ
func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for k in settings.keys():
			settings[k] = cfg.get_value("settings", k, settings[k])
		campaign_unlocked = int(cfg.get_value("campaign", "unlocked", 1))
		campaign_done = cfg.get_value("campaign", "done", [])


func save_game() -> void:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("settings", k, settings[k])
	cfg.set_value("campaign", "unlocked", campaign_unlocked)
	cfg.set_value("campaign", "done", campaign_done)
	cfg.save(SAVE_PATH)


func apply_quality() -> void:
	match String(settings["quality"]):
		"low": quality_level = 0
		"medium": quality_level = 1
		"high": quality_level = 2
		_: quality_level = 1


# ---------------------------------------------------------------- الصوت المولّد
func make_tone(freq: float, dur: float, kind: String, vol: float = 0.5) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var phase := 0.0
	for i in frames:
		var t := float(i) / rate
		var env := 1.0 - float(i) / frames
		var s := 0.0
		match kind:
			"sine":
				phase += TAU * freq / rate
				s = sin(phase)
			"noise":
				s = rng.randf_range(-1.0, 1.0)
			"metal":
				s = sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.76 * t) * 0.4
			"horn":
				var f := freq * (1.0 + 0.08 * sin(TAU * 5.0 * t))
				phase += TAU * f / rate
				s = sign(sin(phase)) * 0.35 + sin(phase) * 0.65
				env = minf(1.0, t * 8.0) * (1.0 - float(i) / frames * 0.6)
		var v := clampf(s * env * vol, -1.0, 1.0)
		var iv := int(v * 32767.0)
		data.encode_s16(i * 2, iv)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream


func make_music() -> AudioStreamWAV:
	# وسادة وترية هادئة أصلية: نغمات بطيئة متداخلة بلا أي لحن محمي.
	var rate := 22050
	var dur := 16.0
	var frames := int(rate * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var chords := [[110.0, 164.8, 220.0], [98.0, 146.8, 196.0], [87.3, 130.8, 174.6], [110.0, 164.8, 261.6]]
	for i in frames:
		var t := float(i) / rate
		var seg := int(t / 4.0) % 4
		var local := fmod(t, 4.0)
		var env := sin(PI * local / 4.0)
		var s := 0.0
		for f in chords[seg]:
			s += sin(TAU * f * t) * 0.33
		s += sin(TAU * 55.0 * t) * 0.25
		var v := clampf(s * env * 0.35, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


func build_audio() -> void:
	sounds["click"] = make_tone(660.0, 0.07, "sine", 0.35)
	sounds["horn"] = make_tone(196.0, 0.9, "horn", 0.5)
	sounds["hit"] = make_tone(2400.0, 0.12, "metal", 0.28)
	sounds["arrow"] = make_tone(0.0, 0.25, "noise", 0.16)
	sounds["thud"] = make_tone(90.0, 0.22, "sine", 0.6)
	sounds["win"] = make_tone(392.0, 1.1, "horn", 0.5)
	sounds["lose"] = make_tone(147.0, 1.2, "horn", 0.5)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		audio_players.append(p)
	music_player = AudioStreamPlayer.new()
	music_player.stream = make_music()
	add_child(music_player)
	update_audio_volumes()
	music_player.play()


func update_audio_volumes() -> void:
	if music_player:
		music_player.volume_db = linear_to_db(maxf(0.001, float(settings["music"]) * 0.7))
		if float(settings["music"]) <= 0.01:
			music_player.stop()
		elif not music_player.playing:
			music_player.play()


func play_sound(name: String) -> void:
	if float(settings["sfx"]) <= 0.01 or not sounds.has(name):
		return
	for p in audio_players:
		if not p.playing:
			p.stream = sounds[name]
			p.volume_db = linear_to_db(maxf(0.001, float(settings["sfx"])))
			p.pitch_scale = rng.randf_range(0.92, 1.08)
			p.play()
			return


# ---------------------------------------------------------------- بناء الواجهة
func style_box(bg: Color, border: Color, radius: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func make_label(text: String, size: int = 20, color: Color = Color(0.95, 0.90, 0.78)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func make_button(text: String, min_h: float = 54.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_color_override("font_color", Color(0.97, 0.93, 0.82))
	b.add_theme_color_override("font_hover_color", Color(1, 0.98, 0.9))
	b.add_theme_stylebox_override("normal", style_box(Color(0.23, 0.18, 0.11, 0.95), Color(0.79, 0.64, 0.36)))
	b.add_theme_stylebox_override("hover", style_box(Color(0.33, 0.26, 0.15, 0.98), Color(0.92, 0.76, 0.45)))
	b.add_theme_stylebox_override("pressed", style_box(Color(0.45, 0.34, 0.16, 1), Color(1, 0.85, 0.5)))
	b.add_theme_stylebox_override("disabled", style_box(Color(0.16, 0.14, 0.11, 0.8), Color(0.4, 0.36, 0.3)))
	b.pressed.connect(func() -> void: play_sound("click"))
	return b


func make_panel_screen() -> VBoxContainer:
	var root := PanelContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_stylebox_override("panel", style_box(Color(0.10, 0.08, 0.05, 0.92), Color(0.55, 0.44, 0.25), 0))
	ui_layer.add_child(root)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(560, 0)
	vbox.add_theme_constant_override("separation", 12)
	center.add_child(vbox)
	root.visible = false
	root.set_meta("vbox", vbox)
	return vbox


func add_cycle_row(vbox: VBoxContainer, title: String, get_text: Callable, on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := make_label(title, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(180, 0)
	row.add_child(l)
	var b := make_button(String(get_text.call()), 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void:
		on_press.call()
		b.text = String(get_text.call()))
	row.add_child(b)
	vbox.add_child(row)
	return b


func cycle_value(options: Array, current: Variant) -> Variant:
	var i := options.find(current)
	return options[(i + 1) % options.size()]


func build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	build_menu()
	build_quick()
	build_campaign()
	build_settings()
	build_intro()
	build_hud()
	build_end()


func show_screen(name: String) -> void:
	screen = name
	for k in screens.keys():
		(screens[k] as Control).visible = (k == name)
	if hud.has("root"):
		(hud["root"] as Control).visible = (name == "battle")
	queue_redraw()


func build_menu() -> void:
	var v := make_panel_screen()
	screens["menu"] = v.get_parent().get_parent().get_parent()
	v.add_child(make_label("THE CONQUEST", 54, Color(0.92, 0.76, 0.45)))
	v.add_child(make_label("الفتح — استراتيجية حربية تاريخية لحظية", 26))
	v.add_child(make_label("قُد جيشك في معارك مستوحاة من جبهة القرن السابع: تشكيلات، خيالة، رماة، ومعنويات تصنع النصر.", 18, Color(0.82, 0.78, 0.68)))
	var b_quick := make_button("معركة سريعة", 62)
	b_quick.pressed.connect(func() -> void: show_screen("quick"))
	v.add_child(b_quick)
	var b_camp := make_button("الحملة", 62)
	b_camp.pressed.connect(func() -> void:
		refresh_campaign()
		show_screen("campaign"))
	v.add_child(b_camp)
	var b_train := make_button("التدريب", 62)
	b_train.pressed.connect(func() -> void: start_training())
	v.add_child(b_train)
	var b_set := make_button("الإعدادات", 62)
	b_set.pressed.connect(func() -> void: show_screen("settings"))
	v.add_child(b_set)
	v.add_child(make_label("التحكم: انقر تشكيلة لتحديدها، ثم انقر الأرض للتحرك أو عدواً للهجوم. اسحب لتحريك الكاميرا وقرص للتقريب.", 16, Color(0.7, 0.66, 0.56)))


func build_quick() -> void:
	var v := make_panel_screen()
	screens["quick"] = v.get_parent().get_parent().get_parent()
	v.add_child(make_label("معركة سريعة", 38, Color(0.92, 0.76, 0.45)))
	add_cycle_row(v, "ساحة المعركة",
		func() -> String: return ENV_NAMES[settings["env"]],
		func() -> void:
			settings["env"] = cycle_value(["desert", "pass", "plains", "fort"], settings["env"])
			save_game())
	add_cycle_row(v, "الصعوبة",
		func() -> String: return DIFF_NAMES[settings["difficulty"]],
		func() -> void:
			settings["difficulty"] = cycle_value(["easy", "normal", "hard"], settings["difficulty"])
			save_game())
	add_cycle_row(v, "حجم الجيشين",
		func() -> String: return str(int(settings["army_size"])) + " جندي",
		func() -> void:
			settings["army_size"] = cycle_value([200, 240, 300], int(settings["army_size"]))
			save_game())
	var b_start := make_button("ابدأ المعركة", 64)
	b_start.pressed.connect(func() -> void:
		start_battle(String(settings["env"]), String(settings["difficulty"]),
			int(settings["army_size"]), "defeat", -1, false))
	v.add_child(b_start)
	var b_back := make_button("رجوع")
	b_back.pressed.connect(func() -> void: show_screen("menu"))
	v.add_child(b_back)


var campaign_buttons: Array = []

func build_campaign() -> void:
	var v := make_panel_screen()
	screens["campaign"] = v.get_parent().get_parent().get_parent()
	v.add_child(make_label("الحملة", 38, Color(0.92, 0.76, 0.45)))
	v.add_child(make_label("سيناريوهات مستوحاة تاريخياً بأهداف متنوعة وصعوبة متدرجة.", 17, Color(0.82, 0.78, 0.68)))
	for i in SCENARIOS.size():
		var sc: Dictionary = SCENARIOS[i]
		var b := make_button("", 58)
		var idx := i
		b.pressed.connect(func() -> void:
			if idx < campaign_unlocked:
				start_battle(String(sc["env"]), String(sc["difficulty"]), int(sc["size"]),
					String(sc["objective"]), idx, false))
		v.add_child(b)
		campaign_buttons.append(b)
	var b_back := make_button("رجوع")
	b_back.pressed.connect(func() -> void: show_screen("menu"))
	v.add_child(b_back)
	refresh_campaign()


func refresh_campaign() -> void:
	for i in campaign_buttons.size():
		var sc: Dictionary = SCENARIOS[i]
		var b: Button = campaign_buttons[i]
		var mark := ""
		if campaign_done.has(i):
			mark = " ✓"
		if i < campaign_unlocked:
			b.text = str(i + 1) + ". " + String(sc["name"]) + mark + " — " + ENV_NAMES[sc["env"]]
			b.disabled = false
		else:
			b.text = str(i + 1) + ". " + String(sc["name"]) + " (مقفل)"
			b.disabled = true


func build_settings() -> void:
	var v := make_panel_screen()
	screens["settings"] = v.get_parent().get_parent().get_parent()
	v.add_child(make_label("الإعدادات", 38, Color(0.92, 0.76, 0.45)))
	add_cycle_row(v, "جودة الرسوم",
		func() -> String: return QUALITY_NAMES[settings["quality"]],
		func() -> void:
			settings["quality"] = cycle_value(["auto", "low", "medium", "high"], settings["quality"])
			apply_quality()
			save_game())
	add_cycle_row(v, "الموسيقى",
		func() -> String: return str(int(float(settings["music"]) * 100)) + "٪",
		func() -> void:
			settings["music"] = cycle_value([0.0, 0.25, 0.5, 0.75, 1.0], float(settings["music"]))
			update_audio_volumes()
			save_game())
	add_cycle_row(v, "المؤثرات الصوتية",
		func() -> String: return str(int(float(settings["sfx"]) * 100)) + "٪",
		func() -> void:
			settings["sfx"] = cycle_value([0.0, 0.4, 0.8, 1.0], float(settings["sfx"]))
			save_game())
	add_cycle_row(v, "حجم الجيشين",
		func() -> String: return str(int(settings["army_size"])) + " جندي",
		func() -> void:
			settings["army_size"] = cycle_value([200, 240, 300], int(settings["army_size"]))
			save_game())
	add_cycle_row(v, "الصعوبة الافتراضية",
		func() -> String: return DIFF_NAMES[settings["difficulty"]],
		func() -> void:
			settings["difficulty"] = cycle_value(["easy", "normal", "hard"], settings["difficulty"])
			save_game())
	v.add_child(make_label("على الأجهزة الضعيفة اختر جودة منخفضة وحجم جيش 200 لأداء أثبت.", 16, Color(0.7, 0.66, 0.56)))
	var b_back := make_button("رجوع")
	b_back.pressed.connect(func() -> void: show_screen("menu"))
	v.add_child(b_back)


var intro_title: Label
var intro_desc: Label

func build_intro() -> void:
	var v := make_panel_screen()
	screens["intro"] = v.get_parent().get_parent().get_parent()
	intro_title = make_label("", 40, Color(0.92, 0.76, 0.45))
	v.add_child(intro_title)
	intro_desc = make_label("", 21)
	v.add_child(intro_desc)
	var b := make_button("إلى المعركة", 64)
	b.pressed.connect(func() -> void:
		show_screen("battle")
		play_sound("horn"))
	v.add_child(b)


var end_title: Label
var end_stats: Label

func build_end() -> void:
	var v := make_panel_screen()
	screens["end"] = v.get_parent().get_parent().get_parent()
	end_title = make_label("", 46, Color(0.92, 0.76, 0.45))
	v.add_child(end_title)
	end_stats = make_label("", 21)
	v.add_child(end_stats)
	var b_retry := make_button("إعادة المعركة", 58)
	b_retry.pressed.connect(func() -> void:
		if scenario_index >= 0:
			var sc: Dictionary = SCENARIOS[scenario_index]
			start_battle(String(sc["env"]), String(sc["difficulty"]), int(sc["size"]),
				String(sc["objective"]), scenario_index, false)
		elif training_mode:
			start_training()
		else:
			start_battle(String(settings["env"]), String(settings["difficulty"]),
				int(settings["army_size"]), objective, -1, false))
	v.add_child(b_retry)
	var b_menu := make_button("القائمة الرئيسية", 58)
	b_menu.pressed.connect(func() -> void: show_screen("menu"))
	v.add_child(b_menu)


func build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root)
	hud["root"] = root

	# الشريط العلوي
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_stylebox_override("panel", style_box(Color(0.10, 0.08, 0.05, 0.88), Color(0.55, 0.44, 0.25), 0))
	root.add_child(top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	top.add_child(top_row)
	hud["timer"] = make_label("00:00", 22)
	hud["timer"].autowrap_mode = TextServer.AUTOWRAP_OFF
	hud["timer"].custom_minimum_size = Vector2(150, 0)
	top_row.add_child(hud["timer"])
	hud["strength"] = make_label("", 20)
	hud["strength"].autowrap_mode = TextServer.AUTOWRAP_OFF
	hud["strength"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(hud["strength"])
	var b_pause := make_button("إيقاف", 44)
	b_pause.custom_minimum_size = Vector2(96, 44)
	b_pause.pressed.connect(func() -> void:
		paused = not paused
		b_pause.text = "استئناف" if paused else "إيقاف")
	top_row.add_child(b_pause)
	hud["pause_btn"] = b_pause
	var b_speed := make_button("السرعة ×1", 44)
	b_speed.custom_minimum_size = Vector2(120, 44)
	b_speed.pressed.connect(func() -> void:
		game_speed = cycle_value([1.0, 2.0, 0.5], game_speed)
		b_speed.text = "السرعة ×" + str(game_speed).trim_suffix(".0"))
	top_row.add_child(b_speed)
	var b_menu := make_button("انسحاب", 44)
	b_menu.custom_minimum_size = Vector2(96, 44)
	b_menu.pressed.connect(func() -> void:
		if screen == "battle" and not battle_over:
			end_battle(false, "انسحبت من المعركة."))
	top_row.add_child(b_menu)

	# التنبيهات
	hud["notify"] = make_label("", 22, Color(1, 0.9, 0.6))
	hud["notify"].set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud["notify"].position = Vector2(-320, 66)
	hud["notify"].size = Vector2(640, 40)
	root.add_child(hud["notify"])

	# معلومات الوحدة المحددة (يسار)
	var info := PanelContainer.new()
	info.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	info.position = Vector2(8, -90)
	info.custom_minimum_size = Vector2(210, 180)
	info.add_theme_stylebox_override("panel", style_box(Color(0.10, 0.08, 0.05, 0.85), Color(0.55, 0.44, 0.25)))
	root.add_child(info)
	hud["info"] = make_label("اختر تشكيلة", 18)
	hud["info"].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(hud["info"])

	# أزرار الأوامر (يمين)
	var cmds := VBoxContainer.new()
	cmds.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	cmds.position = Vector2(-158, -220)
	cmds.custom_minimum_size = Vector2(150, 0)
	cmds.add_theme_constant_override("separation", 8)
	root.add_child(cmds)
	var orders := [
		["تحرك", "move"], ["هاجم", "attack"], ["اثبت", "hold"],
		["دافع", "defend"], ["انسحب", "retreat"], ["ركّز الهدف", "focus"],
	]
	for pair in orders:
		var b := make_button(pair[0], 52)
		var ord := String(pair[1])
		b.pressed.connect(func() -> void: issue_order_button(ord))
		cmds.add_child(b)
	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 8)
	var b_zin := make_button("+", 48)
	b_zin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_zin.pressed.connect(func() -> void: zoom = clampf(zoom * 1.25, 0.22, 1.6))
	zoom_row.add_child(b_zin)
	var b_zout := make_button("−", 48)
	b_zout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_zout.pressed.connect(func() -> void: zoom = clampf(zoom / 1.25, 0.22, 1.6))
	zoom_row.add_child(b_zout)
	cmds.add_child(zoom_row)

	# أزرار التشكيلات (أسفل)
	var forms := HBoxContainer.new()
	forms.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	forms.offset_left = 8
	forms.offset_right = -8
	forms.offset_top = -64
	forms.offset_bottom = -8
	forms.add_theme_constant_override("separation", 8)
	root.add_child(forms)
	for key in FORMATION_NAMES.keys():
		var b := make_button(FORMATION_NAMES[key], 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		var fk := String(key)
		b.pressed.connect(func() -> void: set_formation_selected(fk))
		forms.add_child(b)

	root.visible = false


func notify(text: String) -> void:
	notify_queue.append(text)


func issue_order_button(order: String) -> void:
	if selected_ids.is_empty():
		notify("اختر تشكيلة أولاً")
		return
	for id in selected_ids:
		var f := get_formation(id)
		if f.is_empty() or f["side"] != 0:
			continue
		match order:
			"hold":
				f["order"] = "hold"
				f["target_id"] = -1
			"defend":
				f["order"] = "defend"
				f["target_id"] = -1
			"retreat":
				f["order"] = "retreat"
				f["target_pos"] = Vector2(180, f["pos"].y)
				f["target_id"] = -1
			"move", "attack", "focus":
				pending_order = order
				notify("انقر الوجهة" if order == "move" else "انقر تشكيلة العدو")
	if order in ["hold", "defend", "retreat"]:
		notify("تم تنفيذ الأمر")


var pending_order := ""


func set_formation_selected(key: String) -> void:
	if selected_ids.is_empty():
		notify("اختر تشكيلة أولاً")
		return
	var changed := 0
	for id in selected_ids:
		var f := get_formation(id)
		if f.is_empty() or f["side"] != 0:
			continue
		if key == "wedge" and f["type"] != "cavalry":
			continue
		if key == "archer" and f["type"] != "archer":
			continue
		f["formation"] = key
		f["cohesion"] = minf(float(f["cohesion"]), 0.45)
		f["offsets_dirty"] = true
		changed += 1
	if changed > 0:
		notify("التشكيل: " + FORMATION_NAMES[key])
	else:
		notify("هذا التشكيل لا يناسب الوحدة المحددة")


# ---------------------------------------------------------------- إعداد المعركة
var current_env := "desert"
var current_difficulty := "normal"

func start_training() -> void:
	start_battle("plains", "easy", 200, "defeat", -1, true)


func start_battle(env: String, difficulty: String, total_size: int, obj: String, scen: int, training: bool) -> void:
	current_env = env
	current_difficulty = difficulty
	objective = obj
	scenario_index = scen
	training_mode = training
	training_step = 0
	paused = false
	game_speed = 1.0
	battle_time = 0.0
	battle_over = false
	capture_progress = 0.0
	stats = {"player_lost": 0.0, "enemy_lost": 0.0}
	selected_ids.clear()
	arrows.clear()
	particles.clear()
	notify_queue.clear()
	pending_order = ""
	if hud.has("pause_btn"):
		(hud["pause_btn"] as Button).text = "إيقاف"
	generate_terrain(env)
	spawn_armies(total_size)
	commander = {"pos": Vector2(430, WORLD_H * 0.5), "hp": 100.0, "alive": true}
	objective_zone = Vector2(WORLD_W * 0.62, WORLD_H * 0.5)
	match objective:
		"defend": objective_timer = 180.0
		"survive": objective_timer = 240.0
		_: objective_timer = 0.0
	cam = world_to_iso(Vector2(WORLD_W * 0.38, WORLD_H * 0.5))
	zoom = 0.5
	if scen >= 0:
		var sc: Dictionary = SCENARIOS[scen]
		intro_title.text = String(sc["name"])
		intro_desc.text = String(sc["desc"]) + "\n\nساحة المعركة: " + ENV_NAMES[env] + " — الصعوبة: " + DIFF_NAMES[difficulty]
	elif training:
		intro_title.text = "التدريب"
		intro_desc.text = "تعلّم القيادة خطوة بخطوة: حدّد تشكيلة، حرّكها، غيّر تشكيلها، ثم هاجم.\nالعدو هنا أضعف وأبطأ في رد الفعل."
	else:
		intro_title.text = "معركة في " + ENV_NAMES[env]
		intro_desc.text = "الهدف: اهزم الجيش البيزنطي أو اجبر تشكيلاته على الفرار.\nالصعوبة: " + DIFF_NAMES[difficulty] + " — حجم الجيشين: " + str(total_size) + " جندياً."
	show_screen("intro")
	queue_redraw()


func generate_terrain(env: String) -> void:
	hills.clear()
	blockers.clear()
	decorations.clear()
	var r := RandomNumberGenerator.new()
	r.seed = hash(env) + 12345
	match env:
		"desert":
			for i in 7:
				hills.append({"pos": Vector2(r.randf_range(500, 2200), r.randf_range(250, 1550)),
					"radius": r.randf_range(220, 380)})
			for i in 90:
				decorations.append({"pos": rand_pos(r), "kind": ["rock", "bush", "dune"][r.randi() % 3], "seed": r.randi()})
		"pass":
			# جداران جبليان يتركان ممراً ضيقاً في المنتصف
			blockers.append(Rect2(1150, 0, 320, 620))
			blockers.append(Rect2(1150, 1180, 320, 620))
			hills.append({"pos": Vector2(800, 420), "radius": 300.0})
			hills.append({"pos": Vector2(1850, 1350), "radius": 320.0})
			for i in 110:
				decorations.append({"pos": rand_pos(r), "kind": ["rock", "pine", "rock"][r.randi() % 3], "seed": r.randi()})
		"plains":
			hills.append({"pos": Vector2(1300, 450), "radius": 340.0})
			hills.append({"pos": Vector2(1500, 1400), "radius": 300.0})
			for i in 120:
				decorations.append({"pos": rand_pos(r), "kind": ["pine", "bush", "grass"][r.randi() % 3], "seed": r.randi()})
		"fort":
			# سور عمودي ببوابة في المنتصف وأبراج
			blockers.append(Rect2(1650, 150, 46, 620))
			blockers.append(Rect2(1650, 1030, 46, 620))
			blockers.append(Rect2(1650, 150, 700, 46))
			blockers.append(Rect2(1650, 1604, 700, 46))
			hills.append({"pos": Vector2(750, 500), "radius": 300.0})
			for i in 70:
				decorations.append({"pos": rand_pos(r), "kind": ["rock", "bush", "grass"][r.randi() % 3], "seed": r.randi()})
			for i in 10:
				decorations.append({"pos": Vector2(r.randf_range(300, 1400), r.randf_range(200, 1600)),
					"kind": "barricade", "seed": r.randi()})


func rand_pos(r: RandomNumberGenerator) -> Vector2:
	return Vector2(r.randf_range(120, WORLD_W - 120), r.randf_range(120, WORLD_H - 120))


func spawn_armies(total_size: int) -> void:
	formations.clear()
	next_id = 1
	var per_army := total_size / 2
	var comp := [
		["infantry", 0.30], ["spear", 0.20], ["archer", 0.20],
		["cavalry", 0.15], ["reserve", 0.15],
	]
	var player_x := 520.0
	var enemy_x := WORLD_W - 520.0
	if current_env == "fort":
		enemy_x = 2050.0
	var ys := [0.30, 0.44, 0.58, 0.72, 0.50]
	var xs_off := [0.0, 60.0, -170.0, -60.0, -330.0]
	for side in 2:
		for i in comp.size():
			var type := String(comp[i][0])
			var count := int(round(per_army * float(comp[i][1])))
			var base_x := player_x if side == 0 else enemy_x
			var dir := 1.0 if side == 0 else -1.0
			var pos := Vector2(base_x + xs_off[i] * dir, WORLD_H * ys[i])
			if type == "cavalry":
				pos.y = WORLD_H * (0.22 if side == 0 else 0.78)
			if type == "reserve":
				pos.y = WORLD_H * 0.5
			formations.append(make_formation(side, type, count, pos, 0.0 if side == 0 else PI))


func make_formation(side: int, type: String, count: int, pos: Vector2, facing: float) -> Dictionary:
	var st: Dictionary = TYPE_STATS[type]
	var default_form := "line"
	match type:
		"spear": default_form = "spear"
		"archer": default_form = "archer"
		"cavalry": default_form = "wedge"
	var f := {
		"id": next_id, "side": side, "type": type,
		"pos": pos, "facing": facing,
		"count": float(count), "max_count": float(count),
		"atk": float(st["atk"]), "def": float(st["def"]),
		"speed": float(st["speed"]), "range": float(st["range"]),
		"morale": float(st["morale"]),
		"formation": default_form, "cohesion": 1.0,
		"order": "hold", "target_pos": pos, "target_id": -1,
		"cooldown": rng.randf_range(0.5, 2.0), "charge": 0.0,
		"moving": false, "rout": false, "fled": false,
		"anim": rng.randf() * TAU, "offsets": [], "offsets_dirty": true,
		"morale_state": "steady", "recent_losses": 0.0, "ai_role": "",
	}
	next_id += 1
	return f


func get_formation(id: int) -> Dictionary:
	for f in formations:
		if int(f["id"]) == id:
			return f
	return {}


func formation_offsets(f: Dictionary) -> Array:
	if not f["offsets_dirty"] and not (f["offsets"] as Array).is_empty():
		return f["offsets"]
	var n := int(ceil(float(f["max_count"])))
	var offsets: Array = []
	var spacing := 17.0
	if f["type"] == "cavalry":
		spacing = 26.0
	match String(f["formation"]):
		"line", "shield", "spear":
			var cols := int(ceil(sqrt(float(n) * 2.2)))
			if f["formation"] == "shield":
				spacing *= 0.82
			for i in n:
				var c := i % cols
				var row := i / cols
				offsets.append(Vector2((c - cols * 0.5) * spacing, row * spacing * 0.9))
		"archer":
			var cols := int(ceil(sqrt(float(n) * 2.6)))
			for i in n:
				var c := i % cols
				var row := i / cols
				offsets.append(Vector2((c - cols * 0.5) * spacing * 1.25, row * spacing * 1.1))
		"square":
			var side_n := int(ceil(sqrt(float(n))))
			for i in n:
				var c := i % side_n
				var row := i / side_n
				offsets.append(Vector2((c - side_n * 0.5) * spacing, (row - side_n * 0.5) * spacing))
		"loose":
			var cols := int(ceil(sqrt(float(n) * 1.6)))
			var r := RandomNumberGenerator.new()
			r.seed = int(f["id"]) * 977
			for i in n:
				var c := i % cols
				var row := i / cols
				offsets.append(Vector2((c - cols * 0.5) * spacing * 1.9 + r.randf_range(-8, 8),
					row * spacing * 1.7 + r.randf_range(-8, 8)))
		"wedge":
			var placed := 0
			var row := 0
			while placed < n:
				var in_row := row * 2 + 1
				for c in in_row:
					if placed >= n:
						break
					offsets.append(Vector2((c - row) * spacing, row * spacing * 0.95))
					placed += 1
				row += 1
		_:
			for i in n:
				offsets.append(Vector2.ZERO)
	f["offsets"] = offsets
	f["offsets_dirty"] = false
	return offsets


func soldier_world_pos(f: Dictionary, i: int) -> Vector2:
	var offsets := formation_offsets(f)
	if i >= offsets.size():
		return f["pos"]
	var local: Vector2 = offsets[i]
	# المحور المحلي: x يمين التشكيل، y خلفه؛ الوجهة facing
	var forward := Vector2(cos(f["facing"]), sin(f["facing"]))
	var right := Vector2(-forward.y, forward.x)
	return f["pos"] + right * local.x - forward * local.y


# ---------------------------------------------------------------- المحاكاة
func _process(delta: float) -> void:
	fps_smooth = lerpf(fps_smooth, 1.0 / maxf(delta, 0.0001), 0.05)
	if String(settings["quality"]) == "auto":
		if fps_smooth < 24.0:
			quality_level = 0
		elif fps_smooth > 50.0:
			quality_level = 2
		else:
			quality_level = 1
	if screen == "battle" and not paused and not battle_over:
		var dt := delta * game_speed
		battle_time += dt
		simulate(dt)
		update_hud()
	if notify_timer > 0.0:
		notify_timer -= delta
		if notify_timer <= 0.0 and hud.has("notify"):
			(hud["notify"] as Label).text = ""
	elif not notify_queue.is_empty() and hud.has("notify"):
		(hud["notify"] as Label).text = String(notify_queue.pop_front())
		notify_timer = 3.2
	queue_redraw()


func simulate(dt: float) -> void:
	ai_timer -= dt
	if ai_timer <= 0.0:
		ai_timer = 1.0
		run_ai()
		apply_morale_tick()
	for f in formations:
		update_formation(f, dt)
	update_arrows(dt)
	update_particles(dt)
	update_commander(dt)
	check_objectives(dt)


func terrain_speed_factor(f: Dictionary) -> float:
	var factor := 1.0
	if in_hill(f["pos"]):
		factor *= 0.82
	if current_env == "desert":
		factor *= 0.94
	if f["type"] == "cavalry":
		if current_env == "plains":
			factor *= 1.12
		if near_blocker(f["pos"], 130.0):
			factor *= 0.62 # الخيالة تضعف في الأماكن الضيقة
	match String(f["formation"]):
		"shield": factor *= 0.62
		"square": factor *= 0.55
		"spear": factor *= 0.78
		"loose": factor *= 1.08
		"wedge": factor *= 1.1
	if f["rout"]:
		factor *= 1.45
	return factor


func in_hill(pos: Vector2) -> bool:
	for h in hills:
		if pos.distance_to(h["pos"]) < float(h["radius"]):
			return true
	return false


func near_blocker(pos: Vector2, dist: float) -> bool:
	for b in blockers:
		if (b as Rect2).grow(dist).has_point(pos):
			return true
	return false


func resolve_blockers(f: Dictionary) -> void:
	for b in blockers:
		var rect := (b as Rect2).grow(46.0)
		if rect.has_point(f["pos"]):
			# ادفع التشكيلة لأقرب حافة
			var p: Vector2 = f["pos"]
			var dl := p.x - rect.position.x
			var dr := rect.position.x + rect.size.x - p.x
			var dtp := p.y - rect.position.y
			var db := rect.position.y + rect.size.y - p.y
			var m := minf(minf(dl, dr), minf(dtp, db))
			if m == dl:
				p.x = rect.position.x
			elif m == dr:
				p.x = rect.position.x + rect.size.x
			elif m == dtp:
				p.y = rect.position.y
			else:
				p.y = rect.position.y + rect.size.y
			f["pos"] = p
	f["pos"] = Vector2(clampf(f["pos"].x, 70, WORLD_W - 70), clampf(f["pos"].y, 70, WORLD_H - 70))


func update_formation(f: Dictionary, dt: float) -> void:
	if f["fled"] or float(f["count"]) <= 0.0:
		return
	f["anim"] += dt * (6.0 if f["moving"] else 2.0)
	f["recent_losses"] = maxf(0.0, float(f["recent_losses"]) - dt * 0.6)
	f["cooldown"] -= dt
	f["charge"] = maxf(0.0, float(f["charge"]) - dt)
	var cohesion_target := 1.0
	if f["moving"]:
		cohesion_target = 0.8
	f["cohesion"] = move_toward(float(f["cohesion"]), cohesion_target, dt * 0.14)

	var dest := Vector2.ZERO
	var has_dest := false
	var target: Dictionary = {}
	if int(f["target_id"]) >= 0:
		target = get_formation(int(f["target_id"]))
		if target.is_empty() or target["fled"] or float(target["count"]) <= 0.0:
			f["target_id"] = -1
			target = {}
			if f["order"] in ["attack", "focus"]:
				f["order"] = "hold"

	if f["rout"]:
		dest = Vector2(60, f["pos"].y) if f["side"] == 0 else Vector2(WORLD_W - 60, f["pos"].y)
		has_dest = true
		if f["pos"].x < 110.0 and f["side"] == 0 or f["pos"].x > WORLD_W - 110.0 and f["side"] == 1:
			f["fled"] = true
			notify(("فرّت تشكيلة " if f["side"] == 0 else "فرّت تشكيلة العدو: ") + TYPE_NAMES[f["type"]])
			return
	elif f["order"] == "move" or f["order"] == "retreat":
		dest = f["target_pos"]
		has_dest = f["pos"].distance_to(dest) > 26.0
		if not has_dest and f["order"] == "move":
			f["order"] = "hold"
	elif (f["order"] == "attack" or f["order"] == "focus") and not target.is_empty():
		var dist = f["pos"].distance_to(target["pos"])
		var want = float(f["range"]) * (0.92 if f["type"] == "archer" else 1.0)
		if dist > want:
			dest = target["pos"]
			has_dest = true
		else:
			face_toward(f, target["pos"], dt)
			try_attack(f, target, dt)
	elif f["order"] in ["hold", "defend"]:
		# اشتباك تلقائي مع أقرب عدو في المدى
		var near = nearest_enemy(f, float(f["range"]) * 1.05)
		if not near.is_empty():
			face_toward(f, near["pos"], dt)
			try_attack(f, near, dt)
		elif f["type"] == "archer":
			var far = nearest_enemy(f, float(f["range"]))
			if not far.is_empty():
				face_toward(f, far["pos"], dt)
				try_attack(f, far, dt)

	f["moving"] = has_dest
	if has_dest:
		var to_dest: Vector2 = dest - f["pos"]
		face_toward(f, dest, dt)
		var speed := float(f["speed"]) * terrain_speed_factor(f)
		var step := to_dest.normalized() * minf(speed * dt, to_dest.length())
		f["pos"] += step
		resolve_blockers(f)
		if f["type"] == "cavalry" and speed > 110.0:
			f["charge"] = 1.6
		if quality_level > 0 and rng.randf() < dt * 6.0:
			spawn_dust(f["pos"] + Vector2(rng.randf_range(-40, 40), rng.randf_range(-20, 20)))


func face_toward(f: Dictionary, point: Vector2, dt: float) -> void:
	var desired = (point - f["pos"]).angle()
	var diff := wrapf(desired - float(f["facing"]), -PI, PI)
	var turn := 1.9 * dt * (0.6 + float(f["cohesion"]) * 0.4)
	f["facing"] = float(f["facing"]) + clampf(diff, -turn, turn)


func nearest_enemy(f: Dictionary, max_dist: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for o in formations:
		if o["side"] == f["side"] or o["fled"] or float(o["count"]) <= 0.0:
			continue
		var d = f["pos"].distance_to(o["pos"])
		if d < best_d:
			best_d = d
			best = o
	return best


func formation_defense_factor(f: Dictionary) -> float:
	var d = float(f["def"])
	match String(f["formation"]):
		"shield": d *= 1.45
		"spear": d *= 1.3
		"square": d *= 1.35
		"loose": d *= 0.9
		"wedge": d *= 0.85
	if f["order"] == "defend":
		d *= 1.3
	if in_hill(f["pos"]):
		d *= 1.22
	if near_blocker(f["pos"], 90.0) and current_env == "fort":
		d *= 1.25 # أفضلية الأسوار للمدافع
	d *= 0.65 + float(f["cohesion"]) * 0.35
	return d


func morale_factor(f: Dictionary) -> float:
	var m := float(f["morale"])
	if m >= 55.0:
		return 1.0
	if m >= 40.0:
		return 0.82
	if m >= 25.0:
		return 0.62
	return 0.4


func try_attack(f: Dictionary, target: Dictionary, dt: float) -> void:
	if f["rout"]:
		return
	if f["type"] == "archer":
		if float(f["cooldown"]) <= 0.0:
			f["cooldown"] = 3.0
			fire_volley(f, target)
		return
	# قتال قريب مستمر
	var flank = flank_factor(f, target)
	var charge_bonus := 1.0
	if f["type"] == "cavalry" and float(f["charge"]) > 0.0:
		charge_bonus = 1.9
		target["morale"] = maxf(0.0, float(target["morale"]) - dt * 7.0) # صدمة الشحن
	var type_bonus := 1.0
	if target["type"] == "cavalry" and f["type"] == "spear":
		type_bonus = 1.8
	if f["type"] == "cavalry" and target["type"] == "archer":
		type_bonus = 1.5
	if f["type"] == "cavalry" and String(target["formation"]) in ["spear", "square"]:
		type_bonus = 0.45
	var hill_bonus := 1.18 if in_hill(f["pos"]) and not in_hill(target["pos"]) else 1.0
	var dps = 0.009 * float(f["atk"]) * pow(maxf(float(f["count"]), 1.0), 0.62) \
		* flank * charge_bonus * type_bonus * hill_bonus \
		* morale_factor(f) * (0.6 + float(f["cohesion"]) * 0.4) \
		/ formation_defense_factor(target)
	apply_casualties(target, dps * dt, f)
	if rng.randf() < dt * 2.2:
		play_sound("hit")
	if quality_level > 0 and rng.randf() < dt * 8.0:
		spawn_dust(target["pos"] + Vector2(rng.randf_range(-50, 50), rng.randf_range(-30, 30)))


func flank_factor(attacker: Dictionary, defender: Dictionary) -> float:
	var to_attacker = (attacker["pos"] - defender["pos"]).angle()
	var diff := absf(wrapf(to_attacker - float(defender["facing"]), -PI, PI))
	if diff > 2.4:
		return 1.55 # هجوم من الخلف
	if diff > 1.5:
		return 1.28 # التفاف جانبي
	return 1.0


func fire_volley(f: Dictionary, target: Dictionary) -> void:
	var n := mini(int(float(f["count"])), 14 if quality_level > 0 else 7)
	for i in n:
		var from := soldier_world_pos(f, rng.randi() % maxi(1, int(float(f["count"]))))
		arrows.append({
			"from": from, "to": target["pos"] + Vector2(rng.randf_range(-55, 55), rng.randf_range(-35, 35)),
			"t": 0.0, "dur": rng.randf_range(0.85, 1.15),
			"target_id": int(target["id"]), "attacker_id": int(f["id"]),
		})
	play_sound("arrow")


func update_arrows(dt: float) -> void:
	var i := arrows.size() - 1
	while i >= 0:
		var a: Dictionary = arrows[i]
		a["t"] = float(a["t"]) + dt
		if float(a["t"]) >= float(a["dur"]):
			var target = get_formation(int(a["target_id"]))
			var attacker := get_formation(int(a["attacker_id"]))
			if not target.is_empty() and not attacker.is_empty() and float(target["count"]) > 0.0:
				var loose_factor := 0.45 if String(target["formation"]) == "loose" else 1.0
				var shield_factor := 0.55 if String(target["formation"]) == "shield" else 1.0
				var dmg = 0.085 * float(attacker["atk"]) * pow(maxf(float(attacker["count"]), 1.0), 0.5) \
					* loose_factor * shield_factor / formation_defense_factor(target)
				apply_casualties(target, dmg, attacker)
			arrows.remove_at(i)
		i -= 1


func apply_casualties(f: Dictionary, amount: float, attacker: Dictionary) -> void:
	if amount <= 0.0 or float(f["count"]) <= 0.0:
		return
	var before := float(f["count"])
	f["count"] = maxf(0.0, before - amount)
	f["recent_losses"] = float(f["recent_losses"]) + amount
	f["morale"] = maxf(0.0, float(f["morale"]) - amount * 0.32)
	if f["side"] == 0:
		stats["player_lost"] += amount
	else:
		stats["enemy_lost"] += amount
	if float(f["count"]) <= 0.0:
		f["fled"] = true
		notify(("أُبيدت تشكيلة " if f["side"] == 0 else "أُبيدت تشكيلة العدو: ") + TYPE_NAMES[f["type"]])
		play_sound("thud")


func spawn_dust(pos: Vector2) -> void:
	if particles.size() > (90 if quality_level == 0 else 220):
		return
	particles.append({"pos": pos, "t": 0.0, "dur": rng.randf_range(0.7, 1.4),
		"vel": Vector2(rng.randf_range(-14, 26), rng.randf_range(-20, -6))})


func update_particles(dt: float) -> void:
	var i := particles.size() - 1
	while i >= 0:
		var p: Dictionary = particles[i]
		p["t"] = float(p["t"]) + dt
		p["pos"] += p["vel"] * dt
		if float(p["t"]) >= float(p["dur"]):
			particles.remove_at(i)
		i -= 1


func morale_state_name(m: float) -> String:
	if m >= 55.0: return "ثابت"
	if m >= 40.0: return "مهتز"
	if m >= 25.0: return "متردد"
	if m >= 12.0: return "منكسر"
	return "فارّ"


func apply_morale_tick() -> void:
	for f in formations:
		if f["fled"] or float(f["count"]) <= 0.0:
			continue
		var delta_m = 0.0
		# خسائر حديثة وحجم الخسارة الكلي
		delta_m -= float(f["recent_losses"]) * 0.18
		var loss_ratio = 1.0 - float(f["count"]) / maxf(float(f["max_count"]), 1.0)
		if loss_ratio > 0.5:
			delta_m -= 1.6
		# أصدقاء وأعداء قريبون، وحصار
		var friends := 0
		var enemies := 0
		var enemy_dirs: Array = []
		for o in formations:
			if o == f or o["fled"] or float(o["count"]) <= 0.0:
				continue
			var d = f["pos"].distance_to(o["pos"])
			if d < 330.0:
				if o["side"] == f["side"]:
					friends += 1
				else:
					enemies += 1
					enemy_dirs.append((o["pos"] - f["pos"]).angle())
		delta_m += friends * 0.45
		if enemies >= 2:
			delta_m -= 1.1
		if enemies >= 3:
			delta_m -= 1.4 # محاصَر
		# التفاف: عدو خلف التشكيلة
		for ang in enemy_dirs:
			var diff := absf(wrapf(float(ang) - float(f["facing"]), -PI, PI))
			if diff > 2.2:
				delta_m -= 1.2
				break
		# هالة القائد
		if f["side"] == 0 and commander["alive"] and f["pos"].distance_to(commander["pos"]) < 420.0:
			delta_m += 1.5
		# تماسك التشكيل وانتصار محلي
		delta_m += (float(f["cohesion"]) - 0.6) * 0.8
		if enemies == 0 and float(f["recent_losses"]) < 0.2:
			delta_m += 0.9 # استرداد عند الهدوء
		f["morale"] = clampf(float(f["morale"]) + delta_m, 0.0, 100.0)
		var state = morale_state_name(float(f["morale"]))
		if state != String(f["morale_state"]):
			f["morale_state"] = state
			if f["side"] == 0 and state in ["متردد", "منكسر", "فارّ"]:
				notify("معنويات " + TYPE_NAMES[f["type"]] + ": " + state)
		if float(f["morale"]) < 12.0 and not f["rout"]:
			f["rout"] = true
			f["order"] = "retreat"
			notify(("فرّت معنويات تشكيلة " if f["side"] == 0 else "انهارت معنويات تشكيلة العدو: ") + TYPE_NAMES[f["type"]])
			play_sound("horn")


func update_commander(dt: float) -> void:
	if not commander["alive"]:
		return
	# يتبع مركز ثقل جيش اللاعب من خلفه، أو التشكيلة المحددة
	var anchor = Vector2.ZERO
	var n := 0
	for f in formations:
		if f["side"] == 0 and not f["fled"] and float(f["count"]) > 0.0:
			anchor += f["pos"]
			n += 1
	if n == 0:
		return
	anchor /= n
	var desired = anchor + Vector2(-190, 0)
	commander["pos"] = (commander["pos"] as Vector2).move_toward(desired, 95.0 * dt)
	# خطر على القائد من أعداء قريبين
	for o in formations:
		if o["side"] == 1 and not o["fled"] and float(o["count"]) > 0.0:
			if o["pos"].distance_to(commander["pos"]) < 130.0:
				commander["hp"] = float(commander["hp"]) - dt * 3.2
	if float(commander["hp"]) <= 0.0:
		commander["alive"] = false
		notify("سقط القائد! انهارت معنويات الجيش")
		for f in formations:
			if f["side"] == 0:
				f["morale"] = maxf(0.0, float(f["morale"]) - 26.0)
		play_sound("lose")


# ---------------------------------------------------------------- الذكاء الاصطناعي
func run_ai() -> void:
	var diff := current_difficulty
	var reaction := 1.0
	if training_mode:
		reaction = 0.45
	for f in formations:
		if f["side"] != 1 or f["fled"] or f["rout"] or float(f["count"]) <= 0.0:
			continue
		if rng.randf() > reaction:
			continue
		var hp_ratio = float(f["count"]) / maxf(float(f["max_count"]), 1.0)
		# انسحاب تكتيكي عند ضعف شديد (إلا في السهل)
		if hp_ratio < 0.28 and float(f["morale"]) < 34.0 and diff != "easy":
			f["order"] = "retreat"
			f["target_pos"] = Vector2(WORLD_W - 260, f["pos"].y)
			f["target_id"] = -1
			continue
		match String(f["type"]):
			"archer":
				ai_archer(f, diff)
			"cavalry":
				ai_cavalry(f, diff)
			"reserve":
				ai_reserve(f, diff)
			_:
				ai_frontline(f, diff)


func ai_frontline(f: Dictionary, diff: String) -> void:
	# تعزيز صديق ضعيف قريب في الصعب/العادي
	if diff != "easy":
		for o in formations:
			if o["side"] == 1 and o != f and not o["fled"] and float(o["count"]) > 0.0:
				if float(o["count"]) / maxf(float(o["max_count"]), 1.0) < 0.45 \
						and f["pos"].distance_to(o["pos"]) < 520.0:
					var threat = nearest_enemy(o, 420.0)
					if not threat.is_empty():
						f["order"] = "attack"
						f["target_id"] = int(threat["id"])
						return
	var target = pick_ai_target(f, diff)
	if target.is_empty():
		return
	var dist = f["pos"].distance_to(target["pos"])
	if current_env == "fort" and f["pos"].x > 1700.0 and objective == "capture" and diff != "easy":
		# دفاع عن الحصن: لا تخرج بعيداً
		if dist > 620.0:
			f["order"] = "defend"
			f["target_id"] = -1
			return
	f["order"] = "attack"
	f["target_id"] = int(target["id"])
	# تشكيلات دفاعية عند الاشتباك
	if dist < 260.0:
		if f["type"] == "spear":
			f["formation"] = "spear"
		elif float(f["morale"]) < 45.0:
			f["formation"] = "shield"
		f["offsets_dirty"] = true


func ai_archer(f: Dictionary, diff: String) -> void:
	# ابقَ خلف خط المشاة وابتعد عن الخيالة المقتربة
	var threat = nearest_enemy(f, 300.0)
	if not threat.is_empty() and threat["type"] == "cavalry" and diff != "easy":
		var away: Vector2 = f["pos"] + (f["pos"] - threat["pos"]).normalized() * 260.0 + Vector2(120, 0)
		f["order"] = "move"
		f["target_pos"] = away
		f["target_id"] = -1
		return
	var front = Vector2.ZERO
	var n := 0
	for o in formations:
		if o["side"] == 1 and o["type"] in ["infantry", "spear"] and not o["fled"] and float(o["count"]) > 0.0:
			front += o["pos"]
			n += 1
	if n > 0:
		front /= n
		var desired = front + Vector2(240, clampf(f["pos"].y - front.y, -260, 260))
		if f["pos"].distance_to(desired) > 150.0:
			f["order"] = "move"
			f["target_pos"] = desired
			f["target_id"] = -1
			return
	var target = pick_ai_target(f, diff)
	if not target.is_empty():
		f["order"] = "attack"
		f["target_id"] = int(target["id"])


func ai_cavalry(f: Dictionary, diff: String) -> void:
	# استهدف الرماة والتشكيلات الضعيفة/المنعزلة، والتف حول الجناح
	var best: Dictionary = {}
	var best_score := -1e9
	for o in formations:
		if o["side"] != 0 or o["fled"] or float(o["count"]) <= 0.0:
			continue
		var score = 0.0
		if o["type"] == "archer":
			score += 90.0
		score += (1.0 - float(o["count"]) / maxf(float(o["max_count"]), 1.0)) * 70.0
		score += (100.0 - float(o["morale"])) * 0.5
		if String(o["formation"]) in ["spear", "square"]:
			score -= 80.0
		score -= f["pos"].distance_to(o["pos"]) * 0.03
		if diff == "easy":
			score = -f["pos"].distance_to(o["pos"])
		if score > best_score:
			best_score = score
			best = o
	if best.is_empty():
		return
	var dist = f["pos"].distance_to(best["pos"])
	if diff != "easy" and dist > 520.0 and f["order"] != "attack":
		# التفاف: تحرك لنقطة جانبية أولاً
		var side_sign := 1.0 if f["pos"].y < WORLD_H * 0.5 else -1.0
		f["order"] = "move"
		f["target_pos"] = Vector2(best["pos"].x + 160.0, clampf(best["pos"].y + side_sign * 520.0, 160, WORLD_H - 160))
		f["target_id"] = -1
		# عند الاقتراب من نقطة الالتفاف اشحن
		if f["pos"].distance_to(f["target_pos"]) < 200.0:
			f["order"] = "attack"
			f["target_id"] = int(best["id"])
	else:
		f["order"] = "attack"
		f["target_id"] = int(best["id"])


func ai_reserve(f: Dictionary, diff: String) -> void:
	# الاحتياط يتدخل عند ضعف الجبهة أو اختراق
	var front_weak := false
	var breach: Dictionary = {}
	for o in formations:
		if o["side"] == 1 and o["type"] in ["infantry", "spear"] and not o["fled"]:
			if float(o["count"]) / maxf(float(o["max_count"]), 1.0) < 0.55:
				front_weak = true
	for o in formations:
		if o["side"] == 0 and not o["fled"] and float(o["count"]) > 0.0 and o["pos"].x > WORLD_W * 0.62:
			breach = o
	if not breach.is_empty() and diff != "easy":
		f["order"] = "attack"
		f["target_id"] = int(breach["id"])
	elif front_weak or battle_time > 150.0:
		var target = pick_ai_target(f, diff)
		if not target.is_empty():
			f["order"] = "attack"
			f["target_id"] = int(target["id"])
	else:
		f["order"] = "hold"


func pick_ai_target(f: Dictionary, diff: String) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1e9
	for o in formations:
		if o["side"] != 0 or o["fled"] or float(o["count"]) <= 0.0:
			continue
		var d = f["pos"].distance_to(o["pos"])
		var score = -d
		if diff != "easy":
			score += (1.0 - float(o["count"]) / maxf(float(o["max_count"]), 1.0)) * 260.0
			score += (100.0 - float(o["morale"])) * 1.6
			if o["type"] == "archer" and f["type"] != "archer":
				score += 60.0
		if score > best_score:
			best_score = score
			best = o
	return best


# ---------------------------------------------------------------- الأهداف ونهاية المعركة
func army_strength(side: int) -> float:
	var total := 0.0
	for f in formations:
		if f["side"] == side and not f["fled"]:
			total += maxf(float(f["count"]), 0.0)
	return total


func check_objectives(dt: float) -> void:
	if battle_over:
		return
	var player := army_strength(0)
	var enemy = army_strength(1)
	if enemy <= 4.0:
		end_battle(true, "انهار الجيش البيزنطي وفرّ من الميدان.")
		return
	if player <= 4.0:
		end_battle(false, "انهار جيشك ولم يبقَ من يقاتل.")
		return
	match objective:
		"defend":
			objective_timer -= dt
			for o in formations:
				if o["side"] == 1 and not o["fled"] and float(o["count"]) > 0.0 \
						and o["pos"].distance_to(objective_zone) < 170.0:
					end_battle(false, "اخترق العدو الممر واستولى على النقطة.")
					return
			if objective_timer <= 0.0:
				end_battle(true, "صمدت وحميت الممر حتى النهاية.")
		"survive":
			objective_timer -= dt
			if not commander["alive"]:
				end_battle(false, "سقط القائد قبل وصول التعزيزات.")
			elif objective_timer <= 0.0:
				end_battle(true, "وصلت التعزيزات وصمد جيشك.")
		"capture":
			var inside = false
			for o in formations:
				if o["side"] == 0 and not o["fled"] and float(o["count"]) > 0.0 \
						and o["pos"].distance_to(Vector2(1980, WORLD_H * 0.5)) < 240.0:
					inside = true
			if inside:
				capture_progress += dt
				if capture_progress >= 25.0:
					end_battle(true, "احتللت منطقة البوابة وسيطرت على الحصن.")
			else:
				capture_progress = maxf(0.0, capture_progress - dt * 0.5)


func end_battle(won: bool, reason: String) -> void:
	if battle_over:
		return
	battle_over = true
	if won and scenario_index >= 0:
		if not campaign_done.has(scenario_index):
			campaign_done.append(scenario_index)
		campaign_unlocked = maxi(campaign_unlocked, mini(scenario_index + 2, SCENARIOS.size()))
		save_game()
	play_sound("win" if won else "lose")
	end_title.text = "نصر!" if won else "هزيمة"
	var surviving = 0
	for f in formations:
		if f["side"] == 0 and not f["fled"] and float(f["count"]) > 0.0:
			surviving += 1
	var mins := int(battle_time) / 60
	var secs := int(battle_time) % 60
	end_stats.text = reason + "\n\n" \
		+ "خسائرك: " + str(int(stats["player_lost"])) + " جندياً\n" \
		+ "خسائر العدو: " + str(int(stats["enemy_lost"])) + " جندياً\n" \
		+ "جنودك الباقون: " + str(int(army_strength(0))) + "\n" \
		+ "تشكيلاتك الناجية: " + str(surviving) + "\n" \
		+ "مدة المعركة: " + str(mins) + ":" + "%02d" % secs
	show_screen("end")


func update_hud() -> void:
	if not hud.has("timer"):
		return
	var mins := int(battle_time) / 60
	var secs := int(battle_time) % 60
	var extra := ""
	if objective in ["defend", "survive"]:
		extra = " — المتبقي " + str(maxi(0, int(objective_timer))) + "ث"
	elif objective == "capture":
		extra = " — الاحتلال " + str(int(capture_progress / 25.0 * 100.0)) + "٪"
	(hud["timer"] as Label).text = str(mins) + ":" + "%02d" % secs + extra
	(hud["strength"] as Label).text = "جيشك: " + str(int(army_strength(0))) \
		+ "   |   العدو: " + str(int(army_strength(1)))
	var info := hud["info"] as Label
	if selected_ids.is_empty():
		info.text = "اختر تشكيلة\n\nانقر وحدة من جيشك\nثم انقر الأرض أو عدواً"
	else:
		var lines: Array = []
		for id in selected_ids:
			var f := get_formation(id)
			if f.is_empty():
				continue
			lines.append(TYPE_NAMES[f["type"]] + " — " + str(int(float(f["count"]))) + "/" + str(int(float(f["max_count"])))
				+ "\nالتشكيل: " + FORMATION_NAMES[f["formation"]]
				+ "\nالمعنويات: " + morale_state_name(float(f["morale"])) + " (" + str(int(float(f["morale"]))) + ")"
				+ "\nالأمر: " + order_name(String(f["order"])))
		info.text = "\n—\n".join(lines)


func order_name(order: String) -> String:
	match order:
		"move": return "تحرك"
		"attack": return "هجوم"
		"focus": return "تركيز هدف"
		"defend": return "دفاع"
		"retreat": return "انسحاب"
		_: return "ثبات"


# ---------------------------------------------------------------- الإحداثيات والإدخال
func world_to_iso(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * ISO_X, (p.x + p.y) * 0.5)


func iso_to_world(p: Vector2) -> Vector2:
	var a := p.x / ISO_X
	var b := p.y * 2.0
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


func world_to_screen(p: Vector2) -> Vector2:
	return (world_to_iso(p) - cam) * zoom + get_viewport_rect().size * 0.5


func screen_to_world(s: Vector2) -> Vector2:
	var iso := (s - get_viewport_rect().size * 0.5) / zoom + cam
	return iso_to_world(iso)


func clamp_camera() -> void:
	var corners := [Vector2(0, 0), Vector2(WORLD_W, 0), Vector2(0, WORLD_H), Vector2(WORLD_W, WORLD_H)]
	var min_iso := Vector2(1e9, 1e9)
	var max_iso := Vector2(-1e9, -1e9)
	for c in corners:
		var i := world_to_iso(c)
		min_iso = min_iso.min(i)
		max_iso = max_iso.max(i)
	cam.x = clampf(cam.x, min_iso.x, max_iso.x)
	cam.y = clampf(cam.y, min_iso.y, max_iso.y)


func _unhandled_input(event: InputEvent) -> void:
	if screen != "battle":
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			touches[t.index] = t.position
			if touches.size() == 1:
				begin_pointer(t.position)
			elif touches.size() == 2:
				var pts: Array = touches.values()
				pinch_dist = (pts[0] as Vector2).distance_to(pts[1])
				dragging = false
				box_selecting = false
		else:
			var was_single := touches.size() == 1
			touches.erase(t.index)
			if was_single:
				end_pointer(t.position)
			pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var d = event as InputEventScreenDrag
		touches[d.index] = d.position
		if touches.size() == 2:
			var pts: Array = touches.values()
			var nd := (pts[0] as Vector2).distance_to(pts[1])
			if pinch_dist > 0.0:
				zoom = clampf(zoom * nd / pinch_dist, 0.22, 1.6)
			pinch_dist = nd
		elif touches.size() == 1:
			drag_pointer(d.position, d.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom = clampf(zoom * 1.12, 0.22, 1.6)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom = clampf(zoom / 1.12, 0.22, 1.6)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				mouse_down = true
				mouse_moved = false
				begin_pointer(mb.position)
			else:
				mouse_down = false
				end_pointer(mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			# زر أيمن: أمر حركة/هجوم سريع للتشكيلات المحددة
			handle_tap(mb.position, true)
	elif event is InputEventMouseMotion and mouse_down:
		var mm := event as InputEventMouseMotion
		drag_pointer(mm.position, mm.relative)


func begin_pointer(pos: Vector2) -> void:
	drag_start = pos
	drag_current = pos
	dragging = true
	box_selecting = false
	var w := screen_to_world(pos)
	var f := formation_at(w, 0)
	if not f.is_empty():
		box_selecting = true # السحب من فوق وحدة صديقة = تحديد متعدد


func drag_pointer(pos: Vector2, relative: Vector2) -> void:
	if not dragging:
		return
	drag_current = pos
	if pos.distance_to(drag_start) > 14.0:
		mouse_moved = true
		if not box_selecting:
			cam -= relative / zoom
			clamp_camera()


func end_pointer(pos: Vector2) -> void:
	if not dragging:
		return
	dragging = false
	if box_selecting and pos.distance_to(drag_start) > 24.0:
		# تحديد متعدد بمستطيل
		var rect := Rect2(drag_start, Vector2.ZERO).expand(pos)
		selected_ids.clear()
		for f in formations:
			if f["side"] == 0 and not f["fled"] and float(f["count"]) > 0.0:
				if rect.has_point(world_to_screen(f["pos"])):
					selected_ids.append(int(f["id"]))
		if not selected_ids.is_empty():
			notify("حُدّدت " + str(selected_ids.size()) + " تشكيلات")
		box_selecting = false
		return
	box_selecting = false
	if pos.distance_to(drag_start) <= 14.0:
		handle_tap(pos, false)


func formation_at(world: Vector2, side: int) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 150.0
	for f in formations:
		if f["fled"] or float(f["count"]) <= 0.0:
			continue
		if side >= 0 and f["side"] != side:
			continue
		var d = world.distance_to(f["pos"])
		if d < best_d:
			best_d = d
			best = f
	return best


func handle_tap(pos: Vector2, force_order: bool) -> void:
	if battle_over:
		return
	var w := screen_to_world(pos)
	var own = formation_at(w, 0)
	var enemy = formation_at(w, 1)
	if pending_order == "move" and not selected_ids.is_empty():
		order_move(w)
		pending_order = ""
		return
	if pending_order in ["attack", "focus"] and not enemy.is_empty():
		order_attack(enemy)
		pending_order = ""
		return
	if not own.is_empty() and not force_order:
		selected_ids = [int(own["id"])]
		play_sound("click")
		if training_mode and training_step == 0:
			training_step = 1
			notify("أحسنت! الآن انقر الأرض لتحريك التشكيلة")
		return
	if not selected_ids.is_empty():
		if not enemy.is_empty():
			order_attack(enemy)
		else:
			order_move(w)


func order_move(w: Vector2) -> void:
	var dest := Vector2(clampf(w.x, 80, WORLD_W - 80), clampf(w.y, 80, WORLD_H - 80))
	var n := selected_ids.size()
	for i in n:
		var f := get_formation(int(selected_ids[i]))
		if f.is_empty() or f["side"] != 0 or f["rout"]:
			continue
		var offset := Vector2(0, (i - (n - 1) * 0.5) * 190.0)
		f["order"] = "move"
		f["target_pos"] = dest + offset
		f["target_id"] = -1
	notify("جارٍ التحرك")
	if training_mode and training_step == 1:
		training_step = 2
		notify("جرّب تغيير التشكيل من الأزرار أسفل الشاشة، ثم هاجم العدو")


func order_attack(enemy: Dictionary) -> void:
	for id in selected_ids:
		var f := get_formation(int(id))
		if f.is_empty() or f["side"] != 0 or f["rout"]:
			continue
		f["order"] = "attack"
		f["target_id"] = int(enemy["id"])
	notify("هجوم على " + TYPE_NAMES[enemy["type"]] + " العدو")
	play_sound("horn")
	if training_mode and training_step == 2:
		training_step = 3
		notify("راقب المعنويات: الالتفاف على الجناح يكسّر العدو أسرع")


# ---------------------------------------------------------------- الرسم
func env_palette() -> Dictionary:
	match current_env:
		"desert":
			return {"a": Color(0.75, 0.61, 0.40), "b": Color(0.72, 0.58, 0.38),
				"hill": Color(0.82, 0.68, 0.45), "sky": Color(0.85, 0.72, 0.52)}
		"pass":
			return {"a": Color(0.45, 0.44, 0.38), "b": Color(0.40, 0.40, 0.34),
				"hill": Color(0.52, 0.50, 0.42), "sky": Color(0.62, 0.66, 0.70)}
		"plains":
			return {"a": Color(0.42, 0.52, 0.28), "b": Color(0.40, 0.50, 0.27),
				"hill": Color(0.48, 0.58, 0.32), "sky": Color(0.66, 0.78, 0.85)}
		_:
			return {"a": Color(0.58, 0.52, 0.38), "b": Color(0.53, 0.47, 0.34),
				"hill": Color(0.63, 0.57, 0.42), "sky": Color(0.74, 0.72, 0.64)}


func _draw() -> void:
	var vp := get_viewport_rect().size
	var pal := env_palette()
	draw_rect(Rect2(Vector2.ZERO, vp), pal["sky"])
	if screen == "menu" or formations.is_empty():
		draw_menu_backdrop(vp)
		return
	draw_ground(pal)
	draw_objective_zone()
	# قائمة رسم مرتبة بالعمق الأيزومتري
	var items: Array = []
	for d in decorations:
		if quality_level == 0 and hash(d["seed"]) % 2 == 0:
			continue
		items.append([d["pos"].x + d["pos"].y, "decor", d])
	for b in blockers:
		var rect := b as Rect2
		items.append([rect.position.x + rect.position.y + rect.size.x + rect.size.y, "blocker", rect])
	for f in formations:
		if f["fled"] or float(f["count"]) <= 0.0:
			continue
		var alive := int(ceil(float(f["count"])))
		for i in alive:
			var p := soldier_world_pos(f, i)
			items.append([p.x + p.y, "soldier", [f, i, p]])
	if commander["alive"]:
		items.append([commander["pos"].x + commander["pos"].y + 30.0, "commander", commander["pos"]])
	items.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for item in items:
		match String(item[1]):
			"decor": draw_decor(item[2])
			"blocker": draw_blocker(item[2])
			"soldier":
				var arr: Array = item[2]
				draw_soldier(arr[0], int(arr[1]), arr[2])
			"commander": draw_commander(item[2])
	draw_selection_markers()
	draw_arrows()
	draw_particles()
	if box_selecting and dragging:
		var rect := Rect2(drag_start, Vector2.ZERO).expand(drag_current)
		draw_rect(rect, Color(1, 0.9, 0.5, 0.15))
		draw_rect(rect, Color(1, 0.9, 0.5, 0.8), false, 2.0)
	if screen == "battle":
		draw_minimap(vp)


func draw_menu_backdrop(vp: Vector2) -> void:
	# خلفية صحراوية بسيطة خلف القوائم
	for i in 9:
		var y := vp.y * (0.45 + i * 0.07)
		var c := Color(0.76, 0.62, 0.40).lerp(Color(0.45, 0.34, 0.2), i / 9.0)
		var pts := PackedVector2Array()
		for x in range(-40, int(vp.x) + 60, 60):
			pts.append(Vector2(x, y + sin(x * 0.008 + i * 1.7) * 16.0))
		pts.append(Vector2(vp.x + 40, vp.y + 40))
		pts.append(Vector2(-40, vp.y + 40))
		draw_colored_polygon(pts, c)
	draw_circle(Vector2(vp.x * 0.82, vp.y * 0.16), 46, Color(0.98, 0.85, 0.55, 0.9))


func draw_ground(pal: Dictionary) -> void:
	var step := 130.0
	var tl := screen_to_world(Vector2(-80, -80))
	var br := screen_to_world(get_viewport_rect().size + Vector2(80, 80))
	var tr := screen_to_world(Vector2(get_viewport_rect().size.x + 80, -80))
	var bl := screen_to_world(Vector2(-80, get_viewport_rect().size.y + 80))
	var min_x := clampf(minf(minf(tl.x, br.x), minf(tr.x, bl.x)) - step, -step, WORLD_W)
	var max_x := clampf(maxf(maxf(tl.x, br.x), maxf(tr.x, bl.x)) + step, 0, WORLD_W + step)
	var min_y := clampf(minf(minf(tl.y, br.y), minf(tr.y, bl.y)) - step, -step, WORLD_H)
	var max_y := clampf(maxf(maxf(tl.y, br.y), maxf(tr.y, bl.y)) + step, 0, WORLD_H + step)
	var gx := int(min_x / step)
	while gx * step < max_x:
		var gy := int(min_y / step)
		while gy * step < max_y:
			var x := gx * step
			var y := gy * step
			var corners := [Vector2(x, y), Vector2(x + step, y), Vector2(x + step, y + step), Vector2(x, y + step)]
			var pts := PackedVector2Array()
			for c in corners:
				pts.append(world_to_screen(c))
			var col: Color = pal["a"] if (gx + gy) % 2 == 0 else pal["b"]
			var center := Vector2(x + step * 0.5, y + step * 0.5)
			if in_hill(center):
				col = col.lerp(pal["hill"], 0.75)
			# تنويع حتمي خفيف
			var v := float(hash(Vector2i(gx, gy)) % 13) / 13.0
			col = col.lerp(Color.WHITE, v * 0.05)
			draw_colored_polygon(pts, col)
			gy += 1
		gx += 1
	# حدود الساحة
	var border := PackedVector2Array([
		world_to_screen(Vector2(0, 0)), world_to_screen(Vector2(WORLD_W, 0)),
		world_to_screen(Vector2(WORLD_W, WORLD_H)), world_to_screen(Vector2(0, WORLD_H)),
		world_to_screen(Vector2(0, 0))])
	draw_polyline(border, Color(0.3, 0.22, 0.12, 0.8), 3.0)


func draw_objective_zone() -> void:
	var zone := objective_zone
	if objective == "capture":
		zone = Vector2(1980, WORLD_H * 0.5)
	if objective not in ["defend", "capture"]:
		return
	var c := world_to_screen(zone)
	var r := 200.0 * zoom
	var pulse := 0.55 + 0.3 * sin(Time.get_ticks_msec() * 0.004)
	draw_circle(c, r, Color(1, 0.85, 0.3, 0.13))
	draw_arc(c, r, 0, TAU, 48, Color(1, 0.85, 0.3, pulse), 3.0)


func iso_box(pos: Vector2, w: float, d: float, h: float, top: Color, left: Color, right: Color) -> void:
	# صندوق أيزومتريك: pos مركز القاعدة في العالم
	var hw := w * 0.5
	var hd := d * 0.5
	var base := [pos + Vector2(-hw, -hd), pos + Vector2(hw, -hd), pos + Vector2(hw, hd), pos + Vector2(-hw, hd)]
	var top_pts := PackedVector2Array()
	for c in base:
		top_pts.append(world_to_screen(c) + Vector2(0, -h * zoom))
	var left_pts := PackedVector2Array([
		world_to_screen(base[3]), world_to_screen(base[2]),
		world_to_screen(base[2]) + Vector2(0, -h * zoom), world_to_screen(base[3]) + Vector2(0, -h * zoom)])
	var right_pts := PackedVector2Array([
		world_to_screen(base[1]), world_to_screen(base[2]),
		world_to_screen(base[2]) + Vector2(0, -h * zoom), world_to_screen(base[1]) + Vector2(0, -h * zoom)])
	draw_colored_polygon(left_pts, left)
	draw_colored_polygon(right_pts, right)
	draw_colored_polygon(top_pts, top)


func draw_blocker(rect: Rect2) -> void:
	var center := rect.position + rect.size * 0.5
	if current_env == "pass":
		# كتلة جبلية: صناديق صخرية متدرجة
		var r := RandomNumberGenerator.new()
		r.seed = int(center.x + center.y)
		var steps := 5
		for i in steps:
			var t := float(i) / steps
			var w := rect.size.x * (1.0 - t * 0.55)
			var d = rect.size.y * (1.0 - t * 0.35)
			var shade := 0.32 + t * 0.16
			iso_box(center, w, d, 60.0 + t * 190.0,
				Color(shade + 0.14, shade + 0.12, shade + 0.09),
				Color(shade, shade * 0.96, shade * 0.9),
				Color(shade * 0.8, shade * 0.78, shade * 0.74))
	else:
		# سور حجري
		var long_x := rect.size.x > rect.size.y
		var length := maxf(rect.size.x, rect.size.y)
		var segments := int(length / 130.0)
		for i in segments:
			var t := (float(i) + 0.5) / segments
			var p := rect.position + Vector2(rect.size.x * t, rect.size.y * 0.5) if long_x \
				else rect.position + Vector2(rect.size.x * 0.5, rect.size.y * t)
			iso_box(p, 130.0 if long_x else 52.0, 52.0 if long_x else 130.0, 95.0,
				Color(0.62, 0.58, 0.5), Color(0.48, 0.44, 0.38), Color(0.38, 0.35, 0.3))
		# أبراج عند الطرفين
		for end_t in [0.0, 1.0]:
			var p := rect.position + Vector2(rect.size.x * end_t, rect.size.y * 0.5) if long_x \
				else rect.position + Vector2(rect.size.x * 0.5, rect.size.y * end_t)
			iso_box(p, 96, 96, 175, Color(0.66, 0.61, 0.52), Color(0.5, 0.46, 0.39), Color(0.4, 0.37, 0.31))
			var top := world_to_screen(p) + Vector2(0, -175 * zoom)
			draw_circle(top, 16 * zoom, Color(0.45, 0.2, 0.16))


func draw_decor(d: Dictionary) -> void:
	var p: Vector2 = d["pos"]
	var s := world_to_screen(p)
	var z := zoom
	match String(d["kind"]):
		"pine":
			draw_circle(s + Vector2(6 * z, 2 * z), 15 * z, Color(0, 0, 0, 0.18))
			draw_rect(Rect2(s + Vector2(-2.5 * z, -16 * z), Vector2(5 * z, 16 * z)), Color(0.32, 0.22, 0.13))
			for i in 3:
				var w := (26 - i * 6) * z
				var y := s.y - (14 + i * 15) * z
				draw_colored_polygon(PackedVector2Array([
					Vector2(s.x - w, y), Vector2(s.x + w, y), Vector2(s.x, y - 26 * z)]),
					Color(0.16, 0.32, 0.18).lerp(Color(0.24, 0.42, 0.24), i / 3.0))
		"rock":
			iso_box(p, 44, 36, 24, Color(0.55, 0.52, 0.47), Color(0.42, 0.4, 0.36), Color(0.34, 0.32, 0.29))
		"bush":
			draw_circle(s + Vector2(-8 * z, -6 * z), 11 * z, Color(0.35, 0.42, 0.2, 0.9))
			draw_circle(s + Vector2(7 * z, -9 * z), 13 * z, Color(0.4, 0.48, 0.23, 0.9))
			draw_circle(s + Vector2(0, -15 * z), 10 * z, Color(0.45, 0.52, 0.26, 0.9))
		"grass":
			for i in 5:
				var off := (i - 2) * 5.0 * z
				draw_line(s + Vector2(off, 0), s + Vector2(off * 1.5, -14 * z), Color(0.5, 0.58, 0.28), 2.0)
		"dune":
			draw_circle(s, 34 * z, Color(0.84, 0.7, 0.47, 0.5))
			draw_arc(s, 30 * z, PI * 1.05, PI * 1.95, 20, Color(0.9, 0.77, 0.55, 0.8), 3.0)
		"barricade":
			for i in 4:
				var off := Vector2((i - 1.5) * 16.0, (i % 2) * 8.0 - 4.0)
				var bp := world_to_screen(p + off)
				draw_line(bp, bp + Vector2(10 * z, -34 * z), Color(0.4, 0.29, 0.17), 4.0 * z + 1.0)
			draw_line(s + Vector2(-30 * z, -12 * z), s + Vector2(30 * z, -18 * z), Color(0.46, 0.34, 0.2), 4.0)


func faction_colors(side: int, type: String) -> Dictionary:
	if side == 0:
		# جيش اللاعب: أخضر داكن ورملي وذهبي
		match type:
			"cavalry": return {"tunic": Color(0.16, 0.34, 0.24), "accent": Color(0.85, 0.68, 0.32)}
			"archer": return {"tunic": Color(0.45, 0.42, 0.26), "accent": Color(0.2, 0.4, 0.28)}
			_: return {"tunic": Color(0.22, 0.4, 0.28), "accent": Color(0.78, 0.7, 0.5)}
	else:
		# البيزنطيون: أحمر قرمزي وبنفسجي وحديد
		match type:
			"cavalry": return {"tunic": Color(0.45, 0.16, 0.2), "accent": Color(0.75, 0.72, 0.78)}
			"archer": return {"tunic": Color(0.4, 0.3, 0.42), "accent": Color(0.6, 0.2, 0.22)}
			_: return {"tunic": Color(0.52, 0.2, 0.22), "accent": Color(0.72, 0.7, 0.75)}


func draw_soldier(f: Dictionary, index: int, world_pos: Vector2) -> void:
	var s := world_to_screen(world_pos)
	var z := zoom
	if s.x < -60 or s.y < -80 or s.x > get_viewport_rect().size.x + 60 or s.y > get_viewport_rect().size.y + 60:
		return
	var cols := faction_colors(int(f["side"]), String(f["type"]))
	var tunic: Color = cols["tunic"]
	var accent: Color = cols["accent"]
	var bob := 0.0
	if f["moving"]:
		bob = sin(float(f["anim"]) + index * 1.37) * 2.2 * z
	var flip := 1.0 if cos(float(f["facing"])) >= 0.0 else -1.0
	# ظل
	draw_circle(s + Vector2(4 * z, 2 * z), 11 * z, Color(0, 0, 0, 0.22))
	if f["type"] == "cavalry":
		draw_horse(s, z, flip, tunic, accent, bob, index)
		return
	var base := s + Vector2(0, bob)
	# ساقان
	var leg_swing := sin(float(f["anim"]) + index * 1.37) * 5.0 * z if f["moving"] else 0.0
	draw_line(base + Vector2(-3 * z, -12 * z), base + Vector2(-4 * z + leg_swing, 0), Color(0.3, 0.26, 0.2), 3.4 * z + 0.6)
	draw_line(base + Vector2(3 * z, -12 * z), base + Vector2(4 * z - leg_swing, 0), Color(0.26, 0.22, 0.17), 3.4 * z + 0.6)
	# جذع/درع قماشي وجلدي
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-7 * z, -30 * z), base + Vector2(7 * z, -30 * z),
		base + Vector2(5.5 * z, -11 * z), base + Vector2(-5.5 * z, -11 * z)]), tunic)
	draw_rect(Rect2(base + Vector2(-7 * z, -19 * z), Vector2(14 * z, 3.4 * z)), Color(0.36, 0.25, 0.15))
	# رأس وغطاء/خوذة
	draw_circle(base + Vector2(0, -36 * z), 6.2 * z, Color(0.78, 0.58, 0.42))
	if f["side"] == 0:
		# عمامة/غطاء رأس قماشي
		draw_arc(base + Vector2(0, -37 * z), 6.6 * z, PI * 0.95, PI * 2.05, 14, accent, 4.4 * z + 0.5)
		draw_line(base + Vector2(-6 * z, -36 * z), base + Vector2(-8 * z, -27 * z), accent, 3.0 * z)
	else:
		# خوذة حديدية
		draw_arc(base + Vector2(0, -37 * z), 6.8 * z, PI, TAU, 14, Color(0.62, 0.64, 0.68), 5.0 * z + 0.5)
		draw_line(base + Vector2(0, -44 * z), base + Vector2(0, -38 * z), accent, 2.6 * z)
	# سلاح ودرع حسب النوع
	var atk_swing := sin(float(f["anim"]) * 2.2 + index) * 0.5
	match String(f["type"]):
		"spear":
			var tip := base + Vector2(flip * 20 * z, -46 * z)
			draw_line(base + Vector2(flip * 6 * z, -16 * z), tip, Color(0.42, 0.3, 0.18), 2.6 * z + 0.5)
			draw_colored_polygon(PackedVector2Array([
				tip, tip + Vector2(flip * 3 * z, 8 * z), tip + Vector2(-flip * 2 * z, 7 * z)]),
				Color(0.78, 0.8, 0.84))
			draw_shield(base, z, flip, accent, true)
		"archer":
			var bow_c := base + Vector2(flip * 11 * z, -26 * z)
			draw_arc(bow_c, 13 * z, -1.25 if flip > 0 else PI - 1.25, 1.25 if flip > 0 else PI + 1.25, 16,
				Color(0.4, 0.28, 0.16), 2.6 * z + 0.5)
			draw_line(bow_c + Vector2(flip * 4 * z, -12 * z), bow_c + Vector2(flip * 4 * z, 12 * z),
				Color(0.9, 0.88, 0.8, 0.8), 1.2)
		_:
			var hand := base + Vector2(flip * 8 * z, -24 * z)
			var blade := hand + Vector2(flip * (12 + atk_swing * 5) * z, (-12 + atk_swing * 7) * z)
			draw_line(hand, blade, Color(0.82, 0.84, 0.88), 3.0 * z + 0.5)
			draw_shield(base, z, flip, accent, false)


func draw_shield(base: Vector2, z: float, flip: float, accent: Color, tall: bool) -> void:
	var c := base + Vector2(-flip * 9 * z, -22 * z)
	var w := 7.5 * z
	var h := (17.0 if tall else 14.0) * z
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-w, -h), c + Vector2(w, -h), c + Vector2(w, h * 0.55),
		c + Vector2(0, h), c + Vector2(-w, h * 0.55)]), accent.darkened(0.15))
	draw_circle(c, 3.2 * z, Color(0.85, 0.82, 0.75))


func draw_horse(s: Vector2, z: float, flip: float, tunic: Color, accent: Color, bob: float, index: int) -> void:
	var base := s + Vector2(0, bob * 0.6)
	var coat := Color(0.36, 0.25, 0.17) if index % 3 != 0 else Color(0.5, 0.38, 0.26)
	# أرجل
	for i in 4:
		var lx := (-13.0 + i * 8.5) * z * flip
		var swing := sin(float(index) + i * 1.9 + Time.get_ticks_msec() * 0.012) * 4.0 * z
		draw_line(base + Vector2(lx, -14 * z), base + Vector2(lx + swing, 0), coat.darkened(0.15), 3.6 * z + 0.6)
	# جسم
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-19 * z * flip, -30 * z), base + Vector2(15 * z * flip, -32 * z),
		base + Vector2(19 * z * flip, -18 * z), base + Vector2(-16 * z * flip, -15 * z)]), coat)
	# رقبة ورأس
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(12 * z * flip, -32 * z), base + Vector2(26 * z * flip, -44 * z),
		base + Vector2(31 * z * flip, -38 * z), base + Vector2(18 * z * flip, -24 * z)]), coat)
	draw_line(base + Vector2(14 * z * flip, -34 * z), base + Vector2(24 * z * flip, -46 * z),
		Color(0.2, 0.14, 0.09), 4.0 * z)
	# ذيل
	draw_line(base + Vector2(-18 * z * flip, -29 * z), base + Vector2(-26 * z * flip, -12 * z),
		Color(0.2, 0.14, 0.09), 4.4 * z)
	# سرج وراكب
	draw_rect(Rect2(base + Vector2(-8 * z, -36 * z), Vector2(16 * z, 6 * z)), accent.darkened(0.1))
	var rider := base + Vector2(0, -34 * z)
	draw_colored_polygon(PackedVector2Array([
		rider + Vector2(-6 * z, -16 * z), rider + Vector2(6 * z, -16 * z),
		rider + Vector2(4.5 * z, 0), rider + Vector2(-4.5 * z, 0)]), tunic)
	draw_circle(rider + Vector2(0, -22 * z), 5.6 * z, Color(0.78, 0.58, 0.42))
	draw_arc(rider + Vector2(0, -23 * z), 6.0 * z, PI, TAU, 12, accent, 4.0 * z)
	# رمح الخيالة
	draw_line(rider + Vector2(flip * 6 * z, -8 * z), rider + Vector2(flip * 30 * z, -22 * z),
		Color(0.42, 0.3, 0.18), 2.6 * z + 0.5)


func draw_commander(world_pos: Vector2) -> void:
	var s := world_to_screen(world_pos)
	var z := zoom
	draw_circle(s + Vector2(4 * z, 2 * z), 13 * z, Color(0, 0, 0, 0.25))
	draw_horse(s, z * 1.08, 1.0, Color(0.13, 0.3, 0.2), Color(0.9, 0.72, 0.3), 0.0, 1)
	# راية القائد
	var pole_top := s + Vector2(-16 * z, -96 * z)
	draw_line(s + Vector2(-16 * z, -30 * z), pole_top, Color(0.35, 0.24, 0.14), 3.0)
	var wave := sin(Time.get_ticks_msec() * 0.006) * 4.0 * z
	draw_colored_polygon(PackedVector2Array([
		pole_top, pole_top + Vector2(38 * z, 6 * z + wave),
		pole_top + Vector2(38 * z, 24 * z + wave), pole_top + Vector2(0, 20 * z)]),
		Color(0.15, 0.38, 0.24))
	draw_circle(pole_top + Vector2(18 * z, 13 * z + wave * 0.5), 6 * z, Color(0.9, 0.74, 0.34))
	# هالة المعنويات عند التحديد القريب
	draw_arc(s, 60 * z, 0, TAU, 40, Color(0.9, 0.74, 0.34, 0.16), 2.0)


func draw_selection_markers() -> void:
	for f in formations:
		if f["fled"] or float(f["count"]) <= 0.0:
			continue
		var s := world_to_screen(f["pos"])
		if int(f["id"]) in selected_ids:
			draw_arc(s, 86 * zoom, 0, TAU, 44, Color(1, 0.88, 0.4, 0.95), 3.0)
			draw_arc(s, 74 * zoom, 0, TAU, 44, Color(1, 0.88, 0.4, 0.4), 2.0)
		# شريط صحة ومعنويات فوق التشكيلة
		var w := 76.0 * zoom
		var top := s + Vector2(-w * 0.5, -118 * zoom)
		draw_rect(Rect2(top, Vector2(w, 6)), Color(0, 0, 0, 0.55))
		var hp := clampf(float(f["count"]) / maxf(float(f["max_count"]), 1.0), 0, 1)
		draw_rect(Rect2(top, Vector2(w * hp, 6)),
			Color(0.35, 0.85, 0.4) if f["side"] == 0 else Color(0.9, 0.35, 0.3))
		draw_rect(Rect2(top + Vector2(0, 8), Vector2(w, 4)), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(top + Vector2(0, 8), Vector2(w * clampf(float(f["morale"]) / 100.0, 0, 1), 4)),
			Color(0.95, 0.8, 0.35))


func draw_arrows() -> void:
	for a in arrows:
		var t := clampf(float(a["t"]) / float(a["dur"]), 0, 1)
		var world: Vector2 = (a["from"] as Vector2).lerp(a["to"], t)
		var height := sin(t * PI) * 130.0
		var s := world_to_screen(world) + Vector2(0, -height * zoom)
		var dir: Vector2 = ((a["to"] as Vector2) - (a["from"] as Vector2)).normalized()
		var screen_dir := Vector2(dir.x - dir.y, (dir.x + dir.y) * 0.5).normalized()
		var tilt := cos(t * PI) * 0.7
		var d = (screen_dir + Vector2(0, -tilt)).normalized()
		draw_line(s - d * 11 * zoom, s + d * 11 * zoom, Color(0.3, 0.22, 0.14), 2.0)
		draw_circle(s + d * 11 * zoom, 2.0, Color(0.8, 0.82, 0.86))


func draw_particles() -> void:
	for p in particles:
		var t := float(p["t"]) / float(p["dur"])
		var s := world_to_screen(p["pos"])
		draw_circle(s, (7.0 + t * 15.0) * zoom, Color(0.82, 0.72, 0.55, 0.20 * (1.0 - t)))


func draw_minimap(vp: Vector2) -> void:
	var mw := 190.0
	var mh := 132.0
	var origin := Vector2(10, 66)
	draw_rect(Rect2(origin, Vector2(mw, mh)), Color(0.08, 0.07, 0.05, 0.82))
	draw_rect(Rect2(origin, Vector2(mw, mh)), Color(0.79, 0.64, 0.36, 0.9), false, 2.0)
	for b in blockers:
		var rect := b as Rect2
		draw_rect(Rect2(origin + Vector2(rect.position.x / WORLD_W * mw, rect.position.y / WORLD_H * mh),
			Vector2(rect.size.x / WORLD_W * mw, rect.size.y / WORLD_H * mh)), Color(0.55, 0.5, 0.42, 0.8))
	for f in formations:
		if f["fled"] or float(f["count"]) <= 0.0:
			continue
		var p := origin + Vector2(f["pos"].x / WORLD_W * mw, f["pos"].y / WORLD_H * mh)
		draw_circle(p, 4.5 if int(f["id"]) in selected_ids else 3.5,
			Color(0.4, 0.95, 0.45) if f["side"] == 0 else Color(0.95, 0.4, 0.35))
	if commander["alive"]:
		var cp := origin + Vector2(commander["pos"].x / WORLD_W * mw, commander["pos"].y / WORLD_H * mh)
		draw_circle(cp, 4.0, Color(1, 0.85, 0.3))
