
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var title: TextureRect = $Title

@onready var start_btn: TextureButton = $StartBtn
@onready var quit_btn: TextureButton = $QuitBtn


# ==========================================
# SCENE SETTINGS
# ==========================================

@export var game_scene: PackedScene


# ==========================================
# TITLE ANIMATION
# ==========================================

@export_group("Title Animation")

@export var rock_amount: float = 3.0
@export var rock_speed: float = 1.5

var elapsed_time: float = 0.0


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	# Prevent decorative images from
	# blocking mouse input.
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Center the title's rotation point.
	update_title_pivot()

	title.resized.connect(update_title_pivot)

	# Configure the buttons without changing
	# their size, position, or texture scaling.
	setup_button(start_btn)
	setup_button(quit_btn)

	# Connect button signals.
	if not start_btn.pressed.is_connected(_on_start_pressed):
		start_btn.pressed.connect(_on_start_pressed)

	if not quit_btn.pressed.is_connected(_on_quit_pressed):
		quit_btn.pressed.connect(_on_quit_pressed)

	print("Main menu loaded!")


# ==========================================
# BUTTON SETUP
# ==========================================

func setup_button(button: TextureButton) -> void:

	# Only use normal and pressed textures.
	button.texture_hover = null
	button.texture_focused = null

	# Enable button interaction.
	button.disabled = false
	button.toggle_mode = false

	button.mouse_filter = Control.MOUSE_FILTER_STOP

	# Allow CursorManager to handle the cursor.
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW

	# IMPORTANT:
	# Do not change the button's size, scale,
	# position, stretch mode, or texture sizing.
	# These are controlled through the Inspector.


# ==========================================
# TITLE ROCKING ANIMATION
# ==========================================

func _process(delta: float) -> void:

	elapsed_time += delta

	title.rotation_degrees = sin(
		elapsed_time * rock_speed
	) * rock_amount


func update_title_pivot() -> void:

	# Rotate around the center of the title.
	title.pivot_offset = title.size / 2.0


# ==========================================
# START BUTTON
# ==========================================


func _on_start_pressed() -> void:

	if game_scene == null:
		push_warning("No game scene assigned!")
		return

	SoundManager.play_sfx("button_click")
	# Starting a new game restores all lives.
	LivesManager.reset_lives()

	# Load the introduction scene.
	get_tree().change_scene_to_packed(game_scene)



# ==========================================
# QUIT BUTTON
# ==========================================

func _on_quit_pressed() -> void:

	SoundManager.quit_with_sound()
