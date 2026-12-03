
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var character: TextureRect = $Character

@onready var instruction: TextureRect = $Instruction
@onready var time_bar: ProgressBar = $TimeBar

@onready var result_text: Label = (
	get_node_or_null("ResultsText") as Label
)

# Stationary arrows, in lane order.
@onready var receptors: Array[TextureRect] = [
	$ArrowLeft,
	$ArrowDown,
	$ArrowUp,
	$ArrowRight
]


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

# Number of arrows needed to win.
@export_range(1, 100, 1)
var note_count: int = 12

# Time between consecutive falling arrows.
@export_range(0.1, 3.0, 0.05)
var note_interval: float = 0.75

# Time an arrow takes to reach its target.
@export_range(0.3, 5.0, 0.05)
var travel_time: float = 1.5

# Allowed timing error in either direction.
# 0.2 means 0.2 seconds early or late.
@export_range(0.05, 0.5, 0.01)
var hit_window: float = 0.20

# Whether non-arrow keys also cause failure.
@export var penalize_other_keys: bool = true

# Time spent showing the result.
@export var result_duration: float = 1.5


# ==========================================
# CHARACTER TEXTURES
# ==========================================

@export_group("Character Textures")

@export var idle_texture: Texture2D
@export var react_texture: Texture2D
@export var fail_texture: Texture2D

# How long the reaction frame is displayed.
@export var reaction_duration: float = 0.15


# ==========================================
# ARROW APPEARANCE
# ==========================================

@export_group("Arrow Appearance")

# Stationary arrows are slightly darkened.
@export var arrow_idle_color: Color = Color(
	0.45, 0.45, 0.45, 1.0
)

# Stationary arrows return to full
# brightness when pressed.
@export var arrow_pressed_color: Color = Color.WHITE

# Color modulation of falling arrows.
@export var falling_arrow_color: Color = Color.WHITE

# Minimum duration of a key press flash.
@export var arrow_flash_duration: float = 0.12

# Starting distance above the screen.
@export var arrow_spawn_margin: float = 30.0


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
# KEYBOARD MAPPING
# ==========================================

# These correspond to the receptor array.
# No Input Map actions are required.

const ARROW_KEYS = [
	KEY_LEFT,
	KEY_DOWN,
	KEY_UP,
	KEY_RIGHT
]

const ARROW_NAMES = [
	"LEFT",
	"DOWN",
	"UP",
	"RIGHT"
]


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
# INDIVIDUAL ARROW DATA
# ==========================================

# Each beat stores its lane, expected
# hit time, and visual TextureRect.

class Beat:

	var lane: int = 0
	var hit_time: float = 0.0
	var visual: TextureRect = null


# ==========================================
# INTERNAL VARIABLES
# ==========================================

# Randomly generated arrow sequence.
var beats: Array[Beat] = []

# Number of arrows already spawned.
var next_spawn_index: int = 0

# Index of the next arrow to hit.
var next_hit_index: int = 0

# Elapsed gameplay time.
var elapsed_time: float = 0.0

# Total duration of the sequence.
var total_duration: float = 0.0

# Remaining time for each arrow's flash.
var flash_remaining: Array[float] = [
	0.0, 0.0, 0.0, 0.0
]

# Remaining character reaction time.
var reaction_remaining: float = 0.0

# Instruction animation.
var instruction_rest_position: Vector2
var instruction_overlay: ColorRect


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	print("Prototyping microgame loaded!")
	print("Lives remaining: ", LivesManager.lives)

	# Prevent decorative UI from blocking input.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	instruction.hide()

	# Configure the optional result label.
	if result_text != null:

		result_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_text.z_index = 11
		result_text.hide()

	# Keep the timer above falling arrows.
	time_bar.z_index = 4

	# Keep the lives above falling arrows.
	var lives_display := get_node_or_null(
		"Lives Display"
	) as Control

	if lives_display != null:
		lives_display.z_index = 4

	# Wait for the UI layout to initialize.
	await get_tree().process_frame

	# Remember the instruction position.
	instruction_rest_position = instruction.position

	# Make sure gameplay settings are valid.
	if not validate_settings():
		return

	# Configure the stationary arrows.
	setup_receptors()

	# Use the character's assigned texture
	# if no separate idle texture was assigned.
	if idle_texture == null:
		idle_texture = character.texture

	character.texture = idle_texture

	# Create a new randomized sequence.
	generate_sequence()

	# Set up the smooth countdown bar.
	setup_time_bar()

	# Create the screen darkening overlay.
	create_instruction_overlay()

	# Begin the instruction sequence.
	play_instruction_animation()


# ==========================================
# VALIDATE SETTINGS
# ==========================================

func validate_settings() -> bool:

	if note_count <= 0:

		push_error("Note Count must be positive!")
		return false

	if travel_time <= 0.0:

		push_error("Travel Time must be positive!")
		return false

	if hit_window <= 0.0:

		push_error("Hit Window must be positive!")
		return false

	# Avoid overlapping timing windows.
	if note_interval <= hit_window * 2.0:

		push_error(
			"Note Interval must be greater than "
			+ "twice the Hit Window."
		)

		return false

	# Every receptor needs an arrow texture.
	for i in range(receptors.size()):

		if receptors[i].texture == null:

			push_error(
				"Missing arrow texture: "
				+ ARROW_NAMES[i]
			)

			return false

		if receptors[i].size.x <= 0.0 or receptors[i].size.y <= 0.0:

			push_error(
				"Invalid arrow size: "
				+ ARROW_NAMES[i]
			)

			return false

	return true


# ==========================================
# SET UP STATIONARY ARROWS
# ==========================================

func setup_receptors() -> void:

	for receptor in receptors:

		# Receptors are decorative,
		# not clickable buttons.
		receptor.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		# Begin in the darkened state.
		receptor.self_modulate = arrow_idle_color

		# Draw above the falling arrows.
		receptor.z_index = 3


# ==========================================
# GENERATE RANDOM ARROW SEQUENCE
# ==========================================

func generate_sequence() -> void:

	beats.clear()

	next_spawn_index = 0
	next_hit_index = 0

	var previous_lane: int = -1
	var repeat_count: int = 0

	for i in range(note_count):

		# Randomly select one of four lanes.
		var lane: int = randi_range(0, 3)

		# Prevent more than two consecutive
		# arrows from using the same lane.
		if lane == previous_lane and repeat_count >= 2:

			lane = (
				lane + randi_range(1, 3)
			) % 4

		# Track consecutive repetitions.
		if lane == previous_lane:

			repeat_count += 1

		else:

			previous_lane = lane
			repeat_count = 1

		# Create an individual beat.
		var beat := Beat.new()

		beat.lane = lane

		# Calculate when this arrow should
		# align with its stationary target.
		beat.hit_time = (
			travel_time
			+ float(i) * note_interval
		)

		beats.append(beat)

	# Total time until the final arrow expires.
	total_duration = (
		beats[beats.size() - 1].hit_time
		+ hit_window
	)

	# Print the sequence for debugging.
	var sequence_names := PackedStringArray()

	for beat in beats:

		sequence_names.append(
			ARROW_NAMES[beat.lane]
		)

	print(
		"Arrow sequence: ",
		" | ".join(sequence_names)
	)


# ==========================================
# TIME BAR SETUP
# ==========================================

func setup_time_bar() -> void:

	time_bar.min_value = 0.0
	time_bar.max_value = total_duration

	# Allow fractional countdown values.
	time_bar.step = 0.0
	time_bar.rounded = false

	time_bar.indeterminate = false
	time_bar.show_percentage = false

	time_bar.value = total_duration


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

	instruction_overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Overlay above gameplay,
	# instruction above overlay.
	instruction_overlay.z_index = 9
	instruction.z_index = 10

	instruction_overlay.modulate.a = 0.0


# ==========================================
# INSTRUCTION ANIMATION
# ==========================================

func play_instruction_animation() -> void:

	current_state = GameState.INTRO

	# Move the instruction above the screen.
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
	# HOLD INSTRUCTION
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

	start_game()


# ==========================================
# START GAME
# ==========================================

func start_game() -> void:

	current_state = GameState.PLAYING

	elapsed_time = 0.0

	next_spawn_index = 0
	next_hit_index = 0

	time_bar.value = total_duration

	print("CREATE!")

	# Spawn the first arrow immediately.
	update_falling_arrows()


# ==========================================
# FRAME UPDATE
# ==========================================

func _process(delta: float) -> void:

	if current_state == GameState.INTRO:
		return

	# Continue updating visual reactions
	# even when the game has ended.
	update_arrow_lights(delta)
	update_character_reaction(delta)

	# Only advance falling arrows
	# during active gameplay.
	if current_state != GameState.PLAYING:
		return

	elapsed_time += delta

	# Smoothly update the countdown.
	time_bar.value = maxf(
		0.0,
		total_duration - elapsed_time
	)

	# Spawn and move the falling arrows.
	update_falling_arrows()

	# Check whether an arrow was missed.
	check_missed_arrow()


# ==========================================
# SPAWN A FALLING ARROW
# ==========================================

func spawn_arrow(beat: Beat) -> void:

	# Find its matching stationary arrow.
	var receptor: TextureRect = (
		receptors[beat.lane]
	)

	# Create a new falling arrow.
	var arrow := TextureRect.new()

	# Copy the matching texture.
	arrow.texture = receptor.texture

	# Allow the generated arrow to be resized.
	arrow.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	# Match the stationary arrow's appearance.
	arrow.stretch_mode = receptor.stretch_mode
	arrow.flip_h = receptor.flip_h
	arrow.flip_v = receptor.flip_v

	arrow.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	arrow.self_modulate = falling_arrow_color

	# Draw above background,
	# but beneath the receptors.
	arrow.z_index = 2

	add_child(arrow)

	# Match the actual dimensions
	# of the stationary arrow.
	arrow.size = receptor.size

	# Start completely above the screen.
	arrow.position = Vector2(
		receptor.position.x,
		-arrow.size.y - arrow_spawn_margin
	)

	# Store the visual in the beat.
	beat.visual = arrow


# ==========================================
# UPDATE FALLING ARROWS
# ==========================================

func update_falling_arrows() -> void:

	# Spawn any arrows whose starting
	# time has been reached.
	while next_spawn_index < beats.size():

		var beat: Beat = beats[next_spawn_index]

		var spawn_time: float = (
			beat.hit_time - travel_time
		)

		if elapsed_time < spawn_time:
			break

		spawn_arrow(beat)

		next_spawn_index += 1

	# Update every spawned unfinished arrow.
	for i in range(
		next_hit_index,
		next_spawn_index
	):

		var beat: Beat = beats[i]

		if not is_instance_valid(beat.visual):
			continue

		var receptor: TextureRect = (
			receptors[beat.lane]
		)

		var spawn_time: float = (
			beat.hit_time - travel_time
		)

		# 0.0 = just spawned.
		# 1.0 = perfectly aligned.
		# Above 1.0 = passed the target.
		var travel_progress: float = (
			(elapsed_time - spawn_time)
			/ travel_time
		)

		var start_y: float = (
			-beat.visual.size.y
			- arrow_spawn_margin
		)

		# Move continuously downward.
		beat.visual.position.x = receptor.position.x

		beat.visual.position.y = lerpf(
			start_y,
			receptor.position.y,
			travel_progress
		)


# ==========================================
# KEYBOARD INPUT
# ==========================================

func _input(event: InputEvent) -> void:

	# Ignore input during instructions
	# and after a result.
	if current_state != GameState.PLAYING:
		return

	# Only process keyboard events.
	var key_event := event as InputEventKey

	if key_event == null:
		return

	# Ignore releases and automatic repeats
	# caused by holding down a key.
	if not key_event.pressed or key_event.echo:
		return

	# Determine which arrow was pressed.
	var lane: int = ARROW_KEYS.find(
		key_event.keycode
	)

	# Non-arrow key pressed.
	if lane == -1:

		if penalize_other_keys:

			get_viewport().set_input_as_handled()

			finish_game(
				false,
				"WRONG KEY!"
			)

		return

	# Prevent the event from being used
	# for other UI keyboard actions.
	get_viewport().set_input_as_handled()

	# Light up the pressed stationary arrow.
	flash_arrow(lane)

	# Check whether the key press was correct.
	check_hit(lane)


# ==========================================
# CHECK PLAYER'S TIMING
# ==========================================

func check_hit(lane: int) -> void:

	if next_hit_index >= beats.size():
		return

	# Get the next expected falling arrow.
	var beat: Beat = beats[next_hit_index]

	# Negative timing error = too early.
	# Positive timing error = too late.
	var timing_error: float = (
		elapsed_time - beat.hit_time
	)

	# Check for the wrong direction.
	if lane != beat.lane:

		finish_game(
			false,
			"WRONG KEY!"
		)

		return

	# Correct key, but pressed too early.
	if timing_error < -hit_window:

		finish_game(
			false,
			"TOO EARLY!"
		)

		return

	# Correct key, but pressed too late.
	if timing_error > hit_window:

		finish_game(
			false,
			"TOO LATE!"
		)

		return

	# Correct direction and timing.
	register_successful_hit(beat)


# ==========================================
# SUCCESSFUL ARROW HIT
# ==========================================

func register_successful_hit(
	beat: Beat
) -> void:

	# Play the successful arrow hit sound.
	SoundManager.play_sfx("arrow_hit")
	
	# Remove the falling arrow.
	if is_instance_valid(beat.visual):

		beat.visual.queue_free()
		beat.visual = null

	# Advance to the next expected arrow.
	next_hit_index += 1

	# Change the character's frame.
	react_character()

	print(
		"Correct hits: ",
		next_hit_index,
		" / ",
		beats.size()
	)

	# All arrows successfully hit.
	if next_hit_index >= beats.size():

		finish_game(
			true,
			"SUCCESS!"
		)


# ==========================================
# CHECK MISSED ARROWS
# ==========================================

func check_missed_arrow() -> void:

	if next_hit_index >= beats.size():
		return

	var beat: Beat = beats[next_hit_index]

	# Fail if the player has not pressed
	# the correct key before the deadline.
	if elapsed_time > beat.hit_time + hit_window:

		finish_game(
			false,
			"MISSED!"
		)


# ==========================================
# LIGHT UP A PRESSED ARROW
# ==========================================

func flash_arrow(lane: int) -> void:

	flash_remaining[lane] = arrow_flash_duration

	receptors[lane].self_modulate = (
		arrow_pressed_color
	)


func update_arrow_lights(delta: float) -> void:

	for i in range(receptors.size()):

		# Decrease the minimum flash time.
		flash_remaining[i] = maxf(
			0.0,
			flash_remaining[i] - delta
		)

		# Keep the arrow bright while held.
		var key_held: bool = false

		if current_state == GameState.PLAYING:

			key_held = Input.is_key_pressed(
				ARROW_KEYS[i]
			)

		if key_held or flash_remaining[i] > 0.0:

			receptors[i].self_modulate = (
				arrow_pressed_color
			)

		else:

			receptors[i].self_modulate = (
				arrow_idle_color
			)


# ==========================================
# CHARACTER REACTION
# ==========================================

func react_character() -> void:

	# Only switch the character's texture.
	# No movement, bouncing or scaling.
	if react_texture != null:

		character.texture = react_texture

	reaction_remaining = reaction_duration


func update_character_reaction(
	delta: float
) -> void:

	# Never overwrite the failure frame.
	if current_state == GameState.FAILURE:
		return

	if reaction_remaining <= 0.0:
		return

	reaction_remaining = maxf(
		0.0,
		reaction_remaining - delta
	)

	# Return to the default frame.
	if reaction_remaining <= 0.0:

		character.texture = idle_texture


# ==========================================
# FINISH GAME
# ==========================================

func finish_game(
	won: bool,
	message: String
) -> void:

	# Prevent duplicate results or life loss.
	if current_state != GameState.PLAYING:
		return

	# Lock the game state.
	if won:

		current_state = GameState.SUCCESS
		SoundManager.play_sfx("microgame_success")

	else:

		current_state = GameState.FAILURE

	# All falling arrows stop moving
	# because gameplay is no longer active.

	show_result(message, won)

	print(message)


	# --------------------------------------
	# SUCCESS
	# --------------------------------------

	if won:

		# No success texture is required.
		# The final reaction finishes naturally,
		# and the character returns to idle.

		await get_tree().create_timer(
			result_duration
		).timeout

		go_to_next_scene()

		return


	# --------------------------------------
	# FAILURE
	# --------------------------------------

	reaction_remaining = 0.0

	# Display the failure character frame.
	if fail_texture != null:

		character.texture = fail_texture

	else:

		character.texture = idle_texture

	# Remove exactly one life.
	LivesManager.lose_life(scene_file_path)

	# Give the player time to see the result.
	await get_tree().create_timer(
		result_duration
	).timeout

	# Check whether any lives remain.
	if LivesManager.is_game_over():

		go_to_game_over()

	else:

		restart_microgame()


# ==========================================
# DISPLAY RESULT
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

	print("Restarting Prototyping microgame...")

	# Reloading generates a new sequence
	# without restoring the player's lives.
	var result = get_tree().reload_current_scene()

	if result != OK:

		push_error(
			"Could not restart Prototyping."
		)


# ==========================================
# GAME OVER
# ==========================================

func go_to_game_over() -> void:

	var result = get_tree().change_scene_to_file(
		game_over_scene_path
	)

	if result != OK:

		push_error(
			"Could not load Game Over scene."
		)


# ==========================================
# NEXT SCENE
# ==========================================

func go_to_next_scene() -> void:

	if next_scene == null:

		print(
			"Prototyping complete. "
			+ "No next scene assigned."
		)

		return

	get_tree().change_scene_to_packed(next_scene)
