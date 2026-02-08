@tool
extends Control
class_name Cursor2D

var user_id: int = 0
var username: String = ""
var user_color: Color = Color.WHITE
var name_label: Label
var cursor_shape: Control
var target_position: Vector2 = Vector2.ZERO
var interpolation_speed: float = 15.0
var is_setup := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100

func _ready() -> void:
	_create_cursor_shape()
	_create_name_label()
	
	if is_setup:
		_apply_style()

func _create_cursor_shape() -> void:
	cursor_shape = Control.new()
	cursor_shape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_shape.custom_minimum_size = Vector2(16, 20)
	add_child(cursor_shape)
	cursor_shape.draw.connect(_draw_cursor)
	cursor_shape.queue_redraw()

func _draw_cursor() -> void:
	var points := PackedVector2Array([
		Vector2(0, 0),
		Vector2(0, 16),
		Vector2(4, 12),
		Vector2(7, 19),
		Vector2(9, 18),
		Vector2(6, 11),
		Vector2(11, 11),
		Vector2(0, 0)
	])
	
	cursor_shape.draw_colored_polygon(points, user_color)
	
	var outline := PackedVector2Array([
		Vector2(0, 0),
		Vector2(0, 16),
		Vector2(4, 12),
		Vector2(7, 19),
		Vector2(9, 18),
		Vector2(6, 11),
		Vector2(11, 11)
	])
	cursor_shape.draw_polyline(outline, Color.BLACK, 1.5)

func _create_name_label() -> void:
	name_label = Label.new()
	name_label.position = Vector2(14, 10)
	name_label.add_theme_font_size_override("font_size", 11)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(name_label)

func _process(delta: float) -> void:
	if target_position != Vector2.ZERO:
		global_position = global_position.lerp(target_position, delta * interpolation_speed)

func setup(participant: Participant) -> void:
	user_id = participant.id
	username = participant.name
	user_color = participant.color
	is_setup = true
	
	if cursor_shape:
		_apply_style()

func _apply_style() -> void:
	if cursor_shape:
		cursor_shape.queue_redraw()
	if name_label:
		name_label.text = username
		name_label.add_theme_color_override("font_color", user_color)

func update_position(pos: Vector2) -> void:
	target_position = pos
