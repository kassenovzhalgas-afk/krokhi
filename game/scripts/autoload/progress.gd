extends Node
## Прогресс открытого мира: звёзды за каждую починку, лучшее время, обучение.
## Хранится в user://progress.cfg. Сложность открывается по порядку:
## сначала все лёгкие, потом средние, потом трудные.

signal changed

const PATH := "user://progress.cfg"

var stars := {}        ## id → лучшие звёзды (0..3)
var best_goals := {}   ## результат лучшей попытки по каждому из трёх условий
var best_time := {}    ## id → лучшее время, сек
var intro_seen := false
var tutorial_done := false
var tracked := ""      ## задание, к которому ведёт стрелка (выбрано на карте)


func _ready() -> void:
	load_progress()
	for option in OS.get_cmdline_user_args():
		if option == "--fresh":
			reset(false)
		elif option.begins_with("--done="):
			for id in option.trim_prefix("--done=").split(","):
				stars[id] = 3


func get_stars(id: String) -> int:
	return int(stars.get(id, 0))


func is_done(id: String) -> bool:
	return get_stars(id) > 0


func total_stars() -> int:
	var s := 0
	for id in stars:
		s += int(stars[id])
	return s


func done_count() -> int:
	var n := 0
	for t in TaskDefs.LIST:
		if is_done(t["id"]):
			n += 1
	return n


## Уровень сложности открыт, если все задания предыдущего уровня починены.
func tier_unlocked(tier: int) -> bool:
	if tier <= 0:
		return true
	for t in TaskDefs.LIST:
		if int(t["tier"]) == tier - 1 and not is_done(t["id"]):
			return false
	return true


func is_unlocked(id: String) -> bool:
	var t := TaskDefs.get_task(id)
	return not t.is_empty() and tier_unlocked(int(t["tier"]))


## Звёзды: починил (+1), без ошибок (+1), уложился во время (+1).
static func rate(mistakes: int, secs: float, par: float) -> Array:
	return [true, mistakes == 0, secs <= par]


func record(id: String, got: int, secs: float, goals: Array = []) -> Dictionary:
	var was_tiers := [tier_unlocked(1), tier_unlocked(2)]
	var old := get_stars(id)
	stars[id] = maxi(old, got)
	if goals.size() == 3 and (got > old or (got == old and (not best_goals.has(id) or secs < float(best_time.get(id, INF))))):
		best_goals[id] = goals.duplicate()
	if not best_time.has(id) or secs < float(best_time[id]):
		best_time[id] = secs
	if id == "remote":
		tutorial_done = true
	save_progress()
	changed.emit()
	return {
		"new_best": got > old,
		"unlocked_tier": 1 if (not was_tiers[0] and tier_unlocked(1)) else (2 if (not was_tiers[1] and tier_unlocked(2)) else -1),
	}


func reset(save := true) -> void:
	stars.clear()
	best_time.clear()
	best_goals.clear()
	intro_seen = false
	tutorial_done = false
	tracked = ""
	if save:
		save_progress()
	changed.emit()


func load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	# Файл мог испортиться (обрыв записи, ручная правка): чужой тип не должен ронять игру.
	stars = _dict(cf.get_value("p", "stars", {}))
	best_goals = _dict(cf.get_value("p", "best_goals", {}))
	best_time = _dict(cf.get_value("p", "best_time", {}))
	intro_seen = cf.get_value("p", "intro_seen", false) == true
	tutorial_done = cf.get_value("p", "tutorial_done", false) == true
	for id in stars.keys():
		if typeof(stars[id]) not in [TYPE_INT, TYPE_FLOAT]:
			stars.erase(id)
		else:
			stars[id] = clampi(int(stars[id]), 0, 3)


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


func save_progress() -> void:
	if Dev.is_shooting():
		return
	var cf := ConfigFile.new()
	cf.set_value("p", "stars", stars)
	cf.set_value("p", "best_time", best_time)
	cf.set_value("p", "best_goals", best_goals)
	cf.set_value("p", "intro_seen", intro_seen)
	cf.set_value("p", "tutorial_done", tutorial_done)
	cf.save(PATH)


static func fmt_time(secs: float) -> String:
	var s := int(round(secs))
	return "%d:%02d" % [s / 60, s % 60]
