class_name FarmPaint
extends Node2D

const HALF_W := 48.0
const HALF_H := 24.0
const TILE := Vector2(HALF_W * 2, HALF_H * 2)
const CORNERS := [Vector2(0, -HALF_H), Vector2(HALF_W, 0), Vector2(0, HALF_H), Vector2(-HALF_W, 0)]
const CROP_OFFSETS := [Vector2(-.30, -.25), Vector2(.19, -.25), Vector2(-.21, .24), Vector2(.30, .24)]
const WHEAT_OFFSETS := [Vector2(-.32, -.25), Vector2(0, -.25), Vector2(-.32, .25),
	Vector2(.32, -.25), Vector2(0, .25), Vector2(.32, .25)]
const PUMPKIN_OFFSETS := [Vector2(-.24, -.25), Vector2(.26, -.20), Vector2(-.09, .28)]

var model: FarmState
var art: Dictionary
var layer := "land"
var focus_cell := Vector2i(-100, -100)
var marked_cell := Vector2i(-100, -100)
var can_use := true
var preview: Dictionary = {}
var hit_regions: Array = []
var clock := 0.0

static func iso(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * HALF_W, (cell.x + cell.y) * HALF_H)

static func square(point: Vector2) -> Vector2:
	return Vector2(point.x / TILE.x + point.y / TILE.y, point.y / TILE.y - point.x / TILE.x)

static func jitter(x: int, y: int, salt: int = 0) -> float:
	var hash_value := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	hash_value = ((hash_value >> 15) ^ hash_value) * 2246822519
	return float((hash_value ^ (hash_value >> 13)) & 1023) / 1023.0

func _draw() -> void:
	if model == null:
		return
	match layer:
		"land":
			_paint_land()
		"scenery":
			_paint_contents()
		"cursor":
			_paint_cursor()

func _paint_land() -> void:
	var farm_size := int(model.data.size)
	var outer := farm_size + 6
	var grass: Texture2D = art["meadow-ground"]
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	draw_texture_rect(grass, Rect2(-4200, -4200, 8400, 8400), true, Color("#eff5ee"))
	var edge_world := float(farm_size) - .5
	var field := PackedVector2Array([iso(Vector2(-.5, -.5)), iso(Vector2(edge_world, -.5)), iso(Vector2(edge_world, edge_world)), iso(Vector2(-.5, edge_world))])
	var uv := PackedVector2Array()
	for point: Vector2 in field:
		uv.append(point / Vector2(grass.get_size()))
	draw_polygon(field, PackedColorArray([Color.WHITE]), uv, grass)
	for key: String in model.paths:
		var cell := FarmState.parse_cell(key)
		if model.inside(cell):
			_path(iso(Vector2(cell)), cell.x, cell.y)
	var edge := float(farm_size) - 0.5
	var rim := PackedVector2Array([iso(Vector2(-0.5, -0.5)), iso(Vector2(edge, -0.5)),
		iso(Vector2(edge, edge)), iso(Vector2(-0.5, edge)), iso(Vector2(-0.5, -0.5))])
	draw_polyline(rim, Color(0.18, 0.40, 0.20, 0.17), 1.4, true)
	_paint_pond()
	for y: int in range(-5, outer - 2):
		for x: int in range(-5, outer - 2):
			if jitter(x, y, 37) > 0.10 or model.paths.has(FarmState.cell_key(Vector2i(x, y))):
				continue
			if _at_pond(x, y, 1.1):
				continue
			var base := iso(Vector2(x + jitter(x, y, 21) - 0.5, y + jitter(x, y, 22) - 0.5))
			_grass_blades(base, jitter(x, y, 12))

func _path(center: Vector2, x: int, y: int) -> void:
	var gravel: Texture2D = art.ground8
	var shade := Color("#f0ede2").lerp(Color.WHITE, jitter(x, y, 7))
	var reverse := (x + y) % 2 != 0
	var tile := Rect2(center - TILE * 0.5, TILE)
	if reverse:
		tile.size.x = -tile.size.x
	draw_texture_rect(gravel, tile, false, shade)

func _pond_center() -> Vector2:
	var row: Array = model.catalog.starter.pond.center
	return iso(Vector2(row[0], row[1]))

func _pond_radii() -> Vector2:
	var row: Array = model.catalog.starter.pond.radii
	return Vector2(row[0], row[1])

func _at_pond(x: float, y: float, edge: float) -> bool:
	return ((iso(Vector2(x, y)) - _pond_center()) / _pond_radii()).length_squared() < edge

func on_water(cell: Vector2i) -> bool:
	return _at_pond(cell.x, cell.y, 0.82)

func _paint_pond() -> void:
	var center := _pond_center()
	var radii := _pond_radii()
	_ellipse(center + Vector2(1, 4), radii + Vector2(5, 5), Color("#3b753b"), 375)
	_ellipse(center, radii, Color("#bfaa6c"), 375)
	_ellipse(center + Vector2(-1, -1), radii * 0.94, Color("#58a999"), 375)
	_ellipse(center + Vector2(-2, -2), radii * 0.87, Color("#25869d"), 375)
	_ellipse(center - Vector2(5, 4), radii * 0.75, Color("#2d96ad"), 375)
	_ellipse(center - Vector2(20, 12), radii * 0.54, Color("#3ba3b7"), 375)
	for i: int in range(27):
		var angle := float(i) / 27.0 * TAU
		var base := center + Vector2(cos(angle), sin(angle)) * radii * (0.91 + 0.07 * jitter(i, 0, 91))
		var size := 3.0 + 6.0 * jitter(i, 0, 77)
		_ellipse(base, Vector2(size, size * 0.59), Color("#747c63"), 0, 8)
		_ellipse(base - Vector2(0, 1.6), Vector2(size * 0.84, size * 0.41), Color("#c6c09d"), 0, 8)
		if i % 4 == 0:
			_grass_blades(base, 0.6)
	for i: int in range(19):
		var location := Vector2(jitter(i, 0, 14) - 0.5, jitter(i, 0, 63) - 0.5) * radii * 1.3
		var span := lerpf(5, 24, jitter(i, 0, 28))
		draw_line(center + location, center + location + Vector2(span, 0), Color(0.77, 0.94, 0.96, 0.30), 1.1, true)
	for i: int in range(8):
		var location := center + Vector2(-0.78 + i * 0.055, -0.05 + jitter(i, 0, 4) * 0.4) * radii
		_ellipse(location, Vector2(5.5, 2.8), Color("#79ad45"), 0, 9)
		if i % 3 == 0:
			draw_circle(location, 2.1, Color("#f4bb99"), true, -1., true)

func _grass_blades(base: Vector2, variant: float) -> void:
	var height := 4.0 + variant * 4.5
	var green := Color("#8db95d").lerp(Color("#427f36"), variant)
	draw_line(base, base + Vector2(-4, -height * 0.72), green.darkened(0.18), 1.4, true)
	draw_line(base + Vector2(2, 0), base + Vector2(1, -height), green, 1.3, true)
	draw_line(base + Vector2(1, 1), base + Vector2(5, -height * 0.55), green.lightened(0.20), 1.25, true)

func _ellipse(center: Vector2, radii: Vector2, color: Color, wobble := 0, sides := 48) -> void:
	var contour := PackedVector2Array()
	for i: int in range(sides):
		var angle := TAU * i / sides
		var shape := 1.0 + (sin(angle * 5.0 + 1.4) * .027 + cos(angle * 8.0) * .035) * float(wobble > 0)
		contour.append(center + Vector2(cos(angle), sin(angle)) * radii * shape)
	draw_colored_polygon(contour, color)

func _paint_contents() -> void:
	clock = FarmState.timestamp()
	hit_regions.clear()
	var overlays: Array = []
	for key: String in model.data.plots:
		var cell := FarmState.parse_cell(key)
		var plot: Dictionary = model.data.plots[key]
		_plot_soil(cell, plot)
		if plot.crop != "":
			overlays.append({"sort":float(cell.x + cell.y), "cell":cell, "plot":plot})
	for key: String in model.data.objects:
		var cell := FarmState.parse_cell(key)
		var entry := model.catalog.item(model.data.objects[key].id)
		if entry.get("art") == "path":
			_path(iso(Vector2(cell)), cell.x, cell.y)
		else:
			overlays.append({"sort":float(cell.x + cell.y) + 0.18, "cell":Vector2(cell), "key":key, "item":entry})
	for row: Dictionary in model.catalog.starter.fences:
		var start := Vector2(row.from[0], row.from[1])
		var finish := Vector2(row.to[0], row.to[1])
		var pieces := maxi(1, roundi(start.distance_to(finish)))
		for i: int in range(pieces):
			var first := start.lerp(finish, float(i) / pieces)
			var second := start.lerp(finish, float(i + 1) / pieces)
			var mid := (first + second) * 0.5
			overlays.append({"sort":mid.x + mid.y, "rail":[first, second], "last":i == pieces - 1})
	_add_woods(overlays)
	overlays.sort_custom(func(a: Dictionary, b: Dictionary): return a.sort < b.sort)
	for row: Dictionary in overlays:
		if row.has("rail"):
			_rail(row.rail[0], row.rail[1], row.last)
		elif row.has("plot"):
			_plot_crop(row.cell, row.plot)
		else:
			_object(row)
	if model.settings.ready_markers:
		_paint_ready()

func _add_woods(overlays: Array) -> void:
	var edge := int(model.data.size)
	for i: int in range(-3, edge + 4):
		if i % 4 != 1:
			_wood(overlays, Vector2(i, -2.7 + jitter(i, 6, 3) * 1.05), i)
		if i % 3 != 0:
			_wood(overlays, Vector2(-2.15 - jitter(i, 6, 13) * 1.1, i), i + 22)
		if i % 4 == 1:
			_wood(overlays, Vector2(edge + 1.7 + jitter(i, 6, 8), i - 0.5), i + 47)
		if i % 5 == 2:
			var pos := Vector2(i - 1.3, edge + 2.5 + jitter(i, 6, 9))
			_wood(overlays, pos, i + 73, true)

func _wood(overlays: Array, cell: Vector2, seed_value: int, low := false) -> void:
	if _at_pond(cell.x, cell.y, 1.38):
		return
	var variant := jitter(seed_value, 3, 77)
	var size := lerpf(34, 53, variant) if low else lerpf(62, 113, variant)
	var name := "hedge" if low else ("linden" if seed_value % 5 == 4 else "pine")
	var tone := Color("#dbecd3").lerp(Color.WHITE, jitter(seed_value, 67, 5))
	overlays.append({"sort":cell.x + cell.y, "item":{"art":name, "height":size}, "cell":cell, "tone":tone})

func _plot_soil(cell: Vector2i, plot: Dictionary) -> void:
	var anchor := iso(Vector2(cell))
	var trim := Vector2(1.65, 0.78)
	var tone := Color("#b68a70") if bool(plot.get("watered", false)) else Color.WHITE
	var soil: Texture2D = art.ground6 if jitter(cell.x, cell.y, 72) < 0.58 else art.ground7
	draw_texture_rect(soil, Rect2(anchor - TILE * 0.5 + trim, TILE - trim * 2), false, tone)

func _plot_crop(cell: Vector2i, plot: Dictionary) -> void:
	var anchor := iso(Vector2(cell))
	var crop := model.catalog.item(plot.crop)
	var age := clampf((clock - float(plot.start)) / maxf(0.01, float(plot.ready) - float(plot.start)), 0, 1)
	var crop_style: String = crop.get("art", "turnip")
	var sprite: Texture2D = art.get("crop_" + crop_style)
	if age < .27:
		sprite = art.get("crop_seedling", sprite)
	elif age < .60:
		var young_art := "crop_wheat_young" if crop_style == "wheat" else "crop_young"
		sprite = art.get(young_art, sprite)
	var height := lerpf(9, 29, age)
	var offsets := CROP_OFFSETS
	match crop_style:
		"wheat":
			offsets = WHEAT_OFFSETS
			height *= 1.09
		"corn":
			height *= 1.27
		"pumpkin":
			offsets = PUMPKIN_OFFSETS
			height *= 1.04
		"strawberry":
			height *= .91
	for i: int in range(offsets.size()):
		var variation := jitter(cell.x, cell.y, i + 63)
		var drift := jitter(cell.x, cell.y, i + 90) - 0.5
		var point := anchor + iso(offsets[i]) + Vector2(drift * 5.0, drift * 2.0)
		if sprite != null:
			var local_height := height * lerpf(0.86, 1.12, variation)
			var dimensions := Vector2(local_height * sprite.get_width() / sprite.get_height(), local_height)
			_shadow(point + Vector2(3, 1), Vector2(minf(dimensions.x * .49, 16), minf(local_height * .14, 4.2)), .43)
			var tone := Color("#dfdfc5").lerp(Color.WHITE, variation)
			draw_texture_rect(sprite, Rect2(point - Vector2(dimensions.x * .5, dimensions.y), dimensions), false, tone)
		else:
			_crop_leaves(point, age, Color.from_string(crop.get("color", "#9cba65"), Color("#9cba65")), crop_style)

func _crop_leaves(point: Vector2, age: float, fruit: Color, style: String) -> void:
	var height := lerpf(5.0, 18.0, age)
	if style in ["wheat", "corn"]:
		height *= 1.42
	_ellipse(point, Vector2(8, 3.4) * age + Vector2(2, 1), Color(0.12, 0.17, 0.07, 0.36), 0, 10)
	for i: int in range(3):
		var spread := float(i - 1)
		var stem := point + Vector2(spread * height * 0.28, -height * (1.0 - absf(spread) * 0.22))
		draw_line(point, stem, Color("#445d32"), 1.1, true)
		_ellipse(stem + Vector2(spread * 2.8, 1), Vector2(height * 0.25, height * 0.18), Color("#589837").lightened(0.08 * i), 0, 9)
		if age > .62:
			var center := stem + Vector2(-spread * .8, -1) if style in ["wheat", "corn"] else point + Vector2(spread * height * .32, -age * 4)
			draw_circle(center, maxf(1.25, (age - .6) * 8), fruit, true, -1., true)

func _rail(from: Vector2, to: Vector2, last: bool) -> void:
	var a := iso(from)
	var b := iso(to)
	draw_line(a + Vector2(1.5, 2), b + Vector2(2, 2), Color(0.23, 0.29, 0.14, .34), 5, true)
	for height: float in [9.0, 17.5]:
		draw_line(a - Vector2(0, height - 2), b - Vector2(0, height - 2), Color("#927957"), 5, true)
		draw_line(a - Vector2(0, height), b - Vector2(0, height), Color("#d7c4a0"), 3.8, true)
		draw_line(a - Vector2(0, height + 1.35), b - Vector2(0, height + 1.35), Color("#f8e6c3"), 1.4, true)
	_post(a)
	if last:
		_post(b)

func _post(point: Vector2) -> void:
	draw_line(point + Vector2(1.6, 0), point + Vector2(1.6, -24), Color("#81694c"), 5.6, true)
	draw_line(point - Vector2(0.9, 0), point - Vector2(0.9, 23), Color("#e5d2ad"), 4.6, true)
	draw_line(point - Vector2(1.8, 4), point - Vector2(1.8, 22), Color("#fff1d3"), 1.6, true)
	var cap := PackedVector2Array([point + Vector2(-4.0, -24), point + Vector2(0, -26),
		point + Vector2(4, -24), point + Vector2(0, -22)])
	draw_colored_polygon(cap, Color("#fff3da"))

func _object(row: Dictionary) -> void:
	var entry: Dictionary = row.item
	var anchor := iso(row.cell)
	var position_key: String = row.get("key", "")
	if entry.get("group", "") == "animals":
		var n := (jitter(int(row.cell.x), int(row.cell.y), 52) - .5) * 11
		anchor += Vector2(n, n * .17)
	var height := float(entry.get("height", 35))
	var box := _draw_object(entry, anchor, height, row.get("tone", Color.WHITE))
	if not position_key.is_empty() and box.has_area():
		hit_regions.append({"box":box.grow_individual(-box.size.x * .14, -box.size.y * .08, -box.size.x * .14, 6), "cell":FarmState.parse_cell(position_key)})

func _draw_object(entry: Dictionary, anchor: Vector2, height: float, tone: Color, shadow := true) -> Rect2:
	var texture: Texture2D = art.get(entry.get("art", ""))
	if texture == null:
		if not entry.is_empty():
			_ellipse(anchor, Vector2(15, 7), Color("#c9bf8b"), 0, 16)
			draw_circle(anchor - Vector2(0, 9), 8.0, Color("#e5cc91"), true, -1., true)
		return Rect2(anchor - Vector2(12, 19), Vector2(24, 24))
	var dimensions := Vector2(height * texture.get_width() / texture.get_height(), height)
	var box := Rect2(anchor - Vector2(dimensions.x * .5, dimensions.y), dimensions)
	if shadow:
		_shadow(anchor + Vector2(dimensions.x * .08, -1), Vector2(dimensions.x * .40, minf(dimensions.x * .13, 18)), .39)
	draw_texture_rect(texture, box, false, tone)
	return box

func _paint_ready() -> void:
	for key: String in model.data.objects:
		var row: Dictionary = model.data.objects[key]
		var entry := model.catalog.item(row.id)
		if entry.has("seconds") and float(row.ready) <= clock:
			var cell := FarmState.parse_cell(key)
			_marker(iso(Vector2(cell)) - Vector2(0, float(entry.height) + 11), 4.1)
	for key: String in model.data.plots:
		var plot: Dictionary = model.data.plots[key]
		if plot.crop != "" and float(plot.ready) <= clock:
			var cell := FarmState.parse_cell(key)
			_marker(iso(Vector2(cell)) + Vector2(29, 0), 2.3)

func _marker(at: Vector2, size: float) -> void:
	var shape := PackedVector2Array([at + Vector2(0, -size), at + Vector2(size, 0),
		at + Vector2(0, size), at - Vector2(size, 0)])
	draw_colored_polygon(shape, Color("#fae39d"))
	if size > 3.0:
		shape.append(shape[0])
		draw_polyline(shape, Color("#6d5129"), 1.4, true)

func _paint_cursor() -> void:
	if model.inside(marked_cell) and marked_cell != focus_cell:
		_outline(iso(Vector2(marked_cell)), Color("#a8ceba"), false)
	if model.inside(focus_cell):
		var center := iso(Vector2(focus_cell))
		_outline(center, Color("#ffebac") if can_use else Color("#f2af83"), true)
		if can_use and not preview.is_empty() and preview.get("art") != "path":
			_draw_object(preview, center, float(preview.get("height", 35)), Color(1, 1, 1, .60), false)

func _outline(center: Vector2, color: Color, fill: bool) -> void:
	var ring := PackedVector2Array()
	for offset: Vector2 in CORNERS:
		ring.append(center + offset * .98)
	if fill:
		draw_colored_polygon(ring, Color(color, .19))
	ring.append(ring[0])
	draw_polyline(ring, Color("#323b26"), 4.0, true)
	draw_polyline(ring, color, 2.0, true)

func _shadow(point: Vector2, radii: Vector2, opacity: float) -> void:
	draw_texture_rect(art.shadow, Rect2(point - radii, radii * 2), false, Color(0.15, 0.23, 0.105, opacity))
