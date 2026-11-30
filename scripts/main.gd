extends Control

const TOOL_ORDER := ["inspect", "till", "sow", "water", "gather", "move", "clear"]
const CUES := {
	"click":preload("res://assets/click.wav"), "plant":preload("res://assets/plant.wav"),
	"gather":preload("res://assets/gather.wav"), "coin":preload("res://assets/coin.wav")
}

var state: FarmState
var view: FarmView
var hud: FarmHUD
var save_timer: Timer
var ambient: AudioStreamPlayer
var effects: AudioStreamPlayer
var tool := "inspect"
var seed_id := "turnip"
var place_id := ""
var held_item := FarmView.NO_CELL
var clear_target := FarmView.NO_CELL
var last_effect := 0

func _ready() -> void:
	get_tree().auto_accept_quit = false
	if OS.has_feature("android"):
		get_tree().quit_on_go_back = false
		var window := get_window()
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		window.size_changed.connect(_fit_android_viewport)
		_fit_android_viewport()
	state = FarmState.new(FarmCatalog.new())
	for crop: Dictionary in state.catalog.by_group.crops:
		if int(state.data.seeds.get(crop.id, 0)) > 0:
			seed_id = crop.id
			break
	view = FarmView.new()
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.configure(state)
	hud = FarmHUD.new()
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.configure(state, view, seed_id)
	hud.tool_selected.connect(set_tool)
	hud.seed_selected.connect(_seed_selected)
	hud.placement_selected.connect(_placement)
	hud.zoom_selected.connect(_zoom_request)
	hud.appearance_changed.connect(_apply_settings)
	hud.panel_changed.connect(_panel_changed)
	hud.clear_confirmed.connect(_clear_confirmed)
	view.used.connect(_work)
	view.focus_changed.connect(_hover)
	save_timer = Timer.new()
	save_timer.one_shot = true
	save_timer.wait_time = .22
	save_timer.timeout.connect(state.save_farm)
	add_child(save_timer)
	state.changed.connect(_queue_save)
	if DisplayServer.get_name() != "headless":
		_make_audio()
		state.feedback.connect(_play_effect)
	_apply_settings()
	if not FileAccess.file_exists(state.save_path) and state.save_problem.is_empty():
		state.save_farm()

func _fit_android_viewport() -> void:
	var window := get_window()
	var aspect := float(window.size.x) / maxf(float(window.size.y), 1.0)
	var canvas := Vector2i(850, 520)
	if aspect < .89:
		canvas = Vector2i(440, 700)
	elif aspect < 1.48:
		canvas = Vector2i(740, 580)
	if window.content_scale_size != canvas:
		window.content_scale_size = canvas

func _exit_tree() -> void:
	if is_instance_valid(ambient):
		ambient.stop()
	if is_instance_valid(effects):
		effects.stop()

func _make_audio() -> void:
	var recording := load("res://assets/meadow.ogg").duplicate() as AudioStreamOggVorbis
	recording.loop = true
	ambient = AudioStreamPlayer.new()
	ambient.stream = recording
	add_child(ambient)
	effects = AudioStreamPlayer.new()
	effects.max_polyphony = 2
	add_child(effects)

func _apply_settings() -> void:
	Engine.max_fps = int(state.settings.fps)
	if DisplayServer.get_name() != "headless" and not OS.has_feature("android"):
		var fullscreen: bool = state.settings.fullscreen
		if fullscreen != (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if state.settings.vsync else DisplayServer.VSYNC_DISABLED)
	if ambient != null:
		ambient.volume_db = linear_to_db(maxf(.001, state.settings.ambience))
		if float(state.settings.ambience) <= 0.0:
			ambient.stop()
		elif not ambient.playing:
			ambient.play()
		effects.volume_db = linear_to_db(maxf(.001, state.settings.effects))
	view.refresh()

func _play_effect(_message: String, cue: String) -> void:
	if not CUES.has(cue) or float(state.settings.effects) <= 0 or Time.get_ticks_msec() - last_effect < 85:
		return
	last_effect = Time.get_ticks_msec()
	effects.stream = CUES[cue]
	effects.play()

func _queue_save() -> void:
	if save_timer.is_stopped():
		save_timer.start()

func _notification(what: int) -> void:
	if state == null:
		return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_flush_pending_save()
			get_tree().quit()
		NOTIFICATION_APPLICATION_PAUSED:
			_flush_pending_save()
		NOTIFICATION_APPLICATION_RESUMED:
			if OS.has_feature("android") and is_instance_valid(hud):
				_fit_android_viewport()
				view.set_interaction(hud.panel_mode.is_empty())
				view.refresh()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if OS.has_feature("android") and is_instance_valid(hud):
				if not hud.panel_mode.is_empty():
					hud.close_panel()
				elif tool == "place" or held_item != FarmView.NO_CELL:
					set_tool("inspect")
				else:
					_flush_pending_save()
					get_tree().quit()

func _flush_pending_save() -> void:
	if is_instance_valid(save_timer) and not save_timer.is_stopped():
		save_timer.stop()
		state.save_farm()

func _panel_changed(open: bool) -> void:
	view.set_interaction(not open)

func _seed_selected(id: String) -> void:
	seed_id = id
	set_tool("sow")

func _placement(id: String) -> void:
	place_id = id
	set_tool("place")

func set_tool(next: String) -> void:
	if next != "place":
		place_id = ""
	if next != "move":
		held_item = FarmView.NO_CELL
	tool = next
	view.set_tool(tool, place_id)
	hud.update_tool(tool, seed_id, place_id)

func _zoom_request(action: String) -> void:
	match action:
		"in":
			view.zoom(1.18)
		"out":
			view.zoom(1.0 / 1.18)
		"center":
			view.recenter()

func _hover(cell: Vector2i) -> void:
	if state.inside(cell):
		hud.inspect(cell)
	elif state.inside(view.selected):
		hud.inspect(view.selected)

func _work(cell: Vector2i) -> void:
	if not state.inside(cell):
		return
	if tool != "move" or held_item == FarmView.NO_CELL:
		view.select(cell)
	hud.inspect(cell)
	if tool == "inspect":
		var object: Dictionary = state.data.objects.get(FarmState.cell_key(cell), {})
		if object.get("id", "") == "barn":
			hud.open_panel("barn")
		return
	if not state.data.objects.has(FarmState.cell_key(cell)) and not view.valid_for_work(cell):
		hud.notify("Choose a tile on dry land.", "")
		return
	match tool:
		"till":
			state.till(cell)
		"sow":
			state.sow(cell, seed_id)
		"water":
			state.water(cell)
		"gather":
			state.gather(cell)
		"place":
			if state.place(cell, place_id):
				set_tool("inspect")
		"move":
			_move(cell)
		"clear":
			_ask_clear(cell)

func _move(cell: Vector2i) -> void:
	if held_item == FarmView.NO_CELL:
		if not state.data.objects.has(FarmState.cell_key(cell)):
			hud.notify("Select an animal or farm fixture to move.", "")
			return
		held_item = cell
		hud.notify("Choose an open pasture tile for this item.", "")
	elif held_item == cell:
		held_item = FarmView.NO_CELL
		hud.notify("Move canceled", "")
	elif state.move(held_item, cell):
		held_item = FarmView.NO_CELL
		view.select(cell)

func _ask_clear(cell: Vector2i) -> void:
	var key := FarmState.cell_key(cell)
	var object: Dictionary = state.data.objects.get(key, {})
	if object.get("id", "") == "barn" or (object.is_empty() and not state.data.plots.has(key)):
		hud.notify("Choose a plot or a removable farm item.", "")
		return
	clear_target = cell
	hud.ask_clear(state.summary(cell, FarmState.timestamp())[0])

func _clear_confirmed() -> void:
	if state.inside(clear_target):
		state.remove(clear_target)
	clear_target = FarmView.NO_CELL

func _input(event: InputEvent) -> void:
	if not is_instance_valid(hud) or not hud.panel_mode.is_empty():
		return
	if event is InputEventJoypadButton and event.pressed and _gamepad(event.button_index):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(hud):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if _key(key):
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		if _gamepad(event.button_index):
			get_viewport().set_input_as_handled()

func _key(key: int) -> bool:
	if not hud.panel_mode.is_empty():
		if key == KEY_ESCAPE:
			hud.close_panel()
			return true
		return false
	if key >= KEY_1 and key <= KEY_7:
		set_tool(TOOL_ORDER[key - KEY_1])
		return true
	match key:
		KEY_M:
			hud.open_panel("market")
		KEY_B:
			hud.open_panel("barn")
		KEY_C:
			view.recenter()
		KEY_ESCAPE:
			if tool == "place" or held_item != FarmView.NO_CELL:
				set_tool("inspect")
			else:
				hud.open_panel("settings")
		KEY_EQUAL, KEY_KP_ADD:
			view.zoom(1.18)
		KEY_MINUS, KEY_KP_SUBTRACT:
			view.zoom(1.0 / 1.18)
		_:
			return false
	return true

func _gamepad(button: int) -> bool:
	if not hud.panel_mode.is_empty():
		if button in [JOY_BUTTON_B, JOY_BUTTON_START]:
			hud.close_panel()
			return true
		return false
	match button:
		JOY_BUTTON_A:
			view.use_gamepad()
		JOY_BUTTON_B:
			set_tool("inspect")
		JOY_BUTTON_X:
			hud.open_panel("market")
		JOY_BUTTON_Y:
			hud.open_panel("barn")
		JOY_BUTTON_START:
			hud.open_panel("settings")
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			if tool != "sow":
				return false
			_cycle_seed(1 if button == JOY_BUTTON_DPAD_RIGHT else -1)
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			var previous := maxi(0, TOOL_ORDER.find(tool))
			var direction := 1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1
			set_tool(TOOL_ORDER[posmod(previous + direction, TOOL_ORDER.size())])
		_:
			return false
	return true

func _cycle_seed(direction: int) -> void:
	var seeds: Array[String] = []
	for crop: Dictionary in state.catalog.by_group.crops:
		if int(state.data.seeds.get(crop.id, 0)) > 0:
			seeds.append(crop.id)
	if not seeds.is_empty():
		var index := seeds.find(seed_id)
		_seed_selected(seeds[posmod(index + direction, seeds.size())])
