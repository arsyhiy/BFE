
extends Node2D

const BG = Color("#000000")
const FG = Color("#ffb347")

func _draw():
	# Фон
	draw_rect(
		Rect2(Vector2.ZERO, Vector2(640, 480)),
		BG
	)

	# Комната
	draw_line(
		Vector2(100, 100),
		Vector2(400, 100),
		FG
	)
	draw_line(
		Vector2(400, 100),
		Vector2(400, 350),
		FG
	)
	draw_line(
		Vector2(400, 350),
		Vector2(100, 350),
		FG
	)
	draw_line(
		Vector2(100, 350),
		Vector2(100, 100),
		FG
	)

	# Игрок
	draw_circle(
		Vector2(250, 220),
		8,
		FG
	)

	# Монстр
	draw_rect(
		Rect2(330, 200, 16, 16),
		FG
	)
