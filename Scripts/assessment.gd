
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var spawn_zone: Control = $SpawnZone
@onready var character: TextureRect = $Character

@onready var instruction: TextureRect = $Instruction
@onready var time_bar: ProgressBar = $TimeBar

@onready var result_text: Label = (
	get_node_or_null("ResultsText") as Label
)

@onready var caught_text: Label = (
	get_node_or_null("CaughtText") as Label
)


# ==========================================
# SCENE SETTINGS
# ==========================================

# Assign the final victory screen here.
@export var next_scene: PackedScene

@export_file("*.tscn")
var game_over_scene_path: String = "res://Scenes/game_over.tscn"


# ==========================================
# GAMEPLAY SETTINGS
# ==========================================

@export_group("Gameplay")

# Total number of bubbles needed to win.
@export_range(1, 100, 1)
var bubble_count: int = 10

# Time between falling bubbles.
@export_range(0.1, 5.0, 0.05)
var spawn_interval: float = 1.0

# Falling speed in pixels per second.
@export var fall_speed: float = 350.0

# Horizontal character movement speed.
@export var move_speed: float = 650.0

# Time spent showing the result.
@export var result_duration: float = 1.5


# ==========================================
# CHARACTER TEXTURES
# ==========================================

@export_group("Character Textures")

@export var idle_texture: Texture2D
@export var left_texture: Texture2D
@export var right_texture: Texture2D


# ==========================================
# SPEECH BUBBLE TEXTURES
# ==========================================

@export_group("Speech Bubbles")

# Add one or multiple speech bubble images.
@export var bubble_textures: Array[Texture2D] = []

# Dimensions of every falling bubble.
@export var bubble_size: Vector2 = Vector2(
	130.0,
	100.0
)

# Starting distance above the screen.
@export var spawn_margin: float = 10.0


# ==========================================
# CATCH DETECTION
# ==========================================

@export_group("Catch Detection")

# Width of the character's catch area
# relative to the TextureRect's width.
@export_range(0.1, 1.0, 0.05)
var catch_width_ratio: float = 0.85

# Controls how far apart consecutive
# bubbles can spawn.
# Lower values make them easier to reach.
@export_range(0.1, 1.0, 0.05)
var reachability_factor: float = 0.8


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
# INDIVIDUAL BUBBLE DATA
# ==========================================

class FeedbackBubble:

	var sprite: TextureRect

	# When this bubble began falling.
	var spawn_time: float = 0.0


# ==========================================
# INTERNAL VARIABLES
# ==========================================

# Every falling bubble that has not
# been caught yet.
var active_bubbles: Array[FeedbackBubble] = []

# All assigned, usable bubble textures.
var valid_textures: Array[Texture2D] = []

# Randomized horizontal spawn positions.
var spawn_positions: Array[float] = []

# Spawn and catch counters.
var spawned_count: int = 0
var caught_count: int = 0

# Gameplay timing.
var elapsed_time: float = 0.0
var total_duration: float = 0.0

# Horizontal movement boundaries.
var movement_area: Rect2

# Character's original vertical position.
var character_rest_y: float

# Instruction animation.
var instruction_rest_position: Vector2
var instruction_overlay: ColorRect


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	print("Assessment microgame loaded!")
	print("Lives remaining: ", LivesManager.lives)

	# Prevent decorative elements
	# from interfering with input.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spawn_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Hide editor-only objects.
	spawn_zone.hide()
	instruction.hide()

	# Draw the character above the background.
	character.z_index = 2

	# Keep HUD elements above falling bubbles.
	time_bar.z_index = 5

	var lives_display := get_node_or_null(
		"Lives Display"
	) as Control

	if lives_display != null:
		lives_display.z_index = 5

	# Set up the optional results label.
	if result_text != null:

		result_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_text.z_index = 11
		result_text.hide()

	# Set up the optional catch counter.
	if caught_text != null:

		caught_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caught_text.z_index = 5

	# Allow Godot to initialize the layout.
	await get_tree().process_frame

	# Remember the layout from the editor.
	movement_area = spawn_zone.get_rect()

	character_rest_y = character.position.y

	instruction_rest_position = instruction.position

	# Use the existing character texture
	# if no idle texture has been assigned.
	if idle_texture == null:
		idle_texture = character.texture

	character.texture = idle_texture

	# Collect all usable speech bubble textures.
	for texture in bubble_textures:

		if texture != null:
			valid_textures.append(texture)

	# Check that everything is configured.
	if not validate_settings():
		return

	# Keep the initial character position
	# within the movement boundaries.
	clamp_character_position()

	# Generate a new randomized pattern.
	generate_spawn_pattern()

	# Configure the countdown.
	setup_time_bar()

	update_caught_text()

	# Create the screen darkening effect.
	create_instruction_overlay()

	# Play the instruction animation.
	play_instruction_animation()


# ==========================================
# VALIDATE SETTINGS
# ==========================================

func validate_settings() -> bool:

	if valid_textures.is_empty():

		push_error(
			"Assign at least one Speech Bubble Texture!"
		)

		return false

	if idle_texture == null:

		push_error("Missing character idle texture!")

		return false

	if bubble_count <= 0 or spawn_interval <= 0.0:

		push_error("Invalid bubble count or spawn interval!")

		return false

	if fall_speed <= 0.0 or move_speed <= 0.0:

		push_error("Movement speeds must be positive!")

		return false

	if bubble_size.x <= 0.0 or bubble_size.y <= 0.0:

		push_error("Invalid Speech Bubble Size!")

		return false

	if character.size.x <= 0.0 or character.size.y <= 0.0:

		push_error("Invalid Character Size!")

		return false

	if movement_area.size.x < bubble_size.x:

		push_error("SpawnZone is too narrow for the bubbles!")

		return false

	if movement_area.size.x < character.size.x:

		push_error("SpawnZone is too narrow for the character!")

		return false

	return true


# ==========================================
# GENERATE RANDOMIZED BUBBLE PATTERN
# ==========================================

func generate_spawn_pattern() -> void:

	spawn_positions.clear()

	# Allow both the character and the
	# bubble to fit inside SpawnZone.
	var horizontal_margin: float = maxf(
		bubble_size.x / 2.0,
		character.size.x / 2.0
	)

	var min_center: float = (
		movement_area.position.x
		+ horizontal_margin
	)

	var max_center: float = (
		movement_area.end.x
		- horizontal_margin
	)

	# Begin with the character's center.
	var previous_center: float = (
		character.position.x
		+ character.size.x / 2.0
	)

	previous_center = clampf(
		previous_center,
		min_center,
		max_center
	)

	# Estimate how long the first bubble
	# takes to reach the character.
	var first_fall_time: float = maxf(
		0.0,
		(get_catch_rect().position.y + spawn_margin)
		/ fall_speed
	)

	for i in range(bubble_count):

		# The player has the first bubble's
		# entire fall duration to reach it.
		var movement_time: float = spawn_interval

		if i == 0:
			movement_time = first_fall_time

		# Limit how far consecutive bubbles
		# can be from one another.
		var reachable_distance: float = (
			move_speed
			* movement_time
			* reachability_factor
		)

		var reachable_min: float = maxf(
			min_center,
			previous_center - reachable_distance
		)

		var reachable_max: float = minf(
			max_center,
			previous_center + reachable_distance
		)

		# Randomly select a reachable position.
		var new_center: float = randf_range(
			reachable_min,
			reachable_max
		)

		spawn_positions.append(new_center)

		previous_center = new_center


# ==========================================
# TIME BAR SETUP
# ==========================================

func setup_time_bar() -> void:

	# Time at which the final bubble spawns.
	var final_spawn_time: float = (
		float(bubble_count - 1)
		* spawn_interval
	)

	# Time for a bubble to fall completely
	# past the character.
	var fall_duration: float = (
		get_catch_rect().end.y
		+ bubble_size.y
		+ spawn_margin
	) / fall_speed

	total_duration = (
		final_spawn_time
		+ fall_duration
	)

	time_bar.min_value = 0.0
	time_bar.max_value = total_duration

	# Enable smooth fractional countdowns.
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

	# Draw above gameplay, but below
	# the instruction texture.
	instruction_overlay.z_index = 9
	instruction.z_index = 10

	instruction_overlay.modulate.a = 0.0


# ==========================================
# INSTRUCTION ANIMATION
# ==========================================

func play_instruction_animation() -> void:

	current_state = GameState.INTRO

	# Start the instruction above the screen.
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

	spawned_count = 0
	caught_count = 0

	time_bar.value = total_duration

	character.texture = idle_texture

	update_caught_text()

	# Spawn the first bubble immediately.
	spawn_due_bubbles()

	print("SEEK FEEDBACK!")


# ==========================================
# FRAME UPDATE
# ==========================================

func _process(delta: float) -> void:

	if current_state != GameState.PLAYING:
		return

	# Remember the previous gameplay time.
	var previous_time: float = elapsed_time

	elapsed_time += delta

	# Move the player and change textures.
	update_character(delta)

	# Spawn additional bubbles.
	spawn_due_bubbles()

	# Move bubbles and detect catches.
	update_bubbles(previous_time)

	# Smoothly update the timer.
	if current_state == GameState.PLAYING:

		time_bar.value = maxf(
			0.0,
			total_duration - elapsed_time
		)


# ==========================================
# CHARACTER MOVEMENT
# ==========================================

func update_character(delta: float) -> void:

	var direction: float = 0.0

	# Holding left moves the character left.
	if Input.is_physical_key_pressed(KEY_LEFT):

		direction -= 1.0

	# Holding right moves the character right.
	if Input.is_physical_key_pressed(KEY_RIGHT):

		direction += 1.0

	# Remember the previous horizontal position.
	var previous_x: float = character.position.x

	# Move horizontally.
	character.position.x += (
		direction
		* move_speed
		* delta
	)

	# Prevent vertical movement.
	character.position.y = character_rest_y

	# Keep the character inside SpawnZone.
	clamp_character_position()

	# Determine actual movement.
	var movement: float = (
		character.position.x - previous_x
	)

	# --------------------------------------
	# LEFT FRAME
	# --------------------------------------

	if movement < -0.001:

		if left_texture != null:
			character.texture = left_texture
		else:
			character.texture = idle_texture

	# --------------------------------------
	# RIGHT FRAME
	# --------------------------------------

	elif movement > 0.001:

		if right_texture != null:
			character.texture = right_texture
		else:
			character.texture = idle_texture

	# --------------------------------------
	# IDLE FRAME
	# --------------------------------------

	else:

		character.texture = idle_texture


# ==========================================
# CHARACTER MOVEMENT BOUNDARIES
# ==========================================

func clamp_character_position() -> void:

	var min_x: float = movement_area.position.x

	var max_x: float = (
		movement_area.end.x
		- character.size.x
	)

	character.position.x = clampf(
		character.position.x,
		min_x,
		max_x
	)


# ==========================================
# SPAWN ADDITIONAL BUBBLES
# ==========================================

func spawn_due_bubbles() -> void:

	# Spawn every bubble whose scheduled
	# starting time has been reached.
	while spawned_count < bubble_count:

		var scheduled_time: float = (
			float(spawned_count)
			* spawn_interval
		)

		if elapsed_time < scheduled_time:
			break

		spawn_bubble(
			spawn_positions[spawned_count],
			scheduled_time
		)

		spawned_count += 1


# ==========================================
# CREATE A SPEECH BUBBLE
# ==========================================

func spawn_bubble(
	center_x: float,
	scheduled_time: float
) -> void:

	var bubble := FeedbackBubble.new()

	var sprite := TextureRect.new()

	sprite.name = (
		"Feedback_" + str(spawned_count + 1)
	)

	# Randomly select an assigned texture.
	sprite.texture = valid_textures.pick_random()

	sprite.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	sprite.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	sprite.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	# Draw bubbles above the character.
	sprite.z_index = 3

	add_child(sprite)

	sprite.size = bubble_size

	# Start completely above the screen.
	sprite.position = Vector2(
		center_x - bubble_size.x / 2.0,
		-bubble_size.y - spawn_margin
	)

	# Save the individual bubble data.
	bubble.sprite = sprite

	bubble.spawn_time = scheduled_time

	active_bubbles.append(bubble)

	print(
		"Feedback spawned: ",
		spawned_count + 1,
		" / ",
		bubble_count
	)


# ==========================================
# GET CHARACTER CATCH AREA
# ==========================================

func get_catch_rect() -> Rect2:

	# Get the character's current rectangle.
	var catch_rect: Rect2 = character.get_rect()

	# Slightly reduce the horizontal hitbox
	# to account for transparent padding.
	var new_width: float = (
		catch_rect.size.x * catch_width_ratio
	)

	# Keep the hitbox horizontally centered.
	catch_rect.position.x += (
		catch_rect.size.x - new_width
	) / 2.0

	catch_rect.size.x = new_width

	return catch_rect


# ==========================================
# UPDATE FALLING BUBBLES
# ==========================================

func update_bubbles(previous_time: float) -> void:

	var catch_rect: Rect2 = get_catch_rect()

	# Iterate backwards because caught bubbles
	# are removed from this array.
	for i in range(
		active_bubbles.size() - 1,
		-1,
		-1
	):

		var bubble: FeedbackBubble = active_bubbles[i]

		var sprite: TextureRect = bubble.sprite

		var starting_y: float = (
			-sprite.size.y - spawn_margin
		)

		# Calculate the previous vertical position.
		var previous_y: float = (
			starting_y
			+ maxf(
				0.0,
				previous_time - bubble.spawn_time
			) * fall_speed
		)

		# Calculate the current vertical position.
		var current_y: float = (
			starting_y
			+ maxf(
				0.0,
				elapsed_time - bubble.spawn_time
			) * fall_speed
		)

		# Move the speech bubble downward.
		sprite.position.y = current_y

		# Include the distance traveled this frame
		# to reduce missed collisions at high speeds.
		var swept_rect := Rect2(
			Vector2(
				sprite.position.x,
				previous_y
			),
			Vector2(
				sprite.size.x,
				sprite.size.y
				+ maxf(0.0, current_y - previous_y)
			)
		)

		# ----------------------------------
		# SUCCESSFUL CATCH
		# ----------------------------------

		if swept_rect.intersects(catch_rect, true):

			catch_bubble(bubble)

			# Stop processing if the player won.
			if current_state != GameState.PLAYING:
				return

			continue

		# ----------------------------------
		# MISSED BUBBLE
		# ----------------------------------

		# Fail if the bubble falls completely
		# below the character's catch area.
		if sprite.position.y > catch_rect.end.y:

			finish_game(
				false,
				"MISSED FEEDBACK!"
			)

			return


# ==========================================
# CATCH A SPEECH BUBBLE
# ==========================================

func catch_bubble(bubble: FeedbackBubble) -> void:

	# Play the feedback collection sound.
	SoundManager.play_sfx("feedback_catch")

	# Remove it from the active list.
	active_bubbles.erase(bubble)

	# Hide and delete the bubble's texture.
	bubble.sprite.hide()
	bubble.sprite.queue_free()

	# Increase the number of collected bubbles.
	caught_count += 1

	update_caught_text()

	print(
		"Feedback collected: ",
		caught_count,
		" / ",
		bubble_count
	)

	# Win once every speech bubble
	# has been successfully caught.
	if caught_count >= bubble_count:

		finish_game(
			true,
			"SUCCESS!"
		)


# ==========================================
# UPDATE OPTIONAL CATCH COUNTER
# ==========================================

func update_caught_text() -> void:

	if caught_text == null:
		return

	caught_text.text = (
		str(caught_count)
		+ " / "
		+ str(bubble_count)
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

	# Lock the game state.
	if won:

		current_state = GameState.SUCCESS
		SoundManager.play_sfx("microgame_success")

	else:

		current_state = GameState.FAILURE

	# Return the character to its idle frame.
	character.texture = idle_texture

	# Falling bubbles and character movement
	# stop automatically outside PLAYING.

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

	# Remove exactly one life.
	LivesManager.lose_life(scene_file_path)

	# Wait so the player can see the result.
	await get_tree().create_timer(
		result_duration
	).timeout

	# Check the remaining lives.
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

	print("Restarting Assessment microgame...")

	# Reloading creates a new bubble pattern
	# without restoring lost lives.
	var result = get_tree().reload_current_scene()

	if result != OK:

		push_error("Could not restart Assessment!")


# ==========================================
# GAME OVER
# ==========================================

func go_to_game_over() -> void:

	var result = get_tree().change_scene_to_file(
		game_over_scene_path
	)

	if result != OK:

		push_error("Could not load Game Over scene!")


# ==========================================
# FINAL VICTORY SCREEN
# ==========================================

func go_to_next_scene() -> void:

	if next_scene == null:

		print(
			"Assessment complete! "
			+ "All microgames completed!"
		)

		return

	get_tree().change_scene_to_packed(next_scene)
