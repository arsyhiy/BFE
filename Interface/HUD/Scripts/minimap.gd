extends Control

@export var world_size: float = 5000.0
@export var spawn_area_size: float = 1000.0
@export var map_size: float = 240.0

var player: CharacterBody3D
var map_origin := Vector2(10.0, 10.0)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	player = get_parent().get_parent() as CharacterBody3D
	queue_redraw()

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(map_origin, Vector2(map_size, map_size))
	var panel_rect := Rect2(0.0, 0.0, map_size + 20.0, map_size + 48.0)
	var background := Color(0.015, 0.025, 0.015, 0.88)
	var grid_color := Color(0.45, 0.65, 0.35, 0.35)
	var border_color := Color(0.75, 0.9, 0.65, 0.9)
	var spawn_color := Color(0.95, 0.8, 0.25, 0.8)

	draw_style_box(_make_panel_style(background, border_color), panel_rect)
	draw_rect(rect, Color(0.08, 0.16, 0.07, 0.95), true)

	for step in range(1, 10):
		var offset := map_size * float(step) / 10.0
		draw_line(Vector2(rect.position.x + offset, rect.position.y), Vector2(rect.position.x + offset, rect.end.y), grid_color, 1.0)
		draw_line(Vector2(rect.position.x, rect.position.y + offset), Vector2(rect.end.x, rect.position.y + offset), grid_color, 1.0)

	var spawn_offset := (world_size - spawn_area_size) / (world_size * 2.0) * map_size
	var spawn_length := spawn_area_size / world_size * map_size
	draw_rect(Rect2(rect.position + Vector2(spawn_offset, spawn_offset), Vector2(spawn_length, spawn_length)), spawn_color, false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(15.0, 267.0), "MAP 5 x 5 KM", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, border_color)
	draw_string(ThemeDB.fallback_font, Vector2(145.0, 267.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, border_color)
	draw_line(Vector2(155.0, 260.0), Vector2(155.0, 246.0), border_color, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(155.0, 242.0), Vector2(151.0, 250.0), Vector2(159.0, 250.0)]), border_color)

	if not is_instance_valid(player):
		return

	var half_world := world_size * 0.5
	var player_position := player.global_position
	var player_map_position := rect.position + Vector2(
		clampf((player_position.x + half_world) / world_size, 0.0, 1.0) * map_size,
		clampf((player_position.z + half_world) / world_size, 0.0, 1.0) * map_size
	)
	var forward := -player.global_basis.z
	var direction := Vector2(forward.x, forward.z).normalized()
	var marker_tip := player_map_position + direction * 11.0
	var side := Vector2(-direction.y, direction.x) * 5.0

	draw_colored_polygon(PackedVector2Array([
		marker_tip,
		player_map_position - direction * 6.0 + side,
		player_map_position - direction * 6.0 - side
	]), Color(0.95, 0.25, 0.15, 1.0))
	draw_circle(player_map_position, 3.0, Color.WHITE)

func _make_panel_style(background: Color, border_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border_color
	style.set_border_width_all(2)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style
