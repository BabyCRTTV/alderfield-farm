class_name FarmCatalog
extends RefCounted

const GROUPS := ["crops", "animals", "trees", "decor"]
const ASSET_DIR := "res://assets/"
const FARM_NUMBERS := {
	"starting_coins": [0, 1000000],
	"starting_size": [8, 20],
	"maximum_size": [8, 24],
	"expansion_cost": [1, 1000000],
	"till_cost": [0, 100000],
	"day_seconds": [60, 86400]
}
const ALLOWED_STATS := ["harvested", "sold", "collected", "planted", "expanded"]

var farm: Dictionary
var goods: Dictionary = {}
var by_group: Dictionary = {}
var milestones: Array = []
var starter: Dictionary
var notices: PackedStringArray = []
var data_dir: String

func _init() -> void:
	data_dir = ProjectSettings.globalize_path("res://game-data")
	if OS.has_feature("android"):
		data_dir = "user://game-data"
	elif not OS.has_feature("editor"):
		data_dir = OS.get_executable_path().get_base_dir().path_join("game-data")
	var base_catalog := read_json("res://game-data/catalog.json")
	var base_starter := read_json("res://game-data/starter.json")
	var custom_catalog := _external("catalog.json")
	var custom_start := _external("starter.json")
	if not _is_catalog(custom_catalog):
		if not custom_catalog.is_empty():
			notices.append("catalog.json is invalid. The built-in catalog loaded.")
		custom_catalog = base_catalog
	farm = custom_catalog.farm
	for group: String in GROUPS:
		by_group[group] = []
		for row: Dictionary in custom_catalog[group]:
			var item := row.duplicate()
			item["group"] = group
			# Keep stock and saved farms readable when a named product is edited.
			item["product_id"] = item.id if group == "crops" else "product:" + item.id
			goods[item.id] = item
			by_group[group].append(item)
	milestones = custom_catalog.milestones
	if not _is_starter(custom_start):
		if not custom_start.is_empty():
			notices.append("starter.json is invalid. The built-in layout loaded.")
		custom_start = base_starter
	starter = custom_start

static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _external(name: String) -> Dictionary:
	var path := data_dir.path_join(name)
	if not FileAccess.file_exists(path):
		return {}
	var result := read_json(path)
	if result.is_empty():
		notices.append("%s could not be read. The built-in data loaded." % name)
	return result

func accepts_override(name: String, document: Dictionary) -> bool:
	match name:
		"catalog.json":
			return _is_catalog(document)
		"starter.json":
			return _is_starter(document)
	return false

func _is_catalog(value: Dictionary) -> bool:
	var config: Variant = value.get("farm")
	if not config is Dictionary or not _text(config.get("name"), 60):
		return false
	for field: String in FARM_NUMBERS:
		var limits: Array = FARM_NUMBERS[field]
		if not _number(config.get(field), limits[0], limits[1], true):
			return false
	if int(config.maximum_size) < int(config.starting_size):
		return false
	var seen := {"barn": true}
	for group: String in GROUPS:
		var rows: Variant = value.get(group)
		if not rows is Array or rows.is_empty() or rows.size() > 70:
			return false
		for item: Variant in rows:
			if not _item_ok(item, group):
				return false
			if seen.has(item.id):
				return false
			seen[item.id] = true
	var tasks: Variant = value.get("milestones")
	if not tasks is Array or tasks.size() > 30:
		return false
	var task_ids: Dictionary = {}
	for task: Variant in tasks:
		if not task is Dictionary or not _id(task.get("id")) or task_ids.has(task.id):
			return false
		if not _text(task.get("name"), 60) or task.get("stat") not in ALLOWED_STATS:
			return false
		if not _number(task.get("target"), 1, 100000, true) or not _number(task.get("reward"), 0, 1000000, true):
			return false
		task_ids[task.id] = true
	return true

func _item_ok(item: Variant, group: String) -> bool:
	if not item is Dictionary or not _id(item.get("id")) or not _id(item.get("art")):
		return false
	if not _text(item.get("name"), 60) or not _number(item.get("cost"), 0, 1000000, true):
		return false
	if not _number(item.get("level"), 1, 100, true):
		return false
	if group != "crops" and not _number(item.get("height"), 0, 500, false):
		return false
	if group == "decor":
		return true
	if not _number(item.get("seconds"), 1, 604800, true) or not _number(item.get("sell"), 0, 1000000, true):
		return false
	if not _number(item.get("xp"), 0, 100000, true):
		return false
	if group == "crops":
		return item.get("color") is String and Color.html_is_valid(item.color)
	return _text(item.get("product"), 60)

func _is_starter(value: Dictionary) -> bool:
	if not value.get("seeds") is Dictionary or not value.get("pond") is Dictionary:
		return false
	for key: Variant in value.seeds:
		if not _id(key) or not _number(value.seeds[key], 0, 100000, true):
			return false
	if not _pair(value.pond.get("center"), -5, 30) or not _pair(value.pond.get("radii"), 10, 400):
		return false
	for field: String in ["plots", "objects", "fences", "paths"]:
		if not value.get(field) is Array or value[field].size() > 600:
			return false
	for row: Variant in value.plots:
		if not row is Dictionary or not row.get("rect") is Array or row.rect.size() != 4:
			return false
		for number: Variant in row.rect:
			if not _number(number, 0, 24, true):
				return false
		if not (row.get("crop") == "" or _id(row.get("crop"))) or not _number(row.get("age"), 0, 2, false):
			return false
	for row: Variant in value.objects:
		if not row is Dictionary or not _id(row.get("id")) or not _pair(row.get("cell"), 0, 24, true):
			return false
		if not _number(row.get("age", 0), 0, 2, false):
			return false
	for row: Variant in value.fences:
		if not row is Dictionary or not _pair(row.get("from"), -5, 24) or not _pair(row.get("to"), -5, 24):
			return false
	for cell: Variant in value.paths:
		if not _pair(cell, 0, 24, true):
			return false
	return true

func _pair(value: Variant, minimum: float, maximum: float, integer := false) -> bool:
	return value is Array and value.size() == 2 and _number(value[0], minimum, maximum, integer) and _number(value[1], minimum, maximum, integer)

static func _number(value: Variant, minimum: float, maximum: float, integer := false) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= minimum and value <= maximum and (not integer or float(value) == floorf(float(value)))

static func _text(value: Variant, maximum: int) -> bool:
	return value is String and not value.strip_edges().is_empty() and value.length() <= maximum

static func _id(value: Variant) -> bool:
	if not _text(value, 36):
		return false
	for letter: String in value:
		if not letter in "abcdefghijklmnopqrstuvwxyz_0123456789":
			return false
	return true

func item(id: String) -> Dictionary:
	if id == "barn":
		return {"id": "barn", "name": "Barn", "art": "barn", "height": 181, "group": "structure"}
	return goods.get(id, {})

func product(id: String) -> Dictionary:
	var entry := item(id.trim_prefix("product:"))
	if entry.is_empty():
		return {"name":id.trim_prefix("product:").capitalize(), "sell":1, "art":""}
	if id.begins_with("product:"):
		return {"name":entry.get("product", entry.name), "sell":entry.get("sell", 1), "art":entry.art}
	return entry

func sprite(art: String) -> Texture2D:
	if not _id(art):
		return null
	var custom := data_dir.path_join("art").path_join(art + ".png")
	if FileAccess.file_exists(custom):
		var image := Image.new()
		if image.load(custom) == OK and image.get_width() <= 2048 and image.get_height() <= 2048:
			return ImageTexture.create_from_image(image)
	var path := ASSET_DIR.path_join(art + ".webp")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
