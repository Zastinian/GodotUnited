@tool
extends Control
class_name CollaborationUI

var relay: Relay = null
var toolbar_button: Button
var main_panel: Window
var tab_container: TabContainer
var status_label: Label
var user_list: VBoxContainer
var approval_list: VBoxContainer
var sync_progress: ProgressBar
var cursors_2d: Dictionary = {}
var cursors_3d: Dictionary = {}
var script_indicators: Dictionary = {}
var edit_indicators: Dictionary = {}

var cursor_2d_scene: PackedScene
var cursor_3d_scene: PackedScene

var username_input: LineEdit
var color_picker: ColorPickerButton
var port_input: SpinBox
var host_password_input: LineEdit
var max_clients_input: SpinBox
var require_approval_check: CheckButton
var address_input: LineEdit
var join_port_input: SpinBox
var join_password_input: LineEdit

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_toolbar_button()
	_create_main_panel()
	_create_cursor_scenes()
	
	if relay:
		relay.presence.participant_joined.connect(_on_participant_joined)
		relay.presence.participant_left.connect(_on_participant_left)
		relay.presence.cursor_updated.connect(_on_cursor_updated)
		relay.presence.script_cursor_updated.connect(_on_script_cursor_updated)

func _process(_delta: float) -> void:
	if relay == null or not relay.session_active:
		return
	
	_update_local_cursor()
	_update_local_script_cursor()
	_update_script_indicators_visibility()

func get_toolbar_button() -> Button:
	return toolbar_button

func on_session_started(is_hosting: bool) -> void:
	var mode := "Hosting" if is_hosting else "Connected"
	status_label.text = mode
	toolbar_button.text = "United: " + mode
	sync_progress.visible = not is_hosting
	
	if is_hosting:
		tab_container.set_tab_hidden(1, false)
		tab_container.set_tab_hidden(2, true)
		tab_container.set_tab_hidden(3, false)
		tab_container.current_tab = 3
	else:
		tab_container.set_tab_hidden(1, true)
		tab_container.set_tab_hidden(2, false)
		tab_container.set_tab_hidden(3, true)
		tab_container.current_tab = 0
	
	_reset_join_state()
	_update_button_states(true, is_hosting)

func on_session_ended() -> void:
	status_label.text = "Disconnected"
	toolbar_button.text = "United"
	sync_progress.visible = false
	
	tab_container.set_tab_hidden(1, false)
	tab_container.set_tab_hidden(2, false)
	tab_container.set_tab_hidden(3, true)
	
	_update_button_states(false, false)
	_reset_join_state()
	
	_clear_user_list()
	_clear_approval_list()
	_clear_cursors()
	_clear_script_indicators()

func on_approval_request(user_id: int, username: String, ip_address: String) -> void:
	_add_approval_entry(user_id, username, ip_address)
	tab_container.current_tab = 3

func update_sync_progress(received: int, total: int) -> void:
	if total > 0:
		sync_progress.value = float(received) / float(total) * 100.0
	else:
		sync_progress.value = 100.0

func update_user_entry(participant: Participant) -> void:
	var entry := user_list.find_child("User_" + str(participant.id), false, false)
	if entry:
		var color_rect := entry.get_child(0) as ColorRect
		if color_rect:
			color_rect.color = participant.color

func show_error(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = message
	dialog.exclusive = false
	add_child(dialog)
	dialog.popup_centered()
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)

func _create_toolbar_button() -> void:
	toolbar_button = Button.new()
	toolbar_button.text = "United"
	toolbar_button.pressed.connect(_on_toolbar_pressed)

func _create_main_panel() -> void:
	main_panel = Window.new()
	main_panel.title = "GodotUnited"
	main_panel.size = Vector2(480, 560)
	main_panel.visible = false
	main_panel.transient = true
	main_panel.close_requested.connect(_on_close_requested)
	add_child(main_panel)
	
	var main_vbox := VBoxContainer.new()
	main_vbox.anchor_right = 1.0
	main_vbox.anchor_bottom = 1.0
	main_vbox.offset_left = 12
	main_vbox.offset_top = 12
	main_vbox.offset_right = -12
	main_vbox.offset_bottom = -12
	main_panel.add_child(main_vbox)
	
	var header := HBoxContainer.new()
	main_vbox.add_child(header)
	
	var title_label := Label.new()
	title_label.text = "GodotUnited"
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	
	status_label = Label.new()
	status_label.text = "Disconnected"
	status_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	header.add_child(status_label)
	
	main_vbox.add_child(HSeparator.new())
	
	sync_progress = ProgressBar.new()
	sync_progress.name = "SyncProgress"
	sync_progress.visible = false
	sync_progress.custom_minimum_size.y = 4
	main_vbox.add_child(sync_progress)
	
	tab_container = TabContainer.new()
	tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(tab_container)
	
	_create_welcome_tab()
	_create_host_tab()
	_create_join_tab()
	_create_users_tab()
	_create_settings_tab()
	
	tab_container.set_tab_hidden(3, true)

func _create_welcome_tab() -> void:
	var container := VBoxContainer.new()
	container.name = "Welcome"
	tab_container.add_child(container)
	
	container.add_child(_create_spacer(20))
	
	var welcome_label := Label.new()
	welcome_label.text = "Welcome to GodotUnited"
	welcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	welcome_label.add_theme_font_size_override("font_size", 18)
	container.add_child(welcome_label)
	
	var desc_label := Label.new()
	desc_label.text = "Real-time collaborative editing for Godot Engine"
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	container.add_child(desc_label)
	
	container.add_child(_create_spacer(30))
	
	var profile_box := VBoxContainer.new()
	container.add_child(profile_box)
	
	var profile_label := Label.new()
	profile_label.text = "Your Profile"
	profile_label.add_theme_font_size_override("font_size", 14)
	profile_box.add_child(profile_label)
	
	container.add_child(_create_spacer(10))
	
	var username_box := HBoxContainer.new()
	profile_box.add_child(username_box)
	
	var username_label := Label.new()
	username_label.text = "Username:"
	username_label.custom_minimum_size.x = 100
	username_box.add_child(username_label)
	
	username_input = LineEdit.new()
	username_input.name = "UsernameInput"
	username_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	username_input.placeholder_text = "Enter your name"
	username_box.add_child(username_input)
	
	var color_box := HBoxContainer.new()
	profile_box.add_child(color_box)
	
	var color_label := Label.new()
	color_label.text = "Cursor Color:"
	color_label.custom_minimum_size.x = 100
	color_box.add_child(color_label)
	
	color_picker = ColorPickerButton.new()
	color_picker.name = "ColorPicker"
	color_picker.custom_minimum_size = Vector2(60, 30)
	color_picker.color = Color(0.2, 0.6, 1.0)
	color_picker.color_changed.connect(_on_color_changed)
	color_box.add_child(color_picker)
	
	container.add_child(_create_spacer(30))
	
	var quick_actions := VBoxContainer.new()
	container.add_child(quick_actions)
	
	var actions_label := Label.new()
	actions_label.text = "Quick Actions"
	actions_label.add_theme_font_size_override("font_size", 14)
	quick_actions.add_child(actions_label)
	
	container.add_child(_create_spacer(10))
	
	var btn_box := HBoxContainer.new()
	quick_actions.add_child(btn_box)
	
	var quick_host_btn := Button.new()
	quick_host_btn.text = "Host Session"
	quick_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_host_btn.pressed.connect(func(): tab_container.current_tab = 1)
	btn_box.add_child(quick_host_btn)
	
	var quick_join_btn := Button.new()
	quick_join_btn.text = "Join Session"
	quick_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_join_btn.pressed.connect(func(): tab_container.current_tab = 2)
	btn_box.add_child(quick_join_btn)

func _create_host_tab() -> void:
	var container := VBoxContainer.new()
	container.name = "Host"
	tab_container.add_child(container)
	
	var title := Label.new()
	title.text = "Host a Session"
	title.add_theme_font_size_override("font_size", 16)
	container.add_child(title)
	
	container.add_child(_create_spacer(15))
	
	var port_box := HBoxContainer.new()
	container.add_child(port_box)
	
	var port_label := Label.new()
	port_label.text = "Port:"
	port_label.custom_minimum_size.x = 120
	port_box.add_child(port_label)
	
	port_input = SpinBox.new()
	port_input.name = "PortInput"
	port_input.min_value = 1024
	port_input.max_value = 65535
	port_input.value = 5017
	port_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_box.add_child(port_input)
	
	var password_box := HBoxContainer.new()
	container.add_child(password_box)
	
	var password_label := Label.new()
	password_label.text = "Password:"
	password_label.custom_minimum_size.x = 120
	password_box.add_child(password_label)
	
	host_password_input = LineEdit.new()
	host_password_input.name = "HostPasswordInput"
	host_password_input.secret = true
	host_password_input.placeholder_text = "Optional"
	host_password_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	password_box.add_child(host_password_input)
	
	var max_clients_box := HBoxContainer.new()
	container.add_child(max_clients_box)
	
	var max_label := Label.new()
	max_label.text = "Max Clients:"
	max_label.custom_minimum_size.x = 120
	max_clients_box.add_child(max_label)
	
	max_clients_input = SpinBox.new()
	max_clients_input.name = "MaxClientsInput"
	max_clients_input.min_value = 1
	max_clients_input.max_value = 64
	max_clients_input.value = 32
	max_clients_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	max_clients_box.add_child(max_clients_input)
	
	container.add_child(_create_spacer(10))
	
	var security_label := Label.new()
	security_label.text = "Security Options"
	security_label.add_theme_font_size_override("font_size", 14)
	container.add_child(security_label)
	
	require_approval_check = CheckButton.new()
	require_approval_check.name = "RequireApprovalCheck"
	require_approval_check.text = "Require approval for new users"
	container.add_child(require_approval_check)
	
	container.add_child(_create_spacer(20))
	
	var btn_box := HBoxContainer.new()
	container.add_child(btn_box)
	
	var host_btn := Button.new()
	host_btn.name = "HostButton"
	host_btn.text = "Start Hosting"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_on_host_pressed)
	btn_box.add_child(host_btn)
	
	var disconnect_btn := Button.new()
	disconnect_btn.name = "HostDisconnectButton"
	disconnect_btn.text = "Stop"
	disconnect_btn.visible = false
	disconnect_btn.pressed.connect(_on_disconnect_pressed)
	btn_box.add_child(disconnect_btn)

func _create_join_tab() -> void:
	var container := VBoxContainer.new()
	container.name = "Join"
	tab_container.add_child(container)
	
	var title := Label.new()
	title.text = "Join a Session"
	title.add_theme_font_size_override("font_size", 16)
	container.add_child(title)
	
	container.add_child(_create_spacer(15))
	
	var address_box := HBoxContainer.new()
	container.add_child(address_box)
	
	var address_label := Label.new()
	address_label.text = "Server Address:"
	address_label.custom_minimum_size.x = 120
	address_box.add_child(address_label)
	
	address_input = LineEdit.new()
	address_input.name = "AddressInput"
	address_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address_input.text = "127.0.0.1"
	address_input.placeholder_text = "IP or hostname"
	address_box.add_child(address_input)
	
	var port_box := HBoxContainer.new()
	container.add_child(port_box)
	
	var port_label := Label.new()
	port_label.text = "Port:"
	port_label.custom_minimum_size.x = 120
	port_box.add_child(port_label)
	
	join_port_input = SpinBox.new()
	join_port_input.name = "JoinPortInput"
	join_port_input.min_value = 1024
	join_port_input.max_value = 65535
	join_port_input.value = 5017
	join_port_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_box.add_child(join_port_input)
	
	var password_box := HBoxContainer.new()
	container.add_child(password_box)
	
	var password_label := Label.new()
	password_label.text = "Password:"
	password_label.custom_minimum_size.x = 120
	password_box.add_child(password_label)
	
	join_password_input = LineEdit.new()
	join_password_input.name = "JoinPasswordInput"
	join_password_input.secret = true
	join_password_input.placeholder_text = "If required"
	join_password_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	password_box.add_child(join_password_input)
	
	container.add_child(_create_spacer(20))
	
	var status_box := HBoxContainer.new()
	container.add_child(status_box)
	
	var join_status_label := Label.new()
	join_status_label.name = "JoinStatusLabel"
	join_status_label.text = ""
	join_status_label.add_theme_color_override("font_color", Color(0.9, 0.7, 0.2))
	join_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_box.add_child(join_status_label)
	
	container.add_child(_create_spacer(10))
	
	var btn_box := HBoxContainer.new()
	container.add_child(btn_box)
	
	var join_btn := Button.new()
	join_btn.name = "JoinButton"
	join_btn.text = "Connect"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(_on_join_pressed)
	btn_box.add_child(join_btn)
	
	var disconnect_btn := Button.new()
	disconnect_btn.name = "JoinDisconnectButton"
	disconnect_btn.text = "Disconnect"
	disconnect_btn.visible = false
	disconnect_btn.pressed.connect(_on_disconnect_pressed)
	btn_box.add_child(disconnect_btn)

func _create_users_tab() -> void:
	var container := VBoxContainer.new()
	container.name = "Users"
	tab_container.add_child(container)
	
	var approval_section := VBoxContainer.new()
	approval_section.name = "ApprovalSection"
	container.add_child(approval_section)
	
	var approval_header := HBoxContainer.new()
	approval_section.add_child(approval_header)
	
	var approval_label := Label.new()
	approval_label.text = "Pending Approval"
	approval_label.add_theme_font_size_override("font_size", 14)
	approval_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	approval_header.add_child(approval_label)
	
	var approval_scroll := ScrollContainer.new()
	approval_scroll.custom_minimum_size.y = 80
	approval_section.add_child(approval_scroll)
	
	approval_list = VBoxContainer.new()
	approval_list.name = "ApprovalList"
	approval_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	approval_scroll.add_child(approval_list)
	
	container.add_child(HSeparator.new())
	
	var users_header := HBoxContainer.new()
	container.add_child(users_header)
	
	var users_label := Label.new()
	users_label.text = "Connected Users"
	users_label.add_theme_font_size_override("font_size", 14)
	users_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	users_header.add_child(users_label)
	
	var users_scroll := ScrollContainer.new()
	users_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(users_scroll)
	
	user_list = VBoxContainer.new()
	user_list.name = "UserList"
	user_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	users_scroll.add_child(user_list)

func _create_settings_tab() -> void:
	var container := VBoxContainer.new()
	container.name = "Settings"
	tab_container.add_child(container)
	
	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 16)
	container.add_child(title)
	
	container.add_child(_create_spacer(15))
	
	var notif_label := Label.new()
	notif_label.text = "Notifications"
	notif_label.add_theme_font_size_override("font_size", 14)
	container.add_child(notif_label)
	
	var notif_users := CheckButton.new()
	notif_users.name = "NotifyUsersCheck"
	notif_users.text = "Show user join/leave notifications"
	notif_users.button_pressed = true
	container.add_child(notif_users)
	
	var notif_files := CheckButton.new()
	notif_files.name = "NotifyFilesCheck"
	notif_files.text = "Show file change notifications"
	notif_files.button_pressed = true
	container.add_child(notif_files)
	
	container.add_child(_create_spacer(15))
	
	var security_label := Label.new()
	security_label.text = "Security"
	security_label.add_theme_font_size_override("font_size", 14)
	container.add_child(security_label)
	
	var show_ip := CheckButton.new()
	show_ip.name = "ShowIPCheck"
	show_ip.text = "Show IP addresses (host only)"
	container.add_child(show_ip)
	
	container.add_child(_create_spacer(20))
	
	var save_btn := Button.new()
	save_btn.text = "Save Settings"
	save_btn.pressed.connect(_on_save_settings)
	container.add_child(save_btn)

func _create_spacer(height: int) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer

func _create_cursor_scenes() -> void:
	pass

func _on_toolbar_pressed() -> void:
	main_panel.visible = not main_panel.visible
	if main_panel.visible:
		_load_ui_from_settings()
		main_panel.popup_centered()

func _on_close_requested() -> void:
	main_panel.hide()

func _on_host_pressed() -> void:
	if relay == null:
		return
	
	_save_settings_to_relay()
	
	var err := relay.host_session(int(port_input.value))
	if err != OK:
		show_error("Failed to start hosting: Error " + str(err))

func _on_join_pressed() -> void:
	if relay == null:
		return
	
	var join_btn := main_panel.find_child("JoinButton", true, false) as Button
	var join_status := main_panel.find_child("JoinStatusLabel", true, false) as Label
	
	if join_btn:
		join_btn.disabled = true
		join_btn.text = "Connecting..."
	if join_status:
		join_status.text = "Waiting for approval..."
	
	_save_settings_to_relay()
	relay.set_setting("last_password", join_password_input.text)
	
	var err := relay.join_session(address_input.text, int(join_port_input.value), join_password_input.text)
	if err != OK:
		show_error("Failed to connect: Error " + str(err))
		_reset_join_state()

func _on_disconnect_pressed() -> void:
	if relay:
		relay.end_session()

func _on_color_changed(color: Color) -> void:
	if relay:
		relay.update_user_color(color)

func _on_save_settings() -> void:
	_save_settings_to_relay()

func _save_settings_to_relay() -> void:
	if relay == null:
		return
	
	relay.set_setting("username", username_input.text)
	relay.set_setting("user_color", [color_picker.color.r, color_picker.color.g, color_picker.color.b])
	relay.set_setting("last_port", port_input.value)
	
	var server_settings := relay.get_setting("server", {}) as Dictionary
	server_settings["password"] = host_password_input.text
	server_settings["max_clients"] = int(max_clients_input.value)
	server_settings["require_approval"] = require_approval_check.button_pressed
	relay.set_setting("server", server_settings)
	
	var notif_users := main_panel.find_child("NotifyUsersCheck", true, false) as CheckButton
	var notif_files := main_panel.find_child("NotifyFilesCheck", true, false) as CheckButton
	var show_ip := main_panel.find_child("ShowIPCheck", true, false) as CheckButton
	
	if notif_users and notif_files:
		relay.set_setting("notifications", {
			"users": notif_users.button_pressed,
			"files": notif_files.button_pressed
		})
	
	if show_ip:
		var security := relay.get_setting("security", {}) as Dictionary
		security["show_ip"] = show_ip.button_pressed
		relay.set_setting("security", security)

func _load_ui_from_settings() -> void:
	if relay == null:
		return
	
	username_input.text = relay.get_setting("username", "Collaborator") as String
	
	var saved_color: Array = relay.get_setting("user_color", [0.2, 0.6, 1.0]) as Array
	if saved_color.size() >= 3:
		color_picker.color = Color(saved_color[0], saved_color[1], saved_color[2])
	
	port_input.value = relay.get_setting("last_port", 5017) as float
	join_port_input.value = relay.get_setting("last_port", 5017) as float
	
	var server_settings := relay.get_setting("server", {}) as Dictionary
	host_password_input.text = server_settings.get("password", "") as String
	max_clients_input.value = server_settings.get("max_clients", 32.0) as float
	require_approval_check.button_pressed = server_settings.get("require_approval", false) as bool
	
	var notif := relay.get_setting("notifications", {}) as Dictionary
	var notif_users := main_panel.find_child("NotifyUsersCheck", true, false) as CheckButton
	var notif_files := main_panel.find_child("NotifyFilesCheck", true, false) as CheckButton
	if notif_users:
		notif_users.button_pressed = notif.get("users", true) as bool
	if notif_files:
		notif_files.button_pressed = notif.get("files", true) as bool
	
	var security := relay.get_setting("security", {}) as Dictionary
	var show_ip := main_panel.find_child("ShowIPCheck", true, false) as CheckButton
	if show_ip:
		show_ip.button_pressed = security.get("show_ip", false) as bool

func _update_button_states(session_active: bool, is_hosting: bool) -> void:
	var host_btn := main_panel.find_child("HostButton", true, false) as Button
	var host_disconnect := main_panel.find_child("HostDisconnectButton", true, false) as Button
	var join_btn := main_panel.find_child("JoinButton", true, false) as Button
	var join_disconnect := main_panel.find_child("JoinDisconnectButton", true, false) as Button
	
	if host_btn:
		host_btn.disabled = session_active
	if host_disconnect:
		host_disconnect.visible = session_active and is_hosting
		host_disconnect.disabled = not session_active
	if join_btn:
		join_btn.disabled = session_active
	if join_disconnect:
		join_disconnect.visible = session_active and not is_hosting
		join_disconnect.disabled = not session_active

func _on_participant_joined(participant: Participant) -> void:
	_add_user_entry(participant)
	_create_cursor_2d(participant)
	_create_cursor_3d(participant)

func _on_participant_left(participant: Participant) -> void:
	_remove_user_entry(participant.id)
	_remove_cursor_2d(participant.id)
	_remove_cursor_3d(participant.id)
	_remove_script_indicator(participant.id)

func _on_cursor_updated(participant: Participant) -> void:
	_update_cursor_2d(participant)
	_update_cursor_3d(participant)

func _add_user_entry(participant: Participant) -> void:
	var entry := HBoxContainer.new()
	entry.name = "User_" + str(participant.id)
	entry.custom_minimum_size.y = 32
	
	var color_rect := ColorRect.new()
	color_rect.custom_minimum_size = Vector2(20, 20)
	color_rect.color = participant.color
	entry.add_child(color_rect)
	
	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.add_child(info_box)
	
	var name_label := Label.new()
	name_label.text = participant.name
	info_box.add_child(name_label)
	
	var detail_box := HBoxContainer.new()
	info_box.add_child(detail_box)
	
	var role_label := Label.new()
	role_label.text = "Host" if participant.role == Participant.Role.HOST else "Guest"
	role_label.add_theme_font_size_override("font_size", 11)
	role_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	detail_box.add_child(role_label)
	
	if relay and relay.is_host and participant.ip_address != "":
		var security := relay.get_setting("security", {}) as Dictionary
		if security.get("show_ip", false):
			var ip_label := Label.new()
			ip_label.text = " | " + participant.ip_address
			ip_label.add_theme_font_size_override("font_size", 11)
			ip_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
			detail_box.add_child(ip_label)
	
	if relay and relay.is_host and participant.role != Participant.Role.HOST:
		var kick_btn := Button.new()
		kick_btn.text = "Kick"
		kick_btn.custom_minimum_size.x = 50
		kick_btn.pressed.connect(func(): _on_kick_user(participant.id))
		entry.add_child(kick_btn)
	
	user_list.add_child(entry)

func _add_approval_entry(user_id: int, username: String, ip_address: String) -> void:
	var entry := HBoxContainer.new()
	entry.name = "Approval_" + str(user_id)
	entry.custom_minimum_size.y = 36
	
	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.add_child(info_box)
	
	var name_label := Label.new()
	name_label.text = username
	info_box.add_child(name_label)
	
	var ip_label := Label.new()
	ip_label.text = ip_address
	ip_label.add_theme_font_size_override("font_size", 11)
	ip_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	info_box.add_child(ip_label)
	
	var accept_btn := Button.new()
	accept_btn.text = "Accept"
	accept_btn.custom_minimum_size.x = 60
	accept_btn.pressed.connect(func(): _on_approve_user(user_id))
	entry.add_child(accept_btn)
	
	var reject_btn := Button.new()
	reject_btn.text = "Reject"
	reject_btn.custom_minimum_size.x = 60
	reject_btn.pressed.connect(func(): _on_reject_user(user_id))
	entry.add_child(reject_btn)
	
	approval_list.add_child(entry)

func _on_kick_user(user_id: int) -> void:
	if relay:
		relay.kick_user(user_id, Protocol.RejectReason.REJECTED_BY_HOST)

func _on_approve_user(user_id: int) -> void:
	if relay:
		relay.approve_user(user_id)
		var entry := approval_list.find_child("Approval_" + str(user_id), false, false)
		if entry:
			entry.queue_free()

func _on_reject_user(user_id: int) -> void:
	if relay:
		relay.reject_user(user_id)
		var entry := approval_list.find_child("Approval_" + str(user_id), false, false)
		if entry:
			entry.queue_free()

func _remove_user_entry(user_id: int) -> void:
	var entry := user_list.find_child("User_" + str(user_id), false, false)
	if entry:
		entry.queue_free()

func _clear_user_list() -> void:
	for child in user_list.get_children():
		child.queue_free()

func _clear_approval_list() -> void:
	for child in approval_list.get_children():
		child.queue_free()

func _create_cursor_2d(participant: Participant) -> void:
	if relay == null or participant.id == relay.network.local_id:
		return
	
	var cursor := Cursor2D.new()
	cursor.setup(participant)
	EditorInterface.get_editor_viewport_2d().add_child(cursor)
	cursors_2d[participant.id] = cursor

func _remove_cursor_2d(user_id: int) -> void:
	if cursors_2d.has(user_id):
		cursors_2d[user_id].queue_free()
		cursors_2d.erase(user_id)

func _update_cursor_2d(participant: Participant) -> void:
	if cursors_2d.has(participant.id):
		cursors_2d[participant.id].update_position(participant.cursor_2d)

func _create_cursor_3d(participant: Participant) -> void:
	if relay == null or participant.id == relay.network.local_id:
		return
	
	var cursor := Cursor3D.new()
	cursor.setup(participant)
	add_child(cursor)
	cursors_3d[participant.id] = cursor

func _remove_cursor_3d(user_id: int) -> void:
	if cursors_3d.has(user_id):
		cursors_3d[user_id].queue_free()
		cursors_3d.erase(user_id)

func _update_cursor_3d(participant: Participant) -> void:
	if cursors_3d.has(participant.id):
		cursors_3d[participant.id].update_transform(participant.cursor_3d, participant.rotation_3d)

func _clear_cursors() -> void:
	for cursor in cursors_2d.values():
		if is_instance_valid(cursor):
			cursor.queue_free()
	cursors_2d.clear()
	
	for cursor in cursors_3d.values():
		if is_instance_valid(cursor):
			cursor.queue_free()
	cursors_3d.clear()

func _reset_join_state() -> void:
	var join_btn := main_panel.find_child("JoinButton", true, false) as Button
	var join_status := main_panel.find_child("JoinStatusLabel", true, false) as Label
	
	if join_btn:
		join_btn.disabled = false
		join_btn.text = "Connect"
	if join_status:
		join_status.text = ""

func _update_local_cursor() -> void:
	var viewport_2d := EditorInterface.get_editor_viewport_2d()
	if viewport_2d:
		var canvas_transform := viewport_2d.get_final_transform()
		var mouse_pos := viewport_2d.get_mouse_position()
		var pos_2d := canvas_transform.affine_inverse() * mouse_pos
		relay.presence.update_local_cursor(mouse_pos, Vector3.ZERO, Vector3.ZERO)
	else:
		relay.presence.update_local_cursor(Vector2.ZERO, Vector3.ZERO, Vector3.ZERO)

func _update_local_script_cursor() -> void:
	var script_editor := EditorInterface.get_script_editor()
	if script_editor == null:
		relay.presence.update_local_script_cursor("", 0, 0)
		return
	
	var current_editor := script_editor.get_current_editor()
	if current_editor == null:
		relay.presence.update_local_script_cursor("", 0, 0)
		return
	
	var script := script_editor.get_current_script()
	if script == null:
		relay.presence.update_local_script_cursor("", 0, 0)
		return
	
	var script_path := script.resource_path
	var code_edit := _get_code_edit_from_editor(current_editor)
	if code_edit == null:
		relay.presence.update_local_script_cursor(script_path, 0, 0)
		return
	
	var line := code_edit.get_caret_line() + 1
	var column := code_edit.get_caret_column()
	relay.presence.update_local_script_cursor(script_path, line, column)

func _get_code_edit_from_editor(editor: ScriptEditorBase) -> CodeEdit:
	for child in editor.get_children():
		if child is CodeEdit:
			return child
		var result := _find_code_edit_recursive(child)
		if result:
			return result
	return null

func _find_code_edit_recursive(node: Node) -> CodeEdit:
	if node is CodeEdit:
		return node
	for child in node.get_children():
		var result := _find_code_edit_recursive(child)
		if result:
			return result
	return null

func _on_script_cursor_updated(participant: Participant) -> void:
	if participant.id == relay.network.local_id:
		return
	
	if participant.current_script == "":
		_remove_script_indicator(participant.id)
		return
	
	if script_indicators.has(participant.id):
		var indicator: ScriptCursorIndicator = script_indicators[participant.id]
		indicator.update_from_participant(participant)
	else:
		_create_script_indicator(participant)

func _create_script_indicator(participant: Participant) -> void:
	var indicator := ScriptCursorIndicator.new()
	indicator.setup(participant)
	script_indicators[participant.id] = indicator
	_attach_indicator_to_script_editor(indicator)

func _remove_script_indicator(user_id: int) -> void:
	if script_indicators.has(user_id):
		var indicator: ScriptCursorIndicator = script_indicators[user_id]
		if is_instance_valid(indicator):
			indicator.queue_free()
		script_indicators.erase(user_id)

func _clear_script_indicators() -> void:
	for indicator in script_indicators.values():
		if is_instance_valid(indicator):
			indicator.queue_free()
	script_indicators.clear()

func _attach_indicator_to_script_editor(indicator: ScriptCursorIndicator) -> void:
	var script_editor := EditorInterface.get_script_editor()
	if script_editor == null:
		add_child(indicator)
		indicator.hide_indicator()
		return
	
	var current_editor := script_editor.get_current_editor()
	if current_editor == null:
		add_child(indicator)
		indicator.hide_indicator()
		return
	
	var code_edit := _get_code_edit_from_editor(current_editor)
	if code_edit:
		code_edit.add_child(indicator)
		indicator.position = Vector2(0, 0)
	else:
		add_child(indicator)
		indicator.hide_indicator()

func _update_script_indicators_visibility() -> void:
	var script_editor := EditorInterface.get_script_editor()
	if script_editor == null:
		return
	
	var current_script := script_editor.get_current_script()
	var current_path := "" if current_script == null else current_script.resource_path
	
	for indicator in script_indicators.values():
		if not is_instance_valid(indicator):
			continue
		var ind: ScriptCursorIndicator = indicator
		if ind.get_current_script() == current_path and current_path != "":
			ind.show_indicator()
			_ensure_indicator_attached(ind)
		else:
			ind.hide_indicator()

func _ensure_indicator_attached(indicator: ScriptCursorIndicator) -> void:
	var script_editor := EditorInterface.get_script_editor()
	if script_editor == null:
		return
	
	var current_editor := script_editor.get_current_editor()
	if current_editor == null:
		return
	
	var code_edit := _get_code_edit_from_editor(current_editor)
	if code_edit and indicator.get_parent() != code_edit:
		if indicator.get_parent():
			indicator.get_parent().remove_child(indicator)
		code_edit.add_child(indicator)
		indicator.position = Vector2(0, 0)
