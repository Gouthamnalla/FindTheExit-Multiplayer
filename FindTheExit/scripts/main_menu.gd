extends CanvasLayer

signal start_requested
signal host_requested(server_address: String)
signal join_requested(server_address: String, room_code: String)

const UI_CLICK = preload("res://audio/sfx/key.wav")

var settings_panel: PanelContainer
var tutorial_panel: PanelContainer
var main_screen: Control
var language_option: OptionButton
var difficulty_option: OptionButton
var volume_slider: HSlider
var status_label: Label
var ui_click_player: AudioStreamPlayer
var settings := ConfigFile.new()


func _ready():
    settings.load("user://find_exit_settings.cfg")
    ui_click_player = AudioStreamPlayer.new()
    ui_click_player.name = "UIClickSound"
    ui_click_player.stream = UI_CLICK
    add_child(ui_click_player)
    create_menu()


func create_menu():
    var background := ColorRect.new()
    background.color = Color(0.012, 0.009, 0.015, 1)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(background)

    main_screen = Control.new()
    main_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.add_child(main_screen)

    var scroll := ScrollContainer.new()
    scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    main_screen.add_child(scroll)

    var center := CenterContainer.new()
    center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    center.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.add_child(center)

    var layout := VBoxContainer.new()
    layout.custom_minimum_size = Vector2(380, 0)
    layout.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    layout.add_theme_constant_override("separation", 13)
    center.add_child(layout)

    var title := Label.new()
    title.text = "FIND THE EXIT"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 48)
    title.add_theme_color_override("font_color", Color(0.92, 0.62, 0.32))
    layout.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "ESCAPE THE OLD HOSPITAL"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 17)
    subtitle.add_theme_color_override("font_color", Color(0.75, 0.72, 0.72))
    layout.add_child(subtitle)

    var warning := Label.new()
    warning.text = "FIND THE KEYS. AVOID THE GHOST. SURVIVE."
    warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    warning.add_theme_font_size_override("font_size", 14)
    warning.add_theme_color_override("font_color", Color(0.85, 0.35, 0.28))
    layout.add_child(warning)

    add_menu_button(layout, "▶  START GAME", start_game)
    add_menu_button(layout, "HOW TO PLAY", show_tutorial)
    var server_address := LineEdit.new()
    server_address.name = "ServerAddress"
    server_address.placeholder_text = "Server hostname:port or local Wi-Fi IP:24680"
    server_address.text = "3179f56bfd25.pr.edgegap.net:30138"
    server_address.custom_minimum_size = Vector2(340, 54)
    server_address.add_theme_font_size_override("font_size", 16)
    layout.add_child(server_address)

    add_menu_button(layout, "CREATE ROOM CODE", func():
        host_requested.emit(server_address.text)
    )

    var room_code := LineEdit.new()
    room_code.name = "RoomCode"
    room_code.placeholder_text = "Enter friend's 6-character room code"
    room_code.max_length = 6
    room_code.custom_minimum_size = Vector2(340, 54)
    room_code.add_theme_font_size_override("font_size", 17)
    layout.add_child(room_code)

    add_menu_button(layout, "JOIN ROOM", func():
        join_requested.emit(server_address.text, room_code.text)
    )
    add_menu_button(layout, "SETTINGS", show_settings)
    add_menu_button(layout, "EXIT GAME", exit_game)

    status_label = Label.new()
    status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_font_size_override("font_size", 15)
    status_label.add_theme_color_override("font_color", Color(1, 0.65, 0.4))
    layout.add_child(status_label)

    create_settings_panel(background)
    create_tutorial_panel(background)


func play_ui_click():
    if is_instance_valid(ui_click_player):
        ui_click_player.stop()
        ui_click_player.play()


func connect_button_sound(button: BaseButton):
    button.pressed.connect(play_ui_click)


func add_menu_button(parent: VBoxContainer, caption: String, action: Callable):
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(340, 62)
    button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    button.add_theme_font_size_override("font_size", 20)
    button.add_theme_color_override("font_color", Color(0.95, 0.88, 0.78))
    button.add_theme_color_override("font_hover_color", Color(1.0, 0.72, 0.38))
    connect_button_sound(button)
    button.pressed.connect(action)
    parent.add_child(button)


func create_settings_panel(parent: Control):
    settings_panel = PanelContainer.new()
    settings_panel.visible = false
    settings_panel.custom_minimum_size = Vector2(340, 0)
    settings_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    settings_panel.position = Vector2(-170, -190)
    parent.add_child(settings_panel)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 14)
    settings_panel.add_child(layout)

    var heading := Label.new()
    heading.text = "GAME SETTINGS"
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    heading.add_theme_font_size_override("font_size", 28)
    layout.add_child(heading)

    var language_label := Label.new()
    language_label.text = "LANGUAGE"
    language_label.add_theme_font_size_override("font_size", 17)
    layout.add_child(language_label)

    language_option = OptionButton.new()
    language_option.add_item("English")
    language_option.add_item("Telugu")
    language_option.add_item("Hindi")
    language_option.select(clampi(int(settings.get_value("game", "language", 0)), 0, 2))
    language_option.item_selected.connect(save_language)
    connect_button_sound(language_option)
    layout.add_child(language_option)

    var difficulty_label := Label.new()
    difficulty_label.text = "DIFFICULTY"
    difficulty_label.add_theme_font_size_override("font_size", 17)
    layout.add_child(difficulty_label)

    difficulty_option = OptionButton.new()
    difficulty_option.add_item("Easy")
    difficulty_option.add_item("Medium")
    difficulty_option.add_item("Hard")
    difficulty_option.select(clampi(int(settings.get_value("game", "difficulty", 1)), 0, 2))
    difficulty_option.item_selected.connect(save_difficulty)
    connect_button_sound(difficulty_option)
    layout.add_child(difficulty_option)

    var volume_label := Label.new()
    volume_label.text = "MASTER VOLUME"
    volume_label.add_theme_font_size_override("font_size", 17)
    layout.add_child(volume_label)

    volume_slider = HSlider.new()
    volume_slider.min_value = 0
    volume_slider.max_value = 100
    volume_slider.value = float(settings.get_value("game", "volume", 80))
    volume_slider.value_changed.connect(save_volume)
    layout.add_child(volume_slider)

    var back := Button.new()
    back.text = "BACK TO MENU"
    back.custom_minimum_size.y = 54
    back.add_theme_font_size_override("font_size", 18)
    connect_button_sound(back)
    back.pressed.connect(func(): settings_panel.hide())
    layout.add_child(back)

    apply_volume(volume_slider.value)


func create_tutorial_panel(parent: Control):
    tutorial_panel = PanelContainer.new()
    tutorial_panel.visible = false
    tutorial_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    tutorial_panel.offset_left = 18
    tutorial_panel.offset_top = 18
    tutorial_panel.offset_right = -18
    tutorial_panel.offset_bottom = -18
    parent.add_child(tutorial_panel)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 10)
    tutorial_panel.add_child(layout)

    var heading := Label.new()
    heading.text = "HOW TO PLAY"
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    heading.add_theme_font_size_override("font_size", 32)
    heading.add_theme_color_override("font_color", Color(0.92, 0.62, 0.32))
    layout.add_child(heading)

    var subtitle := Label.new()
    subtitle.text = "SURVIVAL GUIDE  •  READ BEFORE ENTERING"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 14)
    layout.add_child(subtitle)

    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    layout.add_child(scroll)

    var guide := VBoxContainer.new()
    guide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    guide.add_theme_constant_override("separation", 12)
    scroll.add_child(guide)

    add_tutorial_section(guide, "1. YOUR MISSION",
        "You are trapped inside an abandoned hospital. Explore the rooms, search for keys, unlock the required paths and find the exit. Stay alive long enough to escape.")

    add_tutorial_section(guide, "2. PC CONTROLS",
        "W / A / S / D — Move\nMouse — Look around\nE — Interact, search and use objects\nF — Turn flashlight on or off\nSHIFT — Run\nC — Crouch\nESC — Pause or release the mouse when supported.")

    add_tutorial_section(guide, "3. MOBILE CONTROLS",
        "Left joystick — Move your character\nDrag the right side — Look around\nUSE — Interact with doors, keys and hiding places\nLIGHT — Toggle the flashlight\nRUN — Run while moving\nCROUCH / PRONE — Lower your body to stay hidden.\nKeep your fingers clear of the screen edges while looking around.")

    add_tutorial_section(guide, "4. FIND KEYS AND SEARCH",
        "Explore rooms carefully. Look for searchable drawers, objects and clues. Move close to an object and use the interaction control. Collect keys and use them to unlock the required doors. Check your objective text for progress.")

    add_tutorial_section(guide, "5. THE GHOST",
        "The ghost patrols the hospital and can investigate sounds or chase you when it detects you. Keep your distance. Do not run blindly into unknown rooms. If it finds you, escape its sight and find a safe hiding place.")

    add_tutorial_section(guide, "6. HIDING AND STEALTH",
        "Use available hiding places when the ghost is close. Crouch or move carefully when you need to reduce noise. Hiding is not a guarantee of safety if the ghost has already found you. Wait for danger to pass before moving.")

    add_tutorial_section(guide, "7. FLASHLIGHT AND BATTERY",
        "Your flashlight helps you see in dark rooms, but its battery is limited. Switch it off when you do not need it. Search for battery pickups and collect them to recharge. Watch the battery indicator and do not wait until it is empty.")

    add_tutorial_section(guide, "8. SURVIVAL TIPS",
        "Listen for footsteps, breathing and other warning sounds. Watch the danger indicator. Remember the rooms you have explored. Avoid wasting stamina. Search carefully, but leave quickly when the ghost approaches.")

    add_tutorial_section(guide, "9. ESCAPE",
        "Complete the required objectives, collect the necessary keys and reach the exit. Interact with the exit when you are ready. Your goal is to escape the hospital alive.")

    add_tutorial_section(guide, "10. PLAY WITH FRIENDS - INTERNET MULTIPLAYER",
        "1. Make sure both players have an internet connection.\n2. Keep the same server address on both devices.\n3. The host selects CREATE ROOM CODE.\n4. Share the six-character room code with your friends.\n5. Friends enter that code and select JOIN ROOM.\n6. A room supports up to four players.\n7. Use the microphone and speaker controls for voice chat if available.\nAll players should use the same game version. Internet multiplayer and voice chat must be tested on real devices before being considered verified.")

    add_tutorial_section(guide, "IMPORTANT",
        "This is a survival horror game. Explore carefully, manage your flashlight and stamina, listen for danger, and never underestimate the ghost. Good luck!")

    var back := Button.new()
    back.text = "BACK TO MAIN MENU"
    back.custom_minimum_size.y = 58
    back.add_theme_font_size_override("font_size", 19)
    connect_button_sound(back)
    back.pressed.connect(hide_tutorial)
    layout.add_child(back)


func add_tutorial_section(parent: VBoxContainer, heading_text: String, body_text: String):
    var heading := Label.new()
    heading.text = heading_text
    heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    heading.add_theme_font_size_override("font_size", 19)
    heading.add_theme_color_override("font_color", Color(0.92, 0.62, 0.32))
    parent.add_child(heading)

    var body := Label.new()
    body.text = body_text
    body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    body.add_theme_font_size_override("font_size", 16)
    body.add_theme_color_override("font_color", Color(0.88, 0.86, 0.84))
    parent.add_child(body)

    var separator := HSeparator.new()
    parent.add_child(separator)


func show_tutorial():
    main_screen.hide()
    settings_panel.hide()
    tutorial_panel.show()


func hide_tutorial():
    tutorial_panel.hide()
    main_screen.show()


func save_language(value: int):
    settings.set_value("game", "language", value)
    settings.save("user://find_exit_settings.cfg")


func save_difficulty(value: int):
    settings.set_value("game", "difficulty", value)
    settings.save("user://find_exit_settings.cfg")


func save_volume(value: float):
    settings.set_value("game", "volume", value)
    settings.save("user://find_exit_settings.cfg")


func apply_volume(value: float):
    var bus := AudioServer.get_bus_index("Master")
    if bus >= 0:
        AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value / 100.0, 0.001)))


func show_settings():
    settings_panel.show()


func show_multiplayer_status():
    status_label.text = "MULTIPLAYER: Enter the server address, create a room code, or join a friend."


func start_game():
    start_requested.emit()


func exit_game():
    get_tree().quit()
