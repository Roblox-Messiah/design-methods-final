
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var left_character: TextureRect = $LeftCharacter
@onready var right_character: TextureRect = $RightCharacter

@onready var instruction: TextureRect = $Instruction
@onready var time_bar: ProgressBar = $TimeBar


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

@export_range(0.5, 30.0, 0.1)
var time_limit: float = 6.0

@export_range(1, 200, 1)
var presses_required: int = 25

# Duration of the success or failure screen.
@export var result_duration: float = 1.5


# ==========================================
# CHARACTER TEXTURES
# ==========================================

@export_group("Character Textures")

@export var idle_texture: Texture2D
@export var react_texture: Texture2D
@export var success_texture: Texture2D
@export var fail_texture: Texture2D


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
# CHARACTER ANIMATION
# ==========================================

@export_group("Character Animation")

@export var bounce_height: float = 30.0
@export var bounce_duration: float = 0.15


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

# Hidden progress counter.
var press_count: int = 0

# Original graphic positions.
var character_rest_position: Vector2
var instruction_rest_position: Vector2

# Screen darkening overlay.
var instruction_overlay: ColorRect

# Active animations.
var bounce_tween: Tween
var countdown_tween: Tween


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	print("Empathy microgame loaded!")
	print("Current lives: ", LivesManager.lives)

	# Prevent decorative objects from
	# intercepting input.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Preserve your layout from the editor.
	character_rest_position = right_character.position
	instruction_rest_position = instruction.position

	# Use the assigned default image.
	if idle_texture == null:
		idle_texture = right_character.texture

	right_character.texture = idle_texture

	# Reset the hidden progress.
	press_count = 0

	# Reset the timer.
	setup_time_bar()

	# Create the darkening overlay.
	create_instruction_overlay()

	# Play the instruction animation.
	play_instruction_animation()

	# IMPORTANT:
	# Do not reset lives here.
	# This function also runs when retrying.


# ==========================================
# TIME BAR SETUP
# ==========================================

func setup_time_bar() -> void:

	time_bar.min_value = 0.0
	time_bar.max_value = time_limit

	# Allow smooth, fractional countdown values.
	time_bar.step = 0.0
	time_bar.rounded = false

	time_bar.indeterminate = false
	time_bar.show_percentage = false

	# Start with the bar completely full.
	time_bar.value = time_limit


# ==========================================
# CREATE SCREEN OVERLAY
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

	# Overlay above the characters and lives,
	# but below the instruction texture.
	instruction_overlay.z_index = 9
	instruction.z_index = 10

	# Begin transparent.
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
	).set_trans(
		Tween.TRANS_SINE
	).set_ease(
		Tween.EASE_OUT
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
	).set_trans(
		Tween.TRANS_SINE
	).set_ease(
		Tween.EASE_IN_OUT
	)

	await exit_tween.finished

	instruction.hide()
	instruction_overlay.hide()

	# Begin the microgame.
	start_game()


# ==========================================
# START GAME
# ==========================================

func start_game() -> void:

	current_state = GameState.PLAYING

	press_count = 0

	time_bar.value = time_limit

	print("TYPE!")

	start_countdown()


# ==========================================
# SMOOTH COUNTDOWN
# ==========================================

func start_countdown() -> void:

	stop_countdown()

	countdown_tween = create_tween()

	# Update on rendered frames.
	countdown_tween.set_process_mode(
		Tween.TWEEN_PROCESS_IDLE
	)

	countdown_tween.set_trans(
		Tween.TRANS_LINEAR
	)

	# Drain the visible time bar.
	countdown_tween.tween_property(
		time_bar,
		"value",
		0.0,
		time_limit
	)

	# Trigger failure when time expires.
	countdown_tween.tween_callback(
		on_time_expired
	)


func on_time_expired() -> void:

	countdown_tween = null

	finish_game(false)


func stop_countdown() -> void:

	if countdown_tween != null:

		if countdown_tween.is_valid():
			countdown_tween.kill()

		countdown_tween = null


# ==========================================
# KEYBOARD INPUT
# ==========================================

func _input(event: InputEvent) -> void:

	# Only accept input during gameplay.
	if current_state != GameState.PLAYING:
		return

	if event is InputEventKey:

		# Ignore releases and held-key repeats.
		if not event.pressed or event.echo:
			return

		# Only accept A-Z letter keys.
		if event.keycode >= KEY_A and event.keycode <= KEY_Z:

			get_viewport().set_input_as_handled()

			register_key_press()


# ==========================================
# HIDDEN PROGRESS
# ==========================================

func register_key_press() -> void:

	press_count += 1
	SoundManager.play_sfx("typing")

	print(
		"Hidden progress: ",
		press_count,
		" / ",
		presses_required
	)

	# Check for success.
	if press_count >= presses_required:

		finish_game(true)
		return

	# Animate the character.
	react_to_key_press()


# ==========================================
# CHARACTER REACTION
# ==========================================

func react_to_key_press() -> void:

	# Switch to the reaction texture.
	if react_texture != null:
		right_character.texture = react_texture

	# Stop the previous bounce.
	stop_bounce()

	# Pop the character upward.
	right_character.position = (
		character_rest_position
		+ Vector2(0, -bounce_height)
	)

	bounce_tween = create_tween()

	# Return the character to its resting point.
	bounce_tween.tween_property(
		right_character,
		"position",
		character_rest_position,
		bounce_duration
	).set_trans(
		Tween.TRANS_QUAD
	).set_ease(
		Tween.EASE_IN
	)

	bounce_tween.tween_callback(
		restore_idle_texture
	)


func stop_bounce() -> void:

	if bounce_tween != null:

		if bounce_tween.is_valid():
			bounce_tween.kill()

		bounce_tween = null


func restore_idle_texture() -> void:

	if current_state == GameState.PLAYING:

		right_character.texture = idle_texture

		right_character.position = character_rest_position


# ==========================================
# FINISH GAME
# ==========================================

func finish_game(won: bool) -> void:

	# Prevent duplicate results and life loss.
	if current_state != GameState.PLAYING:
		return

	# Immediately lock the game state.
	if won:
		current_state = GameState.SUCCESS
		SoundManager.play_sfx("microgame_success")
	else:
		current_state = GameState.FAILURE

	# Stop all active gameplay animations.
	stop_countdown()
	stop_bounce()

	# Return the character to its resting point.
	right_character.position = character_rest_position


	# --------------------------------------
	# SUCCESS
	# --------------------------------------

	if won:

		if success_texture != null:

			right_character.texture = success_texture

		else:

			right_character.texture = idle_texture

		print("SUCCESS!")

		# Show the success texture before
		# advancing to the next stage.
		await get_tree().create_timer(
			result_duration
		).timeout

		go_to_next_scene()

		return


	# --------------------------------------
	# FAILURE
	# --------------------------------------

	time_bar.value = 0.0

	if fail_texture != null:

		right_character.texture = fail_texture

	else:

		right_character.texture = idle_texture

	print("FAILURE!")


	# --------------------------------------
	# LOSE ONE LIFE
	# --------------------------------------

	# Remember this scene and subtract one life.
	LivesManager.lose_life(scene_file_path)

	# LivesDisplay updates automatically.

	# Give the player time to see the
	# failure sprite and lost life.
	await get_tree().create_timer(
		result_duration
	).timeout


	# --------------------------------------
	# CHECK FOR GAME OVER
	# --------------------------------------

	if LivesManager.is_game_over():

		go_to_game_over()

	else:

		restart_microgame()


# ==========================================
# RESTART CURRENT MICROGAME
# ==========================================

func restart_microgame() -> void:

	print("Restarting microgame...")

	# Reload the entire scene.
	# This resets progress, animations, and timer.
	# LivesManager is unaffected.

	var result = get_tree().reload_current_scene()

	if result != OK:

		push_error("Could not restart microgame.")


# ==========================================
# GAME OVER
# ==========================================

func go_to_game_over() -> void:

	print("No lives remaining. GAME OVER!")

	var result = get_tree().change_scene_to_file(
		game_over_scene_path
	)

	if result != OK:

		push_error("Could not load Game Over scene.")


# ==========================================
# ADVANCE TO NEXT SCENE
# ==========================================

func go_to_next_scene() -> void:

	# Remain on the success screen if the
	# next microgame hasn't been created yet.
	if next_scene == null:

		print("Microgame complete. No next scene assigned.")
		return

	get_tree().change_scene_to_packed(next_scene)
