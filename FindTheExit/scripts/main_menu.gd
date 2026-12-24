extends CanvasLayer

signal start_requested
signal host_requested
signal join_requested(ip: String)

var settings_panel: PanelContainer
var language_option: OptionButton
var difficulty_option: OptionButton
var volume_slider: HSlider
var status_label: Label

var settings := ConfigFile.new()

func _ready():
    settings.load("user://find_exit_settings.cfg")
    create_menu()

func create_menu():
    var background := ColorRect.new()
    background.color = Color(0.012, 0.009, 0.015, 1)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(background)

    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.add_child(center)

    var layout := VBoxContainer.new()
    layout.custom_minimum_size = Vector2(340, 0)
    layout.add_theme_constant_override("separation", 8)
    center.add_child(layout)

    var title := Label.new()
    title.text = "FIND THE EXIT"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 38)
    title.add_theme_color_override("font_color", Color(0.85, 0.65, 0.38))
    layout.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "ESCAPE THE OLD HOSPITAL"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 12)
    layout.add_child(subtitle)

    add_menu_button(layout, "START GAME", start_game)
    add_menu_button(layout, "HOST WI-FI GAME", func(): host_requested.emit())
    var ip := LineEdit.new()
    ip.placeholder_text = "Host IP, for example 192.168.1.5"
    layout.add_child(ip)
    add_menu_button(layout, "JOIN FRIEND", func(): join_requested.emit(ip.text))
    add_menu_button(layout, "SETTINGS", show_settings)
    add_menu_button(layout, "EXIT GAME", exit_game)

    status_label = Label.new()
    status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_color_override("font_color", Color(1, 0.65, 0.4))
    layout.add_child(status_label)

    create_settings_panel(background)

func add_menu_button(parent: VBoxContainer, caption: String, action: Callable):
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(300, 52)
    button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    button.add_theme_font_size_override("font_size", 17)
    button.pressed.connect(action)
    parent.add_child(button)

func create_settings_panel(parent: Control):
    settings_panel = PanelContainer.new()
    settings_panel.visible = false
    settings_panel.custom_minimum_size = Vector2(320, 300)
    settings_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    settings_panel.position = Vector2(-160, -150)
    parent.add_child(settings_panel)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 12)
    settings_panel.add_child(layout)

    var heading := Label.new()
    heading.text = "GAME SETTINGS"
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    heading.add_theme_font_size_override("font_size", 24)
    layout.add_child(heading)

    var language_label := Label.new()
    language_label.text = "Language"
    layout.add_child(language_label)

    language_option = OptionButton.new()
    language_option.add_item("English")
    language_option.add_item("Telugu")
    language_option.add_item("Hindi")
    language_option.select(int(settings.get_value("game", "language", 0)))
    language_option.item_selected.connect(save_language)
    layout.add_child(language_option)

    var difficulty_label := Label.new()
    difficulty_label.text = "Difficulty"
    layout.add_child(difficulty_label)

    difficulty_option = OptionButton.new()
    difficulty_option.add_item("Easy")
    difficulty_option.add_item("Medium")
    difficulty_option.add_item("Hard")
    difficulty_option.select(int(settings.get_value("game", "difficulty", 1)))
    difficulty_option.item_selected.connect(save_difficulty)
    layout.add_child(difficulty_option)

    var volume_label := Label.new()
    volume_label.text = "Master Volume"
    layout.add_child(volume_label)

    volume_slider = HSlider.new()
    volume_slider.min_value = 0
    volume_slider.max_value = 100
    volume_slider.value = float(settings.get_value("game", "volume", 80))
    volume_slider.value_changed.connect(save_volume)
    layout.add_child(volume_slider)

    var back := Button.new()
    back.text = "BACK"
    back.pressed.connect(func(): settings_panel.hide())
    layout.add_child(back)

    apply_volume(volume_slider.value)

func save_language(value: int):
    settings.set_value("game", "language", value)
    settings.save("user://find_exit_settings.cfg")

func save_difficulty(value: int):
    settings.set_value("game", "difficulty", value)
    settings.save("user://find_exit_settings.cfg")

func save_volume(value: float):
    settings.set_value("game", "volume", value)
    settings.save("user://find_exit_settings.cfg")
    apply_volume(value)

func apply_volume(value: float):
    var bus := AudioServer.get_bus_index("Master")
    AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value / 100.0, 0.001)))

func show_settings():
    settings_panel.show()

func show_multiplayer_status():
    status_label.text = "Multiplayer networking is not implemented yet."

func start_game():
    start_requested.emit()

func exit_game():
    get_tree().quit()
