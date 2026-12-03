
extends Node


# ==========================================
# MENU SOUND EFFECTS
# ==========================================

@export_group("Menu Sounds")

@export var button_click: AudioStream


# ==========================================
# GENERAL GAMEPLAY SOUND EFFECTS
# ==========================================

@export_group("General Gameplay Sounds")

@export var life_lost: AudioStream
@export var microgame_success: AudioStream


# ==========================================
# INDIVIDUAL MICROGAME SOUND EFFECTS
# ==========================================

@export_group("Microgame Sounds")

# Empathy
@export var typing: AudioStream

# Definition
@export var note_pickup: AudioStream

# Ideation
@export var sketch_draw: AudioStream

# Prototyping
@export var arrow_hit: AudioStream

# Testing
@export var hammer_swing: AudioStream
@export var bug_splat: AudioStream

# Assessment
@export var feedback_catch: AudioStream


# ==========================================
# FINAL RESULT SOUND EFFECTS
# ==========================================

@export_group("Result Sounds")

@export var game_over: AudioStream
@export var victory: AudioStream


# ==========================================
# AUDIO SETTINGS
# ==========================================

@export_group("Audio Settings")

# Name of the sound effects audio bus.
@export var audio_bus: StringName = &"SFX"

# Default volume of each sound effect.
@export_range(-40.0, 0.0, 0.5)
var default_volume_db: float = -12.0

# Maximum overlapping instances of a sound.
@export_range(1, 16, 1)
var max_overlapping_sounds: int = 6

# Prevent typing and drawing sounds from
# becoming overwhelming during rapid input.
@export var typing_cooldown: float = 0.035
@export var drawing_cooldown: float = 0.1


# ==========================================
# INTERNAL VARIABLES
# ==========================================

# Stores every AudioStreamPlayer.
var players: Dictionary = {}

# Stores the last time each sound was played.
var last_played: Dictionary = {}

# Prevent multiple quit requests.
var quitting: bool = false


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	# Keep the sound manager available
	# regardless of the current scene.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# --------------------------------------
	# MENU SOUNDS
	# --------------------------------------

	register_sound(
		"button_click",
		button_click
	)

	# --------------------------------------
	# GENERAL GAMEPLAY SOUNDS
	# --------------------------------------

	register_sound(
		"life_lost",
		life_lost
	)

	register_sound(
		"microgame_success",
		microgame_success
	)

	# --------------------------------------
	# MICROGAME SOUNDS
	# --------------------------------------

	register_sound(
		"typing",
		typing
	)

	register_sound(
		"note_pickup",
		note_pickup
	)

	register_sound(
		"sketch_draw",
		sketch_draw
	)

	register_sound(
		"arrow_hit",
		arrow_hit
	)

	register_sound(
		"hammer_swing",
		hammer_swing
	)

	register_sound(
		"bug_splat",
		bug_splat
	)

	register_sound(
		"feedback_catch",
		feedback_catch
	)

	# --------------------------------------
	# FINAL RESULT SOUNDS
	# --------------------------------------

	register_sound(
		"game_over",
		game_over
	)

	register_sound(
		"victory",
		victory
	)

	print(
		"Global sound manager loaded! Sounds: ",
		players.size()
	)


# ==========================================
# REGISTER A SOUND
# ==========================================

func register_sound(
	effect_name: String,
	audio_stream: AudioStream
) -> void:

	# Missing sounds will not crash the game.
	if audio_stream == null:

		push_warning(
			"No audio assigned for: "
			+ effect_name
		)

		return

	# Create a dedicated audio player.
	var player := AudioStreamPlayer.new()

	player.name = effect_name

	player.stream = audio_stream

	player.volume_db = default_volume_db

	player.max_polyphony = max_overlapping_sounds

	# Use the SFX bus if it exists.
	# Otherwise use the default Master bus.
	if AudioServer.get_bus_index(audio_bus) >= 0:

		player.bus = audio_bus

	else:

		player.bus = &"Master"

	# Add the player to the global manager.
	add_child(player)

	# Store it for later use.
	players[effect_name] = player


# ==========================================
# PLAY A SOUND EFFECT
# ==========================================

func play_sfx(effect_name: String) -> void:

	# Ignore sounds that have not been assigned.
	if not players.has(effect_name):
		return

	var player: AudioStreamPlayer = (
		players[effect_name]
	)

	# Get the current time in seconds.
	var current_time: float = (
		float(Time.get_ticks_msec()) / 1000.0
	)

	# Determine whether this sound
	# needs a playback cooldown.
	var cooldown: float = 0.0

	match effect_name:

		"typing":

			cooldown = typing_cooldown

		"sketch_draw":

			cooldown = drawing_cooldown

	# Check how recently the sound played.
	if last_played.has(effect_name):

		var previous_time: float = (
			last_played[effect_name]
		)

		if current_time - previous_time < cooldown:

			return

	# Remember when this sound was played.
	last_played[effect_name] = current_time

	# Play the sound.
	player.play()


# ==========================================
# STOP A SPECIFIC SOUND
# ==========================================

func stop_sfx(effect_name: String) -> void:

	if not players.has(effect_name):
		return

	var player: AudioStreamPlayer = (
		players[effect_name]
	)

	player.stop()


# ==========================================
# STOP ALL SOUND EFFECTS
# ==========================================

func stop_all_sfx() -> void:

	for player in players.values():

		player.stop()


# ==========================================
# ADJUST AN INDIVIDUAL SOUND'S VOLUME
# ==========================================

func set_sfx_volume(
	effect_name: String,
	volume_db: float
) -> void:

	if not players.has(effect_name):
		return

	var player: AudioStreamPlayer = (
		players[effect_name]
	)

	player.volume_db = volume_db


# ==========================================
# PLAY BUTTON SOUND BEFORE QUITTING
# ==========================================

func quit_with_sound() -> void:

	if quitting:
		return

	quitting = true

	# Play the shared button click sound.
	play_sfx("button_click")

	# Wait for the button sound to finish
	# before closing the game.
	if players.has("button_click"):

		var player: AudioStreamPlayer = (
			players["button_click"]
		)

		var sound_duration: float = (
			player.stream.get_length()
		)

		await get_tree().create_timer(
			maxf(0.05, sound_duration) + 0.05
		).timeout

	# Close the game.
	get_tree().quit()
