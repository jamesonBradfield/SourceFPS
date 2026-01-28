@tool
extends EditorPlugin

var server := UDPServer.new()
var port := 4242 # The magic channel

func _enter_tree():
	# Start listening when you enable the plugin
	var err = server.listen(port)
	if err != OK:
		print_rich("[color=red]NvimBridge: Failed to listen on port %s[/color]" % port)
	else:
		print_rich("[color=green]NvimBridge: Listening on port %s[/color]" % port)

func _exit_tree():
	server.stop()

func _process(_delta):
	server.poll() # Check for new packets
	if server.is_connection_available():
		var peer = server.take_connection()
		var packet = peer.get_packet()
		var message = packet.get_string_from_utf8()
		_handle_command(message)

func _handle_command(cmd: String):
	# THIS is where you put your custom logic.
	# Nvim sends the full path: "C:/Projects/Game/player.gd"
	print("NvimBridge received: ", cmd)
	
	# Simple Logic:
	# 1. If it's a scene (.tscn), run it directly.
	# 2. If it's a script (.gd), try to find the scene OR run Main.
	
	var file_to_run = cmd
	
	if cmd.ends_with(".gd"):
		# The "Smart Run" logic, but now in GDScript where you can debug it!
		var potential_scene = cmd.replace(".gd", ".tscn")
		if FileAccess.file_exists(potential_scene):
			file_to_run = potential_scene
		else:
			print("No matching scene for script, running Main Scene...")
			# Run the main scene defined in Project Settings
			EditorInterface.play_main_scene() 
			return

	# Tell the Editor to play this specific file
	# Note: 'res://' path handling might be needed depending on what Nvim sends
	EditorInterface.play_custom_scene(file_to_run)
