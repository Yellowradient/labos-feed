extends Node3D

# LAB OS prototype: local construction and JSON persistence only.
const SAVE_PATH := "user://lab_os_world.json"
var placements: Array[Dictionary] = []
var selected_kind := "Wall"
var status_label: Label
var world_root: Node3D
var camera: Camera3D
var player: Node3D
var moving := false
var last_pointer := Vector2.ZERO
const COUCH := Vector3(-14, 0, -9)
const COUCHMAN := Vector3(-10, 0, -14)
const PROGRESS_PATH := "user://lab_os_player.json"
const CAMERA_OFFSET := Vector3(9, 11.4, 11.4)
const RUMOUR := "Couchman: I heard noises from the cellar entrance last night."
var rumour_heard := false
var on_couch := true
var near_couchman := false

func _ready() -> void:
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	_make_floor()
	_make_light()
	_make_camera()
	_make_player_and_companions()
	_make_pub()
	_make_ui()
	_load_world()
	_load_progress()
	camera.position = player.position + CAMERA_OFFSET

func _make_floor() -> void:
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(48, 0.2, 48)
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	floor.position.y = -0.15
	floor.material_override = _material(Color(0.22, 0.39, 0.27))
	add_child(floor)
	var grid := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(48, 48)
	grid.mesh = plane
	grid.position.y = -0.04
	grid.material_override = _material(Color(0.26, 0.46, 0.31))
	add_child(grid)

func _make_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.7
	add_child(sun)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.52, 0.7, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	environment.environment = env
	add_child(environment)

func _make_camera() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(15, 19, 19)
	add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.current = true

func _make_player_and_companions() -> void:
	player = _block("Dr Proton", COUCH + Vector3(0, 1, 0), Vector3(0.8, 2, 0.8), Color(0.1, 0.5, 0.95), self)
	_block("Fox", Vector3(-16, 0.45, -8), Vector3(1.2, 0.8, 0.7), Color(0.95, 0.43, 0.1), self)
	_block("Dragon", Vector3(-11, 1.0, -9), Vector3(1.8, 1.8, 1.2), Color(0.55, 0.19, 0.72), self)
	_block("Yellow Duck", Vector3(-15, 0.45, -12), Vector3(0.7, 0.7, 0.7), Color(1.0, 0.86, 0.1), self)
	_block("Couchman NPC", COUCHMAN + Vector3(0, 1, 0), Vector3(0.8, 2, 0.8), Color(0.6, 0.42, 0.3), self)

func _material(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	return mat

func _block(title: String, pos: Vector3, size: Vector3, col: Color, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = title
	root.position = pos
	parent.add_child(root)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _material(col)
	root.add_child(mesh)
	return root

func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	layer.add_child(panel)
	var row := HBoxContainer.new()
	panel.add_child(row)
	for kind in ["Wall", "House", "Tree", "Portal", "Loot"]:
		var button := Button.new()
		button.text = kind
		button.custom_minimum_size = Vector2(96, 60)
		button.pressed.connect(_select_kind.bind(kind))
		row.add_child(button)
	for action in ["Save", "Load", "Clear", "Test"]:
		var button := Button.new()
		button.text = action
		button.custom_minimum_size = Vector2(96, 60)
		button.pressed.connect(_action.bind(action))
		row.add_child(button)
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	layer.add_child(bottom)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column := VBoxContainer.new()
	bottom.add_child(column)
	status_label = Label.new()
	status_label.text = "LAB OS 0.1.3 | Wall selected | Tap ground to place"
	column.add_child(status_label)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var controls := HBoxContainer.new()
	column.add_child(controls)
	for item in ["◀", "▲", "▼", "▶"]:
		var button := Button.new()
		button.text = item
		button.custom_minimum_size = Vector2(72, 55)
		button.pressed.connect(_move_player.bind(item))
		controls.add_child(button)

func _select_kind(kind: String) -> void:
	selected_kind = kind
	status_label.text = "Selected: %s | Tap ground to place" % kind

func _move_player(direction: String) -> void:
	var delta := Vector3.ZERO
	match direction:
		"◀": delta.x = -1
		"▶": delta.x = 1
		"▲": delta.z = -1
		"▼": delta.z = 1
	player.position += delta
	player.position.x = clampf(player.position.x, -23, 23)
	player.position.z = clampf(player.position.z, -23, 23)
	camera.position = player.position + CAMERA_OFFSET
	_check_places()

func _unhandled_input(event: InputEvent) -> void:
	# Touch arrives as an emulated mouse click, so one branch is enough.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_place_from_screen(event.position)

func _place_from_screen(screen_pos: Vector2) -> void:
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	if absf(direction.y) < 0.001:
		return
	var distance := -origin.y / direction.y
	if distance <= 0:
		return
	var point := origin + direction * distance
	if absf(point.x) > 22 or absf(point.z) > 22:
		return
	var location := Vector3(roundf(point.x), 0, roundf(point.z))
	_add_object(selected_kind, location, true)

func _add_object(kind: String, pos: Vector3, record: bool) -> void:
	var size := Vector3.ONE
	var color := Color(0.55, 0.55, 0.62)
	match kind:
		"Wall": size = Vector3(3, 2.5, 0.4); color = Color(0.66, 0.65, 0.59)
		"House": size = Vector3(5, 3, 4); color = Color(0.74, 0.44, 0.3)
		"Tree": size = Vector3(1.4, 4, 1.4); color = Color(0.12, 0.55, 0.2)
		"Portal": size = Vector3(2, 3.5, 0.5); color = Color(0.28, 0.8, 0.95)
		"Loot": size = Vector3(0.6, 0.6, 0.6); color = Color(1, 0.7, 0.08)
	_block(kind, pos + Vector3(0, size.y * 0.5, 0), size, color, world_root)
	if record:
		placements.append({"kind": kind, "x": pos.x, "z": pos.z})
		status_label.text = "%s placed | %d objects" % [kind, placements.size()]

func _action(action: String) -> void:
	match action:
		"Save":
			var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
			if file == null:
				status_label.text = "Save failed"
				return
			file.store_string(JSON.stringify({"version": 1, "objects": placements}))
			status_label.text = "World saved locally"
		"Load": _load_world()
		"Test":
			var report := "LabOS 0.1.3 | objects: %d | fps: %d | OS: %s | rumour heard: %s" % [placements.size(), Engine.get_frames_per_second(), OS.get_name(), rumour_heard]
			DisplayServer.clipboard_set(report)
			status_label.text = "Copied: " + report
		"Clear":
			_clear_world()
			status_label.text = "World cleared"

func _clear_world() -> void:
	for child in world_root.get_children():
		child.queue_free()
	placements.clear()

func _load_world() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary) or not (parsed.get("objects") is Array):
		status_label.text = "Invalid save file"
		return
	_clear_world()
	for item in parsed["objects"]:
		if item is Dictionary and item.get("kind", "") in ["Wall", "House", "Tree", "Portal", "Loot"]:
			var pos := Vector3(float(item.get("x", 0)), 0, float(item.get("z", 0)))
			if absf(pos.x) <= 22 and absf(pos.z) <= 22:
				_add_object(item["kind"], pos, true)
	status_label.text = "Loaded %d objects" % placements.size()

func _make_pub() -> void:
	var wood := Color(0.42, 0.27, 0.16)
	var red := Color(0.62, 0.12, 0.14)
	_block("Pub floor", Vector3(-12, 0, -12), Vector3(12, 0.08, 11), Color(0.5, 0.36, 0.22), self)
	_block("Pub back wall", Vector3(-12, 1, -17.5), Vector3(12, 2, 0.3), wood, self)
	_block("Pub side wall", Vector3(-18, 1, -12), Vector3(0.3, 2, 11), wood, self)
	_block("Pub counter", Vector3(-10, 0.6, -15.5), Vector3(4, 1.2, 0.8), wood, self)
	_block("Table", Vector3(-15, 0.4, -15), Vector3(1.4, 0.8, 1.4), wood, self)
	_block("Couch seat", COUCH + Vector3(0, 0.3, 0), Vector3(3, 0.6, 1.4), red, self)
	_block("Couch back", COUCH + Vector3(0, 0.9, -0.9), Vector3(3, 1.8, 0.4), red, self)
	_name_tag("Couch", COUCH + Vector3(0, 2.6, -0.9))
	_name_tag("Couchman", COUCHMAN + Vector3(0, 2.7, 0))
	_name_tag("Couchman Pub", Vector3(-12, 3.4, -17.5))

func _name_tag(text: String, pos: Vector3) -> void:
	var tag := Label3D.new()
	tag.text = text
	tag.position = pos
	tag.font_size = 64
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(tag)

func _check_places() -> void:
	var here := Vector2(player.position.x, player.position.z)
	var at_couch := here.distance_to(Vector2(COUCH.x, COUCH.z)) < 1.5
	var at_couchman := here.distance_to(Vector2(COUCHMAN.x, COUCHMAN.z)) < 2.2
	if at_couchman and not near_couchman:
		rumour_heard = true
		status_label.text = RUMOUR + " (Rest on the couch to save this.)"
	if at_couch and not on_couch:
		_save_progress()
	near_couchman = at_couchman
	on_couch = at_couch

func _save_progress() -> void:
	var file := FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if file == null:
		status_label.text = "Couch save failed"
		return
	file.store_string(JSON.stringify({"version": 1, "rumour_heard": rumour_heard}))
	status_label.text = "Rested on the couch. Progress saved."

func _load_progress() -> void:
	if not FileAccess.file_exists(PROGRESS_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS_PATH))
	if parsed is Dictionary:
		rumour_heard = bool(parsed.get("rumour_heard", false))
