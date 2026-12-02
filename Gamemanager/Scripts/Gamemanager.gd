#extends Node
#
## Состояние игры
#enum GameState {
	#MENU,
	#PLAYING,
	#PAUSED,
	#GAME_OVER
#}
#
#var current_state: GameState = GameState.MENU
#
## Игровое время
#var elapsed_time: float = 0.0
#
#
#func _ready() -> void:
	#start_game()
#
#
#func _process(delta: float) -> void:
	#if current_state == GameState.PLAYING:
		#elapsed_time += delta
#
#
## Начало игры
#func start_game() -> void:
	#current_state = GameState.PLAYING
	#elapsed_time = 0.0
	#get_tree().paused = false
	#print("Game started")
#
#
## Пауза
#func pause_game() -> void:
	#if current_state != GameState.PLAYING:
		#return
#
	#current_state = GameState.PAUSED
	#get_tree().paused = true
	#print("Game paused")
#
#
## Продолжение игры
#func resume_game() -> void:
	#if current_state != GameState.PAUSED:
		#return
#
	#current_state = GameState.PLAYING
	#get_tree().paused = false
	#print("Game resumed")
#
#
## Завершение игры
#func game_over() -> void:
	#current_state = GameState.GAME_OVER
	#get_tree().paused = false
	#print("Game over")
#
#
## Перезапуск уровня
#func restart_game() -> void:
	#get_tree().paused = false
	#get_tree().reload_current_scene()
