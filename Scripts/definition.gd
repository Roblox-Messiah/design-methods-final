
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background

@onready var red_zone: Control = $RedZone
@onready var blue_zone: Control = $BlueZone
@onready var spawn_area: Control = $SpawnZone

@onready var time_bar: ProgressBar = $TimeBar
@onready var instruction: TextureRect = $Instruction

@onready var result_text: Label = (
	get_node_or_null("ResultsText") as Label
)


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

@export_range(1.0, 60.0, 0.1)
var time_limit: float = 12.0

@export_range(1, 20, 1)
var red_note_count: int = 5

@export_range(1, 20, 1)
var blue_note_count: int = 5

@export var result_duration: float = 1.5


# ==========================================
# STICKY NOTE TEXTURES
# ==========================================

@export_group("Sticky Notes")

@export var red_note_texture: Texture2D
@export var blue_note_texture: Texture2D

# Size of each generated sticky note.
@export var note_size: Vector2 = Vector2(180, 180)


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
# INTERNAL VARIABLES
# ==========================================

# All unsorted sticky notes.
var active_notes: Array[TextureRect] = []

# Number of correctly sorted notes.
var sorted_count: int = 0

# Total number of notes.
var total_notes: int = 0

# The note currently being dragged.
var dragged_note: TextureRect = null

# Original position before dragging.
var drag_origin: Vector2

# Offset between mouse and note position.
var drag_offset: Vector2

# Original instruction position.
var instruction_rest_position: Vector2

# Darkening overlay.
var instruction_overlay: ColorRect

# Smooth countdown animation.
var countdown_tween: Tween


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	print("Definition microgame loaded!")
	print("Lives remaining: ", LivesManager.lives)

	# Decorative objects should not block input.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	red_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blue_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spawn_area.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Hide the editor-only detection rectangles.
	# Their positions and sizes remain accessible.
	red_zone.hide()
	blue_zone.hide()
	spawn_area.hide()

	instruction.hide()

	if result_text != null:
		result_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_text.z_index = 11
		result_text.hide()

	# Wait for the UI layout to initialize.
	await get_tree().process_frame

	# Remember the instruction's editor position.
	instruction_rest_position = instruction.position

	# Reset game variables.
	sorted_count = 0
	total_notes = red_note_count + blue_note_count

	# Configure the visible timer.
	setup_time_bar()

	# Generate all sticky notes.
	if not spawn_notes():
		return

	# Create the darkening overlay.
	create_instruction_overlay()

	# Begin the instruction animation.
	play_instruction_animation()


# ==========================================
# TIME BAR SETUP
# ==========================================

func setup_time_bar() -> void:

	time_bar.min_value = 0.0
	time_bar.max_value = time_limit

	# Allow smooth fractional values.
	time_bar.step = 0.0
	time_bar.rounded = false

	time_bar.indeterminate = false
	time_bar.show_percentage = false

	time_bar.value = time_limit


# ==========================================
# SPAWN STICKY NOTES
# ==========================================


func spawn_notes() -> bool:

	# Make sure both textures are assigned.
	if red_note_texture == null:
		push_error("Red note texture is missing!")
		return false

	if blue_note_texture == null:
		push_error("Blue note texture is missing!")
		return false

	# Get the boundaries of the SpawnZone.
	var area: Rect2 = spawn_area.get_global_rect()

	# Make sure the note size is valid.
	if note_size.x <= 0.0 or note_size.y <= 0.0:
		push_error("Invalid note size!")
		return false

	# Calculate the available space for spawning.
	# Subtract the note dimensions so notes
	# remain inside the spawn region.
	var available_space: Vector2 = area.size - note_size

	if available_space.x < 0.0 or available_space.y < 0.0:
		push_error("Note size is larger than SpawnZone!")
		return false

	# Create a list containing the note colors.
	# True represents red.
	# False represents blue.
	var colors: Array[bool] = []

	for i in range(red_note_count):
		colors.append(true)

	for i in range(blue_note_count):
		colors.append(false)

	# Randomize the color order.
	colors.shuffle()

	# Create every note at a random position.
	# Overlapping is now allowed.
	for i in range(total_notes):

		var spawn_position := Vector2(
			randf_range(
				area.position.x,
				area.position.x + available_space.x
			),

			randf_range(
				area.position.y,
				area.position.y + available_space.y
			)
		)

		# Generate the sticky note.
		create_note(
			colors[i],
			spawn_position
		)

	print("Sticky notes spawned: ", total_notes)

	return true



# ==========================================
# CREATE AN INDIVIDUAL NOTE
# ==========================================

func create_note(
	is_red: bool,
	spawn_position: Vector2
) -> void:

	var note := TextureRect.new()

	# Assign the corresponding color texture.
	if is_red:
		note.texture = red_note_texture
	else:
		note.texture = blue_note_texture

	# These settings apply only to newly
	# generated sticky notes.
	note.expand_mode = TextureRect.EXPAND_IGNORE_SIZE

	note.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	# Store the note's color for sorting.
	note.set_meta("is_red", is_red)

	# Prevent interaction until gameplay begins.
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Draw notes above the background.
	note.z_index = 2

	# Add the note to the scene.
	add_child(note)

	# Set the visual size and position.
	note.size = note_size
	note.global_position = spawn_position

	# Store the note in our unsorted list.
	active_notes.append(note)


# ==========================================
# CREATE INSTRUCTION OVERLAY
# ==========================================

func create_instruction_overlay() -> void:

	instruction_overlay = ColorRect.new()

	instruction_overlay.name = "InstructionOverlay"
	instruction_overlay.color = overlay_color

	instruction_overlay.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	add_child(instruction_overlay)

	# Cover the entire game screen.
	instruction_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Draw above notes but below instruction.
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
	instruction_overlay.modulate.a = 0.0


	# --------------------------------------
	# SLIDE IN AND DARKEN
	# --------------------------------------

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


	# --------------------------------------
	# HOLD THE INSTRUCTION
	# --------------------------------------

	await get_tree().create_timer(
		instruction_hold_duration
	).timeout


	# --------------------------------------
	# SLIDE OUT AND BRIGHTEN
	# --------------------------------------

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

	# Begin gameplay after the animation.
	start_game()


# ==========================================
# START GAME
# ==========================================

func start_game() -> void:

	current_state = GameState.PLAYING

	# Enable interaction with the notes.
	for note in active_notes:

		note.mouse_filter = Control.MOUSE_FILTER_STOP

		# Allows your existing CursorManager
		# to recognize notes as interactive.
		note.add_to_group("cursor_hover")

		note.mouse_default_cursor_shape = (
			Control.CURSOR_ARROW
		)

	print("FOCUS!")

	start_countdown()


# ==========================================
# SMOOTH COUNTDOWN
# ==========================================

func start_countdown() -> void:

	stop_countdown()

	time_bar.value = time_limit

	countdown_tween = create_tween()

	countdown_tween.set_process_mode(
		Tween.TWEEN_PROCESS_IDLE
	)

	countdown_tween.set_trans(
		Tween.TRANS_LINEAR
	)

	# Smoothly drain the timer.
	countdown_tween.tween_property(
		time_bar,
		"value",
		0.0,
		time_limit
	)

	countdown_tween.tween_callback(
		on_time_expired
	)


func on_time_expired() -> void:

	countdown_tween = null

	finish_game(
		false,
		"TIME'S UP!"
	)


func stop_countdown() -> void:

	if countdown_tween != null:

		if countdown_tween.is_valid():
			countdown_tween.kill()

		countdown_tween = null


# ==========================================
# MOUSE INPUT
# ==========================================

func _input(event: InputEvent) -> void:

	# Ignore input during instructions
	# and after the game ends.
	if current_state != GameState.PLAYING:
		return

	# Detect mouse button presses.
	if event is InputEventMouseButton:

		if event.button_index != MOUSE_BUTTON_LEFT:
			return

		if event.pressed:

			pick_up_note()

		elif dragged_note != null:

			get_viewport().set_input_as_handled()

			drop_note()

	# Move the selected note with the mouse.
	elif event is InputEventMouseMotion:

		if dragged_note != null:

			move_dragged_note()

			get_viewport().set_input_as_handled()


# ==========================================
# PICK UP A STICKY NOTE
# ==========================================


func pick_up_note() -> void:

	# Only allow one note to be held at a time.
	if dragged_note != null:
		return

	var mouse_position: Vector2 = (
		get_global_mouse_position()
	)

	# Search from the topmost note downward.
	for i in range(
		active_notes.size() - 1,
		-1,
		-1
	):

		var note: TextureRect = active_notes[i]

		# Check whether the mouse is over this note.
		if note.get_global_rect().has_point(
			mouse_position
		):

			dragged_note = note
			SoundManager.play_sfx("note_pickup")

			# Remember its original position.
			drag_origin = note.global_position

			# Preserve the mouse's grabbing position.
			drag_offset = (
				mouse_position
				- note.global_position
			)

			# Draw the selected note above all others.
			note.z_index = 3

			move_child(
				note,
				get_child_count() - 1
			)

			# Update the stacking order in the array.
			# The selected note is now the topmost note.
			active_notes.erase(note)
			active_notes.append(note)

			get_viewport().set_input_as_handled()

			return



# ==========================================
# MOVE DRAGGED NOTE
# ==========================================

func move_dragged_note() -> void:

	if dragged_note == null:
		return

	dragged_note.global_position = (
		get_global_mouse_position()
		- drag_offset
	)


# ==========================================
# DROP STICKY NOTE
# ==========================================

func drop_note() -> void:

	if dragged_note == null:
		return

	# Update its position one last time.
	move_dragged_note()

	var note: TextureRect = dragged_note

	# Release the note.
	dragged_note = null

	note.z_index = 2

	# Use the center of the sticky note
	# to determine which zone it is in.
	var note_center: Vector2 = (
		note.get_global_rect().get_center()
	)

	var in_red_zone: bool = (
		red_zone.get_global_rect().has_point(
			note_center
		)
	)

	var in_blue_zone: bool = (
		blue_zone.get_global_rect().has_point(
			note_center
		)
	)

	var is_red: bool = bool(
		note.get_meta("is_red")
	)


	# --------------------------------------
	# DROPPED IN THE RED ZONE
	# --------------------------------------

	if in_red_zone:

		if is_red:

			sort_note_correctly(note)

		else:

			finish_game(
				false,
				"WRONG ZONE!"
			)

		return


	# --------------------------------------
	# DROPPED IN THE BLUE ZONE
	# --------------------------------------

	if in_blue_zone:

		if not is_red:

			sort_note_correctly(note)

		else:

			finish_game(
				false,
				"WRONG ZONE!"
			)

		return


	# --------------------------------------
	# DROPPED OUTSIDE BOTH ZONES
	# --------------------------------------

	# No penalty. Return to original position.
	note.global_position = drag_origin

	print("Note returned to spawn area.")


# ==========================================
# CORRECTLY SORTED NOTE
# ==========================================

func sort_note_correctly(note: TextureRect) -> void:

	# Remove the note from the active list.
	active_notes.erase(note)

	# Prevent it from being picked up again.
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE

	note.remove_from_group("cursor_hover")

	# Draw sorted notes behind unsorted notes.
	note.z_index = 1

	# Increase the sorted counter.
	sorted_count += 1

	print(
		"Sorted notes: ",
		sorted_count,
		" / ",
		total_notes
	)

	# Check if all notes have been sorted.
	if sorted_count >= total_notes:

		finish_game(
			true,
			"SUCCESS!"
		)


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

	# Lock the game state immediately.
	if won:
		current_state = GameState.SUCCESS
		SoundManager.play_sfx("microgame_success")
	else:
		current_state = GameState.FAILURE

	# Stop the timer.
	stop_countdown()

	# Release any note that is still held.
	if dragged_note != null:

		dragged_note.z_index = 2
		dragged_note = null

	# Disable all remaining unsorted notes.
	for note in active_notes:

		note.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if note.is_in_group("cursor_hover"):
			note.remove_from_group("cursor_hover")

	# Display the result.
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
	# FAILURE — LOSE ONE LIFE
	# --------------------------------------

	LivesManager.lose_life(scene_file_path)

	# Wait so the player can see the result.
	await get_tree().create_timer(
		result_duration
	).timeout

	# Check whether the player has lives left.
	if LivesManager.is_game_over():

		go_to_game_over()

	else:

		restart_microgame()


# ==========================================
# RESULT MESSAGE
# ==========================================

func show_result(
	message: String,
	won: bool
) -> void:

	# ResultText is optional.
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

	print("Restarting Definition microgame...")

	# Reloading generates new random notes
	# without restoring lost lives.
	var result = get_tree().reload_current_scene()

	if result != OK:
		push_error("Could not restart Definition.")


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
			"Definition complete. "
			+ "No next scene assigned."
		)

		return

	get_tree().change_scene_to_packed(next_scene)
