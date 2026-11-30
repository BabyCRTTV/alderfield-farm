class_name FarmView
extends Control

signal used(cell: Vector2i)
signal focus_changed(cell: Vector2i)

const NO_CELL := Vector2i(-100, -100)
const MIN_ZOOM := 0.35
const MAX_ZOOM := 2.35
const CLICK_SLOP := 9.0

var state: FarmState
var stage := SubViewport.new()
var display := TextureRect.new()
var world := Node2D.new()
var cursor_world := Node2D.new()
var land := FarmPaint.new()
var scenery := FarmPaint.new()
var cursor := FarmPaint.new()
var art: Dictionary = {}
var selected := NO_CELL
var hovered := NO_CELL
var tool := "inspect"
var item_preview := ""
var tool_enabled := true
var scale_value := 1.0
var camera_is_centered := true
var world_resolution := 0.80
var surface_size := Vector2.ZERO
var world_position := Vector2.ZERO
var last_draw := 0.0
var known_farm_size := 0
var pointer := Vector2.ZERO
var pointer_active := false
var gamepad_active := false
var mouse_pan := false
var mouse_brush := false
var used_cells: Dictionary = {}
var contacts: Dictionary = {}
var touch_origin := Vector2.ZERO
var touch_moved := false
var growth_signature := 0

func configure(model: FarmState) -> void:
	state = model
	name = "FarmView"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_load_art()
	add_child(stage)
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	stage.size = Vector2i(8, 8)
	stage.disable_3d = true
	stage.add_child(world)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.texture = stage.get_texture()
	add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cursor_world)
	for layer: FarmPaint in [land, scenery, cursor]:
		layer.model = model
		layer.art = art
		if layer == cursor:
			cursor_world.add_child(layer)
		else:
			world.add_child(layer)
	land.layer = "land"
	scenery.layer = "scenery"
	cursor.layer = "cursor"
	resized.connect(_on_resize)
	state.changed.connect(refresh)
	known_farm_size = int(state.data.size)
	world_resolution = float(state.settings.render_scale)
	refresh()
	call_deferred("recenter")

func refresh() -> void:
	var next_resolution := float(state.settings.render_scale)
	if not is_equal_approx(world_resolution, next_resolution):
		world_resolution = next_resolution
		_update_transform()
	var new_size := int(state.data.size)
	if new_size != known_farm_size:
		known_farm_size = new_size
		land.queue_redraw()
		recenter()
	scenery.queue_redraw()
	cursor.queue_redraw()
	_refresh_stage()

func _refresh_stage() -> void:
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE

func _load_art() -> void:
	var names: Array[String] = ["barn", "crop_seedling", "crop_young", "crop_wheat_young"]
	for group: String in state.catalog.by_group:
		for item: Dictionary in state.catalog.by_group[group]:
			var texture_name: String = "crop_" + item.art if group == "crops" else item.art
			if texture_name != "path" and texture_name not in names:
				names.append(texture_name)
	for extra: String in ["pine", "linden", "hedge"]:
		if extra not in names:
			names.append(extra)
	for texture_name: String in names:
		art[texture_name] = state.catalog.sprite(texture_name)
	art["meadow-ground"] = load("res://assets/meadow-ground.webp")
	art["shadow"] = load("res://assets/shadow.webp")
	for i: int in range(6, 9):
		art["ground%d" % i] = load("res://assets/ground%d.webp" % i)

func set_tool(value: String, item := "") -> void:
	tool = value
	item_preview = item
	_update_focus(pointer if pointer_active else Vector2(-10000, -10000))
	cursor.queue_redraw()

func select(cell: Vector2i) -> void:
	selected = cell
	cursor.marked_cell = cell
	cursor.queue_redraw()

func set_interaction(enabled: bool) -> void:
	tool_enabled = enabled
	mouse_brush = false
	mouse_pan = false
	contacts.clear()
	pointer_active = enabled and gamepad_active
	cursor.visible = enabled

func valid_for_work(cell: Vector2i) -> bool:
	return state.inside(cell) and not land.on_water(cell)

func _on_resize() -> void:
	if surface_size == Vector2.ZERO or camera_is_centered:
		recenter()
	else:
		world_position += (size - surface_size) * 0.5
		surface_size = size
		_update_transform()

func recenter() -> void:
	if state == null or size.x < 50:
		return
	surface_size = size
	var width := float(state.data.size)
	var landscape := size.x >= size.y * 1.30
	var side_room := 112.0 if landscape else 225.0
	var vertical_room := 132.0 if landscape else 186.0
	var base := minf((size.x - 38.0) / (width * FarmPaint.TILE.x + side_room),
		(size.y - 96.0) / (width * FarmPaint.TILE.y + vertical_room))
	scale_value = clampf(base, _minimum_zoom(), 1.26)
	camera_is_centered = true
	var middle := FarmPaint.iso(Vector2.ONE * ((width - 1.0) * 0.5 + (0.38 if landscape else 0.0)))
	world_position = Vector2(size.x * 0.5, size.y * 0.51 + (12 if landscape else 23)) - middle * scale_value
	_update_transform()

func zoom(amount: float) -> void:
	_zoom_at(amount, size * 0.5)

func _minimum_zoom() -> float:
	return .25 if OS.has_feature("android") and size.x < 650.0 else MIN_ZOOM

func _zoom_at(amount: float, point: Vector2) -> void:
	camera_is_centered = false
	var updated := clampf(scale_value * amount, _minimum_zoom(), MAX_ZOOM)
	world_position = point - (point - world_position) * (updated / scale_value)
	scale_value = updated
	_update_transform()

func _pan(delta: Vector2) -> void:
	camera_is_centered = false
	world_position += delta
	_update_transform()

func _update_transform() -> void:
	var edge_span := float(known_farm_size) * FarmPaint.TILE.y * scale_value
	var far_edge := maxf(size.x, size.y) * 0.25
	world_position.x = clampf(world_position.x, -edge_span - far_edge, size.x + edge_span + far_edge)
	world_position.y = clampf(world_position.y, -edge_span - far_edge, size.y + far_edge)
	var intended_size := Vector2i((size * world_resolution).round()).max(Vector2i(8, 8))
	if stage.size != intended_size:
		stage.size = intended_size
	world.position = world_position * world_resolution
	world.scale = Vector2.ONE * scale_value * world_resolution
	cursor_world.position = world_position
	cursor_world.scale = Vector2.ONE * scale_value
	_refresh_stage()
	if pointer_active:
		_update_focus(pointer)

func _process(delta: float) -> void:
	if state == null:
		return
	last_draw += delta
	if last_draw >= 0.48:
		last_draw = 0.0
		var updated := _growth_signature()
		if updated != growth_signature:
			growth_signature = updated
			scenery.queue_redraw()
			_refresh_stage()
	if not tool_enabled or not get_window().has_focus():
		return
	var motion := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		motion.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		motion.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		motion.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		motion.y += 1
	var pad := _read_gamepad()
	motion += pad.pan
	if motion.length_squared() > 0.05:
		_pan(-motion.limit_length() * 590.0 * float(state.settings.pan_speed) * delta)
	if pad.cursor.length_squared() > 0.0:
		_enable_gamepad()
		pointer = (pointer + pad.cursor * 670.0 * float(state.settings.cursor_speed) * delta).clamp(Vector2(14, 72), size - Vector2(14, 82))
		_update_focus(pointer)
	if absf(pad.zoom) > .12:
		_zoom_at(pow(2, pad.zoom * delta), pointer if gamepad_active else size * .5)

func _growth_signature() -> int:
	var now := FarmState.timestamp()
	var signature := state.ready_count(now)
	for plot: Dictionary in state.data.plots.values():
		if plot.crop != "" and float(plot.ready) > now:
			signature += floori(12.0 * clampf((now - float(plot.start)) / maxf(0.01, float(plot.ready) - float(plot.start)), 0.0, 1.0))
	return signature

func _read_gamepad() -> Dictionary:
	var result := {"pan":Vector2.ZERO, "cursor":Vector2.ZERO, "zoom":0.0}
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return result
	var device := pads[0]
	result.pan = _deadzone(Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)))
	result.cursor = _deadzone(Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)))
	result.zoom = maxf(0, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT)) - maxf(0, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT))
	return result

static func _deadzone(value: Vector2) -> Vector2:
	var amount := value.length()
	if amount < 0.19:
		return Vector2.ZERO
	return value.normalized() * clampf((amount - .19) / .81, 0, 1)

func _enable_gamepad() -> void:
	if not gamepad_active:
		pointer = size * .5
	gamepad_active = true
	pointer_active = true

func use_gamepad() -> void:
	if not tool_enabled:
		return
	_enable_gamepad()
	_use(pointer)

func _update_focus(at: Vector2) -> void:
	var cell := _cell_at(at)
	var usable := valid_for_work(cell) and (item_preview.is_empty() or state.clear_for_placement(cell))
	if cell != hovered:
		hovered = cell
		focus_changed.emit(cell)
	if cursor.focus_cell != cell or cursor.can_use != usable or cursor.preview.get("id", "") != item_preview:
		cursor.focus_cell = cell
		cursor.can_use = usable
		cursor.preview = state.catalog.item(item_preview)
		cursor.queue_redraw()

func _cell_at(at: Vector2) -> Vector2i:
	var local := (at - world_position) / scale_value
	if tool in ["inspect", "gather", "move", "clear"] and item_preview.is_empty():
		for i: int in range(scenery.hit_regions.size() - 1, -1, -1):
			var hit: Dictionary = scenery.hit_regions[i]
			if hit.box.has_point(local):
				return hit.cell
	var map_coord := FarmPaint.square(local)
	var cell := Vector2i(floori(map_coord.x + 0.5), floori(map_coord.y + 0.5))
	return cell if state.inside(cell) else NO_CELL

func _use(at: Vector2) -> void:
	_update_focus(at)
	if not state.inside(hovered):
		return
	used.emit(hovered)

func _brush(at: Vector2) -> void:
	_update_focus(at)
	if not state.inside(hovered) or used_cells.has(hovered):
		return
	used_cells[hovered] = true
	used.emit(hovered)

func _gui_input(event: InputEvent) -> void:
	if not tool_enabled:
		return
	if event is InputEventScreenTouch:
		_touch(event)
		accept_event()
	elif event is InputEventScreenDrag:
		_touch_drag(event)
		accept_event()
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse(event)

func _mouse(event: InputEventMouse) -> void:
	pointer = event.position
	pointer_active = true
	gamepad_active = false
	if event is InputEventMouseMotion:
		if mouse_pan:
			_pan(event.relative)
		elif mouse_brush:
			_brush(pointer)
		else:
			_update_focus(pointer)
		return
	if not event is InputEventMouseButton:
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var up: bool = (event.button_index == MOUSE_BUTTON_WHEEL_UP) != bool(state.settings.invert_zoom)
				_zoom_at(1.115 if up else 1.0 / 1.115, pointer)
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				mouse_brush = tool in ["till", "sow", "water", "gather"] and item_preview.is_empty()
				used_cells.clear()
				if mouse_brush:
					_brush(pointer)
				else:
					_use(pointer)
			else:
				mouse_brush = false
		MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
			mouse_pan = event.pressed
	accept_event()

func _touch(event: InputEventScreenTouch) -> void:
	gamepad_active = false
	if event.pressed:
		if contacts.is_empty():
			touch_origin = event.position
			touch_moved = false
		else:
			touch_moved = true
		contacts[event.index] = event.position
		return
	if not contacts.has(event.index):
		return
	contacts.erase(event.index)
	if contacts.is_empty() and not touch_moved and not event.canceled:
		pointer = event.position
		pointer_active = true
		_use(pointer)

func _touch_drag(event: InputEventScreenDrag) -> void:
	if not contacts.has(event.index):
		return
	var previous: Vector2 = contacts[event.index]
	contacts[event.index] = event.position
	if contacts.size() == 1:
		if not touch_moved and event.position.distance_to(touch_origin) > CLICK_SLOP:
			touch_moved = true
		if touch_moved:
			_pan(event.position - previous)
		return
	var other := Vector2.ZERO
	for finger: int in contacts:
		if finger != event.index:
			other = contacts[finger]
			break
	var old_span := previous.distance_to(other)
	var new_span := event.position.distance_to(other)
	if old_span > 6.0 and new_span > 6.0:
		_zoom_at(new_span / old_span, (other + previous) * 0.5)
	_pan((event.position - previous) * 0.5)
