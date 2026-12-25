extends Control

var coins := 120
var stars := 0
var farm_level := 1
var harvested := 0
var planted_at := -1
var crop_ready := false
var board: Match3Board
var header_coins: Label
var status_label: Label
var content: VBoxContainer
var farm_view := false

const BG := Color("#17251d")
const PANEL := Color("#263b2e")
const GOLD := Color("#f4c95d")
const CREAM := Color("#fff2d5")

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 28)
	root.add_theme_constant_override("margin_top", 22)
	root.add_theme_constant_override("margin_right", 28)
	root.add_theme_constant_override("margin_bottom", 22)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var logo := Label.new()
	logo.text = "🌻 FARMORIA"
	logo.add_theme_font_size_override("font_size", 30)
	logo.add_theme_color_override("font_color", GOLD)
	top.add_child(logo)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	header_coins = Label.new()
	header_coins.add_theme_font_size_override("font_size", 22)
	header_coins.add_theme_color_override("font_color", CREAM)
	top.add_child(header_coins)
	_update_coins()

	var tabs := HBoxContainer.new()
	root.add_child(tabs)
	_add_button(tabs, "🌱 Ферма", func(): _show_farm())
	_add_button(tabs, "🧩 Головоломка", func(): _show_puzzle())

	var separator := HSeparator.new()
	root.add_child(separator)
	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	root.add_child(content)
	_show_puzzle()

func _show_puzzle() -> void:
	farm_view = false
	_clear_content()
	var title := _label("Собирай урожай — развивай ферму!", 25, GOLD)
	content.add_child(title)
	content.add_child(_label("Меняй местами соседние овощи. Собирай линии от трёх и получай монеты.", 15, CREAM))
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(center)
	board = Match3Board.new()
	board.crops_earned.connect(_on_crops_earned)
	board.move_made.connect(func(): pass)
	center.add_child(board)
	status_label = _label("Твоя ферма начинается с первого урожая.", 17, CREAM)
	content.add_child(status_label)

func _show_farm() -> void:
	farm_view = true
	_clear_content()
	content.add_child(_label("Моя ферма", 27, GOLD))
	content.add_child(_label("Небольшой участок — большое будущее. Посади урожай и возвращайся за ним!", 15, CREAM))
	var farm_card := PanelContainer.new()
	farm_card.add_theme_stylebox_override("panel", _panel_style())
	content.add_child(farm_card)
	var farm_rows := VBoxContainer.new()
	farm_rows.add_theme_constant_override("separation", 12)
	farm_card.add_child(farm_rows)
	farm_rows.add_child(_label("🏡  Дом фермера       📦  Сарай       🐔  Курятник", 21, CREAM))
	farm_rows.add_child(_label("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━", 15, Color("#739477")))
	farm_rows.add_child(_label("🌿  Грядка №1", 19, CREAM))
	if planted_at < 0:
		_add_button(farm_rows, "🥕 Посадить морковь (бесплатно)", _plant_crop)
	elif crop_ready:
		_add_button(farm_rows, "🧺 Собрать урожай  (+25 монет)", _harvest_crop)
	else:
		var remaining := maxi(0, 30 - int(Time.get_unix_time_from_system() - planted_at))
		farm_rows.add_child(_label("⏳ Морковь растёт: %d сек." % remaining, 18, GOLD))
		_add_button(farm_rows, "Обновить состояние", _refresh_farm)
	farm_rows.add_child(_label("🌱 Морковь • 🍅 Помидоры • 🌽 Кукуруза", 16, CREAM))
	farm_rows.add_child(_label("Уровень фермы: %d     Собрано овощей: %d" % [farm_level, harvested], 17, GOLD))
	var hint := _label("Следующий этап: расширение участка, новые культуры и постройки.", 14, CREAM)
	content.add_child(hint)

func _on_crops_earned(amount: int) -> void:
	coins += amount * 3
	stars += int(amount / 3)
	_update_coins()
	if is_instance_valid(status_label):
		status_label.text = "Отлично! Собрано %d овощей. +%d монет." % [amount, amount * 3]

func _plant_crop() -> void:
	planted_at = int(Time.get_unix_time_from_system())
	crop_ready = false
	_refresh_farm()

func _refresh_farm() -> void:
	if planted_at >= 0 and Time.get_unix_time_from_system() - planted_at >= 30:
		crop_ready = true
	_show_farm()

func _harvest_crop() -> void:
	coins += 25
	harvested += 1
	planted_at = -1
	crop_ready = false
	if harvested % 3 == 0:
		farm_level += 1
	_update_coins()
	_show_farm()

func _update_coins() -> void:
	if is_instance_valid(header_coins):
		header_coins.text = "🪙 %d     ⭐ %d" % [coins, stars]

func _clear_content() -> void:
	for child in content.get_children():
		child.queue_free()

func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _add_button(parent: Node, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_stylebox_override("normal", _button_style(Color("#426b4c")))
	button.add_theme_stylebox_override("hover", _button_style(Color("#56865e")))
	button.pressed.connect(action)
	parent.add_child(button)

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(16)
	style.set_content_margin_all(18)
	return style

func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(10)
	style.set_content_margin_all(8)
	return style
