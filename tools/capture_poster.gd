extends SceneTree
## Снимает кадр главной 3D-сцены в assets/textures/poster.png (1024×1024).
## Запуск: godot --path . --script tools/capture_poster.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# В script-режиме автозагрузки проекта могут быть недоступны — поднимаем вручную.
	if not root.has_node("GameState"):
		var gs: Node = load("res://scripts/game_state.gd").new()
		gs.name = "GameState"
		root.add_child(gs)
	if not root.has_node("Loc"):
		var loc: Node = load("res://scripts/localization.gd").new()
		loc.name = "Loc"
		root.add_child(loc)
	var scene: PackedScene = load("res://scenes/toon3d.tscn")
	root.add_child(scene.instantiate())
	for i in 8:
		await process_frame
	await create_timer(1.5).timeout
	await process_frame
	var img: Image = root.get_texture().get_image()
	if img == null:
		push_error("Не удалось получить кадр сцены")
		quit(1)
		return
	img.convert(Image.FORMAT_RGB8)
	# Квадратный кроп по центру (персонажи и трон), затем 1024×1024.
	var side := mini(img.get_width(), img.get_height())
	var x := (img.get_width() - side) / 2
	var y := int((img.get_height() - side) * 0.28)
	img = img.get_region(Rect2i(x, y, side, side))
	img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/textures/poster.png")
	img.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/textures/icon.png")
	print("POSTER SAVED: ", img.get_size())
	quit()
