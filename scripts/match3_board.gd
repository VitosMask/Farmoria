extends Control
class_name Match3Board

signal crops_earned(amount: int)
signal move_made
signal progress_changed(score: int, moves_left: int, target_score: int)
signal level_completed
signal level_failed

const SIZE := 8
const TILE := 58.0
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

func _ready() -> void:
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
	for y in SIZE:
		var row: Array = []
		for x in SIZE:
			row.append(rng.randi_range(0, COLORS.size() - 1))
		grid.append(row)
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
	if matches.is_empty():
		_swap(a, b)
		queue_redraw()
		return
	busy = true
	moves_left -= 1
	move_made.emit()
	progress_changed.emit(score, moves_left, target_score)
	_resolve_matches()

func _swap(a: Vector2i, b: Vector2i) -> void:
	var temp = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = temp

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

func _resolve_matches() -> void:
	var matches := _find_matches()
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
	score += matches.size() * 10
	crops_earned.emit(matches.size())
	progress_changed.emit(score, moves_left, target_score)
	for cell in matches:
		grid[cell.y][cell.x] = -1
	for x in SIZE:
		var write_y := SIZE - 1
		for y in range(SIZE - 1, -1, -1):
			if grid[y][x] != -1:
				grid[write_y][x] = grid[y][x]
				write_y -= 1
		for y in range(write_y, -1, -1):
			grid[y][x] = rng.randi_range(0, COLORS.size() - 1)
	queue_redraw()
	await get_tree().create_timer(0.16).timeout
	_resolve_matches()
