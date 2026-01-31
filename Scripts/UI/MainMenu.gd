extends Control

@onready var address_input: LineEdit = $VBoxContainer/AddressInput
@onready var host_btn: Button = $VBoxContainer/HostButton
@onready var join_btn: Button = $VBoxContainer/JoinButton

func _ready() -> void:
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)

func _on_host_pressed() -> void:
	Global.should_host = true
	_start_game()

func _on_join_pressed() -> void:
	Global.should_host = false
	Global.join_address = address_input.text
	if Global.join_address.is_empty():
		Global.join_address = "127.0.0.1"
	_start_game()

func _start_game() -> void:
	get_tree().change_scene_to_file("res://Scenes/BasicFPSTest.tscn")
