extends Node
## Локализация ru + en (Этап 1). Ключ — исходная русская строка,
## поэтому сейвы и константы GameState менять не нужно.
## Язык хранится в user://settings.cfg ([general] language), по умолчанию ru.

signal language_changed

const SETTINGS_PATH := "user://settings.cfg"

var lang := "ru"

## Английские переводы. Чего нет в словаре — остаётся на русском.
const EN := {
	# --- UI ---
	"Благосклонность: %s": "Favor: %s",
	"%s/сек · сила поклона +%d": "%s/sec · bow power +%d",
	"Благосклонность: 0": "Favor: 0",
	" · престиж ×%.1f": " · prestige ×%.1f",
	"← свайп: открыть ЛАВКУ": "← swipe: open SHOP",
	"ЛАВКА": "SHOP",
	"товары Волшебника · свайп вправо — уйти": "Wizard's wares · swipe right to leave",
	"2D-режим": "2D mode",
	"Настройки звука": "Sound settings",
	"Настройки": "Settings",
	"Общая громкость": "Master volume",
	"Музыка": "Music",
	"Эффекты": "Effects",
	"Язык": "Language",
	"Войти в Зазеркалье": "Enter the Looking-Glass",
	"Войти в Зазеркалье (×%.1f навсегда)": "Enter the Looking-Glass (×%.1f forever)",
	"+%d к поклону": "+%d to bow",
	"+%s/сек": "+%s/sec",
	"  ур.%d": "  lv.%d",
	"0/сек · сила поклона +1": "0/sec · bow power +1",
	"Ты входишь в Зазеркалье. Благосклонность утекла сквозь стекло — но теперь всё ×%.1f.":
		"You enter the Looking-Glass. Favor leaked through the glass — but now everything is ×%.1f.",

	# --- Апгрейды ---
	"Глубокий поклон": "Deep Bow",
	"Поклон до земли": "Bow to the Ground",
	"Лбом об пол": "Forehead to the Floor",
	"Толпа зевак": "Crowd of Onlookers",
	"Монашеский хор": "Monastic Choir",
	"Реликвия храма": "Temple Relic",
	"Нож из Лавки": "Knife from the Shop",
	"Долгие свечи": "Long-Lasting Candles",
	"+%d ч оффлайна": "+%d h offline",

	# --- Сюжет (STORY) ---
	"Волшебник молчит. Но взгляд у него — как будто он ждал именно тебя.":
		"The Wizard is silent. But his gaze says he was waiting for you.",
	"Ты замечаешь: его тень кланяется не в ту сторону.":
		"You notice: his shadow bows the wrong way.",
	"Старик у колонны шепчет: «Он не всегда был велик…»":
		"An old man by the column whispers: “He was not always great…”",
	"На мраморе пола — царапины. Кто-то уже стоял здесь на коленях. Долго.":
		"Scratches on the marble floor. Someone has already knelt here. For a long time.",
	"Во сне ты видел зеркало. В зеркале — трон. На троне — ты.":
		"In a dream you saw a mirror. In the mirror — a throne. On the throne — you.",
	"Волшебник впервые улыбнулся. Улыбка была чуть шире, чем надо.":
		"The Wizard smiled for the first time. A little wider than he should have.",
	"Голоса в стенах считают вместе с тобой. Они радуются каждому числу.":
		"Voices in the walls count with you. They rejoice at every number.",
	"Порог Зеркала открыт. За ним — зал. В зале — трон.":
		"The Mirror's threshold is open. Beyond it — a hall. In the hall — a throne.",
	"Зеркало в западном крыле запотело. Изнутри.":
		"The mirror in the west wing has fogged up. From the inside.",
	"Ты понимаешь: благосклонность не растёт. Она перетекает. Из тебя.":
		"You realize: favor does not grow. It flows. Out of you.",
	"В глубине зала есть дверь, которой нет на планах замка.":
		"Deep in the hall there is a door that is not on the castle plans.",
	"Эхо твоих поклонов возвращается на полтакта раньше, чем нужно.":
		"The echo of your bows returns half a beat too early.",
	"Волшебник шепчет: «Ещё немного, и ты увидишь, кому кланяешься на самом деле».":
		"The Wizard whispers: “A little more, and you will see whom you truly bow to.”",
	"В зеркале толпа кланяется тебе. Ты не помнишь, чтобы останавливался.":
		"In the mirror the crowd bows to you. You don't remember ever stopping.",
	"Ты возвращаешься к Зеркалу. Стекло помнит тебя — и уже отсчитывает заново.":
		"You return to the Mirror. The glass remembers you — and is already counting anew.",
	"ЗАЗЕРКАЛЬЕ ждёт. Кланяйся. Кланяйся. Кланяйся.":
		"THE LOOKING-GLASS waits. Bow. Bow. Bow.",
}


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := String(cfg.get_value("general", "language", "ru"))
		if saved == "ru" or saved == "en":
			lang = saved


## Перевод строки-ключа (русский оригинал → en). Форматирование — через tf().
func t(key: String) -> String:
	if lang == "en" and EN.has(key):
		return String(EN[key])
	return key


## Перевод + форматирование: tf("Благосклонность: %s", [value]).
func tf(key: String, args: Array) -> String:
	return t(key) % args


func set_lang(new_lang: String) -> void:
	if new_lang != "ru" and new_lang != "en":
		return
	if new_lang == lang:
		return
	lang = new_lang
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("general", "language", lang)
	cfg.save(SETTINGS_PATH)
	language_changed.emit()


func toggle() -> void:
	set_lang("en" if lang == "ru" else "ru")
