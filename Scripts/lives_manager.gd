
extends Node


# ==========================================
# SIGNALS
# ==========================================

signal lives_changed(amount: int)


# ==========================================
# SETTINGS
# ==========================================

# Maximum number of lives.
const MAX_LIVES: int = 3

# The first microgame of the entire game.
const FIRST_MICROGAME_PATH: String = (
	"res://Scenes/empathy.tscn"
)


# ==========================================
# INTERNAL VARIABLES
# ==========================================

# Current number of lives.
var lives: int = MAX_LIVES


# ==========================================
# RESET LIVES
# ==========================================

func reset_lives() -> void:

	# Restore all three lives.
	lives = MAX_LIVES

	# Update the life icons.
	lives_changed.emit(lives)

	print("Lives restored: ", lives)


# ==========================================
# LOSE A LIFE
# ==========================================


func lose_life(_failed_scene_path: String) -> int:

	# Remember how many lives the player had.
	var previous_lives: int = lives

	# Subtract one life.
	lives = maxi(0, lives - 1)

	# Play the sound if a life was actually lost.
	if lives < previous_lives:

		SoundManager.play_sfx("life_lost")

	# Update the life icons.
	lives_changed.emit(lives)

	print("Lives remaining: ", lives)

	return lives



# ==========================================
# CHECK GAME OVER
# ==========================================

func is_game_over() -> bool:

	return lives <= 0


# ==========================================
# RETRY THE ENTIRE GAME
# ==========================================

func retry_microgame() -> void:

	# Restore all three lives.
	reset_lives()

	print("Restarting from the first microgame...")

	# Always return to Empathy,
	# regardless of which microgame was failed.
	var result = get_tree().change_scene_to_file(
		FIRST_MICROGAME_PATH
	)

	if result != OK:

		push_error(
			"Could not load the first microgame."
		)
