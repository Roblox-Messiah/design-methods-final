
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var spawn_zone: Control = $SpawnZone
@onready var instruction: TextureRect = $Instruction
@onready var time_bar: ProgressBar = $TimeBar

@onready var result_text: Label = (
	get_node_or_null("ResultsText") as Label
)

# ==========================================
# PENCIL CURSOR
# ==========================================

@export_group("Pencil Cursor")

@export var pencil_cursor: Texture2D

# Actual drawing point on the pencil texture.
@export var pencil_hotspot: Vector2 = Vector2.ZERO

var pencil_override_enabled: bool = false

# ==========================================
# SCENE SETTINGS
# ==========================================

@export var next_scene: PackedScene

@export_file("*.tscn")
var game_over_scene_path: String = "res://Scenes/game_over.tscn"


# ==========================================
# GAMEPLAY SETTINGS
# ==========================================

@export_group("Gameplay")

# Number of sketches needed to win.
@export_range(1, 30, 1)
var sketch_count: int = 5

# Time between new drawing squares.
@export_range(0.1, 10.0, 0.1)
var spawn_interval: float = 1.2

# Time before an unfinished square disappears.
@export_range(0.5, 20.0, 0.1)
var square_lifetime: float = 3.5

# Mouse movement needed to complete a sketch.
@export_range(50.0, 3000.0, 10.0)
var drawing_distance: float = 350.0

# Brief pause allowance between mouse movements.
@export var drawing_grace_period: float = 0.15

# Time spent displaying the result.
@export var result_duration: float = 1.5


# ==========================================
# SKETCH TEXTURES
# ==========================================

@export_group("Sketch Textures")

# Add as many possible sketch images as you want.
@export var sketch_textures: Array[Texture2D] = []


# ==========================================
# DRAWING SQUARE APPEARANCE
# ==========================================

@export_group("Drawing Squares")

# Minimum and maximum randomized square sizes.
@export var min_square_size: float = 130.0
@export var max_square_size: float = 260.0

# Minimum spacing between unfinished squares.
@export var square_spacing: float = 5.0

# Number of random positions to test per spawn attempt.
@export var spawn_attempts: int = 60

# Color of the blank drawing square.
@export var paper_color: Color = Color("#f7f3e5")

# Border around an unfinished sketch.
@export var border_color: Color = Color("#333333")

# Border around a completed sketch.
@export var completed_border_color: Color = Color("#329c46")

@export var border_width: int = 3

# Padding between the image and square edges.
@export var image_padding: float = 10.0

@export var square_fade_in: float = 0.25
@export var square_fade_out: float = 0.65


# ==========================================
# INSTRUCTION ANIMATION
# ==========================================

@export_group("Instruction Animation")

@export var slide_in_duration: float = 0.35
@export var instruction_hold_duration: float = 0.8
@export var slide_out_duration: float = 0.25


# ==========================================
# INSTRUCTION OVERLAY
# ==========================================

@export_group("Instruction Overlay")

@export var overlay_color: Color = Color(
	0.0, 0.0, 0.0, 0.65
)

@export var fade_in_duration: float = 0.25
@export var fade_out_duration: float = 0.30


# ==========================================
# GAME STATES
# ==========================================

enum GameState {
	INTRO,
	PLAYING,
	SUCCESS,
	FAILURE
}

var current_state: GameState = GameState.INTRO


# ==========================================
# INDIVIDUAL SKETCH DATA
# ==========================================

# Every drawing square stores its own image,
# progress, remaining time, and animation state.

class SketchTarget:

	var box: Control
	var paper: Panel
	var image: TextureRect

	var progress: float = 0.0
	var time_left: float = 0.0
	var age: float = 0.0

	# Tracks recent drawing activity.
	var activity_left: float = 0.0


# ==========================================
# INTERNAL VARIABLES
# ==========================================

# All unfinished drawing squares.
var active_targets: Array[SketchTarget] = []

# Valid textures from the Inspector array.
var valid_textures: Array[Texture2D] = []

# Number of squares created so far.
var spawned_count: int = 0

# Number of finished sketches.
var completed_count: int = 0

# Countdown until the next square spawns.
var spawn_clock: float = 0.0

# Square currently being drawn on.
var held_target: SketchTarget = null

# Previous mouse position.
var last_mouse_position: Vector2

# Instruction animation variables.
var instruction_rest_position: Vector2
var instruction_overlay: ColorRect


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	# Enable the pencil cursor for this microgame.
	if pencil_cursor != null:

		CursorManager.set_cursor_override(
			pencil_cursor,
			pencil_hotspot
		)

		pencil_override_enabled = true

	print("Ideation microgame loaded!")
	print("Lives remaining: ", LivesManager.lives)

	# Prevent decorative objects from
	# interfering with mouse input.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spawn_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Hide editor-only objects.
	spawn_zone.hide()
	instruction.hide()

	if result_text != null:

		result_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_text.z_index = 11
		result_text.hide()

	# Wait for Godot to initialize the layout.
	await get_tree().process_frame

	# Remember the instruction's position.
	instruction_rest_position = instruction.position

	# Reset all gameplay variables.
	spawned_count = 0
	completed_count = 0

	# Check texture assignments.
	for texture in sketch_textures:

		if texture != null:
			valid_textures.append(texture)

	if valid_textures.is_empty():

		push_error("Assign at least one Sketch Texture!")
		return

	# Calculate available square positions.
	if not generate_spawn_positions():
		return

	# Configure the visible time bar.
	setup_time_bar()

	# Create the instruction overlay.
	create_instruction_overlay()

	# Begin the instruction sequence.
	play_instruction_animation()


# ==========================================
# TIME BAR SETUP
# ==========================================

func setup_time_bar() -> void:

	time_bar.min_value = 0.0
	time_bar.max_value = square_lifetime

	# Enable smooth fractional countdowns.
	time_bar.step = 0.0
	time_bar.rounded = false

	time_bar.indeterminate = false
	time_bar.show_percentage = false

	time_bar.value = square_lifetime


# ==========================================
# GENERATE SPAWN POSITIONS
# ==========================================


func generate_spawn_positions() -> bool:

	# Get the available spawning region.
	var area: Rect2 = spawn_zone.get_rect()

	# Validate the square size settings.
	if min_square_size <= 0.0:

		push_error("Minimum Square Size must be positive!")
		return false

	if max_square_size < min_square_size:

		push_error("Maximum Square Size is too small!")
		return false

	# Make sure at least the smallest square fits.
	if area.size.x < min_square_size or area.size.y < min_square_size:

		push_error(
			"SpawnZone is too small for the drawing squares!"
		)

		return false

	return true


func find_spawn_rect() -> Rect2:

	# Get the boundaries of the spawning area.
	var area: Rect2 = spawn_zone.get_rect()

	# Prevent squares from being larger
	# than the spawning area itself.
	var largest_size: float = minf(
		max_square_size,
		minf(area.size.x, area.size.y)
	)

	# Try several random sizes and positions.
	for attempt in range(spawn_attempts):

		# Generate a random square size.
		var new_size: float = randf_range(
			min_square_size,
			largest_size
		)

		var dimensions := Vector2(
			new_size,
			new_size
		)

		# Generate a random position while keeping
		# the square completely inside SpawnZone.
		var new_position := Vector2(
			randf_range(
				area.position.x,
				area.end.x - new_size
			),

			randf_range(
				area.position.y,
				area.end.y - new_size
			)
		)

		# Create a rectangle representing
		# the potential new drawing square.
		var candidate := Rect2(
			new_position,
			dimensions
		)

		var blocked: bool = false

		# Only check unfinished sketches.
		# Completed sketches are not in this array.
		for target in active_targets:

			var existing_rect: Rect2 = (
				target.box.get_rect()
			)

			# Add a little spacing around
			# the potential new square.
			var padded_candidate: Rect2 = (
				candidate.grow(
					maxf(square_spacing, 0.0)
				)
			)

			# Reject positions overlapping
			# an unfinished drawing.
			if padded_candidate.intersects(existing_rect):

				blocked = true
				break

		# A valid spawning position was found.
		if not blocked:

			return candidate

	# No valid position was found.
	# Return an empty rectangle and try again later.
	return Rect2()


# ==========================================
# CREATE PAPER STYLE
# ==========================================

func create_paper_style(
	outline_color: Color
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = paper_color
	style.border_color = outline_color

	style.set_border_width_all(border_width)

	return style


# ==========================================
# SPAWN A DRAWING SQUARE
# ==========================================


func spawn_sketch() -> void:

	# Stop spawning once the required
	# number of sketches has been reached.
	if spawned_count >= sketch_count:
		return

	# Find a randomized size and position.
	var spawn_rect: Rect2 = find_spawn_rect()

	# If there isn't enough space,
	# postpone spawning until later.
	if not spawn_rect.has_area():
		return

	# Create the individual sketch data.
	var target := SketchTarget.new()

	target.time_left = square_lifetime
	target.progress = 0.0
	target.age = 0.0


	# ======================================
	# CREATE THE DRAWING SQUARE
	# ======================================

	var box := Control.new()

	box.name = "Sketch_" + str(spawned_count + 1)

	box.mouse_filter = Control.MOUSE_FILTER_STOP

	box.mouse_default_cursor_shape = (
		Control.CURSOR_ARROW
	)

	add_child(box)

	# Apply the randomized position and size.
	box.position = spawn_rect.position
	box.size = spawn_rect.size

	# Draw above completed sketches.
	box.z_index = 2

	box.add_to_group("cursor_hover")


	# ======================================
	# CREATE THE PAPER
	# ======================================

	var paper := Panel.new()

	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE

	paper.add_theme_stylebox_override(
		"panel",
		create_paper_style(border_color)
	)

	box.add_child(paper)

	paper.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)


	# ======================================
	# CREATE THE HIDDEN IMAGE
	# ======================================

	var image := TextureRect.new()

	# Randomly choose a sketch image.
	image.texture = valid_textures.pick_random()

	image.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	image.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	image.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	box.add_child(image)

	image.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Scale the padding if the square
	# is particularly small.
	var padding: float = minf(
		image_padding,
		box.size.x * 0.2
	)

	image.offset_left = padding
	image.offset_top = padding
	image.offset_right = -padding
	image.offset_bottom = -padding

	# Start with the drawing invisible.
	image.modulate.a = 0.0

	# Start the entire square invisible
	# so it can fade into view.
	box.modulate.a = 0.0


	# ======================================
	# SAVE THE TARGET
	# ======================================

	target.box = box
	target.paper = paper
	target.image = image

	active_targets.append(target)

	spawned_count += 1

	print(
		"Sketch spawned: ",
		spawned_count,
		" / ",
		sketch_count,
		" | Size: ",
		box.size
	)


func create_instruction_overlay() -> void:

	instruction_overlay = ColorRect.new()

	instruction_overlay.name = "InstructionOverlay"
	instruction_overlay.color = overlay_color

	instruction_overlay.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	add_child(instruction_overlay)

	instruction_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	instruction_overlay.z_index = 9
	instruction.z_index = 10

	instruction_overlay.modulate.a = 0.0


# ==========================================
# INSTRUCTION ANIMATION
# ==========================================

func play_instruction_animation() -> void:

	current_state = GameState.INTRO

	# Position the instruction above the screen.
	var offscreen_position := Vector2(
		instruction_rest_position.x,
		-instruction.size.y - 100.0
	)

	instruction.position = offscreen_position

	instruction.show()
	instruction_overlay.show()

	# Slide down while darkening the screen.
	var intro_tween: Tween = create_tween()

	intro_tween.tween_property(
		instruction,
		"position",
		instruction_rest_position,
		slide_in_duration
	).set_trans(
		Tween.TRANS_BACK
	).set_ease(
		Tween.EASE_OUT
	)

	intro_tween.parallel().tween_property(
		instruction_overlay,
		"modulate:a",
		1.0,
		fade_in_duration
	)

	await intro_tween.finished

	# Hold the instruction on screen.
	await get_tree().create_timer(
		instruction_hold_duration
	).timeout

	# Slide away while restoring brightness.
	var exit_tween: Tween = create_tween()

	exit_tween.tween_property(
		instruction,
		"position",
		offscreen_position,
		slide_out_duration
	).set_trans(
		Tween.TRANS_QUAD
	).set_ease(
		Tween.EASE_IN
	)

	exit_tween.parallel().tween_property(
		instruction_overlay,
		"modulate:a",
		0.0,
		fade_out_duration
	)

	await exit_tween.finished

	instruction.hide()
	instruction_overlay.hide()

	start_game()


# ==========================================
# START GAME
# ==========================================

func start_game() -> void:

	current_state = GameState.PLAYING

	print("SKETCH!")

	# Spawn the first square immediately.
	spawn_sketch()

	# Start the countdown to the next square.
	spawn_clock = spawn_interval


# ==========================================
# FRAME UPDATE
# ==========================================


func _process(delta: float) -> void:

	if current_state != GameState.PLAYING:
		return

	# Release the selected square when
	# the mouse button is released.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		held_target = null

	var mouse_position: Vector2 = get_local_mouse_position()

	# ======================================
	# UPDATE ACTIVE DRAWING SQUARES
	# ======================================

	for target in active_targets:

		target.age += delta

		# Reduce the drawing activity timer.
		target.activity_left = maxf(
			0.0,
			target.activity_left - delta
		)

		# Check whether the player is actively
		# drawing inside this square.
		var actively_drawing: bool = (
			target == held_target
			and target.activity_left > 0.0
			and target.box.get_rect().has_point(mouse_position)
		)

		# Pause the countdown while drawing.
		if not actively_drawing:

			target.time_left = maxf(
				0.0,
				target.time_left - delta
			)

		# Update the square's fade animation.
		update_square_visibility(target)

		# Lose a life if a square expires.
		if target.time_left <= 0.0:

			target.box.modulate.a = 0.0

			finish_game(false, "MISSED A SKETCH!")

			return

	# ======================================
	# SPAWN ADDITIONAL SQUARES
	# ======================================

	if spawned_count < sketch_count:

		spawn_clock -= delta

		if spawn_clock <= 0.0:

			var previous_count: int = spawned_count

			# Attempt to spawn a new square.
			spawn_sketch()

			if spawned_count > previous_count:

				# Successfully spawned.
				spawn_clock = spawn_interval

			else:

				# No available space.
				# Try again after 0.1 seconds.
				spawn_clock = 0.1

	# Update the visible countdown bar.
	update_time_bar()



# ==========================================
# SQUARE FADING ANIMATION
# ==========================================

func update_square_visibility(
	target: SketchTarget
) -> void:

	# Gradually fade into view when spawned.
	var fade_in: float = clampf(
		target.age / maxf(square_fade_in, 0.01),
		0.0,
		1.0
	)

	# Fade out near the end of its lifetime.
	var fade_out: float = clampf(
		target.time_left / maxf(square_fade_out, 0.01),
		0.0,
		1.0
	)

	# Both fade effects control the square.
	target.box.modulate.a = minf(
		fade_in,
		fade_out
	)


# ==========================================
# UPDATE VISIBLE TIME BAR
# ==========================================

func update_time_bar() -> void:

	# Start with the maximum possible time.
	var lowest_time: float = square_lifetime

	# Find the square closest to expiring.
	for target in active_targets:

		lowest_time = minf(
			lowest_time,
			target.time_left
		)

	# Show the most urgent countdown.
	time_bar.value = lowest_time


# ==========================================
# MOUSE INPUT
# ==========================================

func _input(event: InputEvent) -> void:

	if current_state != GameState.PLAYING:
		return

	# --------------------------------------
	# MOUSE BUTTON
	# --------------------------------------

	if event is InputEventMouseButton:

		if event.button_index != MOUSE_BUTTON_LEFT:
			return

		if event.pressed:

			# Convert viewport coordinates into
			# the Ideation scene's coordinates.
			var point: Vector2 = (
				get_global_transform_with_canvas()
				.affine_inverse()
				* event.position
			)

			select_sketch(point)

		else:

			# Stop drawing when released.
			held_target = null


	# --------------------------------------
	# MOUSE MOVEMENT
	# --------------------------------------

	elif event is InputEventMouseMotion:

		if held_target == null:
			return

		if not Input.is_mouse_button_pressed(
			MOUSE_BUTTON_LEFT
		):
			return

		var point: Vector2 = (
			get_global_transform_with_canvas()
			.affine_inverse()
			* event.position
		)

		draw_on_sketch(point)


# ==========================================
# SELECT A DRAWING SQUARE
# ==========================================

func select_sketch(point: Vector2) -> void:

	held_target = null

	# Search through all unfinished sketches.
	for target in active_targets:

		# Ignore squares that are not yet visible.
		if target.box.modulate.a <= 0.01:
			continue

		# Check whether the player clicked
		# within this square.
		if target.box.get_rect().has_point(point):

			held_target = target

			last_mouse_position = point

			return


# ==========================================
# DRAW ON THE SELECTED SQUARE
# ==========================================

func draw_on_sketch(point: Vector2) -> void:

	if held_target == null:
		return

	var target: SketchTarget = held_target

	var bounds: Rect2 = target.box.get_rect()

	# Only count movement if both mouse
	# positions are inside the drawing square.
	var inside_square: bool = (
		bounds.has_point(point)
		and bounds.has_point(last_mouse_position)
	)

	# Calculate the distance traveled.
	var movement: float = (
		point.distance_to(last_mouse_position)
	)

	# Remember the new mouse position.
	last_mouse_position = point

	# Moving outside the square does not count.
	if not inside_square:

		target.activity_left = 0.0
		return

	# Ignore events without movement.
	if movement <= 0.0:
		return
	
	SoundManager.play_sfx("sketch_draw")

	# Increase drawing progress.
	target.progress += (
		movement / maxf(drawing_distance, 1.0)
	)

	target.progress = clampf(
		target.progress,
		0.0,
		1.0
	)

	# Pause the square's countdown briefly.
	# Continued mouse movement refreshes this.
	target.activity_left = drawing_grace_period

	# Reveal more of the hidden drawing.
	target.image.modulate.a = target.progress

	# Check whether the sketch is complete.
	if target.progress >= 1.0:

		complete_sketch(target)


# ==========================================
# COMPLETE A SKETCH
# ==========================================

func complete_sketch(
	target: SketchTarget
) -> void:

	# Make the square and image fully visible.
	target.progress = 1.0

	target.box.modulate.a = 1.0
	target.image.modulate.a = 1.0

	# Change the paper's border to green.
	target.paper.add_theme_stylebox_override(
		"panel",
		create_paper_style(completed_border_color)
	)

	# The finished drawing is no longer
	# interactive or affected by its timer.
	target.box.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	target.box.remove_from_group("cursor_hover")

	target.box.z_index = 1

	# Remove from the unfinished list.
	active_targets.erase(target)

	# Release the selected square.
	held_target = null

	completed_count += 1

	print(
		"Sketches completed: ",
		completed_count,
		" / ",
		sketch_count
	)

	# Win after completing every sketch.
	if completed_count >= sketch_count:

		finish_game(true, "SUCCESS!")


# ==========================================
# FINISH GAME
# ==========================================

func finish_game(
	won: bool,
	message: String
) -> void:

	# Prevent duplicate results and life loss.
	if current_state != GameState.PLAYING:
		return

	if won:
		current_state = GameState.SUCCESS
		SoundManager.play_sfx("microgame_success")
	else:
		current_state = GameState.FAILURE

	# Stop drawing.
	held_target = null

	# Disable all unfinished drawing squares.
	for target in active_targets:

		target.box.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		if target.box.is_in_group("cursor_hover"):

			target.box.remove_from_group(
				"cursor_hover"
			)

	# Display the result message.
	show_result(message, won)

	print(message)


	# --------------------------------------
	# SUCCESS
	# --------------------------------------

	if won:

		await get_tree().create_timer(
			result_duration
		).timeout

		go_to_next_scene()

		return


	# --------------------------------------
	# FAILURE
	# --------------------------------------

	time_bar.value = 0.0

	# Remove exactly one life.
	LivesManager.lose_life(scene_file_path)

	# Show the failure before restarting.
	await get_tree().create_timer(
		result_duration
	).timeout

	# Check the remaining lives.
	if LivesManager.is_game_over():

		go_to_game_over()

	else:

		restart_microgame()


# ==========================================
# DISPLAY RESULT MESSAGE
# ==========================================

func show_result(
	message: String,
	won: bool
) -> void:

	if result_text == null:
		return

	result_text.text = message

	if won:

		result_text.add_theme_color_override(
			"font_color",
			Color("#239b43")
		)

	else:

		result_text.add_theme_color_override(
			"font_color",
			Color("#e61919")
		)

	result_text.show()


# ==========================================
# RESTART MICROGAME
# ==========================================

func restart_microgame() -> void:

	print("Restarting Ideation microgame...")

	# Reload the scene without restoring lives.
	var result = get_tree().reload_current_scene()

	if result != OK:

		push_error("Could not restart Ideation.")


# ==========================================
# GAME OVER
# ==========================================

func go_to_game_over() -> void:

	var result = get_tree().change_scene_to_file(
		game_over_scene_path
	)

	if result != OK:

		push_error("Could not load Game Over scene.")


# ==========================================
# NEXT SCENE
# ==========================================

func go_to_next_scene() -> void:

	if next_scene == null:

		print(
			"Ideation complete. "
			+ "No next scene assigned."
		)

		return

	get_tree().change_scene_to_packed(next_scene)

# ==========================================
# RESTORE NORMAL CURSOR
# ==========================================

func _exit_tree() -> void:

	# Restore the normal cursor when leaving
	# or restarting this microgame.
	if pencil_override_enabled:

		if is_instance_valid(CursorManager):

			CursorManager.clear_cursor_override()
