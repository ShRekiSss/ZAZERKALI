extends SceneTree
## Автотесты логики и локализации. Запуск:
##   godot --headless --path . --script tools/test_all.gd

var _fail := 0
var _ok := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_ok += 1
	else:
		_fail += 1
		printerr("FAIL: ", msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# --- GameState: экономика ---
	var gs: Node = load("res://scripts/game_state.gd").new()
	gs.name = "GameStateTest"
	root.add_child(gs)
	_check(gs.favor == 0.0, "старт: favor == 0")
	_check(gs.tap_power() == 1, "старт: tap_power == 1")
	_check(gs.auto_rate() == 0.0, "старт: auto_rate == 0")
	_check(gs.cost_of("bow_deep") == 15, "цена bow_deep == 15")

	gs.favor = 100.0
	_check(gs.buy("bow_deep"), "покупка bow_deep")
	_check(gs.levels["bow_deep"] == 1, "уровень bow_deep == 1")
	_check(gs.favor == 85.0, "списано 15")
	_check(gs.tap_power() == 2, "tap_power после апгрейда == 2")
	_check(gs.cost_of("bow_deep") == 17, "рост цены 15 * 1.15 -> 17")

	gs.favor = 100.0
	_check(gs.buy("crowd"), "покупка crowd")
	_check(is_equal_approx(gs.auto_rate(), 1.0), "auto_rate == 1.0")
	var before: float = gs.favor
	gs.add_tap()
	_check(is_equal_approx(gs.favor, before + 2.0), "тап добавляет tap_power")

	# story triggers at 10, 50, 200...
	gs.favor = 60.0
	gs.add_tap()
	_check(gs.story_unlocked >= 2, "сюжет открылся по порогам")

	# prestige
	gs.favor = gs.MIRROR_COST
	_check(gs.can_prestige(), "престиж доступен на 100k")
	gs.do_prestige()
	_check(gs.prestige_count == 1, "prestige_count == 1")
	_check(gs.favor == 0.0 and gs.levels.is_empty(), "престиж обнуляет прогресс")
	_check(is_equal_approx(gs.prestige_multiplier(), 1.5), "множитель 1.5")
	_check(gs.tap_power() == 1, "после престижа tap_power снова 1")

	# offline cap: 20 часов -> базовый кап 8 ч + 2 ч за 2 уровня «Долгих свечей»
	_check(is_equal_approx(gs.offline_cap_hours(), 8.0), "базовый кап 8 ч")
	var now := Time.get_unix_time_from_system()
	var payload := {
		"favor": 0.0, "levels": {"crowd": 5, "candles": 2}, "story_unlocked": 0,
		"total_taps": 0, "prestige_count": 0, "time": now - 20.0 * 3600.0,
	}
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	_check(f != null, "открытие save.json на запись")
	if f:
		f.store_string(JSON.stringify(payload))
		f.close()
	gs.load_data()
	_check(is_equal_approx(gs.offline_cap_hours(), 10.0), "кап 10 ч с 2 уровнями свечей")
	_check(is_equal_approx(gs.favor, 5.0 * 10.0 * 3600.0), "оффлайн-кап 10 часов (получено %s)" % gs.favor)

	# --- Локализация ---
	var loc: Node = load("res://scripts/localization.gd").new()
	loc.name = "LocTest"
	root.add_child(loc)
	_check(loc.lang == "ru", "язык по умолчанию ru")
	loc.set_lang("en")
	_check(loc.t("ЛАВКА") == "SHOP", "перевод UI")
	_check(loc.t("Глубокий поклон") == "Deep Bow", "перевод апгрейда")
	_check(loc.tf("Благосклонность: %s", ["5"]) == "Favor: 5", "перевод с форматированием")
	_check(loc.t("Волшебник молчит. Но взгляд у него — как будто он ждал именно тебя.").begins_with("The Wizard"), "перевод сюжетной фразы")
	loc.toggle()
	_check(loc.lang == "ru", "toggle возвращает ru")

	print("TESTS: ", _ok, " passed, ", _fail, " failed")
	if _fail > 0:
		quit(1)
	else:
		quit(0)
