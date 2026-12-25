extends Control
class_name Match3Board

signal crops_earned(amount: int)
signal move_made
signal progress_changed(score: int, moves_left: int, target_score: int)
signal level_completed
signal level_failed

const SIZE := 8
var TILE := 58.0
const GAP := 5.0
const COLORS := [
	Color("#f28b35"), Color("#f3cf45"), Color("#d94e45"),
	Color("#45b96c"), Color("#d94f9a"), Color("#9b72d8")
]
const NAMES := ["Морковь", "Кукуруза", "Томат", "Арбуз", "Клубника", "Тыква"]

var grid: Array = []
var selected := Vector2i(-1, -1)
var busy := false
var rng := RandomNumberGenerator.new()
var level_number := 1
var score := 0
var target_score := 60
var moves_left := 20
var level_finished := false
# 0 = normal, 1 = row rocket, 2 = color basket, 3 = field harvester.
var specials: Array = []
var last_swap_target := Vector2i(-1, -1)
var forced_clear: Array[Vector2i] = []

func _ready() -> void:
	var available_width := get_viewport_rect().size.x - 66.0
	TILE = maxf(30.0, minf(58.0, available_width / float(SIZE) - GAP - 0.5))
	custom_minimum_size = Vector2(SIZE * (TILE + GAP) + GAP, SIZE * (TILE + GAP) + GAP)
	mouse_filter = Control.MOUSE_FILTER_STOP
	rng.randomize()
	_new_board()

func configure_level(number: int) -> void:
	level_number = clampi(number, 1, 30)
	target_score = 60 + (level_number - 1) * 15
	moves_left = maxi(12, 20 - int((level_number - 1) / 5))
	score = 0
	level_finished = false
	busy = false
	selected = Vector2i(-1, -1)
	_new_board()
	progress_changed.emit(score, moves_left, target_score)

func _new_board() -> void:
	grid.clear()
	specials.clear()
	for y in SIZE:
		var row: Array = []
		var special_row: Array = []
		for x in SIZE:
			row.append(rng.randi_range(0, COLORS.size() - 1))
			special_row.append(0)
		grid.append(row)
		specials.append(special_row)
	while not _find_matches().is_empty():
		for y in SIZE:
			for x in SIZE:
				grid[y][x] = rng.randi_range(0, COLORS.size() - 1)
	queue_redraw()

func _draw() -> void:
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(GAP + x * (TILE + GAP), GAP + y * (TILE + GAP))
			var rect := Rect2(p, Vector2(TILE, TILE))
			draw_rect(rect, Color("#294335"), true, 9.0)
			draw_rect(rect, COLORS[grid[y][x]], true, 7.0)
			draw_circle(p + Vector2(TILE * 0.35, TILE * 0.3), 5.0, Color(1, 1, 1, 0.24))
			if specials[y][x] > 0:
				var bonus_color: Color = [Color.TRANSPARENT, Color("#f8e16c"), Color("#f3a5e1"), Color("#9de5ff")][int(specials[y][x])]
				draw_circle(p + Vector2(TILE * 0.5, TILE * 0.5), 13.0, bonus_color)
				var bonus_text: String = ["", "↔", "✦", "✹"][int(specials[y][x])]
				draw_string(ThemeDB.fallback_font, p + Vector2(TILE * 0.5 - 8, TILE * 0.5 + 7), bonus_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 21, Color("#263b2e"))
			if selected == Vector2i(x, y):
				draw_rect(rect.grow(-2), Color("#fff3a6"), false, 4.0, true)

func _gui_input(event: InputEvent) -> void:
	if busy or level_finished or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var cell := Vector2i(int((event.position.x - GAP) / (TILE + GAP)), int((event.position.y - GAP) / (TILE + GAP)))
	if cell.x < 0 or cell.y < 0 or cell.x >= SIZE or cell.y >= SIZE:
		return
	if selected.x == -1:
		selected = cell
	elif absi(selected.x - cell.x) + absi(selected.y - cell.y) == 1:
		var old := selected
		selected = Vector2i(-1, -1)
		_swap_and_resolve(old, cell)
	else:
		selected = cell
	queue_redraw()

func _swap_and_resolve(a: Vector2i, b: Vector2i) -> void:
	_swap(a, b)
	var matches := _find_matches()
	var activated: Array[Vector2i] = []
	if specials[a.y][a.x] > 0:
		activated = _special_clear(a)
	elif specials[b.y][b.x] > 0:
		activated = _special_clear(b)
	if not activated.is_empty():
		for cell in activated:
			if not forced_clear.has(cell):
				forced_clear.append(cell)
		last_swap_target = Vector2i(-1, -1)
	elif matches.is_empty():
		_swap(a, b)
		queue_redraw()
		return
	else:
		last_swap_target = b
	busy = true
	moves_left -= 1
	move_made.emit()
	progress_changed.emit(score, moves_left, target_score)
	_resolve_matches()

func _swap(a: Vector2i, b: Vector2i) -> void:
	var temp = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = temp
	var special_temp = specials[a.y][a.x]
	specials[a.y][a.x] = specials[b.y][b.x]
	specials[b.y][b.x] = special_temp

func _find_matches() -> Array[Vector2i]:
	var found: Dictionary = {}
	for y in SIZE:
		var run := 1
		for x in range(1, SIZE + 1):
			if x < SIZE and grid[y][x] == grid[y][x - 1]:
				run += 1
			else:
				if run >= 3:
					for k in range(x - run, x):
						found[Vector2i(k, y)] = true
				run = 1
	for x in SIZE:
		var run := 1
		for y in range(1, SIZE + 1):
			if y < SIZE and grid[y][x] == grid[y - 1][x]:
				run += 1
			else:
				if run >= 3:
					for k in range(y - run, y):
						found[Vector2i(x, k)] = true
				run = 1
	var result: Array[Vector2i] = []
	for cell in found.keys():
		result.append(cell)
	return result

func _special_for_match(matches: Array[Vector2i], anchor: Vector2i) -> int:
	if not matches.has(anchor):
		return 0
	var horizontal := 0
	var vertical := 0
	for cell in matches:
		if cell.y == anchor.y:
			horizontal += 1
		if cell.x == anchor.x:
			vertical += 1
	if horizontal >= 3 and vertical >= 3:
		return 3
	if matches.size() >= 5:
		return 2
	if horizontal >= 4 or vertical >= 4:
		return 1
	return 0

func _special_clear(cell: Vector2i) -> Array[Vector2i]:
	var kind := int(specials[cell.y][cell.x])
	var color := int(grid[cell.y][cell.x])
	var clear: Dictionary = {}
	if kind == 1:
		for x in SIZE:
			clear[Vector2i(x, cell.y)] = true
	elif kind == 2:
		for y in SIZE:
			for x in SIZE:
				if grid[y][x] == color:
					clear[Vector2i(x, y)] = true
	elif kind == 3:
		for y in range(maxi(0, cell.y - 1), mini(SIZE, cell.y + 2)):
			for x in range(maxi(0, cell.x - 1), mini(SIZE, cell.x + 2)):
				clear[Vector2i(x, y)] = true
	specials[cell.y][cell.x] = 0
	var result: Array[Vector2i] = []
	for position in clear.keys():
		result.append(position)
	return result

func _resolve_matches() -> void:
	var matches := _find_matches()
	if not forced_clear.is_empty():
		for cell in forced_clear:
			if not matches.has(cell):
				matches.append(cell)
		forced_clear.clear()
	if matches.is_empty():
		busy = false
		queue_redraw()
		if not level_finished and score >= target_score:
			level_finished = true
			level_completed.emit()
		elif not level_finished and moves_left <= 0:
			level_finished = true
			level_failed.emit()
		return
	var special_type := 0
	var special_cell := Vector2i(-1, -1)
	if last_swap_target.x >= 0:
		special_type = _special_for_match(matches, last_swap_target)
		if special_type > 0:
			special_cell = last_swap_target
		last_swap_target = Vector2i(-1, -1)
	score += matches.size() * 10
	crops_earned.emit(matches.size())
	progress_changed.emit(score, moves_left, target_score)
	for cell in matches:
		if cell == special_cell:
			continue
		grid[cell.y][cell.x] = -1
		if specials[cell.y][cell.x] > 0:
			specials[cell.y][cell.x] = 0
	if special_type > 0:
		specials[special_cell.y][special_cell.x] = special_type
	for x in SIZE:
		var write_y := SIZE - 1
		for y in range(SIZE - 1, -1, -1):
			if grid[y][x] != -1:
				grid[write_y][x] = grid[y][x]
				specials[write_y][x] = specials[y][x]
				if write_y != y:
					specials[y][x] = 0
				write_y -= 1
		for y in range(write_y, -1, -1):
			grid[y][x] = rng.randi_range(0, COLORS.size() - 1)
			specials[y][x] = 0
	queue_redraw()
	await get_tree().create_timer(0.16).timeout
	_resolve_matches()
