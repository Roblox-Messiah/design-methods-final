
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
var time_limit: float = 15.0

@export_range(0, 50, 1)
var regular_bug_count: int = 4

@export_range(0, 50, 1)
var tough_bug_count: int = 2

@export var result_duration: float = 1.5


# ==========================================
# BUG TEXTURES
# ==========================================

@export_group("Bug Textures")

@export var regular_bug_texture: Texture2D
@export var tough_bug_texture: Texture2D
@export var splat_texture: Texture2D


# ==========================================
# REGULAR BUG SETTINGS
# ==========================================

@export_group("Regular Bugs")

@export_range(1, 20, 1)
var regular_bug_health: int = 3

@export var regular_bug_size: float = 100.0

@export var regular_bug_speed: float = 130.0


# ==========================================
# TOUGH BUG SETTINGS
# ==========================================

@export_group("Tough Bugs")

@export_range(1, 20, 1)
var tough_bug_health: int = 6

@export var tough_bug_size: float = 140.0

@export var tough_bug_speed: float = 85.0

# ==========================================
# BUG MOVEMENT
# ==========================================

@export_group("Bug Movement")

# Rotation speed in degrees per second.
@export var turn_speed: float = 540.0

# How long bugs walk before turning.
@export var min_walk_duration: float = 0.8
@export var max_walk_duration: float = 2.0

# Minimum and maximum random turning angles.
@export var min_turn_angle: float = 45.0
@export var max_turn_angle: float = 135.0

# Adjust these depending on which direction
# the original bug textures are facing.
@export var regular_rotation_offset: float = 90.0
@export var tough_rotation_offset: float = 90.0

# ==========================================
# BUG VISUAL EFFECTS
# ==========================================

@export_group("Bug Effects")

# Briefly tint a bug when it takes damage.
@export var hit_flash_color: Color = Color(
	1.0, 0.35, 0.35, 1.0
)

@export var hit_flash_duration: float = 0.12

# Size of the splat relative to the bug.
@export var splat_size_multiplier: float = 1.15


# ==========================================
# HAMMER CURSOR
# ==========================================

@export_group("Hammer Cursor")

@export var hammer_idle_texture: Texture2D
@export var hammer_windup_texture: Texture2D
@export var hammer_contact_texture: Texture2D

# Each frame can have its own hotspot.
@export var hammer_idle_hotspot: Vector2 = Vector2.ZERO
@export var hammer_windup_hotspot: Vector2 = Vector2.ZERO
@export var hammer_contact_hotspot: Vector2 = Vector2.ZERO

@export_range(0.01, 1.0, 0.01)
var windup_duration: float = 0.05

@export_range(0.01, 1.0, 0.01)
var contact_duration: float = 0.08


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
# HAMMER STATES
# ==========================================

enum HammerState {
	IDLE,
	WINDUP,
	CONTACT
}

var hammer_state: HammerState = HammerState.IDLE

var hammer_time_left: float = 0.0

var hammer_override_enabled: bool = false


# ==========================================
# INDIVIDUAL BUG DATA
# ==========================================

# Each bug stores its own health,
# movement speed, direction and texture.

class Bug:

	var sprite: TextureRect

	var health: int = 3
	var speed: float = 100.0

	# Current walking direction in radians.
	var heading: float = 0.0

	# Direction the bug is turning toward.
	var target_heading: float = 0.0

	# Corrects the orientation of the artwork.
	var rotation_offset: float = 0.0

	# Whether the bug is currently turning.
	var is_turning: bool = false

	# Time until the next direction change.
	var turn_time_left: float = 0.0

	# Remaining damage flash time.
	var flash_time_left: float = 0.0


# ==========================================
# INTERNAL VARIABLES
# ==========================================

# Every living bug.
var active_bugs: Array[Bug] = []

# Bug selected when the hammer was clicked.
var pending_target: Bug = null

# Boundaries of the crawling area.
var movement_area: Rect2

# Countdown timer.
var time_left: float = 0.0

var total_bugs: int = 0
var killed_bugs: int = 0

# Instruction animation.
var instruction_rest_position: Vector2
var instruction_overlay: ColorRect


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	print("Testing microgame loaded!")
	print("Lives remaining: ", LivesManager.lives)

	# Prevent decorative UI from blocking input.
	mouse_default_cursor_shape = Control.CURSOR_ARROW

	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spawn_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Hide editor-only objects.
	spawn_zone.hide()
	instruction.hide()

	# Configure the result label.
	if result_text != null:

		result_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_text.z_index = 11
		result_text.hide()

	# Keep HUD elements above the bugs.
	time_bar.z_index = 5

	var lives_display := get_node_or_null(
		"Lives Display"
	) as Control

	if lives_display != null:
		lives_display.z_index = 5

	# Enable the special hammer cursor.
	setup_hammer_cursor()

	# Wait for the UI layout to initialize.
	await get_tree().process_frame

	# Remember positions and boundaries
	# configured in the Godot editor.
	movement_area = spawn_zone.get_rect()

	instruction_rest_position = instruction.position

	total_bugs = regular_bug_count + tough_bug_count

	# Check all gameplay settings.
	if not validate_settings():
		return

	# Configure the countdown.
	setup_time_bar()

	# Create the screen darkening effect.
	create_instruction_overlay()

	# Begin the TEST! instruction animation.
	play_instruction_animation()


# ==========================================
# VALIDATE SETTINGS
# ==========================================

func validate_settings() -> bool:

	if total_bugs <= 0:

		push_error("You must spawn at least one bug!")
		return false

	if regular_bug_count > 0:

		if regular_bug_texture == null:

			push_error("Missing Regular Bug Texture!")
			return false

		if not bug_size_fits(regular_bug_size):

			push_error("Regular bug size does not fit SpawnZone!")
			return false

	if tough_bug_count > 0:

		if tough_bug_texture == null:

			push_error("Missing Tough Bug Texture!")
			return false

		if not bug_size_fits(tough_bug_size):

			push_error("Tough bug size does not fit SpawnZone!")
			return false

	if splat_texture == null:

		push_warning("No splat texture assigned!")

	return true


func bug_size_fits(bug_size: float) -> bool:

	return (
		bug_size > 0.0
		and bug_size <= movement_area.size.x
		and bug_size <= movement_area.size.y
	)


# ==========================================
# HAMMER CURSOR SETUP
# ==========================================

func setup_hammer_cursor() -> void:

	# Make sure all three cursor frames exist.
	if (
		hammer_idle_texture == null
		or hammer_windup_texture == null
		or hammer_contact_texture == null
	):

		push_warning(
			"Assign all three hammer cursor textures!"
		)

		# Gameplay can still work with
		# the original global cursor.
		return

	# Check the cursor image dimensions.
	var frames: Array[Texture2D] = [
		hammer_idle_texture,
		hammer_windup_texture,
		hammer_contact_texture
	]

	for frame in frames:

		if frame.get_width() > 256 or frame.get_height() > 256:

			push_warning(
				"Hammer cursor textures must be "
				+ "256 x 256 pixels or smaller."
			)

			return

	hammer_override_enabled = true

	set_hammer_frame(HammerState.IDLE)


# ==========================================
# CHANGE HAMMER FRAME
# ==========================================

func set_hammer_frame(new_state: HammerState) -> void:

	hammer_state = new_state

	if not hammer_override_enabled:
		return

	var texture: Texture2D
	var hotspot: Vector2

	match new_state:

		HammerState.IDLE:

			texture = hammer_idle_texture
			hotspot = hammer_idle_hotspot

		HammerState.WINDUP:

			texture = hammer_windup_texture
			hotspot = hammer_windup_hotspot

		HammerState.CONTACT:

			texture = hammer_contact_texture
			hotspot = hammer_contact_hotspot

	# Keep the hotspot inside the texture.
	hotspot = hotspot.clamp(
		Vector2.ZERO,
		texture.get_size() - Vector2.ONE
	)

	# Reuse our existing global cursor override.
	CursorManager.set_cursor_override(
		texture,
		hotspot
	)


# ==========================================
# TIME BAR SETUP
# ==========================================

func setup_time_bar() -> void:

	time_bar.min_value = 0.0
	time_bar.max_value = time_limit

	# Smooth fractional countdown values.
	time_bar.step = 0.0
	time_bar.rounded = false

	time_bar.indeterminate = false
	time_bar.show_percentage = false

	time_left = time_limit
	time_bar.value = time_limit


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

	# Overlay above the gameplay,
	# but below the instruction.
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

	# Slide down and darken the screen.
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

	# Hold the instruction in place.
	await get_tree().create_timer(
		instruction_hold_duration
	).timeout

	# Slide the instruction out again.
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

	# Restore normal screen brightness.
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

	time_left = time_limit
	time_bar.value = time_limit

	killed_bugs = 0

	# Spawn every regular bug.
	for i in range(regular_bug_count):

		spawn_bug(false)

	# Spawn every tough bug.
	for i in range(tough_bug_count):

		spawn_bug(true)

	current_state = GameState.PLAYING

	print("TEST!")
	print("Total bugs: ", total_bugs)


# ==========================================
# CREATE A TEXTURE RECT
# ==========================================

# Helper used for both bugs and splats.

func create_artwork(
	texture: Texture2D,
	dimensions: Vector2,
	art_position: Vector2,
	draw_layer: int
) -> TextureRect:

	var artwork := TextureRect.new()

	artwork.texture = texture

	artwork.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	artwork.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	# Click detection is handled manually.
	artwork.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	artwork.z_index = draw_layer

	add_child(artwork)

	artwork.size = dimensions
	artwork.position = art_position

	return artwork


# ==========================================
# SPAWN A BUG
# ==========================================


func spawn_bug(is_tough: bool) -> void:

	var bug := Bug.new()

	var texture: Texture2D
	var bug_size: float

	# Choose the correct bug properties.
	if is_tough:

		texture = tough_bug_texture
		bug_size = tough_bug_size

		bug.health = tough_bug_health
		bug.speed = maxf(0.0, tough_bug_speed)

		bug.rotation_offset = deg_to_rad(
			tough_rotation_offset
		)

	else:

		texture = regular_bug_texture
		bug_size = regular_bug_size

		bug.health = regular_bug_health
		bug.speed = maxf(0.0, regular_bug_speed)

		bug.rotation_offset = deg_to_rad(
			regular_rotation_offset
		)

	# Dimensions of the bug.
	var dimensions := Vector2(bug_size, bug_size)

	# Leave room for the bug to rotate.
	var radius: float = dimensions.length() / 2.0

	var safe_area: Rect2 = movement_area.grow(-radius)

	# Choose a random center position.
	# Overlapping other bugs is still allowed.
	var spawn_center := Vector2(
		randf_range(
			safe_area.position.x,
			safe_area.end.x
		),

		randf_range(
			safe_area.position.y,
			safe_area.end.y
		)
	)

	# Create the bug texture.
	bug.sprite = create_artwork(
		texture,
		dimensions,
		spawn_center - dimensions / 2.0,
		2
	)

	# Rotate around the center of the bug.
	bug.sprite.pivot_offset = bug.sprite.size / 2.0

	# Give the bug a random initial direction.
	bug.heading = randf_range(-PI, PI)

	bug.target_heading = bug.heading

	bug.sprite.rotation = (
		bug.heading + bug.rotation_offset
	)

	# Begin by walking, rather than turning.
	bug.is_turning = false

	bug.turn_time_left = randf_range(
		min_walk_duration,
		max_walk_duration
	)

	# Store the new bug.
	active_bugs.append(bug)



# ==========================================
# RANDOM MOVEMENT DIRECTION
# ==========================================


func change_bug_direction(bug: Bug) -> void:

	# Choose a random turning angle.
	var turn_angle: float = deg_to_rad(
		randf_range(
			min_turn_angle,
			max_turn_angle
		)
	)

	# Randomly choose clockwise or
	# counterclockwise rotation.
	if randf() < 0.5:
		turn_angle *= -1.0

	# Set the direction the bug needs to face.
	bug.target_heading = wrapf(
		bug.heading + turn_angle,
		-PI,
		PI
	)

	# Stop walking and begin turning.
	bug.is_turning = true



# ==========================================
# FRAME UPDATE
# ==========================================

func _process(delta: float) -> void:

	if current_state == GameState.PLAYING:

		# Smoothly decrease the timer.
		time_left = maxf(
			0.0,
			time_left - delta
		)

		time_bar.value = time_left

		# Fail if time runs out.
		if time_left <= 0.0:

			finish_game(false, "TIME'S UP!")

			return

		# Move every living bug.
		update_bugs(delta)

	# Continue the hammer animation
	# even during the result screen.
	if current_state != GameState.INTRO:

		update_hammer(delta)


# ==========================================
# UPDATE ALL BUGS
# ==========================================


func update_bugs(delta: float) -> void:

	for bug in active_bugs:

		# Continue updating damage flashes,
		# even when the bug is turning.
		update_bug_flash(bug, delta)

		# ==================================
		# TURNING STATE
		# ==================================

		if bug.is_turning:

			# Smoothly rotate toward the
			# desired walking direction.
			bug.heading = rotate_toward(
				bug.heading,
				bug.target_heading,
				deg_to_rad(
					maxf(turn_speed, 1.0)
				) * delta
			)

			# Rotate the actual bug texture.
			bug.sprite.rotation = (
				bug.heading
				+ bug.rotation_offset
			)

			# Check if the turn is complete.
			if absf(
				angle_difference(
					bug.heading,
					bug.target_heading
				)
			) <= 0.001:

				bug.heading = bug.target_heading

				bug.sprite.rotation = (
					bug.heading
					+ bug.rotation_offset
				)

				bug.is_turning = false

				# Choose how long to walk
				# before turning again.
				bug.turn_time_left = randf_range(
					min_walk_duration,
					max_walk_duration
				)

			# Do not move while turning.
			continue


		# ==================================
		# WALKING STATE
		# ==================================

		# Count down until the next turn.
		bug.turn_time_left -= delta

		if bug.turn_time_left <= 0.0:

			change_bug_direction(bug)

			continue

		# Calculate the direction the
		# bug is currently facing.
		var forward: Vector2 = Vector2.from_angle(
			bug.heading
		)

		# Only move forward.
		bug.sprite.position += (
			forward
			* bug.speed
			* delta
		)

		# Check if the bug reaches an edge.
		keep_bug_in_bounds(bug)


# ==========================================
# BUG MOVEMENT BOUNDARIES
# ==========================================


func keep_bug_in_bounds(bug: Bug) -> void:

	# Find the center of the bug.
	var half_size: Vector2 = bug.sprite.size / 2.0

	var center: Vector2 = (
		bug.sprite.position + half_size
	)

	# Leave enough space for the bug
	# to rotate without clipping.
	var radius: float = half_size.length()

	var safe_area: Rect2 = movement_area.grow(
		-radius
	)

	# Keep the bug's center inside the zone.
	var clamped_center: Vector2 = center.clamp(
		safe_area.position,
		safe_area.end
	)

	# Check if the bug has reached an edge.
	if not center.is_equal_approx(clamped_center):

		# Correct its position.
		bug.sprite.position = (
			clamped_center - half_size
		)

		# Find the direction toward the
		# interior of the movement area.
		var inward_direction: Vector2 = (
			safe_area.get_center()
			- clamped_center
		)

		# Set the new direction.
		bug.target_heading = (
			inward_direction.angle()
		)

		# Stop walking and physically turn.
		bug.is_turning = true



# ==========================================
# DAMAGE FLASH
# ==========================================

func update_bug_flash(
	bug: Bug,
	delta: float
) -> void:

	if bug.flash_time_left <= 0.0:
		return

	bug.flash_time_left = maxf(
		0.0,
		bug.flash_time_left - delta
	)

	# Restore normal color after the flash.
	if bug.flash_time_left <= 0.0:

		bug.sprite.self_modulate = Color.WHITE


# ==========================================
# MOUSE INPUT
# ==========================================

func _input(event: InputEvent) -> void:

	# Ignore input during instructions
	# and after gameplay ends.
	if current_state != GameState.PLAYING:
		return

	var click := event as InputEventMouseButton

	if click == null:
		return

	# Only accept new left mouse clicks.
	if click.button_index != MOUSE_BUTTON_LEFT:
		return

	if not click.pressed:
		return

	get_viewport().set_input_as_handled()

	# Do not interrupt a hammer swing.
	if hammer_state != HammerState.IDLE:
		return

	# Convert the mouse position to
	# the Testing scene's local coordinates.
	var click_position: Vector2 = (
		get_global_transform_with_canvas()
		.affine_inverse()
		* click.position
	)

	start_hammer_swing(click_position)


# ==========================================
# START HAMMER SWING
# ==========================================

func start_hammer_swing(
	click_position: Vector2
) -> void:
	
	# Play the hammer whoosh.
	SoundManager.play_sfx("hammer_swing")
	
	# Remember which bug was clicked.
	# Null means the player clicked empty space.
	pending_target = find_clicked_bug(
		click_position
	)

	# Display the wind-up frame.
	set_hammer_frame(HammerState.WINDUP)

	hammer_time_left = windup_duration


# ==========================================
# FIND THE TOPMOST CLICKED BUG
# ==========================================


func find_clicked_bug(
	click_position: Vector2
) -> Bug:

	# Search in reverse drawing order,
	# so the topmost bug is hit first.
	for i in range(
		active_bugs.size() - 1,
		-1,
		-1
	):

		var bug: Bug = active_bugs[i]

		# Convert the click into the bug's
		# own rotated coordinate system.
		var local_click: Vector2 = (
			bug.sprite.get_transform()
			.affine_inverse()
			* click_position
		)

		# Create a hitbox in local coordinates.
		var hitbox := Rect2(
			Vector2.ZERO,
			bug.sprite.size
		)

		# Check if the hammer hit this bug.
		if hitbox.has_point(local_click):

			return bug

	# No bug was clicked.
	return null



# ==========================================
# ANIMATE HAMMER CURSOR
# ==========================================

func update_hammer(delta: float) -> void:

	if hammer_state == HammerState.IDLE:
		return

	hammer_time_left -= delta

	if hammer_time_left > 0.0:
		return

	match hammer_state:

		# ----------------------------------
		# WIND-UP FINISHED: MAKE CONTACT
		# ----------------------------------

		HammerState.WINDUP:

			set_hammer_frame(HammerState.CONTACT)

			hammer_time_left = contact_duration

			# Remember the target locally
			# before clearing the pending hit.
			var target: Bug = pending_target

			pending_target = null

			# Apply damage at the contact frame.
			if (
				current_state == GameState.PLAYING
				and target != null
			):

				damage_bug(target)

		# ----------------------------------
		# CONTACT FINISHED: RETURN TO IDLE
		# ----------------------------------

		HammerState.CONTACT:

			set_hammer_frame(HammerState.IDLE)

			hammer_time_left = 0.0


# ==========================================
# DAMAGE A BUG
# ==========================================

func damage_bug(bug: Bug) -> void:

	# Make sure the bug is still alive.
	if not active_bugs.has(bug):
		return

	# Every registered hammer strike
	# removes exactly one health point.
	bug.health -= 1

	print("Bug health remaining: ", bug.health)

	# Check whether the bug was killed.
	if bug.health <= 0:

		kill_bug(bug)

		return

	# Briefly flash to indicate damage.
	bug.sprite.self_modulate = hit_flash_color

	bug.flash_time_left = maxf(
		0.01,
		hit_flash_duration
	)


# ==========================================
# KILL A BUG
# ==========================================

func kill_bug(bug: Bug) -> void:

	# Play the bug death sound.
	SoundManager.play_sfx("bug_splat")
	
	# Remember the bug's last position.
	var bug_center: Vector2 = (
		bug.sprite.get_rect().get_center()
	)

	var bug_dimensions: Vector2 = (
		bug.sprite.size
	)

	# Create a splat where the bug died.
	create_splat(
		bug_center,
		bug_dimensions
	)

	# Remove the bug from gameplay.
	active_bugs.erase(bug)

	# Hide and delete its visual texture.
	bug.sprite.hide()
	bug.sprite.queue_free()

	killed_bugs += 1

	print(
		"Bugs squashed: ",
		killed_bugs,
		" / ",
		total_bugs
	)

	# Win after squashing every bug.
	if active_bugs.is_empty():

		finish_game(true, "SUCCESS!")


# ==========================================
# CREATE PERMANENT SPLAT
# ==========================================

func create_splat(
	bug_center: Vector2,
	bug_dimensions: Vector2
) -> void:

	if splat_texture == null:
		return

	# Scale the splat relative to the bug.
	var splat_dimensions: Vector2 = (
		bug_dimensions
		* maxf(0.01, splat_size_multiplier)
	)

	# Center the splat where the bug died.
	var splat_position: Vector2 = (
		bug_center
		- splat_dimensions / 2.0
	)

	# Draw splats underneath all living bugs.
	# Splats do not receive mouse input.
	create_artwork(
		splat_texture,
		splat_dimensions,
		splat_position,
		1
	)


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

	if won:

		current_state = GameState.SUCCESS
		SoundManager.play_sfx("microgame_success")

	else:

		current_state = GameState.FAILURE

	# The bugs and timer stop moving because
	# the game is no longer in PLAYING state.

	show_result(message, won)

	print(message)


	# --------------------------------------
	# SUCCESS
	# --------------------------------------

	if won:

		# Allow the final hammer animation
		# to finish naturally.
		await get_tree().create_timer(
			result_duration
		).timeout

		go_to_next_scene()

		return


	# --------------------------------------
	# FAILURE
	# --------------------------------------

	# Cancel any unfinished hammer strike.
	pending_target = null

	hammer_time_left = 0.0

	set_hammer_frame(HammerState.IDLE)

	time_bar.value = 0.0

	# Remove exactly one life.
	LivesManager.lose_life(scene_file_path)

	# Show the result and lost life.
	await get_tree().create_timer(
		result_duration
	).timeout

	# Check whether lives remain.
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

	print("Restarting Testing microgame...")

	# Reloading resets the bugs, splats,
	# hammer animation and timer.
	# Lost lives remain lost.
	var result = get_tree().reload_current_scene()

	if result != OK:

		push_error("Could not restart Testing.")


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
			"Testing complete. "
			+ "No next scene assigned."
		)

		return

	get_tree().change_scene_to_packed(next_scene)


# ==========================================
# RESTORE GLOBAL CURSOR
# ==========================================

func _exit_tree() -> void:

	# Restore the normal three-state hand
	# cursor when leaving this microgame.
	if hammer_override_enabled:

		if is_instance_valid(CursorManager):

			CursorManager.clear_cursor_override()
