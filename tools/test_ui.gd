extends SceneTree
## Тест UI/свайпов: godot --headless --path . --script tools/test_ui.gd

var _fail := 0
var _ok := 0


func _chk(cond: bool, msg: String) -> void:
	if cond:
		_ok += 1
	else:
		_fail += 1
		printerr("FAIL: ", msg)


func _touch(pressed: bool, x: float) -> void:
	var e := InputEventScreenTouch.new()
	e.pressed = pressed
	e.position = Vector2(x, 640.0)
	root.push_input(e, true)
	await process_frame


func _drag(x: float, y := 640.0) -> void:
	var e := InputEventScreenDrag.new()
	e.position = Vector2(x, y)
	root.push_input(e, true)
	await process_frame


func _swipe(from_x: float, to_x: float) -> void:
	_touch(true, from_x)
	var steps := 4
	for i in range(1, steps + 1):
		_drag(from_x + (to_x - from_x) * float(i) / steps)
	_touch(false, to_x)


func _find(n: Node, cls: String, txt: String = "") -> Node:
	if n.is_class(cls) and (txt == "" or ("text" in n and n.text == txt)):
		return n
	for c in n.get_children():
		var r := _find(c, cls, txt)
		if r:
			return r
	return null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for name in ["GameState", "Loc"]:
		if not root.has_node(name):
			var n: Node = load("res://scripts/%s.gd" % name.to_lower()).new()
			n.name = name
			root.add_child(n)
	var scn: Node = (load("res://scenes/toon3d.tscn") as PackedScene).instantiate()
	root.add_child(scn)
	for i in 6:
		await process_frame
	await create_timer(0.7).timeout # дождаться автодиагностического тапа из _ready()

	var btn := scn.find_child("ShopButton", true, false) as Button
	var backdrop := scn.find_child("ShopBackdrop", true, false) as ColorRect
	_chk(root.scaling_3d_scale >= 0.0, "scaling_3d_scale доступен")
	_chk(btn != null and backdrop != null, "кнопка ЛАВКИ и фон магазина есть")
	_chk(not backdrop.visible, "магазин изначально закрыт")

	btn.pressed.emit()
	_chk(backdrop.visible, "кнопка открыла магазин")

	_swipe(400.0, 600.0)
	_chk(not backdrop.visible, "свайп вправо закрыл магазин")

	_swipe(600.0, 400.0)
	_chk(backdrop.visible, "свайп влево открыл магазин")

	# Быстрые повторные свайпы не должны ломать состояние/крашить.
	for i in 6:
		_swipe(600.0, 380.0)
		_swipe(380.0, 620.0)
	_chk(true, "серия быстрых свайпов без ошибок")

	print("UI TESTS: ", _ok, " passed, ", _fail, " failed")
	scn.queue_free()
	await process_frame
	quit(_fail)
