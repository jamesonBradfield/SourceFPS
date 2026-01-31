extends Node

@export var network_manager: NetworkManager

func _ready() -> void:
	# Small delay to ensure everything is initialized
	await get_tree().process_frame
	
	if Global.should_host:
		network_manager.host_game(Global.port)
	else:
		network_manager.join_game(Global.join_address, Global.port)
