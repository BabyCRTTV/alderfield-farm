extends Node

# Included only in the emulator APK. Real taps use the current screen coordinates.
var elapsed := 0.0

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < .4:
		return
	elapsed = 0.0
	var tree := get_tree()
	var app := tree.current_scene
	if app == null or not is_instance_valid(app.get("hud")):
		return
	var hud: FarmHUD = app.get("hud")
	var view: FarmView = app.get("view")
	var state: FarmState = app.get("state")
	var window := tree.root
	var map_to_screen := Vector2(window.size) / hud.size
	var controls := {}
	var bounds := window.get_visible_rect()
	var offscreen: Array[String] = []
	for node: Node in hud.frame.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree():
			controls[button.text] = _pixels(button.get_global_rect().get_center() * map_to_screen)
			if not bounds.grow(1).encloses(button.get_global_rect()):
				offscreen.append(button.text)
	var cell := Vector2(4, 8)
	var farm_point := view.world_position + FarmPaint.iso(cell) * view.scale_value
	var saved := FarmCatalog.read_json(state.save_path)
	print("ALDERFIELD_ANDROID_CHECK " + JSON.stringify({
		"width": window.size.x, "height": window.size.y, "compact": hud.compact,
		"panel": hud.panel_mode, "tool": view.tool, "controls": controls, "offscreen": offscreen,
		"farm_point": _pixels(farm_point * map_to_screen),
		"saved_harvested": saved.get("stats", {}).get("harvested", 0),
	}))

func _pixels(point: Vector2) -> Array[int]:
	return [roundi(point.x), roundi(point.y)]
