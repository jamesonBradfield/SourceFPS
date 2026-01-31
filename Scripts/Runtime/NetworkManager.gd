extends Node
class_name NetworkManager

## Handles basic networking: Host, Join, and Player Spawning.
## Automatically spawns a player for every connected peer using MultiplayerSpawner.

@export var player_scene: PackedScene = preload("res://Scenes/FPSController.tscn")
@export var spawn_point: Node3D # Optional: Where to spawn players

var _spawner: MultiplayerSpawner

func _ready() -> void:
	# Setup MultiplayerSpawner dynamically
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "PlayerSpawner"
	_spawner.spawn_function = _spawn_player_node
	add_child(_spawner)
	
	# The spawner will sync children of the Level Root (Parent of this node)
	# ensuring players are added to the same path on all clients.
	if get_parent():
		_spawner.spawn_path = get_parent().get_path()
	
	# Connect Signals
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

# --- PUBLIC API ---

func host_game(port: int = 7777) -> void:
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_server(port)
	if error != OK:
		push_error("Failed to host: " + str(error))
		return
		
	multiplayer.multiplayer_peer = peer
	print("Hosting on port %d..." % port)
	
	# Spawn Host's player immediately
	add_player(1)

func join_game(address: String = "127.0.0.1", port: int = 7777) -> void:
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(address, port)
	if error != OK:
		push_error("Failed to join: " + str(error))
		return
		
	multiplayer.multiplayer_peer = peer
	print("Joining %s:%d..." % [address, port])

func add_player(peer_id: int) -> void:
	# Wrapper for spawner to be explicit
	_spawner.spawn(peer_id)

# --- SIGNAL HANDLERS ---

func _on_peer_connected(id: int) -> void:
	# Only the server spawns players
	if multiplayer.is_server():
		print("Peer connected: %d. Spawning player..." % id)
		add_player(id)

func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		print("Peer disconnected: %d. Removing player..." % id)
		# We need to find the node at the spawn path with the name str(id)
		var player = get_node_or_null(str(_spawner.spawn_path) + "/" + str(id))
		if player:
			player.queue_free()

# --- SPAWN LOGIC ---

## Custom spawn function called by MultiplayerSpawner
## data is passed from .spawn(data)
func _spawn_player_node(data: Variant) -> Node:
	var id := int(data)
	var player := player_scene.instantiate()
	
	# CRITICAL: Name must match Peer ID for authority to work
	player.name = str(id)
	player.set_multiplayer_authority(id)
	
	# Input Assignment for Local Testing
	# Note: In a real decoupled system, InputDevice management might be separate.
	if id == multiplayer.get_unique_id():
		# Local player - assign explicit input device
		var joys := Input.get_connected_joypads()
		if joys.size() > 0:
			# First connected controller
			player.input_device_id = joys[0]
		else:
			# Keyboard/Mouse only (no joystick input)
			player.input_device_id = -1
		
		# Optional: For local multi-instance testing, offset device by peer index.
		# Enables: Host -> Device 0, Client -> Device 1, etc.
		# Uncomment to test split inputs across multiple Godot instances:
		# var peer_index := _get_peer_index(id)
		# if peer_index >= 0 and peer_index < joys.size():
		#     player.input_device_id = joys[peer_index]
	else:
		# Remote player - disable local input entirely
		# Authority check in fps_controller handles this, but -2 acts as sentinel
		player.input_device_id = -2
	
	# Set position if spawn point exists
	if spawn_point:
		var offset = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		player.global_position = spawn_point.global_position + offset
	else:
		player.position = Vector3(0, 2, 0)
	
	return player

## Returns 0-based index of this peer (Host=0, First Client=1, etc.)
## Useful for local multi-instance testing with device offset.
func _get_peer_index(peer_id: int) -> int:
	if not multiplayer.is_server():
		return 1 # Client is always index 1 in simple 2-player test
	var peers := multiplayer.get_peers()
	peers.sort()
	return peers.find(peer_id) + 1 if peer_id != 1 else 0
