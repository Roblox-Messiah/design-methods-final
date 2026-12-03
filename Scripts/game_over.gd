
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var title: TextureRect = $Title
@onready var retry_btn: TextureButton = $RetryBtn
@onready var quit_btn: TextureButton = $QuitBtn


# ==========================================
# TITLE ANIMATION SETTINGS
# ==========================================

@export var rock_amount: float = 3.0
@export var rock_speed: float = 1.5

var elapsed_time: float = 0.0
var transitioning: bool = false


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	SoundManager.play_sfx("game_over")
	
	# Prevent decorative images from
	# blocking button interaction.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Connect the button signals.
	if not retry_btn.pressed.is_connected(_on_retry_pressed):
		retry_btn.pressed.connect(_on_retry_pressed)

	if not quit_btn.pressed.is_connected(_on_quit_pressed):
		quit_btn.pressed.connect(_on_quit_pressed)

	# Wait until Godot has initialized the layout.
	await get_tree().process_frame

	# Center the title's rotation point.
	update_title_pivot()

	title.resized.connect(update_title_pivot)

	# Begin the title animation.
	set_process(true)

	print("Game Over screen loaded!")


# ==========================================
# TITLE ANIMATION
# ==========================================

func _process(delta: float) -> void:

	elapsed_time += delta

	title.rotation_degrees = sin(
		elapsed_time * rock_speed
	) * rock_amount


func update_title_pivot() -> void:

	# Center the pivot without changing
	# the size or position of the title.
	title.pivot_offset = title.size / 2.0


# ==========================================
# RETRY BUTTON
# ==========================================

func _on_retry_pressed() -> void:

	if transitioning:
		return

	transitioning = true

	# Stop the failure jingle if it is
	# still playing when Retry is clicked.
	SoundManager.stop_sfx("game_over")

	# Play the button sound.
	SoundManager.play_sfx("button_click")

	# Restore lives and restart Empathy.
	LivesManager.retry_microgame()


# ==========================================
# QUIT BUTTON
# ==========================================

func _on_quit_pressed() -> void:

	SoundManager.stop_sfx("game_over")

	SoundManager.quit_with_sound()
