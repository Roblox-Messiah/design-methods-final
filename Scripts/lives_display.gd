
extends HBoxContainer


# ==========================================
# LIFE ICONS
# ==========================================

# Automatically stores all life icon nodes.
var life_icons: Array[TextureRect] = []


# Opacity of a lost life.
# 0.0 = completely invisible.
# 0.2 = faded out.
@export_range(0.0, 1.0)
var lost_life_opacity: float = 0.0


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	# Prevent the container from blocking input.
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Find all TextureRect children automatically.
	for child in get_children():

		if child is TextureRect:

			life_icons.append(child)

			child.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Debugging message.
	print("Life icons found: ", life_icons.size())

	# Warn if the scene is set up incorrectly.
	if life_icons.size() != LivesManager.MAX_LIVES:

		push_warning(
			"Expected 3 life icons, but found "
			+ str(life_icons.size())
		)

	# Listen for changes to the player's lives.
	LivesManager.lives_changed.connect(update_lives)

	# Display the current number of lives.
	update_lives(LivesManager.lives)


# ==========================================
# UPDATE LIFE ICONS
# ==========================================

func update_lives(amount: int) -> void:

	for i in range(life_icons.size()):

		if i < amount:

			# Active life.
			life_icons[i].modulate.a = 1.0

		else:

			# Lost life.
			life_icons[i].modulate.a = lost_life_opacity
