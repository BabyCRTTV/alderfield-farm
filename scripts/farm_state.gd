class_name FarmState
extends RefCounted

signal changed
signal feedback(message: String, cue: String)

const SAVE_PATH := "user://farm-save.json"
const SETTINGS_PATH := "user://settings.json"
const FORMAT := 1
const DEFAULT_SETTINGS := {
	"ui_scale": 1.0, "text_scale": 1.0, "fullscreen": false, "vsync": true, "fps": 60,
	"pan_speed": 1.0, "cursor_speed": 1.0, "render_scale": 0.8, "invert_zoom": false, "motion": true,
	"ready_markers": true, "show_fps": false, "effects": 0.65, "ambience": 0.4
}
const MILESTONE_ACTIONS := {
	"harvested": "Harvest crops", "planted": "Sow crops", "sold": "Sell goods",
	"collected": "Gather from animals or trees", "expanded": "Expand the farm"
}

var catalog: FarmCatalog
var data: Dictionary = {}
var settings: Dictionary
var save_path: String
var settings_path: String
var save_problem := ""
var paths: Dictionary
var last_written := false

func _init(source: FarmCatalog, profile := SAVE_PATH, preferences := SETTINGS_PATH) -> void:
	catalog = source
	save_path = profile
	settings_path = preferences
	settings = DEFAULT_SETTINGS.duplicate()
	var saved_settings := FarmCatalog.read_json(settings_path)
	if saved_settings.is_empty():
		saved_settings = FarmCatalog.read_json(settings_path + ".bak")
	for key: String in DEFAULT_SETTINGS:
		var value: Variant = saved_settings.get(key, DEFAULT_SETTINGS[key])
		match typeof(DEFAULT_SETTINGS[key]):
			TYPE_BOOL:
				if value is bool:
					settings[key] = value
			TYPE_INT:
				if value in [30, 60, 120]:
					settings[key] = int(value)
			TYPE_FLOAT:
				if value is float or value is int:
					var low := 0.75
					if key in ["ambience", "effects"]:
						low = 0.0
					elif key == "render_scale":
						low = 0.60
					var high := 1.0 if key in ["ambience", "effects", "render_scale"] else 1.6
					settings[key] = clampf(value, low, high)
	var loaded := FarmCatalog.read_json(save_path)
	if _loadable(loaded):
		data = loaded
	else:
		var backup := FarmCatalog.read_json(save_path + ".bak")
		if _loadable(backup):
			data = backup
			save_problem = "Restored the last readable farm backup."
		elif FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak"):
			save_problem = "Save unreadable. The farm is in preview mode. Fix or move the save to resume saving."
	for row: Array in catalog.starter.paths:
		paths[cell_key(Vector2i(int(row[0]), int(row[1])))] = true
	if data.is_empty():
		new_farm()

static func timestamp() -> float:
	return Time.get_unix_time_from_system()

static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]

static func parse_cell(key: String) -> Vector2i:
	var coords := key.split(",")
	return Vector2i(int(coords[0]), int(coords[1])) if coords.size() == 2 else Vector2i(-100, -100)

func _loadable(save: Dictionary) -> bool:
	if save.get("format") != FORMAT or not FarmCatalog._number(save.get("size"), 8, 24, true):
		return false
	for key: String in ["coins", "xp", "since"]:
		if not FarmCatalog._number(save.get(key), 0, 999999999999, false):
			return false
	for key: String in ["seeds", "stock", "stats", "claimed", "plots", "objects"]:
		if not save.get(key) is Dictionary:
			return false
	for key: String in ["seeds", "stock", "stats"]:
		for id: Variant in save[key]:
			if not id is String or not FarmCatalog._number(save[key][id], 0, 999999999, true):
				return false
	for key: String in ["plots", "objects"]:
		if save[key].size() > 576:
			return false
		for id: Variant in save[key]:
			if not id is String or not save[key][id] is Dictionary:
				return false
			var cell := parse_cell(id)
			if not Rect2i(0, 0, int(save.size), int(save.size)).has_point(cell):
				return false
			var row: Dictionary = save[key][id]
			if key == "plots":
				if not row.get("crop") is String:
					return false
				if row.crop != "" and (not FarmCatalog._number(row.get("start"), 0, 999999999999) or not FarmCatalog._number(row.get("ready"), 0, 999999999999) or not row.get("watered") is bool):
					return false
			elif not row.get("id") is String or not FarmCatalog._number(row.get("ready"), 0, 999999999999):
				return false
	return true

func new_farm() -> void:
	var now := timestamp()
	var size := int(catalog.farm.starting_size)
	data = {
		"format": FORMAT, "size": size, "since": now,
		"coins": int(catalog.farm.starting_coins), "xp": 0,
		"seeds": catalog.starter.seeds.duplicate(), "stock": {}, "stats": {},
		"claimed": {}, "plots": {}, "objects": {}
	}
	for row: Dictionary in catalog.starter.plots:
		var bounds := Rect2i(int(row.rect[0]), int(row.rect[1]), int(row.rect[2]), int(row.rect[3]))
		var crop := catalog.item(row.crop)
		for x: int in range(bounds.position.x, mini(bounds.end.x, size)):
			for y: int in range(bounds.position.y, mini(bounds.end.y, size)):
				var key := cell_key(Vector2i(x, y))
				data.plots[key] = {"crop": ""}
				if crop.get("group") == "crops":
					var age := float(crop.seconds) * float(row.age)
					data.plots[key] = {"crop": row.crop, "start": now - age, "ready": now + float(crop.seconds) - age, "watered": false}
	for row: Dictionary in catalog.starter.objects:
		var cell := Vector2i(int(row.cell[0]), int(row.cell[1]))
		var entry := catalog.item(row.id)
		if entry.is_empty() or entry.get("group") == "crops" or not inside(cell):
			continue
		var key := cell_key(cell)
		var delay := float(entry.get("seconds", 0))
		data.objects[key] = {"id": row.id, "ready": now + delay * (1.0 - float(row.get("age", 0)))}
		data.plots.erase(key)

func inside(cell: Vector2i) -> bool:
	return Rect2i(0, 0, int(data.size), int(data.size)).has_point(cell)

func level() -> int:
	return 1 + floori(sqrt(float(data.xp) / 50.0))

func level_progress() -> Vector2i:
	var rank := level()
	var baseline := (rank - 1) * (rank - 1) * 50
	return Vector2i(int(data.xp) - baseline, rank * rank * 50 - baseline)

func day() -> int:
	return 1 + maxi(0, floori((timestamp() - float(data.since)) / float(catalog.farm.day_seconds)))

func ready_count(now: float) -> int:
	var count := 0
	for plot: Dictionary in data.plots.values():
		if plot.crop != "" and float(plot.ready) <= now:
			count += 1
	for obj: Dictionary in data.objects.values():
		if catalog.item(obj.id).has("seconds") and float(obj.ready) <= now:
			count += 1
	return count

func summary(cell: Vector2i, now: float) -> Array[String]:
	if not inside(cell):
		return ["Meadow", "Select a tile inside your farm."]
	var key := cell_key(cell)
	if data.objects.has(key):
		var object: Dictionary = data.objects[key]
		var entry := catalog.item(object.id)
		if entry.has("seconds"):
			if float(object.ready) <= now:
				return [entry.name, "%s ready to gather" % entry.product]
			return [entry.name, "%s in %s" % [entry.product, format_time(float(object.ready) - now)]]
		if object.id == "barn":
			return ["Barn", "Open the barn to sell stored goods."]
		return [entry.get("name", str(object.id).capitalize()), "Farm fixture"]
	if data.plots.has(key):
		var plot: Dictionary = data.plots[key]
		if plot.crop == "":
			return ["Tilled soil", "Ready to sow"]
		var crop := catalog.item(plot.crop)
		var name: String = crop.get("name", str(plot.crop).capitalize())
		if float(plot.ready) <= now:
			return [name, "Ready to harvest"]
		var prefix := "Watered  •  " if plot.watered else ""
		return [name, prefix + "Ready in " + format_time(float(plot.ready) - now)]
	if paths.has(key):
		return ["Gravel path", "Farm walkway"]
	return ["Pasture", "Till this tile or place a farm item."]

static func format_time(seconds: float) -> String:
	var whole := maxi(0, ceili(seconds))
	if whole < 60:
		return "%ds" % whole
	if whole < 3600:
		return "%dm %02ds" % [whole / 60, whole % 60]
	return "%dh %02dm" % [whole / 3600, whole / 60 % 60]

func till(cell: Vector2i) -> bool:
	var key := cell_key(cell)
	if not inside(cell) or data.plots.has(key) or data.objects.has(key) or paths.has(key):
		return _reject("Choose a free pasture tile.")
	var cost := int(catalog.farm.till_cost)
	if int(data.coins) < cost:
		return _reject("You need %d coins to till this tile." % cost)
	data.coins -= cost
	data.plots[key] = {"crop": ""}
	return _commit("Plot tilled", "plant")

func sow(cell: Vector2i, crop_id: String) -> bool:
	var crop := catalog.item(crop_id)
	if crop.get("group") != "crops":
		return _reject("Choose seeds from the tool bar or market.")
	var key := cell_key(cell)
	var plot: Dictionary = data.plots.get(key, {})
	if plot.get("crop") != "":
		return _reject("Sow seeds on an empty tilled plot.")
	if int(data.seeds.get(crop_id, 0)) <= 0:
		return _reject("Buy more %s seeds in the market." % str(crop.name).to_lower())
	var now := timestamp()
	data.seeds[crop_id] -= 1
	data.plots[key] = {"crop": crop_id, "start": now, "ready": now + float(crop.seconds), "watered": false}
	_record("planted", 1)
	return _commit("%s sown" % crop.name, "plant")

func water(cell: Vector2i) -> bool:
	var plot: Dictionary = data.plots.get(cell_key(cell), {})
	var now := timestamp()
	if plot.get("crop", "") == "" or float(plot.ready) <= now or plot.watered:
		return _reject("Choose a growing crop that still needs watering.")
	plot.ready = now + (float(plot.ready) - now) * 0.72
	plot.watered = true
	return _commit("Watered  •  Faster growth", "plant")

func gather(cell: Vector2i) -> bool:
	var key := cell_key(cell)
	var now := timestamp()
	var object: Dictionary = data.objects.get(key, {})
	if not object.is_empty():
		var entry := catalog.item(object.id)
		if not entry.has("seconds") or float(object.ready) > now:
			return _reject("Gather from an animal or tree when its goods are ready.")
		object.ready = now + float(entry.seconds)
		_stock(entry.product_id, 1)
		data.xp += int(entry.xp)
		_record("collected", 1)
		return _commit("+1 %s  •  +%d XP" % [entry.product, entry.xp], "gather")
	var plot: Dictionary = data.plots.get(key, {})
	if plot.get("crop", "") == "" or float(plot.ready) > now:
		return _reject("Choose a crop that is ready to harvest.")
	var crop := catalog.item(plot.crop)
	_stock(plot.crop, 1)
	data.plots[key] = {"crop": ""}
	var xp := int(crop.get("xp", 1))
	data.xp += xp
	_record("harvested", 1)
	return _commit("+1 %s  •  +%d XP" % [crop.get("name", str(plot.crop).capitalize()), xp], "gather")

func _stock(id: String, count: int) -> void:
	data.stock[id] = int(data.stock.get(id, 0)) + count

func _record(id: String, count: int) -> void:
	data.stats[id] = int(data.stats.get(id, 0)) + count

func purchase_seeds(id: String, quantity: int) -> bool:
	var crop := catalog.item(id)
	if crop.get("group") != "crops" or level() < int(crop.level) or quantity < 1 or quantity > 99:
		return _reject("This seed is still locked.")
	var cost := int(crop.cost) * quantity
	if int(data.coins) < cost:
		return _reject("You need %d coins for these seeds." % cost)
	data.coins -= cost
	data.seeds[id] = int(data.seeds.get(id, 0)) + quantity
	return _commit("+%d %s seeds" % [quantity, crop.name], "coin")

func clear_for_placement(cell: Vector2i) -> bool:
	var key := cell_key(cell)
	return inside(cell) and not (data.plots.has(key) or data.objects.has(key) or paths.has(key))

func place(cell: Vector2i, id: String) -> bool:
	var item := catalog.item(id)
	if item.get("group", "") not in ["animals", "trees", "decor"] or level() < int(item.level):
		return _reject("This item is still locked.")
	if not clear_for_placement(cell):
		return _reject("Choose a free pasture tile.")
	if int(data.coins) < int(item.cost):
		return _reject("You need %d coins for this item." % item.cost)
	data.objects[cell_key(cell)] = {"id": id, "ready": timestamp() + float(item.get("seconds", 0))}
	data.coins -= int(item.cost)
	return _commit("%s placed" % item.name, "coin")

func move(from: Vector2i, to: Vector2i) -> bool:
	var key := cell_key(from)
	if from == to:
		return false
	if not data.objects.has(key) or not clear_for_placement(to):
		return _reject("Choose a free pasture tile.")
	data.objects[cell_key(to)] = data.objects[key]
	data.objects.erase(key)
	return _commit("Farm item moved", "plant")

func remove(cell: Vector2i) -> bool:
	var key := cell_key(cell)
	if data.objects.has(key) and data.objects[key].id != "barn":
		var item := catalog.item(data.objects[key].id)
		var refund := floori(float(item.get("cost", 0)) * 0.5)
		data.coins += refund
		data.objects.erase(key)
		return _commit("Item removed  •  +%d coins" % refund, "coin")
	if data.plots.has(key):
		data.plots.erase(key)
		return _commit("Plot returned to pasture", "plant")
	return _reject("Choose a plot or a movable farm item.")

func sell(id: String, requested: int) -> bool:
	var quantity := mini(int(data.stock.get(id, 0)), requested)
	if quantity <= 0:
		return _reject("There are no goods of this kind in the barn.")
	var value := quantity * int(catalog.product(id).get("sell", 1))
	data.stock[id] -= quantity
	data.coins += value
	_record("sold", quantity)
	return _commit("Sold %d  •  +%d coins" % [quantity, value], "coin")

func sell_all() -> bool:
	var quantity := 0
	var value := 0
	for id: String in data.stock:
		var count := int(data.stock[id])
		quantity += count
		value += count * int(catalog.product(id).get("sell", 1))
		data.stock[id] = 0
	if quantity == 0:
		return _reject("Harvest and gather to fill the barn.")
	data.coins += value
	_record("sold", quantity)
	return _commit("Sold %d goods  •  +%d coins" % [quantity, value], "coin")

func expansion_cost() -> int:
	return int(catalog.farm.expansion_cost) * (1 + maxi(0, int(data.size) - int(catalog.farm.starting_size)))

func expand() -> bool:
	if int(data.size) >= int(catalog.farm.maximum_size):
		return _reject("Your farm already reaches its full size.")
	var cost := expansion_cost()
	if int(data.coins) < cost:
		return _reject("You need %d coins to expand." % cost)
	data.coins -= cost
	data.size += 1
	_record("expanded", 1)
	return _commit("New pasture unlocked", "coin")

func claim(id: String) -> bool:
	for task: Dictionary in catalog.milestones:
		if task.id == id and not data.claimed.has(id) and int(data.stats.get(task.stat, 0)) >= int(task.target):
			data.claimed[id] = true
			data.coins += int(task.reward)
			return _commit("%s  •  +%d coins" % [task.name, task.reward], "coin")
	return _reject("Complete the milestone to claim it.")

func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	if not _write(settings_path, settings):
		feedback.emit("Could not save preferences.", "")

func _reject(message: String) -> bool:
	feedback.emit(message, "")
	return false

func _commit(message: String, cue: String) -> bool:
	changed.emit()
	feedback.emit(message, cue)
	return true

func save_farm() -> bool:
	# A damaged save stays available for repair instead of getting overwritten.
	if save_problem.begins_with("Save unreadable"):
		return false
	last_written = _write(save_path, data)
	if not last_written:
		save_problem = "Could not save. Check whether the save folder is writable."
	elif not save_problem.is_empty():
		save_problem = ""
	return last_written

static func _write(path: String, value: Dictionary) -> bool:
	var temporary := path + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(value, "\t", false, true))
	file.flush()
	var write_ok := file.get_error() == OK
	file.close()
	if not write_ok:
		DirAccess.remove_absolute(temporary)
		return false
	var keep_backup := FileAccess.file_exists(path)
	# Keep the readable backup when repairing a broken primary file.
	if keep_backup and FarmCatalog.read_json(path).is_empty() and FileAccess.file_exists(path + ".bak"):
		keep_backup = false
	if keep_backup and DirAccess.rename_absolute(path, path + ".bak") != OK:
		DirAccess.remove_absolute(temporary)
		return false
	if DirAccess.rename_absolute(temporary, path) != OK:
		if keep_backup:
			DirAccess.rename_absolute(path + ".bak", path)
		DirAccess.remove_absolute(temporary)
		return false
	return true
