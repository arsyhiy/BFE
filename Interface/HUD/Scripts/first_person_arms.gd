extends Node3D

@export var idle_sway_amount: float = 0.006
@export var idle_sway_speed: float = 1.8
@export var recoil_distance: float = 0.09
@export var recoil_recovery_speed: float = 12.0

var recoil := 0.0
var elapsed := 0.0
var base_position := Vector3.ZERO

@onready var left_arm: MeshInstance3D = $LeftArm
@onready var right_arm: MeshInstance3D = $RightArm
@onready var left_hand: MeshInstance3D = $LeftHand
@onready var right_hand: MeshInstance3D = $RightHand

func _ready() -> void:
	base_position = position

func _process(delta: float) -> void:
	elapsed += delta
	if Input.is_action_just_pressed("play_char_shoot_action"):
		recoil = recoil_distance

	recoil = move_toward(recoil, 0.0, recoil_recovery_speed * delta)
	var sway := sin(elapsed * idle_sway_speed) * idle_sway_amount
	position = base_position + Vector3(sway, absf(sway) * 0.35 - recoil * 0.25, recoil)

	var hand_recoil := recoil * 0.5
	left_arm.position.z = -0.55 + hand_recoil
	right_arm.position.z = -0.55 + hand_recoil
	left_hand.position.z = -0.66 + hand_recoil
	right_hand.position.z = -0.66 + hand_recoil
