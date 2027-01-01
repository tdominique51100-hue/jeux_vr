extends Control
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UI.make_theme()
	get_tree().quit_on_go_back = false
	Game.root = self
	Game.go("menu")
