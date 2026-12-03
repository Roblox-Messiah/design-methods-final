
extends Control


# ==========================================
# NODE REFERENCES
# ==========================================

@onready var background: TextureRect = $Background
@onready var heading: Label = $Heading
@onready var story_text: Label = $StoryText
@onready var continue_text: Label = $ContinueText


# ==========================================
# SETTINGS
# ==========================================

@export var next_scene: PackedScene

@export var pulse_speed: float = 3.0

@export_range(0.0, 1.0)
var minimum_alpha: float = 0.35

var elapsed_time: float = 0.0
var transitioning: bool = false
var click_started: bool = false


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_text.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Allow CursorManager to detect the label.
	continue_text.mouse_filter = Control.MOUSE_FILTER_PASS

	continue_text.add_to_group("cursor_hover")


# ==========================================
# PULSING TEXT
# ==========================================

func _process(delta: float) -> void:

	elapsed_time += delta

	var wave: float = (
		sin(elapsed_time * pulse_speed) + 1.0
	) / 2.0

	continue_text.modulate.a = lerpf(
		minimum_alpha,
		1.0,
		wave
	)


# ==========================================
# CLICK TO CONTINUE
# ==========================================

func _input(event: InputEvent) -> void:

	if transitioning:
		return

	if event is InputEventMouseButton:

		if event.button_index == MOUSE_BUTTON_LEFT:

			if event.pressed:

				click_started = true

			elif click_started:

				click_started = false

				get_viewport().set_input_as_handled()

				continue_game()


func continue_game() -> void:

	if next_scene == null:
		push_warning("No next scene assigned!")
		return

	transitioning = true

	SoundManager.play_sfx("button_click")
	var result = get_tree().change_scene_to_packed(next_scene)

	if result != OK:
		transitioning = false
		push_error("Could not load the next scene.")
