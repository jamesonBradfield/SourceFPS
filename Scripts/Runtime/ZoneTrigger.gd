class_name ZoneTrigger
extends Area3D

## Contextual Trigger for Tutorial Zones
## Tells the PhysicsTweaker which tab/section to highlight when entered.
## Can also lock a gate until a parameter is tuned.

@export var message: String = ""
@export var target_tab: String = ""
@export var target_section: String = ""
@export var required_param: String = ""
@export var gate_node: Node3D

var _has_triggered_unlock: bool = false

func _ready() -> void:
	collision_layer = 0 
	collision_mask = 3 # Monitor Player (Layer 1 & 2)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node3D) -> void:
	# Only trigger for local player (Authority)
	if not body.is_multiplayer_authority(): return
	
	# Check for player (case-insensitive group check to be safe)
	if body.is_in_group("player") or body.is_in_group("Player") or body.name == "Player":
		var tweaker = get_tree().get_first_node_in_group("PhysicsTweaker")
		if tweaker:
			if tweaker.has_method("on_zone_entered"):
				tweaker.on_zone_entered(message, target_tab, target_section, required_param)
			
			if not required_param.is_empty() and not _has_triggered_unlock:
				if not tweaker.param_changed.is_connected(_on_param_changed):
					print("ZoneTrigger: Connected to param_changed for '%s'" % required_param)
					tweaker.param_changed.connect(_on_param_changed)

func _on_body_exited(body: Node3D) -> void:
	if not body.is_multiplayer_authority(): return
	
	if body.is_in_group("player") or body.is_in_group("Player") or body.name == "Player":
		var tweaker = get_tree().get_first_node_in_group("PhysicsTweaker")
		if tweaker:
			if tweaker.has_method("on_zone_exited"):
				tweaker.on_zone_exited()
			
			if tweaker.param_changed.is_connected(_on_param_changed):
				# print("ZoneTrigger: Disconnected param_changed") # Too spammy
				tweaker.param_changed.disconnect(_on_param_changed)

func _on_param_changed(name: String, _value: Variant) -> void:
	if required_param.is_empty(): return
	
	var params = required_param.split(",")
	for p in params:
		if p.strip_edges() == name:
			_unlock_gate()
			return

func _unlock_gate() -> void:
	if _has_triggered_unlock: return
	_has_triggered_unlock = true
	
	print("ZoneTrigger: Unlocking gate for param '%s'" % required_param)
	
	var tweaker = get_tree().get_first_node_in_group("PhysicsTweaker")
	
	if gate_node:
		# Play unlock effect
		# Bind tween to tweaker (which is PROCESS_MODE_ALWAYS) so it runs while paused
		var t = tweaker.create_tween() if tweaker else create_tween()
		t.tween_property(gate_node, "position:y", gate_node.position.y - 4.0, 1.0).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		t.tween_callback(gate_node.queue_free)
	else:
		print("ZoneTrigger: Error - Gate node is null!")
	
	# Disconnect
	if tweaker and tweaker.param_changed.is_connected(_on_param_changed):
		tweaker.param_changed.disconnect(_on_param_changed)

