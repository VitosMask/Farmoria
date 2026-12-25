extends Control
class_name IsometricFarm

signal tile_selected(cell: Vector2i)

const GRID_W := 9
const GRID_H := 7
const TILE_W := 76.0
const TILE_H := 38.0
const GRASS_A := Color("#79ad62")
const GRASS_B := Color("#6fa45b")
const GRID_LINE := Color("#a8cf86", 0.55)

var farm_objects: Array[Dictionary] = []
var selected_cell := Vector2i(-1, -1)
var render_scale := 1.0
var draw_origin := Vector2(380, 58)

func _ready() -> void:
	custom_minimum_size = Vector2(360, 220)
	mouse_filter = Control.MOUSE_FILTER_STOP

func set_objects(objects: Array[Dictionary]) -> void:
	farm_objects = objects.duplicate(true)
	queue_redraw()

func _draw() -> void:
	render_scale = minf(minf(size.x / 760.0, size.y / 420.0), 1.0)
	draw_origin = Vector2(380, 58)
	draw_set_transform(Vector2(size.x * 0.5 - 380.0 * render_scale, 0), 0.0, Vector2(render_scale, render_scale))
	var origin := draw_origin
	for y in GRID_H:
		for x in GRID_W:
			var cell := Vector2i(x, y)
			var center := _cell_to_screen(cell, origin)
			var points := PackedVector2Array([
				center + Vector2(0, -TILE_H * 0.5),
				center + Vector2(TILE_W * 0.5, 0),
				center + Vector2(0, TILE_H * 0.5),
				center + Vector2(-TILE_W * 0.5, 0)
			])
			draw_colored_polygon(points, GRASS_A if (x + y) % 2 == 0 else GRASS_B)
			for i in 4:
				draw_line(points[i], points[(i + 1) % 4], GRID_LINE, 1.2, true)
			if selected_cell == cell:
				draw_colored_polygon(points, Color("#f5d76e", 0.35))
				draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color("#fff1a8"), 3.0, true)
	var ordered := farm_objects.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("x", 0)) + int(a.get("y", 0)) < int(b.get("x", 0)) + int(b.get("y", 0))
	)
	for item in ordered:
		_draw_object(item, _cell_to_screen(Vector2i(int(item.get("x", 0)), int(item.get("y", 0))), origin))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _cell_to_screen(cell: Vector2i, origin: Vector2) -> Vector2:
	return origin + Vector2((cell.x - cell.y) * TILE_W * 0.5, (cell.x + cell.y) * TILE_H * 0.5)

func _draw_object(item: Dictionary, center: Vector2) -> void:
	var kind := str(item.get("type", ""))
	match kind:
		"house":
			_draw_house(center, Color("#e8d4a0"), Color("#a84f3e"), "ДОМ")
		"barn":
			_draw_house(center, Color("#d9b477"), Color("#8d3e35"), "САРАЙ")
		"coop":
			_draw_house(center, Color("#e5d7b4"), Color("#c18b43"), "КУРЫ")
		"plot":
			_draw_plot(center)
		_:
			_draw_plot(center)

func _draw_house(center: Vector2, wall: Color, roof: Color, caption: String) -> void:
	_draw_shadow(center + Vector2(0, 12), Vector2(36, 12))
	var left := center + Vector2(-25, -13)
	var right := center + Vector2(25, -13)
	var top := center + Vector2(0, -38)
	var front := center + Vector2(0, -3)
	draw_colored_polygon(PackedVector2Array([left, top, front, center + Vector2(-25, 0)]), roof)
	draw_colored_polygon(PackedVector2Array([top, right, center + Vector2(25, 0), front]), roof.darkened(0.12))
	draw_colored_polygon(PackedVector2Array([center + Vector2(-21, -2), front, center + Vector2(0, 12), center + Vector2(-21, 8)]), wall.darkened(0.12))
	draw_colored_polygon(PackedVector2Array([front, center + Vector2(21, -2), center + Vector2(21, 8), center + Vector2(0, 12)]), wall)
	draw_rect(Rect2(center + Vector2(-5, 0), Vector2(10, 12)), Color("#704a32"))
	draw_string(ThemeDB.fallback_font, center + Vector2(-25, 28), caption, HORIZONTAL_ALIGNMENT_CENTER, 50, 10, Color("#fff4d8"))

func _draw_shadow(center: Vector2, radii: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 16:
		var angle := TAU * float(i) / 16.0
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(points, Color(0, 0, 0, 0.22))

func _draw_plot(center: Vector2) -> void:
	var diamond := PackedVector2Array([
		center + Vector2(0, -15), center + Vector2(31, 0),
		center + Vector2(0, 15), center + Vector2(-31, 0)
	])
	draw_colored_polygon(diamond, Color("#79563c"))
	for i in 3:
		var start := center + Vector2(-18 + i * 12, 4 - i * 2)
		draw_line(start, start + Vector2(0, -10), Color("#4b8c43"), 3.0)
		draw_circle(start + Vector2(0, -10), 4, Color("#6abf55"))

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var zoom := minf(minf(size.x / 760.0, size.y / 420.0), 1.0)
	var offset := Vector2(size.x * 0.5 - 380.0 * zoom, 0)
	var unscaled := Vector2((event.position.x - offset.x) / zoom, event.position.y / zoom)
	var local := unscaled - Vector2(380, 58)
	var dx := local.x / (TILE_W * 0.5)
	var dy := local.y / (TILE_H * 0.5)
	var cell := Vector2i(roundi((dx + dy) * 0.5), roundi((dy - dx) * 0.5))
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return
	selected_cell = cell
	tile_selected.emit(cell)
	queue_redraw()
