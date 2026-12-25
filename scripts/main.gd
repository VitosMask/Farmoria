extends Control

const SAVE_PATH := "user://farmoria_save.cfg"
const GOLD := Color("#f4c95d")
const CREAM := Color("#fff2d5")
const PANEL := Color("#263b2e")

const CROPS := {
	"carrot": {"name": "Морковь", "icon": "🥕", "duration": 120, "reward": 25},
	"tomato": {"name": "Помидоры", "icon": "🍅", "duration": 300, "reward": 55},
	"corn": {"name": "Кукуруза", "icon": "🌽", "duration": 600, "reward": 100}
}

var coins := 120
var stars := 0
var farm_level := 1
var harvested := 0
var match_level := 1
var inventory: Dictionary = {"carrot": 0, "tomato": 0, "corn": 0, "egg": 0}
var planted_at := -1
var planted_crop := ""
var crop_ready := false

var board: Match3Board
var header_coins: Label
var status_label: Label
var level_label: Label
var retry_button: Button
var content: VBoxContainer
var crop_timer_label: Label
var plot_timer_labels: Dictionary = {}
var coop_timer_labels: Dictionary = {}
var harvest_button: Button
var farm_view := false
var tick_accumulator := 0.0
var farm_map: IsometricFarm
var farm_objects: Array[Dictionary] = [
	{"type": "house", "x": 4, "y": 1},
	{"type": "barn", "x": 6, "y": 3},
	{"type": "coop", "x": 2, "y": 4},
	{"type": "plot", "x": 4, "y": 5}
]
var selected_building := ""
var move_mode := false
var moving_object_index := -1
const ORDERS := [
	{"title": "Овощная корзина", "requirements": {"carrot": 1, "tomato": 1, "corn": 1}, "coins": 120, "xp": 15},
	{"title": "Запас для кухни", "requirements": {"carrot": 2, "tomato": 1}, "coins": 85, "xp": 10},
	{"title": "Кукурузная партия", "requirements": {"corn": 2}, "coins": 150, "xp": 20},
	{"title": "Завтрак на ферме", "requirements": {"egg": 2, "carrot": 1}, "coins": 110, "xp": 18}
]
const BUILDINGS := {
	"barn": {"name": "Сарай", "price": 80},
	"coop": {"name": "Курятник", "price": 100},
	"plot": {"name": "Грядка", "price": 60}
}

func _ready() -> void:
	_load_game()
	_initialize_farm_objects()
	_build_ui()

func _initialize_farm_objects() -> void:
	var changed := false
	var now := int(Time.get_unix_time_from_system())
	for i in farm_objects.size():
		var item: Dictionary = farm_objects[i]
		var item_type := str(item.get("type", ""))
		if item_type == "plot":
			if not item.has("crop"):
				farm_objects[i]["crop"] = ""
				changed = true
			if not item.has("planted_at"):
				farm_objects[i]["planted_at"] = -1
				changed = true
			if not item.has("ready"):
				farm_objects[i]["ready"] = false
				changed = true
		elif item_type == "coop":
			if not item.has("egg_ready_at") or int(item.get("egg_ready_at", 0)) <= 0:
				farm_objects[i]["egg_ready_at"] = now + 180
				farm_objects[i]["egg_ready"] = false
				changed = true
			elif not item.has("egg_ready"):
				farm_objects[i]["egg_ready"] = int(item.get("egg_ready_at", 0)) <= now
				changed = true
	if changed:
		_save_game()

func _process(delta: float) -> void:
	var has_growing_crops := false
	for item in farm_objects:
		if str(item.get("type", "")) == "coop" and int(item.get("egg_ready_at", 0)) > 0 and not bool(item.get("egg_ready", false)):
			has_growing_crops = true
			break
	for item in farm_objects:
		if str(item.get("type", "")) == "plot" and int(item.get("planted_at", -1)) >= 0 and not bool(item.get("ready", false)):
			has_growing_crops = true
			break
	if not has_growing_crops:
		return
	tick_accumulator += delta
	if tick_accumulator >= 1.0:
		tick_accumulator = 0.0
		_update_crop_clock()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_game()

func _exit_tree() -> void:
	_save_game()

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 14
	root.offset_top = 14
	root.offset_right = -14
	root.offset_bottom = -14
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var logo := Label.new()
	logo.text = "🌻 FARMORIA"
	logo.add_theme_font_size_override("font_size", 24)
	logo.add_theme_color_override("font_color", GOLD)
	top.add_child(logo)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	header_coins = Label.new()
	header_coins.add_theme_font_size_override("font_size", 16)
	header_coins.add_theme_color_override("font_color", CREAM)
	top.add_child(header_coins)
	_update_coins()

	var tabs := HFlowContainer.new()
	root.add_child(tabs)
	_add_button(tabs, "🌱 Ферма", func(): _show_farm())
	_add_button(tabs, "🧩 Головоломка", func(): _show_puzzle())
	_add_button(tabs, "📦 Склад и заказы", func(): _show_orders())

	root.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	_show_farm()

func _show_puzzle() -> void:
	farm_view = false
	_clear_content()
	content.add_child(_label("Головоломка Match-3", 25, GOLD))
	content.add_child(_label("Собирай линии из трёх и более овощей. Выполняй цель за ограниченное число ходов.", 15, CREAM))
	level_label = _label("", 18, GOLD)
	content.add_child(level_label)
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(center)
	board = Match3Board.new()
	board.crops_earned.connect(_on_crops_earned)
	board.progress_changed.connect(_on_match_progress)
	board.level_completed.connect(_on_level_completed)
	board.level_failed.connect(_on_level_failed)
	center.add_child(board)
	board.configure_level(match_level)
	status_label = _label("Каждый уровень становится сложнее. За совпадения получаешь монеты.", 16, CREAM)
	content.add_child(status_label)
	retry_button = Button.new()
	retry_button.text = "Повторить уровень"
	retry_button.visible = false
	retry_button.pressed.connect(_retry_level)
	content.add_child(retry_button)

func _on_match_progress(score: int, moves_left: int, target_score: int) -> void:
	if is_instance_valid(level_label):
		level_label.text = "Уровень %d / 30   •   Очки %d / %d   •   Ходы: %d" % [match_level, score, target_score, moves_left]

func _on_level_completed() -> void:
	if is_instance_valid(retry_button):
		retry_button.visible = false
	coins += 40
	stars += 1
	if match_level < 30:
		match_level += 1
	_save_game()
	_update_coins()
	if is_instance_valid(status_label):
		status_label.text = "Уровень пройден! +40 монет и +1 опыт. Вперёд!"
	if is_instance_valid(board):
		board.configure_level(match_level)

func _on_level_failed() -> void:
	if is_instance_valid(status_label):
		status_label.text = "Ходы закончились. Попробуй ещё раз — уровень сохранён."
	if is_instance_valid(retry_button):
		retry_button.visible = true

func _retry_level() -> void:
	if is_instance_valid(retry_button):
		retry_button.visible = false
	if is_instance_valid(board):
		board.configure_level(match_level)

func _show_farm() -> void:
	farm_view = true
	plot_timer_labels.clear()
	coop_timer_labels.clear()
	_clear_content()
	content.add_child(_label("Моя ферма", 27, GOLD))
	content.add_child(_label("Твоя земля в Новограде. Выбирай постройку, затем нажми на свободную клетку.", 15, CREAM))
	farm_map = IsometricFarm.new()
	farm_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	farm_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	farm_map.tile_selected.connect(_on_farm_tile_selected)
	farm_map.set_objects(farm_objects)
	var map_center := CenterContainer.new()
	map_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_center.add_child(farm_map)
	content.add_child(map_center)
	content.add_child(_label("Строительство — выбери объект и укажи место на карте:", 16, GOLD))
	var build_row := HFlowContainer.new()
	build_row.add_theme_constant_override("separation", 8)
	content.add_child(build_row)
	_add_button(build_row, "🪵 Сарай · 80", func(): _select_building("barn"))
	_add_button(build_row, "🐔 Курятник · 100", func(): _select_building("coop"))
	_add_button(build_row, "🌱 Грядка · 60", func(): _select_building("plot"))
	_add_button(build_row, "↔ Переместить", _enable_move_mode)
	var selection_text := "Выбрано: " + str(BUILDINGS[selected_building]["name"]) if BUILDINGS.has(selected_building) else ("Выбери объект на карте, чтобы переместить." if move_mode else ("Выбери клетку для переноса объекта." if moving_object_index >= 0 else "Выбери постройку для размещения."))
	content.add_child(_label(selection_text, 14, CREAM))
	content.add_child(_label("Склад: 🥕 %d   🍅 %d   🌽 %d   🥚 %d" % [inventory.get("carrot", 0), inventory.get("tomato", 0), inventory.get("corn", 0), inventory.get("egg", 0)], 15, CREAM))
	content.add_child(_label("Уровень фермы: %d   •   Собрано урожаев: %d" % [farm_level, harvested], 16, GOLD))
	content.add_child(_label("Грядки и урожай", 18, GOLD))
	var plot_count := 0
	var coop_count := 0
	for i in farm_objects.size():
		var object_type := str(farm_objects[i].get("type", ""))
		if object_type == "plot":
			plot_count += 1
			_show_plot_controls(i)
		elif object_type == "coop":
			coop_count += 1
			_show_coop_controls(i)
	if plot_count == 0:
		content.add_child(_label("Построй первую грядку, чтобы начать выращивать урожай.", 14, CREAM))
	if coop_count == 0:
		content.add_child(_label("Построй курятник, чтобы получать яйца.", 14, CREAM))
	_update_crop_clock()

func _show_orders() -> void:
	farm_view = false
	_clear_content()
	content.add_child(_label("Склад и доска заказов", 27, GOLD))
	content.add_child(_label("Собирай урожай на ферме и обменивай его на монеты и опыт.", 15, CREAM))
	var stock_card := PanelContainer.new()
	stock_card.add_theme_stylebox_override("panel", _panel_style())
	content.add_child(stock_card)
	var stock_rows := VBoxContainer.new()
	stock_rows.add_theme_constant_override("separation", 8)
	stock_card.add_child(stock_rows)
	stock_rows.add_child(_label("ТВОЙ СКЛАД", 17, GOLD))
	stock_rows.add_child(_label("🥕 Морковь: %d" % inventory.get("carrot", 0), 16, CREAM))
	stock_rows.add_child(_label("🍅 Помидоры: %d" % inventory.get("tomato", 0), 16, CREAM))
	stock_rows.add_child(_label("🌽 Кукуруза: %d" % inventory.get("corn", 0), 16, CREAM))
	stock_rows.add_child(_label("🥚 Яйца: %d" % inventory.get("egg", 0), 16, CREAM))
	content.add_child(_label("АКТИВНЫЕ ЗАКАЗЫ", 20, GOLD))
	for i in ORDERS.size():
		var order: Dictionary = ORDERS[i]
		var requirements: Dictionary = order["requirements"]
		var can_complete := true
		for crop_id in requirements:
			if int(inventory.get(crop_id, 0)) < int(requirements[crop_id]):
				can_complete = false
			break
		var order_card := PanelContainer.new()
		order_card.add_theme_stylebox_override("panel", _panel_style())
		content.add_child(order_card)
		var order_rows := VBoxContainer.new()
		order_rows.add_theme_constant_override("separation", 6)
		order_card.add_child(order_rows)
		order_rows.add_child(_label(str(order["title"]), 18, CREAM))
		order_rows.add_child(_label(_order_requirements_text(requirements), 14, CREAM))
		order_rows.add_child(_label("Награда: %d монет • %d опыта" % [order["coins"], order["xp"]], 14, GOLD))
		var order_button := Button.new()
		var order_index := i
		order_button.text = "Выполнить заказ" if can_complete else "Пока не хватает урожая"
		order_button.disabled = not can_complete
		order_button.custom_minimum_size = Vector2(0, 42)
		order_button.pressed.connect(func(): _complete_order(order_index))
		order_rows.add_child(order_button)

func _order_requirements_text(requirements: Dictionary) -> String:
	var parts: Array[String] = []
	for crop_id in requirements:
		if crop_id == "egg":
			parts.append("🥚 Яйца × %d" % requirements[crop_id])
		else:
			var crop: Dictionary = CROPS[crop_id]
			parts.append("%s %s × %d" % [crop["icon"], crop["name"], requirements[crop_id]])
	return "Нужно: " + ", ".join(parts)

func _complete_order(order_index: int) -> void:
	if order_index < 0 or order_index >= ORDERS.size():
		return
	var order: Dictionary = ORDERS[order_index]
	var requirements: Dictionary = order["requirements"]
	for crop_id in requirements:
		if int(inventory.get(crop_id, 0)) < int(requirements[crop_id]):
			return
	for crop_id in requirements:
		inventory[crop_id] = int(inventory.get(crop_id, 0)) - int(requirements[crop_id])
	coins += int(order["coins"])
	stars += int(order["xp"])
	_save_game()
	_update_coins()
	_show_orders()

func _select_building(building_id: String) -> void:
	if BUILDINGS.has(building_id):
		selected_building = building_id
		move_mode = false
		moving_object_index = -1
		_show_farm()

func _enable_move_mode() -> void:
	selected_building = ""
	move_mode = true
	moving_object_index = -1
	_show_farm()

func _on_farm_tile_selected(cell: Vector2i) -> void:
	var occupied_index := -1
	for i in farm_objects.size():
		var item: Dictionary = farm_objects[i]
		if int(item.get("x", -1)) == cell.x and int(item.get("y", -1)) == cell.y:
			occupied_index = i
			break

	if moving_object_index >= 0:
		if occupied_index >= 0:
			return
		farm_objects[moving_object_index]["x"] = cell.x
		farm_objects[moving_object_index]["y"] = cell.y
		moving_object_index = -1
		_save_game()
		_show_farm()
		return

	if move_mode:
		if occupied_index >= 0:
			moving_object_index = occupied_index
			move_mode = false
			_show_farm()
		return

	if selected_building.is_empty() or occupied_index >= 0:
		return
	var building: Dictionary = BUILDINGS[selected_building]
	var price := int(building["price"])
	if coins < price:
		selected_building = ""
		_show_farm()
		return
	coins -= price
	var new_object := {"type": selected_building, "x": cell.x, "y": cell.y}
	if selected_building == "plot":
		new_object["crop"] = ""
		new_object["planted_at"] = -1
		new_object["ready"] = false
	elif selected_building == "coop":
		new_object["egg_ready_at"] = int(Time.get_unix_time_from_system()) + 180
		new_object["egg_ready"] = false
	farm_objects.append(new_object)
	selected_building = ""
	_save_game()
	_update_coins()
	_show_farm()

func _show_plot_controls(plot_index: int) -> void:
	var plot: Dictionary = farm_objects[plot_index]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style())
	content.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	card.add_child(rows)
	rows.add_child(_label("🌱 Грядка %d · клетка %d:%d" % [plot_index + 1, int(plot.get("x", 0)), int(plot.get("y", 0))], 15, GOLD))
	var crop_id := str(plot.get("crop", ""))
	var planted_time := int(plot.get("planted_at", -1))
	if planted_time >= 0 and CROPS.has(crop_id):
		var crop: Dictionary = CROPS[crop_id]
		var elapsed := int(Time.get_unix_time_from_system()) - planted_time
		var remaining := maxi(0, int(crop["duration"]) - elapsed)
		if remaining == 0:
			rows.add_child(_label("✨ Созрело: %s" % crop["name"], 14, CREAM))
			var harvest_button := Button.new()
			harvest_button.text = "🧺 Собрать урожай"
			harvest_button.custom_minimum_size = Vector2(0, 40)
			harvest_button.pressed.connect(func(): _harvest_crop(plot_index))
			rows.add_child(harvest_button)
		else:
			var timer_label := _label("⏳ %s · осталось %s" % [crop["name"], _format_duration(remaining)], 14, CREAM)
			rows.add_child(timer_label)
			plot_timer_labels[plot_index] = timer_label
	else:
		rows.add_child(_label("Выбери культуру для посадки:", 13, CREAM))
		var crop_row := HFlowContainer.new()
		crop_row.add_theme_constant_override("separation", 6)
		rows.add_child(crop_row)
		_add_button(crop_row, "🥕 2 мин", func(): _plant_crop(plot_index, "carrot"))
		_add_button(crop_row, "🍅 5 мин", func(): _plant_crop(plot_index, "tomato"))
		_add_button(crop_row, "🌽 10 мин", func(): _plant_crop(plot_index, "corn"))

func _show_coop_controls(coop_index: int) -> void:
	var coop: Dictionary = farm_objects[coop_index]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style())
	content.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	card.add_child(rows)
	rows.add_child(_label("🐔 Курятник %d" % [coop_index + 1], 15, GOLD))
	var ready_at := int(coop.get("egg_ready_at", 0))
	var remaining := maxi(0, ready_at - int(Time.get_unix_time_from_system()))
	if ready_at > 0 and bool(coop.get("egg_ready", false)):
		rows.add_child(_label("🥚 Яйцо готово к сбору!", 14, CREAM))
		var collect_button := Button.new()
		collect_button.text = "Собрать яйцо"
		collect_button.custom_minimum_size = Vector2(0, 40)
		collect_button.pressed.connect(func(): _collect_egg(coop_index))
		rows.add_child(collect_button)
	else:
		var timer_label := _label("🐣 Следующее яйцо через %s" % _format_duration(remaining), 14, CREAM)
		rows.add_child(timer_label)
		coop_timer_labels[coop_index] = timer_label

func _collect_egg(coop_index: int) -> void:
	if coop_index < 0 or coop_index >= farm_objects.size():
		return
	var coop: Dictionary = farm_objects[coop_index]
	var ready_at := int(coop.get("egg_ready_at", 0))
	if ready_at <= 0 or not bool(coop.get("egg_ready", false)) or ready_at > int(Time.get_unix_time_from_system()):
		return
	inventory["egg"] = int(inventory.get("egg", 0)) + 1
	farm_objects[coop_index]["egg_ready_at"] = int(Time.get_unix_time_from_system()) + 180
	farm_objects[coop_index]["egg_ready"] = false
	save_game_and_refresh_farm()

func save_game_and_refresh_farm() -> void:
	_save_game()
	_show_farm()

func _plant_crop(plot_index: int, crop_id: String) -> void:
	if plot_index < 0 or plot_index >= farm_objects.size() or not CROPS.has(crop_id):
		return
	var plot: Dictionary = farm_objects[plot_index]
	if str(plot.get("type", "")) != "plot" or int(plot.get("planted_at", -1)) >= 0:
		return
	farm_objects[plot_index]["crop"] = crop_id
	farm_objects[plot_index]["planted_at"] = int(Time.get_unix_time_from_system())
	farm_objects[plot_index]["ready"] = false
	_save_game()
	_show_farm()

func _update_crop_clock() -> void:
	var became_ready := false
	var now := int(Time.get_unix_time_from_system())
	for i in farm_objects.size():
		var item: Dictionary = farm_objects[i]
		var item_type := str(item.get("type", ""))
		if item_type == "plot":
			var planted_time := int(item.get("planted_at", -1))
			var crop_id := str(item.get("crop", ""))
			if planted_time < 0 or not CROPS.has(crop_id):
				continue
			var crop: Dictionary = CROPS[crop_id]
			var remaining := maxi(0, int(crop["duration"]) - (now - planted_time))
			if remaining == 0 and not bool(item.get("ready", false)):
				farm_objects[i]["ready"] = true
				became_ready = true
			elif plot_timer_labels.has(i) and is_instance_valid(plot_timer_labels[i]):
				plot_timer_labels[i].text = "⏳ %s · осталось %s" % [crop["name"], _format_duration(remaining)]
		elif item_type == "coop":
			var egg_ready_at := int(item.get("egg_ready_at", 0))
			if egg_ready_at > 0 and egg_ready_at <= now and not bool(item.get("egg_ready", false)):
				farm_objects[i]["egg_ready"] = true
				became_ready = true
			elif egg_ready_at > now and coop_timer_labels.has(i) and is_instance_valid(coop_timer_labels[i]):
				coop_timer_labels[i].text = "🐣 Следующее яйцо через %s" % _format_duration(egg_ready_at - now)
	if became_ready:
		_save_game()
		if farm_view and is_instance_valid(content):
			_show_farm()

func _harvest_crop(plot_index: int) -> void:
	if plot_index < 0 or plot_index >= farm_objects.size():
		return
	var plot: Dictionary = farm_objects[plot_index]
	var crop_id := str(plot.get("crop", ""))
	var planted_time := int(plot.get("planted_at", -1))
	if planted_time < 0 or not CROPS.has(crop_id):
		return
	var crop: Dictionary = CROPS[crop_id]
	if int(Time.get_unix_time_from_system()) - planted_time < int(crop["duration"]):
		return
	inventory[crop_id] = int(inventory.get(crop_id, 0)) + 1
	harvested += 1
	if harvested % 3 == 0:
		farm_level += 1
	farm_objects[plot_index]["crop"] = ""
	farm_objects[plot_index]["planted_at"] = -1
	farm_objects[plot_index]["ready"] = false
	_save_game()
	_update_coins()
	_show_farm()

func _on_crops_earned(amount: int) -> void:
	coins += amount * 3
	stars += int(amount / 3)
	_update_coins()
	_save_game()
	if is_instance_valid(status_label):
		status_label.text = "Отлично! Совпадений: %d. +%d монет." % [amount, amount * 3]

func _save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("player", "coins", coins)
	config.set_value("player", "stars", stars)
	config.set_value("player", "farm_level", farm_level)
	config.set_value("player", "match_level", match_level)
	config.set_value("player", "harvested", harvested)
	config.set_value("player", "inventory", inventory)
	config.set_value("farm", "planted_at", planted_at)
	config.set_value("farm", "planted_crop", planted_crop)
	config.set_value("farm", "objects", farm_objects)
	config.save(SAVE_PATH)

func _load_game() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	coins = int(config.get_value("player", "coins", coins))
	stars = int(config.get_value("player", "stars", stars))
	farm_level = int(config.get_value("player", "farm_level", farm_level))
	match_level = clampi(int(config.get_value("player", "match_level", match_level)), 1, 30)
	harvested = int(config.get_value("player", "harvested", harvested))
	var saved_inventory: Variant = config.get_value("player", "inventory", inventory)
	if saved_inventory is Dictionary:
		for crop_id in CROPS:
			inventory[crop_id] = int(saved_inventory.get(crop_id, 0))
		inventory["egg"] = int(saved_inventory.get("egg", 0))
	planted_at = int(config.get_value("farm", "planted_at", -1))
	planted_crop = str(config.get_value("farm", "planted_crop", ""))
	var saved_objects: Array = config.get_value("farm", "objects", [])
	farm_objects.clear()
	for entry in saved_objects:
		if entry is Dictionary:
			farm_objects.append(entry)
	if farm_objects.is_empty():
		farm_objects = [
			{"type": "house", "x": 4, "y": 1},
			{"type": "barn", "x": 6, "y": 3},
			{"type": "coop", "x": 2, "y": 4},
			{"type": "plot", "x": 4, "y": 5, "crop": "", "planted_at": -1}
		]
	# Migrate older saves and initialize coop production clocks.
	for i in farm_objects.size():
		if str(farm_objects[i].get("type", "")) == "coop" and not farm_objects[i].has("egg_ready_at"):
			farm_objects[i]["egg_ready_at"] = int(Time.get_unix_time_from_system()) + 180
			farm_objects[i]["egg_ready"] = false
	# Migrate saves created before independent plot timers were introduced.
	for i in farm_objects.size():
		if str(farm_objects[i].get("type", "")) == "plot":
			if not farm_objects[i].has("crop"):
				farm_objects[i]["crop"] = ""
				farm_objects[i]["planted_at"] = -1
				farm_objects[i]["ready"] = false
	if planted_at >= 0 and CROPS.has(planted_crop):
		for i in farm_objects.size():
			if str(farm_objects[i].get("type", "")) == "plot" and int(farm_objects[i].get("planted_at", -1)) < 0:
				farm_objects[i]["crop"] = planted_crop
				farm_objects[i]["planted_at"] = planted_at
				farm_objects[i]["ready"] = int(Time.get_unix_time_from_system()) - planted_at >= int(CROPS[planted_crop]["duration"])
				break
	planted_at = -1
	planted_crop = ""
	crop_ready = false

func _update_coins() -> void:
	if is_instance_valid(header_coins):
		header_coins.text = "🪙 %d     ⭐ %d" % [coins, stars]

func _clear_content() -> void:
	harvest_button = null
	retry_button = null
	level_label = null
	status_label = null
	for child in content.get_children():
		child.queue_free()
	crop_timer_label = null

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
	button.add_theme_font_size_override("font_size", 16)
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

func _format_duration(seconds: int) -> String:
	var minutes := int(seconds / 60)
	var secs := seconds % 60
	if minutes > 0:
		return "%d мин %02d сек" % [minutes, secs]
	return "%d сек" % secs
