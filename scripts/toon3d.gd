extends Node3D
## ГЛАВНАЯ сцена игры (3D): тронный зал Волшебника.
## Весь игровой процесс кликера живёт здесь: тап → челик кланяется →
## +Благосклонность, апгрейды внизу экрана, сюжетные фразы, Зазеркалье.
## Логика чисел — в GameState (autoload), эта сцена только показывает.

const TOON_SHADER := preload("res://assets/shaders/toon.gdshader")
const MIRROR_SHADER := preload("res://assets/shaders/mirror.gdshader")
## Пак Kenney (CC0): модели подхватываются отсюда.
const MODELS_DIR := "res://assets/models/Models/GLB format/"
## Meshy-модели пользователя: челик (риг + анимации) и волшебник.
const CHELIK_GLB := "res://assets/models/meshy/chelik_meshy.glb"
const WIZARD_GLB := "res://assets/models/meshy/wizard_meshy.glb"

## Через сколько секунд без тапов челик сам делает поклон.
const IDLE_BOW_EVERY := 2.5

## Настройки громкости сохраняются сюда (шины Master/Music/SFX)
const SETTINGS_PATH := "user://settings.cfg"

var _chelik: Node3D
var _chelik_anim: AnimationPlayer
var _chelik_base_scale := Vector3.ONE
var _idle_anim := ""
var _bow_anim := ""
var _wizard: Node3D
var _wizard_anim: AnimationPlayer
var _mirror_mat: ShaderMaterial
var _env: Environment
var _bow_t := 0.0
var _idle_t := 0.0
var _root_bowing := false

## Welwitschia Goth: бабочки, лепестки, мерцающие свечи
var _butterflies: Array[Dictionary] = []
var _petal_mm: MultiMeshInstance3D
var _petals: Array[Dictionary] = []
var _candle_lights: Array[Dictionary] = []
var _welw_t := 0.0
## База по вертикали для «дыхания» волшебника (модель от центра таза)
var _wizard_base_y := 0.0
## Камера сцены — для отсечки лепестков возле объектива
var _cam: Camera3D

## Звуки: ключ → плеер. Тапы — случайный «шорох ткани» (Kenney CC0),
## эмбиент-дрон синтезируется кодом на старте — файлы не нужны.
var _sfx := {}
var _tap_players: Array[AudioStreamPlayer] = []

## Juice: всплеск частиц при тапе + затухающая тряска камеры
var _tap_burst: CPUParticles3D
var _shake_amp := 0.0
const SHAKE_MAX := 0.05
var _cam_base: Vector3
var _cam_drift_t := 0.0

## Нож из Лавки: появляется в руке челика после покупки (крепится к кости кисти).
var _knife: Node3D
## Кровь при тапе (когда нож куплен): брызги + пятна на полу.
var _blood: CPUParticles3D
var _blood_stains: Array[MeshInstance3D] = []
const BLOOD_STAIN_MAX := 24

## Дедуп тапов: мышь и эмулированный из неё тач приходят в один кадр —
## без этого каждый клик на ПК засчитывается дважды.
var _last_tap_ms := -1000
var _last_tap_pos := Vector2.ONE * 1e9

## Текущий твин сюжетной надписи — чтобы пачка фраз не мешала анимации твинам.
var _story_tween: Tween

## Процедурные текстуры (крыло/лепесток/лист/кровь) — рисуются один раз при старте
var _tex_wing: ImageTexture
var _tex_petal: ImageTexture
var _tex_leaf: ImageTexture
var _tex_blood_drop: ImageTexture
var _tex_blood_stain: ImageTexture

## UI
var _ui_layer: CanvasLayer
var _counter_label: Label
var _rate_label: Label
var _story_label: Label
var _buttons := {}
var _prestige_button: Button
## Ссылки на подписи для переключения языка ru/en (этап 1).
var _shop_button: Button
var _shop_title_label: Label
var _shop_sub_label: Label
var _gear_button: Button
var _settings_title: Label
var _volume_labels: Array[Label] = []
var _lang_button: Button
## Лавка (магазин): выдвижная панель под свайп влево.
var _shop_backdrop: ColorRect
## Свайп: драг запущен, старт, «один свайп = одно действие».
var _mobile := false
var _drag_active := false
var _drag_start := Vector2.ZERO
var _last_drag_pos := Vector2.ZERO
var _swipe_dx := 0.0
var _swipe_used := false
## Все интерактивные элементы UI: тап по ним не должен быть поклоном.
var _tap_blockers: Array[Control] = []


func _ready() -> void:
	_mobile = OS.has_feature("mobile")
	if _mobile:
		# 3D рендерится в 0.65 от размера экрана — на телефоне даёт подобный FPS без мыла в UI.
		get_viewport().scaling_3d_scale = 0.65
	_setup_environment()
	_setup_ground()
	_setup_throne_area()
	_setup_welwitschia()
	_setup_wizard()
	_setup_wizard_attire()
	_chelik = _make_character(Color(0.72, 0.64, 0.49))
	# Композиция вдоль оси Z (портретный экран узкий по X!): челик на переднем плане,
	# волшебник и трон — в глубине по центральной оси, всё влезает в кадр.
	_chelik.position.x = 0.0
	_chelik.position.z = 1.2
	_setup_character_lights()
	# Зеркало отключено: SubViewport рендерит всю сцену второй раз каждый кадр,
	# а в портретном кадре он вообще не виден.
	#if _setup_mirror()
	_setup_camera()
	_setup_tap_burst()
	_setup_blood()
	_setup_knife()
	_setup_dust()
	_setup_vignette()
	_setup_audio()
	_setup_ui()
	GameState.changed.connect(_update_ui)
	GameState.story_line.connect(_show_story)
	GameState.story_line.connect(func(_t: String) -> void: _play_sfx("creak"))
	Loc.language_changed.connect(_refresh_texts)
	_refresh_texts()
	_update_ui()
	if DisplayServer.get_name() == "headless":
		_diag()


func _diag() -> void:
	var cp := _find_animation_player(_chelik)
	print("CHELIK: ", _chelik.name,
		" | анимации: ", cp.get_animation_list() if cp else ["нет"],
		" | поклон: ", _bow_anim)
	var wp := _find_animation_player(_wizard) if _wizard else null
	print("WIZARD: ", _wizard.name if _wizard else "примитивы",
		" | анимации: ", wp.get_animation_list() if wp else ["нет"])
	# Автотест тапа: синтетический тап в центр экрана → благосклонность должна вырасти.
	await get_tree().create_timer(0.5).timeout
	var ev := InputEventScreenTouch.new()
	ev.pressed = true
	ev.position = Vector2(360, 640)
	Input.parse_input_event(ev)
	await get_tree().create_timer(0.3).timeout
	print("TAP TEST: favor=", GameState.favor, " (ожидался +", GameState.tap_power(), ")")


func _process(delta: float) -> void:
	# Затухающая тряска камеры после тапа.
	if _shake_amp > 0.001:
		_shake_amp *= pow(0.05, delta) # почти полный спад за ~0.3 с
		_cam.position = _cam_base + Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake_amp
	elif _shake_amp != 0.0:
		_shake_amp = 0.0
	_cam_drift_t += delta
	if _shake_amp <= 0.001:
		_cam.position = _cam_base + Vector3(
			sin(_cam_drift_t * 0.4) * 0.06, sin(_cam_drift_t * 0.27) * 0.05, 0.0)
	# Пассивный поклон: если игрок не тапает, челик кланяется сам (медленная версия).
	if not _root_bowing:
		_idle_t += delta
		if _idle_t >= IDLE_BOW_EVERY:
			_idle_t = 0.0
			_play_bow(true)
	_update_welwitschia(delta)


func _input(event: InputEvent) -> void:
	# Свайпы: драг запущен тачем, «дожимается» горизонтальным движением.
	# emulated_touch работает и на ПК (мышь → тач), так что свайп везде как на телефоне.
	# Свайп считаем и по драгу, и по отпусканию: при низком FPS драг может теряться,
	# но точка отпускания всё равно даёт направление жеста.
	if event is InputEventScreenTouch:
		if event.pressed:
			_drag_active = true
			_drag_start = event.position
			_last_drag_pos = event.position
			_swipe_dx = 0.0
			_swipe_used = false
		else:
			if _drag_active and not _swipe_used:
				_try_swipe(event.position.x - _drag_start.x)
			_drag_active = false
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_active = true
			_drag_start = event.position
			_last_drag_pos = event.position
			_swipe_dx = 0.0
			_swipe_used = false
		elif _drag_active and not _swipe_used:
			_try_swipe(event.position.x - _drag_start.x)
			_drag_active = false
	elif _drag_active and not _swipe_used:
		var pos_x := 0.0
		if event is InputEventScreenDrag:
			pos_x = event.position.x
		elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			pos_x = event.position.x
		if pos_x != 0.0:
			_swipe_dx += pos_x - _last_drag_pos.x
			_last_drag_pos.x = pos_x
			_try_swipe(_swipe_dx)
	var tapped := false
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		tapped = true
		pos = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		tapped = true
		pos = event.position
	if not tapped:
		return
	# Один физический клик = события мыши И эмулированный тач. Дубликат из
	# того же места в течение 50 мс игнорируем (человек так тапать не может).
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_tap_ms < 50 and pos.distance_to(_last_tap_pos) < 6.0:
		return
	_last_tap_ms = now_ms
	_last_tap_pos = pos
	# Тапы по панелям и кнопкам UI — не поклоны (невидимые не блокируют).
	for control: Control in _tap_blockers:
		if control.visible and control.get_global_rect().has_point(pos):
			return
	_idle_t = 0.0
	GameState.add_tap()
	_play_sfx("tap")
	# Juice: всплеск частиц + короткая тряска камеры (сильнее при спаме не становится).
	# С ножом вместо лепестков — брызги крови и пятно на полу.
	if GameState.levels.get("knife", 0) > 0:
		if _blood:
			_blood.restart()
		_spawn_blood_stain()
	elif _tap_burst:
		_tap_burst.restart()
	_shake_amp = minf(_shake_amp + 0.03, SHAKE_MAX)
	_play_bow() # быстрый резкий поклон-хореография


## --- Поклоны -----------------------------------------------------------

## Поклон-хореография (процедурный, не зависит от анимаций GLB):
## приседание-антисипация (squash) → глубокий поклон с «утопанием» в нижней
## точке → возврат с отскоком (overshoot) → расправление в idle.
func _play_bow(idle := false) -> void:
	if _root_bowing:
		return
	_root_bowing = true
	if _chelik_anim:
		_chelik_anim.pause() # позой управляем сами, idle включим после
	var depth := 0.8 if idle else 1.35
	var prep := 0.3 if idle else 0.08
	var down := 0.45 if idle else 0.14
	var hold := 0.35 if idle else 0.06
	var up := 0.6 if idle else 0.32
	var base := _chelik.scale
	var t := create_tween()
	# Антисипация: слегка приседает — сплющивается и чуть расширяется.
	t.set_parallel(true)
	t.tween_property(_chelik, "scale:y", _chelik_base_scale.y * 0.92, prep) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_chelik, "scale:x", _chelik_base_scale.x * 1.04, prep) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.set_parallel(false)
	# Наклон вперёд вокруг ног (пивот от _fit_model — на полу).
	t.tween_property(_chelik, "rotation:x", -depth, down) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# «Утопание» + Fran Bow: в нижней точке поклон ведёт себя «неправильно».
	if idle:
		# Медленный ритуал: жуткий наклон вбок, голова как будто слушает.
		t.set_parallel(true)
		t.tween_property(_chelik, "rotation:x", -depth - 0.04, hold) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_property(_chelik, "rotation:z", 0.12, hold * 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.set_parallel(false)
	else:
		t.tween_property(_chelik, "rotation:x", -depth - 0.04, hold) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		# Нервный тик: два резких микродёрганья, и только потом возврат.
		t.tween_property(_chelik, "rotation:x", -depth + 0.05, 0.035)
		t.tween_property(_chelik, "rotation:x", -depth - 0.02, 0.04)
	# Возврат с отскоком: TRANS_BACK даёт прогиб назад в конце, расправление.
	t.set_parallel(true)
	t.tween_property(_chelik, "rotation:x", 0.0, up) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_chelik, "rotation:z", 0.0, up * 0.6) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_chelik, "scale:y", _chelik_base_scale.y, up) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_chelik, "scale:x", _chelik_base_scale.x, up) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.set_parallel(false)
	t.finished.connect(func() -> void:
		_chelik.rotation = Vector3(0.0, _chelik.rotation.y, 0.0)
		_chelik.scale = base
		_root_bowing = false
		if _chelik_anim:
			_chelik_anim.play(_idle_anim))


func _on_bow_finished(_anim_name: String) -> void:
	# После GLB-поклона возвращаемся в idle-анимацию.
	if _idle_anim != "" and _chelik_anim.current_animation != _idle_anim:
		_chelik_anim.play(_idle_anim)


## --- Персонажи ---------------------------------------------------------

func _setup_wizard() -> void:
	# Великий Волшебник — Meshy-модель пользователя.
	var scene: PackedScene = load(WIZARD_GLB)
	if scene:
		var wizard: Node3D = scene.instantiate()
		add_child(wizard)
		wizard.position = Vector3(0.36, 0.0, -1.4) # перед троном, по центру кадра
		wizard.rotation.y = 0.0
		_fit_model(wizard, 2.3)
		_calm_materials(wizard) # гасим блики/прозрачность — «застрявшие текстуры»
		# Анимации из GLB (если Meshy-экспорт их вложил): зацикливаем первую как idle,
		# иначе волшебник застывает в Т-позе; процедурное «дыхание» остаётся поверх.
		var w_anim := _find_animation_player(wizard)
		if w_anim and w_anim.get_animation_list().size() > 0:
			var anims := w_anim.get_animation_list()
			w_anim.get_animation(anims[0]).loop_mode = Animation.LOOP_LINEAR
			w_anim.play(anims[0])
			_wizard_anim = w_anim
		_wizard_base_y = wizard.position.y # ноги на полу (модель от центра таза!)
		_wizard = wizard
		return

	# Запасной волшебник из примитивов.
	var fallback := Node3D.new()
	fallback.position = Vector3(0.0, 0.0, -1.4)
	add_child(fallback)
	_wizard = fallback
	var mat := _toon_material(Color(0.29, 0.18, 0.33))
	var robe := CylinderMesh.new()
	robe.top_radius = 0.25
	robe.bottom_radius = 0.55
	robe.height = 2.1
	_mesh(fallback, robe, mat, Vector3(0, 1.05, 0))
	var hat := CylinderMesh.new()
	hat.top_radius = 0.03
	hat.bottom_radius = 0.55
	hat.height = 0.6
	_mesh(fallback, hat, mat, Vector3(0, 2.35, 0))


## Мантия, плащ и седая борода Волшебника: превращают базовую модель в мага.
func _setup_wizard_attire() -> void:
	var robe := _toon_material(Color(0.16, 0.07, 0.29))
	var robe_dark := _toon_material(Color(0.095, 0.042, 0.18))
	var trim := _toon_material(Color(0.62, 0.46, 0.2))
	var hair := _toon_material(Color(0.5, 0.5, 0.57))
	# Длинная мантия-колокол до пола (модель стоит на верхней ступени ~y 0.5).
	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.3
	skirt.bottom_radius = 0.54
	skirt.height = 1.3
	_mesh(self, skirt, robe, Vector3(0.0, 1.1, -1.4))
	var hem := CylinderMesh.new()
	hem.top_radius = 0.53
	hem.bottom_radius = 0.535
	hem.height = 0.07
	_mesh(self, hem, trim, Vector3(0.0, 0.545, -1.4))
	# Накидка от плеч до пояса + золотой пояс.
	var mantle := CylinderMesh.new()
	mantle.top_radius = 0.45
	mantle.bottom_radius = 0.54
	mantle.height = 0.66
	_mesh(self, mantle, robe, Vector3(0.0, 1.5, -1.4))
	var belt := CylinderMesh.new()
	belt.top_radius = 0.445
	belt.bottom_radius = 0.445
	belt.height = 0.09
	_mesh(self, belt, trim, Vector3(0.0, 1.3, -1.4))
	# Плащ за спиной.
	_box(self, Vector3(0.72, 1.45, 0.04), Vector3(0.0, 1.32, -1.64), robe_dark)
	# Седая борода клином вниз, усы и брови.
	var beard := CylinderMesh.new()
	beard.top_radius = 0.14
	beard.bottom_radius = 0.02
	beard.height = 0.34
	_mesh(self, beard, hair, Vector3(0.0, 1.74, -0.93))
	_box(self, Vector3(0.17, 0.035, 0.04), Vector3(0.0, 1.935, -0.94), hair)
	for side in [-1.0, 1.0]:
		var brow := _box(self, Vector3(0.085, 0.028, 0.04), Vector3(side * 0.07, 2.08, -1.23), hair)
		brow.rotation.z = -side * deg_to_rad(12.0)


func _make_character(_color: Color) -> Node3D:
	# Челик — персонаж Kenney (Casual_Male) с idle-анимацией; поклон — процедурный
	# (надёжнее, чем сломанная поза Meshy-модели).
	var scene: PackedScene = load(MODELS_DIR + "Textures/Casual_Male.gltf")
	if scene:
		var root: Node3D = scene.instantiate()
		root.position = Vector3.ZERO
		root.rotation.y = PI
		add_child(root)
		_fit_model(root, 1.62)
		_calm_materials(root) # анизотропная фильтрация + mipmaps, без бликов
		_chelik_base_scale = root.scale
		_chelik_anim = _find_animation_player(root)
		if _chelik_anim and _chelik_anim.get_animation_list().size() > 0:
			var anims := _chelik_anim.get_animation_list()
			_idle_anim = "Idle" if "Idle" in anims else anims[0]
			_bow_anim = _idle_anim
			_chelik_anim.get_animation(_idle_anim).loop_mode = Animation.LOOP_LINEAR
			_chelik_anim.play(_idle_anim)
		return root
	var meshy_scene: PackedScene = load(CHELIK_GLB)
	if meshy_scene:
		var root: Node3D = meshy_scene.instantiate()
		root.position = Vector3.ZERO
		root.rotation.y = PI
		add_child(root)
		_fit_model(root, 1.7)
		_chelik_base_scale = root.scale
		_chelik_anim = _find_animation_player(root)
		return root
	# Последний запасной: капсула.
	var fallback := Node3D.new()
	add_child(fallback)
	var mat := _toon_material(Color(0.72, 0.64, 0.49))
	var body := CapsuleMesh.new()
	body.radius = 0.35
	body.height = 1.3
	_mesh(fallback, body, mat, Vector3(0, 0.65, 0))
	var head := SphereMesh.new()
	head.radius = 0.28
	head.height = 0.56
	_mesh(fallback, head, mat, Vector3(0, 1.55, 0))
	_chelik_base_scale = fallback.scale
	return fallback


## Ищет AnimationPlayer где-то в детях (Meshy кладёт его внутри иерархии).
func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null


## Meshy-модели бывают любого масштаба: нормируем рост и ставим на пол.
func _fit_model(root: Node3D, target_height: float) -> void:
	var boxes: Array[AABB] = []
	_collect_aabb(root, Transform3D(), boxes)
	if boxes.is_empty():
		return
	var box := boxes[0]
	for b in boxes:
		box = box.merge(b)
	if box.size.y < 0.001:
		return
	var scale_factor := target_height / box.size.y
	root.scale = Vector3.ONE * scale_factor
	root.position.y = -box.position.y * scale_factor


func _collect_aabb(node: Node3D, xform: Transform3D, acc: Array[AABB]) -> void:
	if node is MeshInstance3D:
		acc.append(xform * (node as MeshInstance3D).get_aabb())
	for child in node.get_children():
		if child is Node3D:
			_collect_aabb(child, xform * (child as Node3D).transform, acc)


## --- Окружение ---------------------------------------------------------

func _toon_material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TOON_SHADER
	mat.set_shader_parameter("base_color", color)
	return mat


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _prop(file: String, pos: Vector3, rot_y_deg := 0.0, color := Color(0.55, 0.5, 0.42)) -> Node3D:
	var scene: PackedScene = load(MODELS_DIR + file)
	if scene == null:
		push_warning("Модель не найдена: " + file)
		var empty := Node3D.new()
		add_child(empty)
		return empty
	var node: Node3D = scene.instantiate()
	_apply_toon(node, _toon_material(color))
	node.position = pos
	node.rotation.y = deg_to_rad(rot_y_deg)
	add_child(node)
	return node


func _apply_toon(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.material_override = mat
	for child in node.get_children():
		_apply_toon(child, mat)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, mat, pos)


func _setup_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.075, 0.055, 0.13)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.55, 0.48, 0.72)
	_env.ambient_light_energy = 0.5
	# Густой фиолетовый туман с тёплой дымкой
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.16, 0.11, 0.24)
	_env.fog_density = 0.006
	_env.tonemap_exposure = 1.05
	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -32, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(0.78, 0.72, 1.0)
	sun.shadow_enabled = false
	add_child(sun)


## Мягкий точечный подсвет лиц: тёплый на челике, холодный на Волшебнике.
func _setup_character_lights() -> void:
	var chelik_light := OmniLight3D.new()
	chelik_light.light_color = Color(1.0, 0.84, 0.66)
	chelik_light.light_energy = 1.1
	chelik_light.omni_range = 3.2
	chelik_light.omni_attenuation = 1.2
	chelik_light.position = Vector3(0.0, 1.7, 0.8)
	add_child(chelik_light)

	var wizard_light := OmniLight3D.new()
	wizard_light.light_color = Color(0.76, 0.64, 1.0)
	wizard_light.light_energy = 1.25
	wizard_light.omni_range = 3.6
	wizard_light.omni_attenuation = 1.2
	wizard_light.position = Vector3(0.0, 2.1, -0.9)
	add_child(wizard_light)

	# На телефоне 2 точечных источника уже дорого — остальные только для ПК.
	if _mobile:
		return

	# Контровой свет позади Волшебника: отделяет силуэт от стены.
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.66, 0.44, 1.0)
	rim.light_energy = 2.4
	rim.omni_range = 3.8
	rim.position = Vector3(0.0, 2.5, -2.1)
	add_child(rim)

	# Тёплый свет на трон и золотую отделку.
	var throne_light := OmniLight3D.new()
	throne_light.light_color = Color(1.0, 0.72, 0.38)
	throne_light.light_energy = 1.7
	throne_light.omni_range = 7.0
	throne_light.omni_attenuation = 1.3
	throne_light.position = Vector3(0.0, 2.7, -1.9)
	add_child(throne_light)

	# Холодное свечение арок позади трона.
	var back_light := OmniLight3D.new()
	back_light.light_color = Color(0.55, 0.42, 1.0)
	back_light.light_energy = 1.9
	back_light.omni_range = 8.0
	back_light.omni_attenuation = 1.2
	back_light.position = Vector3(0.0, 3.0, -4.3)
	add_child(back_light)

	# Лунный луч сверху-справа на дорожку и персонажей.
	var moon := SpotLight3D.new()
	moon.light_color = Color(0.6, 0.72, 1.0)
	moon.light_energy = 2.6
	moon.spot_range = 16.0
	moon.spot_angle = 26.0
	moon.spot_angle_attenuation = 1.2
	moon.position = Vector3(3.2, 6.2, 3.6)
	add_child(moon)
	moon.look_at(Vector3(0.0, 1.0, 0.2))

	# Мягкая подсветка пола и персонажей спереди (чтобы не тонули в черноте).
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.72, 0.58, 0.95)
	fill.light_energy = 1.1
	fill.omni_range = 7.5
	fill.omni_attenuation = 1.4
	fill.position = Vector3(0.0, 2.6, 2.2)
	add_child(fill)

	# Мягкий фиолетовый свет в глубине зала — проявляет мраморный пол.
	var hall_fill := OmniLight3D.new()
	hall_fill.light_color = Color(0.56, 0.42, 0.85)
	hall_fill.light_energy = 1.0
	hall_fill.omni_range = 6.5
	hall_fill.omni_attenuation = 1.2
	hall_fill.position = Vector3(0.0, 3.4, -0.4)
	add_child(hall_fill)


## --- Атмосфера -------------------------------------------------------------------

## Пылинки в лучах света над тронной частью: медленный дрейф, дешёвые CPU-частицы,
## совместимы с GL Compatibility.
func _setup_dust() -> void:
	var dust := CPUParticles3D.new()
	dust.amount = 28
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(3.2, 1.6, 3.0)
	dust.direction = Vector3(0.2, 0.0, -0.1)
	dust.spread = 20.0
	dust.gravity = Vector3(0.0, 0.02, 0.0)
	dust.initial_velocity_min = 0.03
	dust.initial_velocity_max = 0.12
	dust.scale_amount_min = 0.4
	dust.scale_amount_max = 1.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.86, 0.68, 0.55)
	material.albedo_texture = _make_dot_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.no_depth_test = true
	quad.material = material
	dust.mesh = quad
	dust.position = Vector3(0.0, 1.8, 0.4)
	add_child(dust)


## Мягкая светящаяся точка для пылинок.
func _make_dot_texture() -> ImageTexture:
	var s := 16
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5 - s * 0.5, y + 0.5 - s * 0.5).length() / (s * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)

## Виньетка поверх 3D и под UI: затемнение краёв кадра через canvas-шейдер.
func _setup_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var vignette_shader := Shader.new()
	vignette_shader.code = """
shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.38;

void fragment() {
	vec2 offset = UV - vec2(0.5);
	float edge = smoothstep(0.38, 0.85, length(offset) * 1.45);
	COLOR = vec4(0.03, 0.02, 0.05, edge * strength);
}
"""
	var vignette_material := ShaderMaterial.new()
	vignette_material.shader = vignette_shader
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = vignette_material
	layer.add_child(rect)

func _setup_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(24, 24)
	_mesh(self, plane, _toon_material(Color(0.06, 0.05, 0.10)), Vector3.ZERO)
	# Шахматный мраморный пол в духе Зазеркалья.
	var dark_tile := _toon_material(Color(0.15, 0.13, 0.25))
	var light_tile := _toon_material(Color(0.29, 0.25, 0.45))
	var tile := 1.8
	for ix in 8:
		for iz in 8:
			var mat := light_tile if (ix + iz) % 2 == 0 else dark_tile
			_box(self, Vector3(tile - 0.04, 0.03, tile - 0.04),
				Vector3((ix - 3.5) * tile, 0.0, (iz - 3.5) * tile), mat)
	# Тонкая золотая филёнка вдоль дорожки.
	var gold_trim := _toon_material(Color(0.55, 0.42, 0.18))
	_box(self, Vector3(0.06, 0.02, 8.1), Vector3(-1.32, 0.06, 2.2), gold_trim)
	_box(self, Vector3(0.06, 0.02, 8.1), Vector3(1.32, 0.06, 2.2), gold_trim)


## Тронный зал: трон по центральной оси на возвышении, ковровая дорожка,
## боковые стены, колонны, фонари. Экран портретный — всё строим в глубину.
func _setup_throne_area() -> void:
	var stone := _toon_material(Color(0.45, 0.44, 0.48))
	var wall := Color(0.33, 0.28, 0.36)

	# Торцевая стена: арки позади трона.
	for i in 4:
		_prop("wall-arch.glb", Vector3(-3.45 + i * 2.3, 0.0, -4.2), 0.0, wall)

	# Боковые стены зала.
	for i in 4:
		_prop("wall.glb", Vector3(3.6, 0.0, -3.5 + i * 2.3), -90.0, wall)
		_prop("wall.glb", Vector3(-3.6, 0.0, -3.5 + i * 2.3), 90.0, wall)

	# Лестница к трону.
	_prop("stairs-wide-stone.glb", Vector3(0.0, 0.0, -1.15), 0.0, Color(0.5, 0.49, 0.52))

	# Ковровая дорожка от трона до самой камеры — портрет не «проваливается» в чёрный.
	var carpet := Node3D.new()
	add_child(carpet)
	_box(carpet, Vector3(2.6, 0.04, 8.0), Vector3(0.0, 0.02, 2.2),
		_toon_material(Color(0.34, 0.06, 0.13)))

	# Узкие готические знамёна с золотым кантом и светящейся эмблемой.
	var banner_mat := _toon_material(Color(0.32, 0.055, 0.14))
	var rod_mat := _toon_material(Color(0.46, 0.35, 0.17))
	var emblem_mat := StandardMaterial3D.new()
	emblem_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emblem_mat.albedo_color = Color(0.76, 0.55, 0.27)
	for bx in [-2.55, 2.55]:
		_box(self, Vector3(0.72, 2.5, 0.06), Vector3(bx, 2.85, -4.08), banner_mat)
		_box(self, Vector3(0.78, 0.07, 0.09), Vector3(bx, 4.14, -4.06), rod_mat)
		_box(self, Vector3(0.78, 0.06, 0.09), Vector3(bx, 1.6, -4.06), rod_mat)
		_box(self, Vector3(0.05, 2.55, 0.08), Vector3(bx - 0.38, 2.87, -4.07), rod_mat)
		_box(self, Vector3(0.05, 2.55, 0.08), Vector3(bx + 0.38, 2.87, -4.07), rod_mat)
		var emblem := CylinderMesh.new()
		emblem.top_radius = 0.17
		emblem.bottom_radius = 0.17
		emblem.height = 0.04
		var em := _mesh(self, emblem, emblem_mat, Vector3(bx, 2.95, -4.03))
		em.rotation.x = PI / 2.0

	# (Сфера над троном убрана: читалась как плоское пятно; фокус держит тёплый свет.)

	# Арочное окно с витражным свечением на торцевой стене — фокус за троном.
	var frame_mat := _toon_material(Color(0.27, 0.21, 0.12))
	var glass_mat := StandardMaterial3D.new()
	glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass_mat.albedo_color = Color(0.27, 0.15, 0.47)
	_box(self, Vector3(1.34, 1.62, 0.05), Vector3(0.0, 3.32, -4.16), glass_mat)
	var arch := CylinderMesh.new()
	arch.top_radius = 0.67
	arch.bottom_radius = 0.67
	arch.height = 0.05
	var glass_arch := _mesh(self, arch, glass_mat, Vector3(0.0, 4.13, -4.16))
	glass_arch.rotation.x = PI / 2.0
	_box(self, Vector3(0.06, 1.66, 0.09), Vector3(-0.7, 3.32, -4.13), frame_mat)
	_box(self, Vector3(0.06, 1.66, 0.09), Vector3(0.7, 3.32, -4.13), frame_mat)
	_box(self, Vector3(1.46, 0.07, 0.09), Vector3(0.0, 2.48, -4.13), frame_mat)
	_box(self, Vector3(0.045, 1.66, 0.08), Vector3(0.0, 3.32, -4.12), frame_mat)
	_box(self, Vector3(1.36, 0.045, 0.08), Vector3(0.0, 3.36, -4.12), frame_mat)
	var arch_ring := TorusMesh.new()
	arch_ring.inner_radius = 0.65
	arch_ring.outer_radius = 0.74
	var ring := _mesh(self, arch_ring, frame_mat, Vector3(0.0, 4.13, -4.14))
	ring.rotation.x = PI / 2.0

	# Трон: каменный подиум, высокая спинка, бронзовая отделка и пики.
	var throne := Node3D.new()
	throne.position = Vector3(0.0, 0.0, -2.9)
	add_child(throne)
	var red := _toon_material(Color(0.3, 0.055, 0.13))
	var red_deep := _toon_material(Color(0.16, 0.03, 0.085))
	var gold := _toon_material(Color(0.34, 0.25, 0.12))
	_box(throne, Vector3(3.3, 0.32, 2.1), Vector3(0, 0.16, 0), stone)
	_box(throne, Vector3(1.6, 0.42, 1.2), Vector3(0, 0.5, 0.05), red_deep)
	_box(throne, Vector3(1.46, 2.0, 0.22), Vector3(0, 1.66, -0.5), red)
	_box(throne, Vector3(1.62, 0.1, 0.3), Vector3(0, 2.7, -0.48), gold)
	for side in [-1.0, 1.0]:
		_box(throne, Vector3(0.18, 0.86, 1.15), Vector3(side * 0.82, 1.0, 0.05), red_deep)
		_box(throne, Vector3(0.22, 0.09, 1.22), Vector3(side * 0.82, 1.46, 0.05), gold)
		_box(throne, Vector3(0.07, 2.06, 0.26), Vector3(side * 0.79, 1.66, -0.48), gold)
		_box(throne, Vector3(0.075, 0.5, 0.14), Vector3(side * 0.66, 2.92, -0.48), gold)

	# Колонны по бокам трона (знамёна убраны — читались как случайные красные пятна)
	_prop("pillar-stone.glb", Vector3(-2.7, 0.0, -2.6), 0.0, Color(0.52, 0.51, 0.55))
	_prop("pillar-stone.glb", Vector3(2.7, 0.0, -2.6), 0.0, Color(0.52, 0.51, 0.55))

	# Фонари вдоль дорожки + кривое дерево (жутко-милая деталь Fran Bow).
	_prop("lantern.glb", Vector3(1.7, 0.0, 1.4), 0.0, Color(0.25, 0.22, 0.26))
	_prop("lantern.glb", Vector3(-1.7, 0.0, 1.4), 0.0, Color(0.25, 0.22, 0.26))
	_prop("lantern.glb", Vector3(1.7, 0.0, -0.6), 0.0, Color(0.25, 0.22, 0.26))
	_prop("lantern.glb", Vector3(-1.7, 0.0, -0.6), 0.0, Color(0.25, 0.22, 0.26))
	_prop("tree-crooked.glb", Vector3(2.9, 0.0, -3.6), 0.0, Color(0.24, 0.3, 0.2))


## --- Зеркало (SubViewport + «плывущее» отражение) ----------------------

func _setup_mirror() -> void:
	var mirror_view := SubViewport.new()
	mirror_view.size = Vector2i(320, 400)
	mirror_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(mirror_view)

	var mirror_cam := Camera3D.new()
	mirror_cam.fov = 55
	mirror_view.add_child(mirror_cam)
	mirror_cam.position = Vector3(4.4, 1.6, 0.6)
	mirror_cam.rotation.y = PI / 2

	_mirror_mat = ShaderMaterial.new()
	_mirror_mat.shader = MIRROR_SHADER
	# Явно задаём параметры — иначе get_shader_parameter вернёт Nil (источник краша)
	_mirror_mat.set_shader_parameter("invert_amount", 0.0)
	_mirror_mat.set_shader_parameter("distortion_strength", 0.015)
	_mirror_mat.set_shader_parameter("distort_speed", 1.0)
	var tex := ViewportTexture.new()
	tex.viewport_path = mirror_view.get_path()
	_mirror_mat.set_shader_parameter("reflection", tex)

	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 3.4)
	var screen := MeshInstance3D.new()
	screen.mesh = quad
	screen.material_override = _mirror_mat
	screen.position = Vector3(3.55, 1.7, 0.6)
	screen.rotation.y = PI / 2
	add_child(screen)

	var frame_quad := QuadMesh.new()
	frame_quad.size = Vector2(2.9, 3.7)
	var frame := MeshInstance3D.new()
	frame.mesh = frame_quad
	frame.material_override = _toon_material(Color(0.16, 0.12, 0.14))
	frame.position = Vector3(3.59, 1.7, 0.6)
	frame.rotation.y = PI / 2
	add_child(frame)


func _setup_camera() -> void:
	# Портретный кадр: камера по центральной оси, смотрит в глубину зала.
	var cam := Camera3D.new()
	cam.fov = 58
	cam.position = Vector3(0.0, 2.55, 5.7)
	add_child(cam)
	cam.look_at(Vector3(0.0, 1.45, -0.8))
	cam.current = true
	_cam = cam
	_cam_base = cam.position


## Тап-всплеск: разовый выброс лепестков у ног челика.
func _setup_tap_burst() -> void:
	_tap_burst = CPUParticles3D.new()
	_tap_burst.one_shot = true
	_tap_burst.emitting = false
	_tap_burst.amount = 14
	_tap_burst.lifetime = 0.55
	_tap_burst.explosiveness = 1.0
	_tap_burst.direction = Vector3(0, 1, 0)
	_tap_burst.spread = 55.0
	_tap_burst.initial_velocity_min = 1.8
	_tap_burst.initial_velocity_max = 3.6
	_tap_burst.gravity = Vector3(0, -5.0, 0)
	_tap_burst.scale_amount_min = 0.6
	_tap_burst.scale_amount_max = 1.0
	_tap_burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_tap_burst.emission_sphere_radius = 0.22
	# Лепесток-текстура уже нарисована задником Welwitschia — переиспользуем.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.12)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _tex_petal:
		pm.albedo_texture = _tex_petal
		pm.albedo_color = Color(1.0, 0.75, 0.9)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.alpha_scissor_threshold = 0.5
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = pm
	_tap_burst.mesh = quad
	_tap_burst.position = Vector3(0.0, 0.9, 1.2) # у ног челика
	add_child(_tap_burst)


## --- Нож из Лавки + кровь ---------------------------------------------

## Процедурный нож (по мотивам Alice: Madness Returns): стальное лезвие,
## латунная гарда, тёмная рукоять. Лезвие вдоль +Y — у Mixamo-кости кисти
## ось Y ведёт от запястья к пальцам, так что нож «лежит» в ладони.
func _make_knife() -> Node3D:
	var knife := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.82, 0.85, 0.9)
	steel.metallic = 0.85
	steel.roughness = 0.25
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.55, 0.42, 0.2)
	brass.metallic = 0.7
	brass.roughness = 0.4
	var grip := _toon_material(Color(0.24, 0.07, 0.06))

	var blade := PrismMesh.new()
	blade.size = Vector3(0.04, 0.3, 0.014)
	_mesh(knife, blade, steel, Vector3(0, 0.17, 0))
	var guard := BoxMesh.new()
	guard.size = Vector3(0.1, 0.022, 0.03)
	_mesh(knife, guard, brass, Vector3(0, 0.01, 0))
	var handle := CylinderMesh.new()
	handle.top_radius = 0.016
	handle.bottom_radius = 0.022
	handle.height = 0.09
	_mesh(knife, handle, grip, Vector3(0, -0.04, 0))
	var pommel := SphereMesh.new()
	pommel.radius = 0.018
	pommel.height = 0.036
	_mesh(knife, pommel, brass, Vector3(0, -0.09, 0))
	return knife


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found:
			return found
	return null


func _setup_knife() -> void:
	_knife = _make_knife()
	_knife.visible = GameState.levels.get("knife", 0) > 0
	var skel := _find_skeleton(_chelik)
	if skel:
		# Кость правой кисти: строгие кандидаты, потом любая «hand» с «right/r».
		var candidates := ["mixamorig:RightHand", "RightHand", "hand_r", "Hand_R"]
		var bone := ""
		for c in candidates:
			if skel.find_bone(c) != -1:
				bone = c
				break
		if bone == "":
			for i in skel.get_bone_count():
				var n := skel.get_bone_name(i).to_lower()
				if n.contains("hand") and (n.contains("right") or n.ends_with("_r")):
					bone = skel.get_bone_name(i)
					break
		if bone != "":
			var attach := BoneAttachment3D.new()
			attach.bone_name = bone
			skel.add_child(attach)
			attach.add_child(_knife)
			return # кость наследует масштаб модели — больше ничего не нужно
	# Запасной вариант: приматываем к корню на высоте кисти.
	_chelik.add_child(_knife)
	_knife.position = Vector3(0.3, 1.05, -0.05)


## Брызги крови: one-shot выброс тёмно-красных капель у челика.
func _setup_blood() -> void:
	_tex_blood_drop = _make_blood_drop_texture()
	_blood = CPUParticles3D.new()
	_blood.one_shot = true
	_blood.emitting = false
	_blood.amount = 20
	_blood.lifetime = 0.8
	_blood.explosiveness = 1.0
	_blood.direction = Vector3(0, 1, 0)
	_blood.spread = 65.0
	_blood.initial_velocity_min = 2.0
	_blood.initial_velocity_max = 4.5
	_blood.gravity = Vector3(0, -9.0, 0)
	_blood.scale_amount_min = 0.7
	_blood.scale_amount_max = 1.4
	_blood.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_blood.emission_sphere_radius = 0.12
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.09)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_texture = _tex_blood_drop
	pm.albedo_color = Color(0.5, 0.02, 0.06)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.alpha_scissor_threshold = 0.5
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = pm
	_blood.mesh = quad
	_blood.position = Vector3(0.0, 1.15, 1.1) # у челика (он на z = 1.2)
	add_child(_blood)


## Пятно крови на полу: лежащий квад с процедурной текстурой-кляксой.
## Старые пятна (больше BLOOD_STAIN_MAX) удаляются.
func _spawn_blood_stain() -> void:
	if _tex_blood_stain == null:
		_tex_blood_stain = _make_blood_stain_texture()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5) * randf_range(0.6, 1.3)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_texture = _tex_blood_stain
	pm.albedo_color = Color(0.75, 0.0, 0.04, randf_range(0.75, 0.95))
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = pm
	mi.position = Vector3(randf_range(-0.9, 0.9), 0.045, randf_range(0.2, 1.9))
	mi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	add_child(mi)
	_blood_stains.append(mi)
	if _blood_stains.size() > BLOOD_STAIN_MAX:
		_blood_stains[0].queue_free()
		_blood_stains.pop_front()


## Капля крови: вытянутый вниз эллипс с плотным ядром.
func _make_blood_drop_texture() -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var fx := (float(x) / size - 0.5) * 2.0
			var fy := (float(y) / size - 0.5) * 2.0
			var d := fx * fx * 2.2 + fy * fy
			if d <= 1.0:
				img.set_pixel(x, y, Color(0.9, 0.02, 0.08, 0.6 + 0.4 * (1.0 - d)))
	return ImageTexture.create_from_image(img)


## Клякса: центральное пятно + россыпь брызг вокруг (случайная при каждом старте).
func _make_blood_stain_texture() -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var blobs: Array[Vector3] = [] # x, y, радиус
	blobs.append(Vector3(64, 64, randf_range(22, 30)))
	for i in randi_range(6, 10):
		var ang := randf() * TAU
		var dist := randf_range(0.35, 0.85) * size * 0.5
		blobs.append(Vector3(
			64.0 + cos(ang) * dist, 64.0 + sin(ang) * dist, randf_range(3.0, 10.0)))
	for y in size:
		for x in size:
			var best := 0.0
			for b in blobs:
				var d := Vector2(float(x) - b.x, float(y) - b.y).length() / b.z
				if d <= 1.0:
					best = maxf(best, 1.0 - d)
			if best > 0.0:
				var shade := 0.75 + 0.25 * best
				img.set_pixel(x, y, Color(shade, 0.02, 0.05, clampf(best * 1.6, 0.0, 0.95)))
	return ImageTexture.create_from_image(img)


## --- UI кликера --------------------------------------------------------

func _make_box_style(bg: Color, border: Color, radius := 14, border_w := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb


func _style_button(btn: Button, primary := false) -> void:
	var gold := Color(0.78, 0.6, 0.32, 0.9)
	var bg := Color(0.12, 0.08, 0.19, 0.94)
	if primary:
		bg = Color(0.28, 0.12, 0.36, 0.96)
		gold = Color(0.95, 0.78, 0.42, 1.0)
	btn.add_theme_stylebox_override("normal", _make_box_style(bg, gold))
	btn.add_theme_stylebox_override("hover", _make_box_style(bg.lightened(0.16), gold.lightened(0.15)))
	btn.add_theme_stylebox_override("pressed", _make_box_style(bg.darkened(0.22), gold))
	btn.add_theme_stylebox_override("focus", _make_box_style(bg.lightened(0.08), gold, 14, 3))
	btn.add_theme_stylebox_override("disabled", _make_box_style(Color(0.07, 0.055, 0.1, 0.72), Color(0.3, 0.26, 0.36, 0.55)))
	btn.add_theme_color_override("font_color", Color(0.96, 0.9, 0.78))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.85))
	btn.add_theme_color_override("font_pressed_color", Color(0.9, 0.82, 0.68))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.96, 0.85))
	btn.add_theme_color_override("font_disabled_color", Color(0.52, 0.48, 0.58))


func _style_label(lbl: Label, color: Color, size := 0, outline := 4) -> void:
	lbl.add_theme_color_override("font_color", color)
	if size > 0:
		lbl.add_theme_font_size_override("font_size", size)
	if outline > 0:
		lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.07, 0.9))
		lbl.add_theme_constant_override("outline_size", outline)
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
		lbl.add_theme_constant_override("shadow_offset_x", 0)
		lbl.add_theme_constant_override("shadow_offset_y", 3)
		lbl.add_theme_constant_override("shadow_outline_size", 1)


func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_layer = layer

	# Шапка: тёмная полупрозрачная плашка с золотой линией снизу.
	var header := Panel.new()
	header.position = Vector2.ZERO
	header.size = Vector2(720.0, 126.0)
	var header_sb := StyleBoxFlat.new()
	header_sb.bg_color = Color(0.055, 0.035, 0.09, 0.78)
	header_sb.border_color = Color(0.72, 0.55, 0.3, 0.55)
	header_sb.border_width_bottom = 2
	header.add_theme_stylebox_override("panel", header_sb)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(header)

	_counter_label = Label.new()
	_counter_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_counter_label.position = Vector2(22, 14)
	_counter_label.size = Vector2(510, 52)
	_counter_label.add_theme_font_size_override("font_size", 34)
	_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_counter_label.text = Loc.t("Благосклонность: 0")
	_style_label(_counter_label, Color(1.0, 0.86, 0.55), 34, 6)
	layer.add_child(_counter_label)

	_rate_label = Label.new()
	_rate_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_rate_label.position = Vector2(24, 64)
	_rate_label.size = Vector2(510, 44)
	_rate_label.add_theme_font_size_override("font_size", 20)
	_rate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_label(_rate_label, Color(0.8, 0.73, 0.94), 19, 5)
	layer.add_child(_rate_label)

	_story_label = Label.new()
	_story_label.visible = false
	_story_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_story_label.position = Vector2(-330, -500)
	_story_label.size = Vector2(660, 150)
	_story_label.add_theme_font_size_override("font_size", 24)
	_story_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_story_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_story_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_story_label, Color(0.95, 0.9, 0.82), 24, 5)
	_story_label.add_theme_stylebox_override("normal",
		_make_box_style(Color(0.055, 0.03, 0.1, 0.88), Color(0.72, 0.52, 0.28, 0.8), 18, 2))
	layer.add_child(_story_label)

	# --- Кнопка ЛАВКИ (без надписи-подсказки про свайп) ---
	_shop_button = Button.new()
	_shop_button.name = "ShopButton"
	_shop_button.text = Loc.t("ЛАВКА")
	_shop_button.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_shop_button.offset_left = 180.0
	_shop_button.offset_right = -180.0
	_shop_button.offset_top = -76.0
	_shop_button.offset_bottom = -18.0
	_shop_button.add_theme_font_size_override("font_size", 24)
	_style_button(_shop_button, true)
	_shop_button.pressed.connect(_open_shop)
	layer.add_child(_shop_button)
	_tap_blockers.append(_shop_button)

	# --- ЛАВКА (магазин): свайп влево открывает, вправо закрывает ---
	_shop_backdrop = ColorRect.new()
	_shop_backdrop.name = "ShopBackdrop"
	_shop_backdrop.color = Color(0.04, 0.025, 0.075, 0.975)
	_shop_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shop_backdrop.visible = false
	layer.add_child(_shop_backdrop)
	_tap_blockers.append(_shop_backdrop)

	var close := Button.new()
	close.text = "✕"
	close.position = Vector2(648.0, 20.0)
	close.size = Vector2(52.0, 52.0)
	close.add_theme_font_size_override("font_size", 26)
	close.pressed.connect(_close_shop)
	_style_button(close)
	_shop_backdrop.add_child(close)

	_shop_title_label = Label.new()
	_shop_title_label.text = Loc.t("ЛАВКА")
	_shop_title_label.position = Vector2(0.0, 56.0)
	_shop_title_label.size = Vector2(720.0, 72.0)
	_shop_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_shop_title_label, Color(1.0, 0.84, 0.48), 46, 8)
	_shop_backdrop.add_child(_shop_title_label)

	_shop_sub_label = Label.new()
	_shop_sub_label.text = Loc.t("товары Волшебника")
	_shop_sub_label.position = Vector2(0.0, 124.0)
	_shop_sub_label.size = Vector2(720.0, 32.0)
	_shop_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_shop_sub_label, Color(0.72, 0.65, 0.85), 18, 4)
	_shop_backdrop.add_child(_shop_sub_label)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24.0, 170.0)
	scroll.size = Vector2(672.0, 1060.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shop_backdrop.add_child(scroll)
	# Ряд наклонной «полки» — тень, чтобы товары не висели в воздухе.
	var shelf := VBoxContainer.new()
	shelf.add_theme_constant_override("separation", 14)
	scroll.add_child(shelf)
	for id in GameState.UPGRADES:
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(670.0, 88.0)
		button.add_theme_font_size_override("font_size", 22)
		_style_button(button)
		button.pressed.connect(func() -> void:
			if GameState.buy(id):
				_play_sfx("coins"))
		shelf.add_child(button)
		_buttons[id] = button

	# --- Настройки звука ---
	_gear_button = Button.new()
	_gear_button.text = Loc.t("Настройки звука")
	_gear_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_gear_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN # расти влево, не за экран
	_gear_button.add_theme_font_size_override("font_size", 15)
	_style_button(_gear_button)
	layer.add_child(_gear_button)
	_tap_blockers.append(_gear_button)

	var panel := PanelContainer.new()
	panel.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 58)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.add_theme_stylebox_override("panel",
		_make_box_style(Color(0.075, 0.05, 0.13, 0.98), Color(0.78, 0.6, 0.32, 0.9), 18, 2))
	layer.add_child(panel)
	_tap_blockers.append(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	_settings_title = Label.new()
	_settings_title.text = Loc.t("Настройки")
	_style_label(_settings_title, Color(1.0, 0.84, 0.5), 24, 5)
	vbox.add_child(_settings_title)

	for row in [["Общая громкость", "Master"], ["Музыка", "Music"], ["Эффекты", "SFX"]]:
		var lbl := Label.new()
		lbl.text = Loc.t(row[0])
		_style_label(lbl, Color(0.86, 0.8, 0.94), 17, 4)
		vbox.add_child(lbl)
		_volume_labels.append(lbl)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = _bus_volume(row[1])
		slider.custom_minimum_size = Vector2(250, 24)
		slider.value_changed.connect(func(v: float) -> void:
			_set_bus_volume(row[1], v)
			_save_settings())
		vbox.add_child(slider)

	_lang_button = Button.new()
	_lang_button.add_theme_font_size_override("font_size", 15)
	_style_button(_lang_button)
	_lang_button.pressed.connect(func() -> void:
		Loc.toggle()
		_refresh_texts())
	vbox.add_child(_lang_button)

	_gear_button.pressed.connect(func() -> void: panel.visible = not panel.visible)

	# --- Кнопка престижа (появляется при MIRROR_COST благосклонности) ---
	_prestige_button = Button.new()
	_prestige_button.text = Loc.t("Войти в Зазеркалье")
	_prestige_button.visible = false
	_prestige_button.position = Vector2(220, 470)
	_prestige_button.size = Vector2(280, 64)
	_prestige_button.add_theme_font_size_override("font_size", 20)
	_style_button(_prestige_button, true)
	_prestige_button.pressed.connect(_do_prestige)
	layer.add_child(_prestige_button)
	_tap_blockers.append(_prestige_button)


func _refresh_texts() -> void:
	_shop_button.text = Loc.t("ЛАВКА")
	_shop_title_label.text = Loc.t("ЛАВКА")
	_shop_sub_label.text = Loc.t("товары Волшебника")
	_gear_button.text = Loc.t("Настройки звука")
	_settings_title.text = Loc.t("Настройки")
	var rows := ["Общая громкость", "Музыка", "Эффекты"]
	for i in mini(_volume_labels.size(), rows.size()):
		_volume_labels[i].text = Loc.t(rows[i])
	_lang_button.text = "%s: %s" % [Loc.t("Язык"), "RU" if Loc.lang == "ru" else "EN"]
	_update_ui()


func _update_ui() -> void:
	_counter_label.text = Loc.tf("Благосклонность: %s", [_fmt(GameState.favor)])
	_rate_label.text = Loc.tf("%s/сек · сила поклона +%d", [_fmt(GameState.auto_rate()), GameState.tap_power()])
	if GameState.prestige_count > 0:
		_rate_label.text += Loc.tf(" · престиж ×%.1f", [GameState.prestige_multiplier()])
	# Кнопка престижа: видна только когда зеркало «созрело»
	_prestige_button.visible = GameState.can_prestige()
	# Нож из Лавки: появляется в руке, когда куплен.
	if _knife:
		_knife.visible = GameState.levels.get("knife", 0) > 0
	if GameState.can_prestige():
		_prestige_button.text = Loc.tf("Войти в Зазеркалье (×%.1f навсегда)", [pow(1.5, GameState.prestige_count + 1)])
	else:
		_prestige_button.text = Loc.t("Войти в Зазеркалье")
	for id in _buttons:
		var u: Dictionary = GameState.UPGRADES[id]
		var lvl := int(GameState.levels.get(id, 0))
		var bonus := ""
		if int(u["tap"]) > 0:
			bonus = Loc.tf("+%d к поклону", [int(u["tap"])])
		if float(u["auto"]) > 0.0:
			bonus = Loc.tf("+%s/сек", [_fmt(float(u["auto"]))])
		if float(u.get("offline_hours", 0.0)) > 0.0:
			bonus = Loc.tf("+%d ч оффлайна", [int(u["offline_hours"])])
		var level_part := "" if lvl == 0 else Loc.tf("  ур.%d", [lvl])
		var button: Button = _buttons[id]
		button.text = "%s%s\n%s  ·  %s" % [Loc.t(String(u["name"])), level_part, bonus, _fmt(GameState.cost_of(id))]
		button.disabled = not GameState.can_buy(id)


func _show_story(text: String) -> void:
	# При перепрыгивании нескольких порогов за кадр предыдущий твин убиваем
	# (иначе две анимации одновременно дёргают одну надпись).
	if _story_tween and _story_tween.is_valid():
		_story_tween.kill()
	_story_label.text = "«%s»" % Loc.t(text)
	_story_label.visible = true
	_story_label.modulate.a = 0.0
	_story_tween = create_tween()
	_story_tween.tween_property(_story_label, "modulate:a", 1.0, 0.6)
	_story_tween.tween_interval(5.0)
	_story_tween.tween_property(_story_label, "modulate:a", 0.0, 1.0)
	_story_tween.tween_callback(func() -> void: _story_label.visible = false)


## Вход в Зазеркалье: сброс всего, но постоянный множитель + зловещий флеш
func _do_prestige() -> void:
	if not GameState.can_prestige():
		return
	GameState.do_prestige()
	_play_sfx("gong")
	_show_story(Loc.tf("Ты входишь в Зазеркалье. Благосклонность утекла сквозь стекло — но теперь всё ×%.1f.", [GameState.prestige_multiplier()]))
	_mirror_mat.set_shader_parameter("invert_amount", 1.0)
	_env.background_color = Color(0.45, 0.28, 0.5)
	var timer := get_tree().create_timer(4.0)
	timer.timeout.connect(func() -> void:
		if _mirror_mat and _env:
			_mirror_mat.set_shader_parameter("invert_amount", 0.0)
			_env.background_color = Color(0.05, 0.04, 0.075))


## --- Лавка: открытие/закрытие -----------------------------------------

func _try_swipe(dx: float) -> void:
	if _swipe_used:
		return
	if dx < -95.0 and not _shop_backdrop.visible:
		_swipe_used = true
		_open_shop()
	elif dx > 95.0 and _shop_backdrop.visible:
		_swipe_used = true
		_close_shop()


func _open_shop() -> void:
	if _shop_backdrop.visible:
		return
	_play_sfx("creak")
	_shop_backdrop.visible = true


func _close_shop() -> void:
	_shop_backdrop.visible = false


## 1234 → "1.23K", 5600000 → "5.60M" — чтобы цифры не уезжали за экран.
func _fmt(n: float) -> String:
	var suffixes := ["", "K", "M", "B", "T", "Qa"]
	var i := 0
	while n >= 1000.0 and i < suffixes.size() - 1:
		n /= 1000.0
		i += 1
	if i == 0:
		return str(int(n))
	return "%.2f%s" % [n, suffixes[i]]


## ================= WELWITSCHIA GOTH: задник из веб-сцены =================
## Мёртвый лес над стенами, каменные плиты, канделябры с мерцанием,
## бабочки с полупрозрачными крыльями, падающие лепестки.

func _setup_welwitschia() -> void:
	# Каменные плиты поверх пола (у каждой свой оттенок и поворот)
	var slab_a := _toon_material(Color(0.21, 0.19, 0.26))
	var slab_b := _toon_material(Color(0.17, 0.15, 0.22))
	for i in (12 if _mobile else 36):
		var slab := BoxMesh.new()
		slab.size = Vector3(1.3, 0.08, 0.95)
		var a := randf() * TAU
		var r := randf_range(2.6, 11.0)
		var mi := _mesh(self, slab, slab_a if i % 5 == 0 else slab_b,
			Vector3(cos(a) * r, 0.02 + randf() * 0.04, sin(a) * r - 1.0))
		mi.rotation.y = randf() * PI

	# Мёртвый искривлённый лес за стенами — кроны видны над арками
	var spots := [
		Vector3(-6.5, 0, -7.0), Vector3(0.0, 0, -9.5), Vector3(6.5, 0, -7.5),
		Vector3(-9.0, 0, -3.0), Vector3(9.5, 0, -3.5), Vector3(-3.4, 0, -10.0),
	]
	for pos in (spots.slice(0, 3) if _mobile else spots):
		_make_tree(pos, randf_range(4.5, 6.5))

	if not _mobile:
		var green := OmniLight3D.new()
		green.light_color = Color(0.45, 0.55, 0.3)
		green.omni_range = 11.0
		green.light_energy = 1.5
		green.position = Vector3(-5.5, 2.6, -7.5)
		add_child(green)

	# Канделябры со свечами вдоль дорожки — глубже в зал,
	# иначе в портретном кадре свеча упиралась в край экрана и выглядела гигантской.
	_make_candelabra(Vector3(-2.55, 0.1, -1.1), not _mobile)
	_make_candelabra(Vector3(2.55, 0.1, -1.7), not _mobile)

	# Бабочки
	for i in (2 if _mobile else 5):
		_make_butterfly(Vector3(randf_range(-3.0, 3.0), randf_range(1.2, 2.4), randf_range(-3.0, 1.5)))

	# Падающие лепестки и опавшие листья
	if _tex_petal == null:
		_tex_petal = _make_petal_texture()
	if _tex_leaf == null:
		_tex_leaf = _make_leaf_texture()
	_setup_petals()
	_setup_fallen_leaves()


## Искривлённый ствол из сегментов + ветви
func _make_tree(pos: Vector3, h: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = randf() * TAU
	add_child(root)
	var mat := _toon_material(Color(0.2, 0.15, 0.23))
	var x := 0.0
	var y := 0.0
	var r := 0.13 + h * 0.018
	for i in 5:
		var seg_h := h / 5.0
		var tilt := randf_range(-0.3, 0.3)
		var seg := CylinderMesh.new()
		seg.top_radius = r * 0.72
		seg.bottom_radius = r
		seg.height = seg_h
		var mi := _mesh(root, seg, mat, Vector3(x, y + seg_h / 2.0, 0.0))
		mi.rotation.z = tilt
		x += sin(tilt) * seg_h * 0.8
		y += seg_h
		r *= 0.72
	for b in 3:
		var bl := randf_range(0.6, 1.1)
		var branch := CylinderMesh.new()
		branch.top_radius = 0.012
		branch.bottom_radius = 0.045
		branch.height = bl
		var mi := _mesh(root, branch, mat, Vector3(x, y * randf_range(0.5, 0.9), 0.0))
		mi.rotation.z = randf_range(0.9, 1.5)
		mi.rotation.y = randf() * TAU


func _make_candelabra(pos: Vector3, with_light: bool) -> void:
	var g := Node3D.new()
	g.position = pos
	add_child(g)
	var brass := _toon_material(Color(0.55, 0.44, 0.24))
	var candle_mat := _toon_material(Color(0.82, 0.77, 0.68))
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.83, 0.5)

	var stem := CylinderMesh.new()
	stem.top_radius = 0.04
	stem.bottom_radius = 0.08
	stem.height = 1.5
	_mesh(g, stem, brass, Vector3(0, 0.75, 0))
	var base := CylinderMesh.new()
	base.top_radius = 0.02
	base.bottom_radius = 0.2
	base.height = 0.16
	_mesh(g, base, brass, Vector3(0, 0.08, 0))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.72, 0.05, 0.05)
	_mesh(g, bar, brass, Vector3(0, 1.52, 0))
	for cx in [-0.3, 0.0, 0.3]:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 0.035
		cm.height = 0.34
		_mesh(g, cm, candle_mat, Vector3(cx, 1.7, 0))
		var fm := CylinderMesh.new()
		fm.top_radius = 0.0
		fm.bottom_radius = 0.03
		fm.height = 0.12
		_mesh(g, fm, flame_mat, Vector3(cx, 1.93, 0))
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.75, 0.45)
		l.omni_range = 7.0
		l.light_energy = 1.8
		l.position = Vector3(0, 1.9, 0)
		g.add_child(l)
		_candle_lights.append({"light": l, "base": 1.8, "phase": randf() * TAU})


func _make_butterfly(pos: Vector3) -> void:
	if _tex_wing == null:
		_tex_wing = _make_wing_texture()
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _tex_wing
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wing := QuadMesh.new()
	wing.size = Vector2(0.26, 0.26)
	var lw := Node3D.new()
	root.add_child(lw)
	_mesh(lw, wing, mat, Vector3(-0.015, 0.05, 0))
	var rw := Node3D.new()
	root.add_child(rw)
	var rmi := _mesh(rw, wing, mat, Vector3(0.015, 0.05, 0))
	rmi.scale = Vector3(-1, 1, 1) # зеркальное правое крыло
	# Тельце и усики
	var body := CapsuleMesh.new()
	body.radius = 0.018
	body.height = 0.18
	_mesh(root, body, _toon_material(Color(0.1, 0.08, 0.12)), Vector3(0, 0.02, 0))
	var ant_mat := _toon_material(Color(0.1, 0.08, 0.12))
	for side in [-1.0, 1.0]:
		var ant := CylinderMesh.new()
		ant.top_radius = 0.002
		ant.bottom_radius = 0.004
		ant.height = 0.09
		var ami := _mesh(root, ant, ant_mat, Vector3(side * 0.012, 0.13, 0))
		ami.rotation.z = side * 0.5
	_butterflies.append({
		"root": root, "lw": lw, "rw": rw, "phase": randf() * TAU,
		"orbit": randf() < 0.4, "home": pos, "r": randf_range(0.5, 1.2),
	})


## Крыло: силуэт из двух «лопастей», прожилки от корня, тёмная кромка, пятна
func _make_wing_texture() -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var root_x := 10.0
	var root_y := 64.0
	for y in size:
		for x in size:
			var fx := float(x)
			var fy := float(y)
			var d_fore := pow((fx - 62.0) / 54.0, 2.0) + pow((fy - 42.0) / 40.0, 2.0)
			var d_hind := pow((fx - 44.0) / 38.0, 2.0) + pow((fy - 94.0) / 32.0, 2.0)
			if d_fore > 1.0 and d_hind > 1.0:
				continue
			var dist := sqrt(pow(fx - root_x, 2.0) + pow(fy - root_y, 2.0)) / 110.0
			var col := Color(0.6 - 0.28 * dist, 0.38 - 0.2 * dist, 0.75 - 0.32 * dist, 0.92)
			var vein := false
			for ang in [-0.55, -0.2, 0.15, 0.5]:
				var vx := cos(ang)
				var vy := sin(ang)
				var t := (fx - root_x) * vx + (fy - root_y) * vy
				if t > 0.0:
					var px := root_x + vx * t
					var py := root_y + vy * t
					if Vector2(fx - px, fy - py).length() < 1.6:
						vein = true
						break
			if vein:
				col = Color(0.15, 0.1, 0.2, 0.95)
			elif d_fore > 0.86 or d_hind > 0.82:
				col = Color(0.2, 0.12, 0.26, 0.95)
			if Vector2(fx - 86.0, fy - 34.0).length() < 5.0 \
					or Vector2(fx - 66.0, fy - 104.0).length() < 4.0:
				col = Color(0.85, 0.78, 0.55, 0.95)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Лепесток: капля с тёмными загнутыми краями
func _make_petal_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var fx := (float(x) / size - 0.5) * 2.0
			var fy := (float(y) / size - 0.5) * 2.0
			var belly := pow(fx, 2.0) / 0.3 + pow(fy - 0.2, 2.0) / 0.75
			var tip := absf(fx) < 0.1 + 0.13 * (-fy) and fy < -0.05 and fy > -1.0
			if belly <= 1.0 or tip:
				var shade := clampf(0.85 + 0.2 * fy, 0.55, 1.0)
				var col := Color(0.42 * shade + 0.05, 0.05 * shade + 0.01, 0.1 * shade + 0.02, 0.96)
				if absf(fx) > 0.5:
					col = col.darkened(0.4)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Опавший лист: ромб с жилкой и подгоревшими краями
func _make_leaf_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var fx := (float(x) / size - 0.5) * 2.0
			var fy := (float(y) / size - 0.5) * 2.0
			var w := 0.42 * (1.0 - absf(fy))
			if absf(fx) <= w:
				var col := Color(0.36, 0.3, 0.14)
				if fy < 0.0:
					col = Color(0.42, 0.34, 0.13)
				if absf(fx) > w * 0.62:
					col = col.darkened(0.3)
				elif absf(fx) < 0.04:
					col = Color(0.24, 0.2, 0.1)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _setup_petals() -> void:
	_petal_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.11)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_texture = _tex_petal
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.alpha_scissor_threshold = 0.5
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = pm
	mm.mesh = quad
	mm.instance_count = 60
	_petal_mm.multimesh = mm
	add_child(_petal_mm)
	for i in 60:
		var p := {
			"x": randf_range(-10.0, 10.0), "y": randf_range(0.5, 8.0), "z": randf_range(-9.0, 5.0),
			"speed": randf_range(0.12, 0.3), "sway": randf_range(0.3, 0.8),
			"phase": randf() * TAU, "spin": randf() * TAU, "rspeed": randf_range(-0.8, 0.8),
		}
		_petals.append(p)
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(p["x"], p["y"], p["z"])))


## Статичные опавшие листья — разбросаны по плитам
func _setup_fallen_leaves() -> void:
	var leaf_mm := MultiMeshInstance3D.new()
	var lmm := MultiMesh.new()
	lmm.transform_format = MultiMesh.TRANSFORM_3D
	lmm.use_colors = true
	var lquad := QuadMesh.new()
	lquad.size = Vector2(0.1, 0.14)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_texture = _tex_leaf
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	lm.alpha_scissor_threshold = 0.5
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lquad.material = lm
	lmm.mesh = lquad
	lmm.instance_count = 48
	leaf_mm.multimesh = lmm
	add_child(leaf_mm)
	var leaf_colors := [
		Color(1.15, 1.0, 0.85), Color(0.8, 1.1, 0.7),
		Color(1.1, 0.75, 0.6), Color(0.75, 0.7, 0.65),
	]
	for i in 48:
		var a := randf() * TAU
		var r := randf_range(1.6, 10.5)
		var basis := Basis(Vector3.UP, randf() * TAU) \
			.rotated(Vector3.RIGHT, -PI / 2.0 + randf_range(-0.25, 0.25))
		var t := Transform3D(basis, Vector3(cos(a) * r, 0.06 + randf() * 0.05, sin(a) * r - 1.0))
		lmm.set_instance_transform(i, t)
		lmm.set_instance_color(i, leaf_colors[i % 4] * randf_range(0.8, 1.2))


func _update_welwitschia(delta: float) -> void:
	_welw_t += delta
	# «Дыхание» волшебника: у модели нет анимаций, оживляем процедурно.
	# ВАЖНО: модель начинается от центра таза — прибавляем к базовой высоте
	# от _fit_model, а не перезаписываем (иначе проваливается под пол)!
	# Если у Meshy-модели свои анимации — не трогаем корень, чтобы не воевать с ними.
	if _wizard:
		_wizard.rotation.z = sin(_welw_t * 0.8) * 0.025
		if _wizard_anim == null:
			_wizard.position.y = _wizard_base_y + absf(sin(_welw_t * 1.1)) * 0.03
	# мерцание свечей + лёгкое дыхание общего ambient в такт пламени
	var flicker_sum := 0.0
	for c in _candle_lights:
		var f := 0.85 + 0.1 * sin(_welw_t * 10.0 + c["phase"]) \
			+ 0.05 * sin(_welw_t * 23.0 + c["phase"] * 2.0)
		c["light"].light_energy = c["base"] * f
		flicker_sum += f
	if _env:
		var avg_f := 1.0 if _candle_lights.is_empty() else flicker_sum / _candle_lights.size()
		_env.ambient_light_energy = 0.45 + 0.09 * avg_f + 0.02 * sin(_welw_t * 1.7)
	# бабочки: мягкий трепет с «проплывами», часть кружит
	for b in _butterflies:
		var glide := 0.45 + 0.55 * absf(sin(_welw_t * 0.7 + b["phase"] * 0.3))
		var flap := sin(_welw_t * 6.0 + b["phase"]) * glide
		b["lw"].rotation.y = 0.6 * flap
		b["rw"].rotation.y = -0.6 * flap
		var bob: float = sin(_welw_t * 1.1 + b["phase"]) * 0.08
		if b["orbit"]:
			var a: float = _welw_t * 0.35 + b["phase"]
			b["root"].position = b["home"] + Vector3(
				cos(a) * b["r"], bob, sin(a) * b["r"])
			b["root"].rotation.y = -a + PI / 2.0
	# падающие лепестки; лепесток у самого объектива выглядит гигантским
	# пятном — рядом с камерой сразу переносим наверх
	var cam_pos := _cam.global_position if _cam else Vector3(0, 2.7, 6.6)
	if _petal_mm:
		var mm := _petal_mm.multimesh
		for i in _petals.size():
			var p: Dictionary = _petals[i]
			p["y"] -= p["speed"] * delta
			p["x"] += sin(_welw_t * p["sway"] + p["phase"]) * 0.3 * delta
			var dx: float = p["x"] - cam_pos.x
			var dy: float = p["y"] - cam_pos.y
			var dz: float = p["z"] - cam_pos.z
			if p["y"] < 0.12 or dx * dx + dy * dy + dz * dz < 2.25:
				p["y"] = randf_range(5.0, 8.0)
				p["x"] = randf_range(-10.0, 10.0)
				p["z"] = randf_range(-9.0, 2.5)
			p["spin"] += p["rspeed"] * delta
			var basis := Basis(Vector3.UP, p["spin"])
			mm.set_instance_transform(i, Transform3D(basis, Vector3(p["x"], p["y"], p["z"])))


## ================= ЗВУК =================
## Шины: Master (всё) → Music (тема + эмбиент) и SFX (эффекты).
## Тема: theme.ogg (Vaanrile — Drowning Into Despair), loop-импорт.
## Эмбиент: ambient.ogg (бесшовный дрон, tools/generate_ambient.py).
## Эффекты: cloth1-4.ogg (Kenney CC0), coins.ogg, creak.ogg, gong (синтез).
func _setup_audio() -> void:
	_ensure_bus("Music")
	_ensure_bus("SFX")

	var theme_path := "res://assets/audio/theme.ogg"
	var ambient_path := "res://assets/audio/ambient.ogg"
	var a := AudioStreamPlayer.new()
	a.bus = "Music"
	if FileAccess.file_exists(theme_path):
		var theme_stream: AudioStream = load(theme_path)
		if theme_stream is AudioStreamOggVorbis:
			(theme_stream as AudioStreamOggVorbis).loop = true
		a.stream = theme_stream
		a.volume_db = -8.0
	elif FileAccess.file_exists(ambient_path):
		var amb_fallback: AudioStream = load(ambient_path)
		if amb_fallback is AudioStreamOggVorbis:
			(amb_fallback as AudioStreamOggVorbis).loop = true
		a.stream = amb_fallback
		a.volume_db = -10.0
	else:
		a.stream = _make_ambient_stream() # запасной синтез-дрон
		a.volume_db = -8.0
	add_child(a)
	a.finished.connect(a.play) # страховка, если loop не выставлен импортом
	a.play()

	# Отдельный тихий слой эмбиента поверх темы.
	if FileAccess.file_exists(theme_path) and FileAccess.file_exists(ambient_path):
		var amb := AudioStreamPlayer.new()
		var amb_stream: AudioStream = load(ambient_path)
		if amb_stream is AudioStreamOggVorbis:
			(amb_stream as AudioStreamOggVorbis).loop = true
		amb.stream = amb_stream
		amb.bus = "Music"
		amb.volume_db = -16.0
		add_child(amb)
		amb.finished.connect(amb.play)
		amb.play()

	for i in range(1, 5):
		var cloth_path := "res://assets/audio/cloth%d.ogg" % i
		if FileAccess.file_exists(cloth_path):
			var cp := AudioStreamPlayer.new()
			cp.stream = load(cloth_path)
			cp.bus = "SFX"
			cp.volume_db = -8.0
			add_child(cp)
			_tap_players.append(cp)
	for pair in [["coins", -6.0], ["creak", -4.0]]:
		var path := "res://assets/audio/%s.ogg" % pair[0]
		if FileAccess.file_exists(path):
			var p := AudioStreamPlayer.new()
			p.stream = load(path)
			p.bus = "SFX"
			p.volume_db = pair[1]
			add_child(p)
			_sfx[pair[0]] = p

	# Престиж-гонг: процедурный удар с негармоническими обертонами и затуханием.
	var gong := AudioStreamPlayer.new()
	gong.stream = _make_gong_stream()
	gong.bus = "SFX"
	gong.volume_db = -3.0
	add_child(gong)
	_sfx["gong"] = gong

	_apply_saved_volumes()


func _ensure_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
	return idx


func _bus_volume(bus_name: String) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1 or AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


func _set_bus_volume(bus_name: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, v <= 0.001)
	if v > 0.001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(v))


func _apply_saved_volumes() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for bus_name in ["Master", "Music", "SFX"]:
			_set_bus_volume(bus_name, float(cfg.get_value("audio", bus_name.to_lower(), 1.0)))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for bus_name in ["Master", "Music", "SFX"]:
		cfg.set_value("audio", bus_name.to_lower(), _bus_volume(bus_name))
	cfg.save(SETTINGS_PATH)


## Генерируем 24-секундный бесшовный луп: все частоты — целые герцы,
## поэтому период ровно укладывается в длину лупа и стыка не слышно.
func _make_ambient_stream() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 24.0
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		v += sin(TAU * 55.0 * t)          # низкий гул
		v += 0.7 * sin(TAU * 56.0 * t)    # биения 1 Гц — «тревожность»
		v += 0.5 * sin(TAU * 82.0 * t)
		v += 0.35 * sin(TAU * 41.0 * t)
		var swell := 0.6 + 0.4 * sin(TAU * t / seconds)      # один «прилив» за луп
		var tremble := 1.0 + 0.15 * sin(TAU * 3.0 * t)       # едва заметная дрожь
		v *= 0.22 * swell * tremble
		var s := int(clampf(v, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = data
	return wav


## Гонг входа в Зазеркалье: 1.8 с, негармонические партиалы + щелчок удара.
func _make_gong_stream() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 1.8
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 2.2)
		var v := sin(TAU * 98.0 * t) * 0.6
		v += sin(TAU * 196.0 * 1.012 * t) * 0.28
		v += sin(TAU * 294.0 * 1.03 * t) * 0.16
		v += sin(TAU * 440.0 * 0.5 * t) * 0.08
		v += sin(TAU * 1200.0 * t) * exp(-t * 40.0) * 0.5
		var s := int(clampf(v * env * 0.55, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav


func _play_sfx(key: String) -> void:
	if key == "tap":
		if not _tap_players.is_empty():
			_tap_players.pick_random().play()
	elif _sfx.has(key):
		_sfx[key].play()


## Приглушаем PBR Meshy-моделей: без бликов и прозрачности — иначе на тёмной
## сцене глянцевые пятна выглядят как «застрявшие текстуры»
func _calm_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(i)
				if mat is BaseMaterial3D:
					var b := mat as BaseMaterial3D
					b.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					b.roughness = 1.0
					b.metallic = 0.0
					b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for child in node.get_children():
		_calm_materials(child)
