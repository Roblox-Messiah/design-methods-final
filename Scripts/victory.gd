
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var title: TextureRect = $Title

@onready var play_again_btn: TextureButton = $PlayAgainBtn
@onready var quit_btn: TextureButton = $QuitBtn

# Optional decorative nodes.
@onready var message: Label = (
	get_node_or_null("Message") as Label
)

@onready var iteration_stamp: TextureRect = (
	get_node_or_null("IterationStamp") as TextureRect
)


# ==========================================
# TITLE ANIMATION
# ==========================================

@export_group("Title Animation")

# Maximum rotation in degrees.
@export var rock_amount: float = 3.0

# Speed of the rocking motion.
@export var rock_speed: float = 1.5


# ==========================================
# STAMP ANIMATION
# ==========================================

@export_group("Stamp Animation")

# Whether the stamp should animate.
@export var animate_stamp: bool = true

# Delay before the stamp appears.
@export var stamp_delay: float = 0.8

# Duration of the stamping animation.
@export var stamp_duration: float = 0.25

# How large the stamp starts.
@export var stamp_start_scale: float = 1.8


# ==========================================
# INTERNAL VARIABLES
# ==========================================

var elapsed_time: float = 0.0

var transitioning: bool = false

var title_rest_rotation: float = 0.0


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	SoundManager.play_sfx("victory")

	print("All microgames completed!")
	print("Time for another iteration!")

	# Wait before starting the title animation.
	set_process(false)

	# Prevent decorative textures from
	# interfering with button interaction.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if message != null:

		message.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if iteration_stamp != null:

		iteration_stamp.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)

		# Hide the stamp before its animation.
		if animate_stamp:

			iteration_stamp.modulate.a = 0.0

	# Connect the buttons automatically.
	if not play_again_btn.pressed.is_connected(
		_on_play_again_pressed
	):

		play_again_btn.pressed.connect(
			_on_play_again_pressed
		)

	if not quit_btn.pressed.is_connected(
		_on_quit_pressed
	):

		quit_btn.pressed.connect(
			_on_quit_pressed
		)

	# Wait for Godot to initialize the layout.
	await get_tree().process_frame

	# Remember the title's original rotation.
	title_rest_rotation = title.rotation_degrees

	# Rotate around the center of the title.
	update_title_pivot()

	title.resized.connect(update_title_pivot)

	# Start rocking the title.
	set_process(true)

	# Play the optional stamp animation.
	if iteration_stamp != null and animate_stamp:

		play_stamp_animation()


# ==========================================
# TITLE ROCKING
# ==========================================

func _process(delta: float) -> void:

	elapsed_time += delta

	# Smoothly rock back and forth.
	title.rotation_degrees = (
		title_rest_rotation
		+ sin(elapsed_time * rock_speed)
		* rock_amount
	)


func update_title_pivot() -> void:

	# Rotate around the center of the image.
	title.pivot_offset = title.size / 2.0


# ==========================================
# ITERATION STAMP ANIMATION
# ==========================================

func play_stamp_animation() -> void:

	if iteration_stamp == null:
		return

	# Center the animation around the stamp.
	iteration_stamp.pivot_offset = (
		iteration_stamp.size / 2.0
	)

	# Remember the scale assigned in the editor.
	var rest_scale: Vector2 = iteration_stamp.scale

	# Start larger than its normal size.
	iteration_stamp.scale = (
		rest_scale * stamp_start_scale
	)

	iteration_stamp.modulate.a = 0.0

	# Wait before revealing the stamp.
	await get_tree().create_timer(
		maxf(0.0, stamp_delay)
	).timeout

	# Create the stamping animation.
	var stamp_tween: Tween = create_tween()

	# Slam the stamp down to its normal size.
	stamp_tween.tween_property(
		iteration_stamp,
		"scale",
		rest_scale,
		stamp_duration
	).set_trans(
		Tween.TRANS_BACK
	).set_ease(
		Tween.EASE_OUT
	)

	# Reveal the stamp at the same time.
	stamp_tween.parallel().tween_property(
		iteration_stamp,
		"modulate:a",
		1.0,
		stamp_duration * 0.5
	)


# ==========================================
# PLAY AGAIN BUTTON
# ==========================================

func _on_play_again_pressed() -> void:

	if transitioning:
		return

	transitioning = true

	# Stop the victory fanfare if it
	# has not finished playing yet.
	SoundManager.stop_sfx("victory")

	# Play the shared button sound.
	SoundManager.play_sfx("button_click")

	print("Beginning the next design iteration...")

	# Reset lives and return to Empathy.
	LivesManager.retry_microgame()


# ==========================================
# QUIT BUTTON
# ==========================================

func _on_quit_pressed() -> void:

	SoundManager.stop_sfx("victory")

	SoundManager.quit_with_sound()
