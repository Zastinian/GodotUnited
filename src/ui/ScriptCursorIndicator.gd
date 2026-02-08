@tool
extends Control
class_name ScriptCursorIndicator

var user_id: int = 0
var username: String = ""
var user_color: Color = Color.WHITE
var target_line: int = 0
var current_line: int = 0
var script_path: String = ""

var line_indicator: ColorRect
var name_label: Label
var tooltip_panel: Panel
var is_visible_in_editor := false

const INDICATOR_WIDTH := 4
const LINE_HEIGHT := 22
const FADE_DURATION := 0.15

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100

func _ready() -> void:
	_create_line_indicator()
	_create_tooltip()
	visible = false

func _process(delta: float) -> void:
	if not is_visible_in_editor:
		return
	
	if current_line != target_line:
		current_line = target_line
		_update_indicator_position()

func setup(participant: Participant) -> void:
	user_id = participant.id
	username = participant.name
	user_color = participant.color
	script_path = participant.current_script
	target_line = participant.script_line
	
	_apply_style()
	is_visible_in_editor = true
	visible = true

func update_from_participant(participant: Participant) -> void:
	script_path = participant.current_script
	target_line = participant.script_line
	
	if user_color != participant.color:
		user_color = participant.color
		_apply_style()

func hide_indicator() -> void:
	is_visible_in_editor = false
	visible = false

func show_indicator() -> void:
	is_visible_in_editor = true
	visible = true

func _create_line_indicator() -> void:
	line_indicator = ColorRect.new()
	line_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_indicator.custom_minimum_size = Vector2(INDICATOR_WIDTH, LINE_HEIGHT - 2)
	line_indicator.size = Vector2(INDICATOR_WIDTH, LINE_HEIGHT - 2)
	add_child(line_indicator)

func _create_tooltip() -> void:
	tooltip_panel = Panel.new()
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_panel.visible = true
	add_child(tooltip_panel)
	
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.15, 0.15, 0.95)
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	tooltip_panel.add_theme_stylebox_override("panel", style)
	
	name_label = Label.new()
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 11)
	tooltip_panel.add_child(name_label)
	
	name_label.position = Vector2(6, 3)

func _apply_style() -> void:
	if line_indicator:
		line_indicator.color = user_color
	if name_label:
		name_label.text = username
		name_label.add_theme_color_override("font_color", user_color)
		var text_size := name_label.get_theme_font("font").get_string_size(username, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		tooltip_panel.size = Vector2(text_size.x + 12, text_size.y + 6)

func _update_indicator_position() -> void:
	var y_pos := (current_line - 1) * LINE_HEIGHT
	position.y = y_pos
	
	line_indicator.position = Vector2(0, 1)
	tooltip_panel.position = Vector2(INDICATOR_WIDTH + 4, 0)

func get_current_script() -> String:
	return script_path
