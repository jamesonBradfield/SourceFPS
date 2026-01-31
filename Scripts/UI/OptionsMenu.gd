extends Control

signal back_pressed

@onready var monitor_opt: OptionButton = $Panel/VBoxContainer/MonitorOption
@onready var back_btn: Button = $Panel/VBoxContainer/BackButton

func _ready() -> void:
	back_btn.pressed.connect(_on_back_pressed)
	_setup_monitor_option()
	
	# Initial focus
	if monitor_opt.visible:
		monitor_opt.grab_focus()
	else:
		back_btn.grab_focus()

func _setup_monitor_option() -> void:
	monitor_opt.clear()
	var screen_count = DisplayServer.get_screen_count()
	var current = DisplayServer.window_get_current_screen()
	
	for i in range(screen_count):
		monitor_opt.add_item("Monitor %d" % (i + 1), i)
	
	monitor_opt.select(current)
	monitor_opt.item_selected.connect(_on_monitor_selected)

func _on_monitor_selected(index: int) -> void:
	var screen_id = monitor_opt.get_item_id(index)
	DisplayServer.window_set_current_screen(screen_id)
	
	# Update mode to ensure it redraws correctly on new screen (sometimes needed)
	var mode = DisplayServer.window_get_mode()
	DisplayServer.window_set_mode(mode)

func _on_back_pressed() -> void:
	emit_signal("back_pressed")
