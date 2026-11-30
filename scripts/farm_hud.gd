class_name FarmHUD
extends Control

signal tool_selected(id: String)
signal seed_selected(id: String)
signal placement_selected(id: String)
signal zoom_selected(action: String)
signal appearance_changed
signal panel_changed(open: bool)
signal clear_confirmed

const PANEL := Color("#f1d7a2")
const PANEL_LIFT := Color("#fff0cd")
const HOVER := Color("#fff7dd")
const HAIRLINE := Color("#986333")
const INK := Color("#482c1b")
const MUTED := Color("#6b472d")
const GOLD := Color("#864b12")
const ACCENT := Color("#ffd06a")
const DARK_INK := Color("#382413")
const TOOLS := {
	"inspect": ["Inspect", "1", "Pick a tile or farm item to check it."],
	"till": ["Till", "2", "Turn free pasture into a tilled plot."],
	"sow": ["Sow", "3", "Choose a seed and sow it in tilled soil."],
	"water": ["Water", "4", "Water a growing crop to bring harvest forward."],
	"gather": ["Harvest", "5", "Harvest crops or gather from animals and trees."],
	"move": ["Move", "6", "Select a fixture or animal, then a free pasture tile."],
	"clear": ["Clear", "7", "Return a plot or fixture to pasture."]
}

var model: FarmState
var view: FarmView
var ui := 1.0
var text_scale := 1.0
var is_android := OS.has_feature("android")
var compact := false
var safe_insets := Vector4.ZERO
var content_margins: MarginContainer
var file_message: Label
var serif := SystemFont.new()
var sans := SystemFont.new()
var frame: VBoxContainer
var tool_dock: PanelContainer
var reflow_pending := false
var status: Label
var status_info: Label
var gold_total: Label
var date_rank: Label
var ready_total: Label
var fps_label: Label
var saved_label: Label
var toast: PanelContainer
var toast_label: Label
var active_tool_label: Label
var seed_picker: OptionButton
var tool_buttons: Dictionary = {}
var level_bar: ProgressBar
var overlay: ColorRect
var panel: PanelContainer
var panel_title: Label
var menu_tabs: HFlowContainer
var menu_scroll: ScrollContainer
var menu_contents: VBoxContainer
var panel_mode := ""
var market_tab := "crops"
var barn_tab := "goods"
var settings_tab := "display"
var selected_tool := "inspect"
var selected_seed := ""
var selected_placement := ""
var inspect_cell := FarmView.NO_CELL
var last_toast := ""
var toast_until := 0.0
var status_ticks := 0.0
var pending_clear_label := ""
var notification_tween: Tween

func configure(state: FarmState, farm_view: FarmView, seed_id: String) -> void:
	model = state
	view = farm_view
	selected_seed = seed_id
	name = "FarmHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	serif.font_names = PackedStringArray(["Georgia", "DejaVu Serif", "Liberation Serif"])
	sans.font_names = PackedStringArray(["Segoe UI", "DejaVu Sans", "Liberation Sans"])
	if is_android:
		serif.font_names = PackedStringArray(["Noto Serif", "serif"])
		sans.font_names = PackedStringArray(["Roboto", "Noto Sans", "sans-serif"])
	model.changed.connect(_model_changed)
	model.feedback.connect(notify)
	resized.connect(_window_resized)
	rebuild()
	notify("Pick Harvest to clear the ripe rows, then sell your goods at the Barn.", "")

func _size(n: float) -> int:
	return maxi(1, roundi(n * ui))

func _font(n: float) -> int:
	return maxi(10, roundi(n * ui * text_scale))

func _theme() -> Theme:
	var palette := Theme.new()
	palette.default_font = sans
	palette.default_font_size = _font(15)
	palette.set_color("font_color", "Label", INK)
	palette.set_constant("separation", "HBoxContainer", _size(8))
	palette.set_constant("separation", "VBoxContainer", _size(8))
	palette.set_constant("h_separation", "HFlowContainer", _size(7))
	palette.set_constant("v_separation", "HFlowContainer", _size(6))
	for kind: String in ["Button", "OptionButton", "CheckButton"]:
		palette.set_color("font_color", kind, INK)
		palette.set_color("font_hover_color", kind, INK)
		palette.set_color("font_pressed_color", kind, DARK_INK)
		palette.set_color("font_hover_pressed_color", kind, DARK_INK)
		palette.set_color("font_disabled_color", kind, Color("#6b5741"))
		palette.set_color("icon_normal_color", kind, Color.WHITE)
		palette.set_color("icon_hover_color", kind, Color.WHITE)
		palette.set_color("icon_pressed_color", kind, Color.WHITE)
		palette.set_constant("icon_max_width", kind, _size(22))
		var raised := _box(PANEL_LIFT, HAIRLINE, 6, 10, 7)
		raised.set_border_width(SIDE_BOTTOM, _size(2))
		palette.set_stylebox("normal", kind, raised)
		palette.set_stylebox("hover", kind, _box(HOVER, HAIRLINE, 7, 10, 7))
		palette.set_stylebox("pressed", kind, _box(ACCENT, GOLD, 7, 10, 7))
		palette.set_stylebox("disabled", kind, _box(Color("#ddc49c"), Color("#b69266"), 7, 10, 7))
		var outline := _box(Color.TRANSPARENT, GOLD, 7, 0, 0, 2)
		outline.draw_center = false
		palette.set_stylebox("focus", kind, outline)
	for bar_type: String in ["ProgressBar", "HSlider", "VScrollBar"]:
		palette.set_stylebox("background", bar_type, _box(Color("#c1a271"), HAIRLINE, 5, 0, 0))
		palette.set_stylebox("fill", bar_type, _box(Color("#43814b"), Color.TRANSPARENT, 5, 0, 0, 0))
	palette.set_stylebox("slider", "HSlider", _box(Color("#b99769"), HAIRLINE, 5, 0, 4))
	palette.set_stylebox("grabber_area", "HSlider", _box(Color("#43814b"), Color.TRANSPARENT, 5, 0, 4, 0))
	palette.set_stylebox("panel", "PopupMenu", _box(PANEL, HAIRLINE, 8, 7, 7))
	palette.set_stylebox("hover", "PopupMenu", _box(HOVER, ACCENT, 5, 7, 5))
	palette.set_color("font_color", "PopupMenu", INK)
	palette.set_color("font_hover_color", "PopupMenu", INK)
	palette.set_color("font_disabled_color", "PopupMenu", MUTED)
	palette.set_font_size("font_size", "PopupMenu", _font(15))
	return palette

func _box(fill: Color, edge: Color, radius: int, pad_x: int, pad_y: int, border := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(_size(radius))
	style.content_margin_left = _size(pad_x) if pad_x > 0 else 0
	style.content_margin_right = style.content_margin_left
	style.content_margin_top = _size(pad_y) if pad_y > 0 else 0
	style.content_margin_bottom = style.content_margin_top
	return style

func _button(label: String, callback: Callable, minimum := 40) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = _size(maxi(48, minimum) if is_android else minimum)
	button.pressed.connect(callback)
	return button

func _label(value: String, font_size := 15, tone := INK, heading := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", _font(font_size))
	label.add_theme_color_override("font_color", tone)
	if heading:
		label.add_theme_font_override("font", serif)
	return label

func _card(parent: Node, fill := PANEL, pad_x := 12, pad_y := 9) -> PanelContainer:
	var card := PanelContainer.new()
	var skin := _box(fill, HAIRLINE, 9, pad_x, pad_y, _size(2))
	skin.shadow_color = Color(0.16, 0.12, 0.06, .35)
	skin.shadow_size = _size(3)
	skin.shadow_offset = Vector2(0, _size(2))
	card.add_theme_stylebox_override("panel", skin)
	parent.add_child(card)
	return card

func _texture(parent: Node, artwork: Texture2D, dimensions: Vector2) -> TextureRect:
	var graphic := TextureRect.new()
	graphic.texture = artwork
	graphic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	graphic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	graphic.custom_minimum_size = dimensions * ui
	graphic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(graphic)
	return graphic

func _spacer(parent: Node, vertical := false) -> void:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(gap)

func _screen_insets() -> Vector4:
	if not is_android:
		return Vector4.ZERO
	var window := get_window()
	var bounds := Rect2i(window.position, window.size)
	var safe := DisplayServer.get_display_safe_area().intersection(bounds)
	if not safe.has_area() or not bounds.has_area():
		return Vector4.ZERO
	var units := size / Vector2(bounds.size)
	return Vector4((safe.position.x - bounds.position.x) * units.x,
		(safe.position.y - bounds.position.y) * units.y,
		(bounds.end.x - safe.end.x) * units.x, (bounds.end.y - safe.end.y) * units.y)

func _content_size() -> Vector2:
	return size - Vector2(safe_insets.x + safe_insets.z, safe_insets.y + safe_insets.w)

func _fitted_ui_scale(narrow: bool) -> float:
	var requested := float(model.settings.ui_scale)
	var available := _content_size()
	if available.x <= 0.0 or available.y <= 0.0:
		return requested
	var text_growth := maxf(0.0, float(model.settings.text_scale) - 1.0)
	var horizontal := available.x / (424.0 + 64.0 * text_growth) if narrow else available.x / (786.0 + 100.0 * text_growth)
	var vertical := available.y / (475.0 + 52.0 * text_growth)
	return minf(requested, minf(horizontal, vertical))

func _update_margins() -> void:
	content_margins.add_theme_constant_override("margin_left", _size(16) + roundi(safe_insets.x))
	content_margins.add_theme_constant_override("margin_top", _size(16) + roundi(safe_insets.y))
	content_margins.add_theme_constant_override("margin_right", _size(16) + roundi(safe_insets.z))
	content_margins.add_theme_constant_override("margin_bottom", _size(16) + roundi(safe_insets.w))

func _window_resized() -> void:
	if model == null or reflow_pending:
		return
	reflow_pending = true
	_reflow.call_deferred()

func _reflow() -> void:
	reflow_pending = false
	safe_insets = _screen_insets()
	var narrow := is_android and _content_size().x < 650.0
	if narrow != compact or absf(ui - _fitted_ui_scale(narrow)) > 0.02:
		rebuild()
	elif is_instance_valid(tool_dock):
		_update_margins()
		tool_dock.custom_minimum_size.x = minf(_content_size().x - _size(32), _size(885))
		_resize_panel()

func rebuild() -> void:
	safe_insets = _screen_insets()
	compact = is_android and _content_size().x < 650.0
	ui = _fitted_ui_scale(compact)
	text_scale = float(model.settings.text_scale)
	theme = _theme()
	for node: Node in get_children():
		remove_child(node)
		node.queue_free()
	tool_buttons.clear()
	content_margins = MarginContainer.new()
	content_margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content_margins)
	content_margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_update_margins()
	frame = VBoxContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_margins.add_child(frame)
	_build_header()
	_spacer(frame, true)
	_build_footer()
	_build_modal()
	update_tool(selected_tool, selected_seed, selected_placement)
	_update_status()
	_resize_panel()
	if not panel_mode.is_empty():
		overlay.show()
		_populate_panel()
	if not last_toast.is_empty() and toast_until > Time.get_ticks_msec() / 1000.0:
		toast_label.text = last_toast
		toast.show()

func _build_header() -> void:
	var header_parent: Control = frame
	if compact:
		header_parent = VBoxContainer.new()
		header_parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(header_parent)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_parent.add_child(header)
	var brand := _card(header, PANEL, 10, 7)
	if compact:
		brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		brand.custom_minimum_size.x = _size(286)
	var band := HBoxContainer.new()
	brand.add_child(band)
	_texture(band, load("res://assets/icon.png"), Vector2(43, 43))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	band.add_child(titles)
	var farm_name := _label(model.catalog.farm.name, 26, INK, true)
	farm_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	farm_name.custom_minimum_size.x = _size(100 if compact else 200)
	farm_name.tooltip_text = model.catalog.farm.name
	titles.add_child(farm_name)
	var rank_row := HBoxContainer.new()
	titles.add_child(rank_row)
	date_rank = _label("", 12, MUTED)
	rank_row.add_child(date_rank)
	level_bar = ProgressBar.new()
	level_bar.show_percentage = false
	level_bar.custom_minimum_size = Vector2(_size(42 if compact else 66), _size(7))
	level_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank_row.add_child(level_bar)
	if not compact:
		_spacer(header)
	var coin_card := _card(header, PANEL, 11, 7)
	var wallet := HBoxContainer.new()
	coin_card.add_child(wallet)
	_texture(wallet, load("res://assets/tool-coins.png"), Vector2(24, 24))
	var coins := VBoxContainer.new()
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_theme_constant_override("separation", 0)
	wallet.add_child(coins)
	coins.add_child(_label("Coins", 11, MUTED))
	gold_total = _label("", 23, GOLD, true)
	gold_total.custom_minimum_size.x = _size(86 if compact else 42)
	coins.add_child(gold_total)
	var navigation := _card(header_parent if compact else header, PANEL, 7, 7)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	navigation.add_child(buttons)
	for spec: Array in [["Market", "market", "M"], ["Barn", "barn", "B"], ["Settings", "settings", "Esc"]]:
		var button := _button(spec[0], open_panel.bind(spec[1]), 44)
		button.tooltip_text = "%s [%s]" % [spec[0], spec[2]]
		if spec[1] == "settings":
			button.icon = load("res://assets/tool-settings.png")
		if compact:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)

func _build_footer() -> void:
	var footer := VBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(footer)
	var note_row := HBoxContainer.new()
	note_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(note_row)
	var field_note := _card(note_row, PANEL, 12, 8)
	field_note.custom_minimum_size.x = _size(155 if compact else 190)
	if compact:
		field_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", _size(2))
	field_note.add_child(details)
	status = _label("", 17, INK, true)
	status_info = _label("", 12, MUTED)
	status_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(status)
	details.add_child(status_info)
	var toast_parent: Control = footer
	if not compact:
		_spacer(note_row)
		var toast_wrap := VBoxContainer.new()
		toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		toast_wrap.alignment = BoxContainer.ALIGNMENT_END
		note_row.add_child(toast_wrap)
		toast_parent = toast_wrap
	toast = _card(toast_parent, PANEL_LIFT, 11, 8)
	if compact:
		footer.move_child(toast, 0)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = _label("", 13, INK)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.custom_minimum_size.x = _size(150 if compact else 225)
	toast.add_child(toast_label)
	toast.hide()
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_END
	note_row.add_child(right)
	var ready := _card(right, PANEL, 11, 7)
	var ready_text := VBoxContainer.new()
	ready_text.add_theme_constant_override("separation", _size(2))
	ready.add_child(ready_text)
	ready_total = _label("", 15, GOLD, true)
	ready_text.add_child(ready_total)
	saved_label = _label("", 11, MUTED)
	ready_text.add_child(saved_label)
	fps_label = _label("", 11, MUTED)
	ready_text.add_child(fps_label)
	tool_dock = _card(footer, Color("#c49050"), 8, 7)
	var dock_skin := tool_dock.get_theme_stylebox("panel") as StyleBoxFlat
	dock_skin.border_color = Color("#6e432b")
	dock_skin.set_border_width(SIDE_BOTTOM, _size(4))
	tool_dock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tool_dock.custom_minimum_size.x = minf(_content_size().x - _size(32), _size(885))
	var dock := HFlowContainer.new()
	dock.alignment = FlowContainer.ALIGNMENT_CENTER
	tool_dock.add_child(dock)
	var group := ButtonGroup.new()
	for id: String in TOOLS:
		var entry: Array = TOOLS[id]
		var button := _button(entry[0], _choose_tool.bind(id), 44)
		button.custom_minimum_size.x = _size(64)
		button.icon = load("res://assets/tool-%s.png" % id)
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = "%s [%s]\n%s" % [entry[0], entry[1], entry[2]]
		tool_buttons[id] = button
		dock.add_child(button)
	seed_picker = OptionButton.new()
	seed_picker.custom_minimum_size = Vector2(_size(122), _size(48 if is_android else 44))
	seed_picker.item_selected.connect(_seed_from_picker)
	dock.add_child(seed_picker)
	var helper := HBoxContainer.new()
	helper.add_theme_constant_override("separation", _size(4))
	dock.add_child(helper)
	for button_data: Array in [["−","out","Zoom out"],["Center","center","Center the farm [C]"],["+","in","Zoom in"]]:
		var button := _button(button_data[0], _choose_zoom.bind(button_data[1]), 44)
		button.tooltip_text = button_data[2]
		helper.add_child(button)
	active_tool_label = _label("", 12, Color("#fff5d2"))
	active_tool_label.add_theme_color_override("font_shadow_color", Color("#284021"))
	active_tool_label.add_theme_constant_override("shadow_offset_x", 1)
	active_tool_label.add_theme_constant_override("shadow_offset_y", 1)
	active_tool_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	active_tool_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(active_tool_label)

func _choose_tool(value: String) -> void:
	tool_selected.emit(value)

func _choose_zoom(value: String) -> void:
	zoom_selected.emit(value)

func _seed_from_picker(index: int) -> void:
	if index >= 0:
		seed_selected.emit(str(seed_picker.get_item_metadata(index)))

func _sync_seeds() -> void:
	var saved_id := selected_seed
	seed_picker.clear()
	for crop: Dictionary in model.catalog.by_group.crops:
		var count := int(model.data.seeds.get(crop.id, 0))
		var entry := seed_picker.item_count
		seed_picker.add_item("%s  ·  %d" % [crop.name, count])
		seed_picker.set_item_metadata(entry, crop.id)
		seed_picker.set_item_disabled(entry, count == 0)
		if crop.id == saved_id:
			seed_picker.select(entry)

func update_tool(current: String, seed: String, placement: String) -> void:
	var grew := selected_seed != seed
	selected_tool = current
	selected_seed = seed
	selected_placement = placement
	var tool_info: Array = TOOLS.get(current, [])
	if current == "place":
		var item := model.catalog.item(placement)
		active_tool_label.text = "%s  •  %d coins   |   Select an open pasture tile" % [item.get("name", "Place item"), int(item.get("cost", 0))]
		for button: Button in tool_buttons.values():
			button.set_pressed_no_signal(false)
	elif not tool_info.is_empty():
		active_tool_label.text = tool_info[2]
		tool_buttons[current].set_pressed_no_signal(true)
	seed_picker.visible = current == "sow"
	if grew or seed_picker.item_count == 0:
		_sync_seeds()

func inspect(cell: Vector2i) -> void:
	inspect_cell = cell
	_update_status()

func notify(message: String, _cue: String) -> void:
	last_toast = message
	toast_until = Time.get_ticks_msec() / 1000.0 + (6.5 if message.length() > 65 else 3.6)
	if toast_label != null:
		toast_label.text = message
		toast.show()
		if model.settings.motion:
			toast.modulate.a = 0.70
			if is_instance_valid(notification_tween):
				notification_tween.kill()
			notification_tween = create_tween()
			notification_tween.tween_property(toast, "modulate:a", 1.0, .12)
		else:
			toast.modulate.a = 1.0

func _process(delta: float) -> void:
	if model == null:
		return
	status_ticks += delta
	if toast.visible and Time.get_ticks_msec() / 1000.0 >= toast_until:
		toast.hide()
	if status_ticks >= .33:
		status_ticks = 0
		_update_status()

func _model_changed() -> void:
	_update_status()
	if is_instance_valid(seed_picker):
		_sync_seeds()
	if panel_mode in ["market", "barn"]:
		_refresh_rows()

func _update_status() -> void:
	if not is_instance_valid(status):
		return
	var hint: Array = model.summary(inspect_cell, FarmState.timestamp()) if model.inside(inspect_cell) else ["Field notes", "Click a tile to inspect it."]
	status.text = hint[0]
	status_info.text = hint[1]
	date_rank.text = "Day %d   /   Level %d" % [model.day(), model.level()]
	var fill := model.level_progress()
	level_bar.max_value = fill.y
	level_bar.value = fill.x
	level_bar.tooltip_text = "%d of %d XP to the next level" % [fill.x, fill.y]
	gold_total.text = "%d" % int(model.data.coins)
	var count := model.ready_count(FarmState.timestamp())
	ready_total.text = "%d ready" % count
	saved_label.text = "Autosave on" if model.save_problem.is_empty() else "Check save status"
	saved_label.tooltip_text = model.save_problem
	fps_label.visible = model.settings.show_fps
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func _build_modal() -> void:
	overlay = ColorRect.new()
	overlay.color = Color(0.055, 0.09, 0.06, .63)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = _card(overlay, PANEL, 18, 15)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", _size(12))
	panel.add_child(layout)
	var heading := HBoxContainer.new()
	layout.add_child(heading)
	panel_title = _label("", 26, INK, true)
	heading.add_child(panel_title)
	_spacer(heading)
	heading.add_child(_button("Close", close_panel, 38))
	menu_tabs = HFlowContainer.new()
	layout.add_child(menu_tabs)
	menu_scroll = ScrollContainer.new()
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.follow_focus = true
	menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(menu_scroll)
	menu_contents = VBoxContainer.new()
	menu_contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_scroll.add_child(menu_contents)
	overlay.hide()

func _resize_panel() -> void:
	if panel == null:
		return
	var available := _content_size()
	var width := minf(available.x - 30.0, _size(676))
	var height := minf(available.y - 30.0, _size(582))
	panel.position = Vector2(safe_insets.x, safe_insets.y) + (available - Vector2(width, height)) * .5
	panel.size = Vector2(width, height)

func open_panel(which: String) -> void:
	panel_mode = which
	panel_changed.emit(true)
	overlay.show()
	_populate_panel()

func close_panel() -> void:
	if panel_mode.is_empty():
		return
	panel_mode = ""
	overlay.hide()
	panel_changed.emit(false)
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()

func ask_clear(title: String) -> void:
	pending_clear_label = title
	open_panel("clear")

func _populate_panel() -> void:
	_remove_children(menu_tabs)
	var tabs: Array = []
	match panel_mode:
		"market":
			panel_title.text = "Market"
			tabs = [["Seeds", "crops"], ["Livestock", "animals"], ["Orchard", "trees"], ["Decor", "decor"], ["Land", "land"]]
		"barn":
			panel_title.text = "Barn"
			tabs = [["Stored goods", "goods"], ["Milestones", "goals"]]
		"settings":
			panel_title.text = "Settings"
			tabs = [["Display", "display"], ["Controls", "controls"], ["Sound", "sound"], ["Files", "files"]]
		"clear":
			panel_title.text = "Clear tile"
	menu_tabs.visible = not tabs.is_empty()
	var active_tab: String = {"market":market_tab, "barn":barn_tab, "settings":settings_tab}.get(panel_mode, "")
	var initial: Button
	var group := ButtonGroup.new()
	for option: Array in tabs:
		var button := _button(option[0], _select_tab.bind(option[1]), 38)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = option[1] == active_tab
		menu_tabs.add_child(button)
		if button.button_pressed:
			initial = button
	_refresh_rows()
	menu_scroll.scroll_vertical = 0
	if initial == null:
		initial = panel.find_children("*", "Button", true, false)[0] as Button
	initial.grab_focus.call_deferred()

func _select_tab(tab: String) -> void:
	match panel_mode:
		"market":
			market_tab = tab
		"barn":
			barn_tab = tab
		"settings":
			settings_tab = tab
	menu_scroll.scroll_vertical = 0
	_refresh_rows()

func _remove_children(parent: Node) -> void:
	for node: Node in parent.get_children():
		parent.remove_child(node)
		node.queue_free()

func _refresh_rows() -> void:
	var previous_focus := get_viewport().gui_get_focus_owner()
	var restore_focus: StringName = previous_focus.name if previous_focus != null and menu_contents.is_ancestor_of(previous_focus) else &""
	_remove_children(menu_contents)
	match panel_mode:
		"market":
			_market_rows()
		"barn":
			_barn_rows()
		"settings":
			_settings_rows()
		"clear":
			_intro("Return %s to pasture?" % pending_clear_label)
			var confirm := _button("Clear tile", _confirm_clear)
			menu_contents.add_child(confirm)
	if restore_focus != &"":
		for control: Node in menu_contents.find_children("*", "Button", true, false):
			if control.name == restore_focus:
				control.grab_focus.call_deferred()
				break

func _confirm_clear() -> void:
	close_panel()
	clear_confirmed.emit()

func _intro(message: String) -> void:
	var line := _label(message, 14, MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_contents.add_child(line)

func _row(title: String, caption: String, graphic: Texture2D = null) -> HBoxContainer:
	var card := _card(menu_contents, PANEL_LIFT, 10, 7)
	var line := HBoxContainer.new()
	card.add_child(line)
	if graphic != null:
		_texture(line, graphic, Vector2(47, 47))
	var description := VBoxContainer.new()
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.add_theme_constant_override("separation", _size(1))
	var name_label := _label(title, 17, INK, true)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_child(name_label)
	var caption_label := _label(caption, 12, MUTED)
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_child(caption_label)
	line.add_child(description)
	return line

func _market_rows() -> void:
	_intro("%d coins available" % int(model.data.coins))
	if market_tab == "land":
		var farm_size := int(model.data.size)
		var limit := int(model.catalog.farm.maximum_size)
		var content := _row("%d × %d tiles" % [farm_size, farm_size], "One new row and column per purchase")
		var price := model.expansion_cost()
		var next := _button("Expand  ·  %d" % price, model.expand)
		next.name = "Expand"
		next.disabled = farm_size >= limit or int(model.data.coins) < price
		if farm_size >= limit:
			next.text = "Fully expanded"
		content.add_child(next)
		return
	for item: Dictionary in model.catalog.by_group[market_tab]:
		var locked := model.level() < int(item.level)
		var art_id: String = "crop_" + item.art if market_tab == "crops" else item.art
		var detail := ""
		if market_tab == "crops":
			detail = "%s grow time  /  %d coins at sale  /  %d seeds" % [FarmState.format_time(item.seconds), int(item.sell), int(model.data.seeds.get(item.id, 0))]
		elif item.has("seconds"):
			detail = "%s every %s  /  %d coins at sale" % [item.product, FarmState.format_time(item.seconds), int(item.sell)]
		else:
			detail = "Place on open pasture"
		var content := _row(item.name, detail, view.art.get(art_id))
		var price := int(item.cost)
		if locked:
			var level_requirement := _label("Level %d" % int(item.level), 13, GOLD)
			level_requirement.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			content.add_child(level_requirement)
		elif market_tab == "crops":
			var purchase := _button("1  ·  %d" % price, model.purchase_seeds.bind(item.id, 1))
			purchase.name = "Buy_" + item.id
			purchase.disabled = int(model.data.coins) < price
			content.add_child(purchase)
			var bulk := _button("5  ·  %d" % (price * 5), model.purchase_seeds.bind(item.id, 5))
			bulk.name = "Bulk_" + item.id
			bulk.disabled = int(model.data.coins) < price * 5
			content.add_child(bulk)
		else:
			var purchase := _button("Place  ·  %d" % price, _start_placement.bind(item.id))
			purchase.name = "Place_" + item.id
			purchase.disabled = int(model.data.coins) < price
			content.add_child(purchase)

func _start_placement(id: String) -> void:
	close_panel()
	placement_selected.emit(id)

func _barn_rows() -> void:
	if barn_tab == "goals":
		for item: Dictionary in model.catalog.milestones:
			var count := int(model.data.stats.get(item.stat, 0))
			var caption := "%s   ·   %d / %d" % [FarmState.MILESTONE_ACTIONS[item.stat], mini(count, int(item.target)), int(item.target)]
			var line := _row(item.name, caption)
			var button := _button("Claim  ·  %d" % int(item.reward), model.claim.bind(item.id))
			button.name = "Claim_" + item.id
			button.disabled = count < int(item.target) or model.data.claimed.has(item.id)
			if model.data.claimed.has(item.id):
				button.text = "Claimed"
			line.add_child(button)
		return
	var value := 0
	for id: String in model.data.stock:
		var quantity := int(model.data.stock[id])
		if quantity > 0:
			value += quantity * int(model.catalog.product(id).get("sell", 1))
	if value == 0:
		_intro("Harvest crops and gather eggs, milk, wool, and fruit to fill the barn.")
		return
	var total := _row("Farm stock", "%d coins in stored goods" % value)
	var sell_all := _button("Sell everything", model.sell_all)
	sell_all.name = "SellEverything"
	total.add_child(sell_all)
	for id: String in model.data.stock:
		var count := int(model.data.stock[id])
		if count < 1:
			continue
		var product: Dictionary = model.catalog.product(id)
		var art_id: String = product.get("art", "")
		var content := _row("%d × %s" % [count, product.name], "%d coins each" % int(product.get("sell", 1)), view.art.get(art_id) if id.begins_with("product:") else view.art.get("crop_" + art_id))
		var single := _button("Sell one", model.sell.bind(id, 1))
		single.name = "SellOne_" + id.replace(":", "_")
		content.add_child(single)
		if count > 1:
			var stack := _button("Sell %d" % count, model.sell.bind(id, count))
			stack.name = "SellStack_" + id.replace(":", "_")
			content.add_child(stack)

func _settings_rows() -> void:
	match settings_tab:
		"display":
			if not is_android:
				_option("Window mode", "Display", "fullscreen", [["Windowed", false], ["Fullscreen", true]])
			_option("UI scale", "Button and panel size. Small windows use compact spacing.", "ui_scale", [["80%", .8], ["90%", .9], ["100%", 1.0], ["110%", 1.1], ["125%", 1.25], ["150%", 1.5]])
			_option("Text size", "Adjust labels separately from panel size", "text_scale", [["85%", .85], ["100%", 1.0], ["115%", 1.15], ["130%", 1.3], ["150%", 1.5]])
			_option("Frame limit", "60 FPS is the default", "fps", [["30 FPS", 30], ["60 FPS", 60], ["120 FPS", 120]])
			_option("Farm rendering scale", "Adjust field detail while keeping menus sharp", "render_scale", [["60%", .6], ["80%", .8], ["100%", 1.0]])
			if not is_android:
				_toggle("VSync", "Sync rendering to the display refresh", "vsync")
			_toggle("FPS counter", "Display the current frame rate", "show_fps")
			_toggle("Ready markers", "Mark crops and goods that can be gathered", "ready_markers")
			_toggle("Interface motion", "Fade in notifications", "motion")
		"controls":
			_intro("Mouse: click to use a tool, right-drag to pan, scroll to zoom.")
			_intro("Keyboard: 1–7 tools, WASD or arrows pan, M market, B barn, C center, Esc settings.")
			_intro("Touch: tap to use a tool, drag to pan, pinch to zoom.")
			_intro("Gamepad: left stick pans, right stick aims, A uses the tool, LB/RB switch tools, D-pad left/right switches seeds while sowing, LT/RT zoom, X market, Y barn, Menu settings. In menus use the D-pad, A and B.")
			_option("Camera speed", "Keyboard and gamepad panning", "pan_speed", [["Slow", .75], ["Standard", 1.0], ["Fast", 1.4]])
			_option("Gamepad cursor speed", "Right-stick movement", "cursor_speed", [["Slow", .75], ["Standard", 1.0], ["Fast", 1.4]])
			_toggle("Reverse mouse zoom", "Change the scroll wheel direction", "invert_zoom")
		"sound":
			_slider("Farm ambience", "Meadow wind and birds", "ambience")
			_slider("Action sounds", "Tools, harvesting, and selling", "effects")
		"files":
			_files_rows()

func _files_rows() -> void:
	for note: String in model.catalog.notices:
		_intro(note)
	if not model.save_problem.is_empty():
		_intro(model.save_problem)
	if is_android:
		_intro("Copy game data to a text editor, make your changes, then paste the JSON here. Reopen the game to apply it.")
		file_message = _label("", 14, GOLD)
		file_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		menu_contents.add_child(file_message)
		_mobile_data_row("Catalog", "Prices, timers, and items", "catalog.json")
		_mobile_data_row("Starter layout", "Layout for a new farm", "starter.json")
	else:
		_intro("Edit catalog.json for balance and items or starter.json for new farm layouts. Restart to reload your changes.")
		var data_row := _row("Game data", "Editable JSON and optional PNG replacements")
		data_row.add_child(_button("Open data folder", _open_folder.bind(model.catalog.data_dir)))
		var save_row := _row("Local save", "Farm and settings are stored as JSON")
		save_row.add_child(_button("Open save folder", _open_folder.bind(ProjectSettings.globalize_path("user://"))))
	var build_version := FileAccess.get_file_as_string("res://VERSION").strip_edges()
	var app_data := _row("Version", "Alderfield Farm  •  " + build_version)
	app_data.add_child(_button("Save farm", _manual_save))

func _mobile_data_row(title: String, detail: String, name: String) -> void:
	var row := _row(title, detail)
	var actions: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	actions.add_child(_button("Copy JSON", _copy_data.bind(name)))
	actions.add_child(_button("Paste JSON", _paste_data.bind(name)))
	row.add_child(actions)

func _copy_data(name: String) -> void:
	var source := model.catalog.data_dir.path_join(name)
	if not FileAccess.file_exists(source):
		source = "res://game-data".path_join(name)
	DisplayServer.clipboard_set(FileAccess.get_file_as_string(source))
	file_message.text = "%s copied." % name

func _paste_data(name: String) -> void:
	var raw := DisplayServer.clipboard_get()
	var document: Variant = JSON.parse_string(raw) if raw.length() <= 1000000 else null
	if not document is Dictionary or not model.catalog.accepts_override(name, document):
		file_message.text = "Copy a valid %s before pasting." % name
		return
	var folder := model.catalog.data_dir
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not FarmState._write(folder.path_join(name), document):
		file_message.text = "Could not save %s." % name
		return
	file_message.text = "%s saved. Reopen the game to apply it." % name

func _setting_value(key: String, value: Variant) -> void:
	model.set_setting(key, value)
	appearance_changed.emit()
	if key in ["ui_scale", "text_scale"]:
		rebuild.call_deferred()

func _option(title: String, caption: String, key: String, choices: Array) -> void:
	var line := _row(title, caption)
	var choice := OptionButton.new()
	choice.custom_minimum_size = Vector2(_size(112), _size(48 if is_android else 39))
	for i: int in range(choices.size()):
		choice.add_item(choices[i][0])
		choice.set_item_metadata(i, choices[i][1])
		if choices[i][1] == model.settings[key] or is_same(choices[i][1], model.settings[key]):
			choice.select(i)
	choice.item_selected.connect(func(i: int) -> void: _setting_value(key, choice.get_item_metadata(i)))
	line.add_child(choice)

func _toggle(title: String, caption: String, key: String) -> void:
	var line := _row(title, caption)
	var box := CheckButton.new()
	box.text = "On" if model.settings[key] else "Off"
	box.button_pressed = model.settings[key]
	box.custom_minimum_size.y = _size(48 if is_android else 39)
	box.toggled.connect(func(value: bool) -> void:
		box.text = "On" if value else "Off"
		_setting_value(key, value)
	)
	line.add_child(box)

func _slider(title: String, caption: String, key: String) -> void:
	var line := _row(title, caption)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(_size(140), _size(43))
	slider.step = .05
	slider.max_value = 1.0
	slider.value = model.settings[key]
	slider.value_changed.connect(func(value: float) -> void: _setting_value(key, value))
	line.add_child(slider)

func _open_folder(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	if OS.shell_open(path) != OK:
		_intro(path)

func _manual_save() -> void:
	if model.save_farm():
		notify("Farm saved", "click")
	else:
		_intro(model.save_problem)
