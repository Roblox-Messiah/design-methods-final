
extends Node


# ==========================================
# CURSOR TEXTURES
# ==========================================

@export var cursor_neutral: Texture2D
@export var cursor_hover: Texture2D
@export var cursor_click: Texture2D


# ==========================================
# CURSOR HOTSPOTS
# ==========================================

@export var neutral_hotspot: Vector2 = Vector2.ZERO
@export var hover_hotspot: Vector2 = Vector2.ZERO
@export var click_hotspot: Vector2 = Vector2.ZERO


# ==========================================
# CURSOR STATES
# ==========================================

enum CursorState {
	NEUTRAL,
	HOVER,
	CLICK
}

var current_state: int = -1


# ==========================================
# CURSOR OVERRIDE
# ==========================================

# When enabled, the normal cursor state
# system is temporarily disabled.
var cursor_override_active: bool = false


# ==========================================
# INITIAL SETUP
# ==========================================

func _ready() -> void:

	process_mode = Node.PROCESS_MODE_ALWAYS

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	Input.set_default_cursor_shape(
		Input.CURSOR_ARROW
	)

	change_cursor(CursorState.NEUTRAL)

	print("Global cursor manager loaded!")


# ==========================================
# UPDATE CURSOR
# ==========================================

func _process(_delta: float) -> void:

	# Do not change the cursor while
	# a microgame has overridden it.
	if cursor_override_active:
		return

	# Normal three-state cursor behavior.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):

		change_cursor(CursorState.CLICK)

	elif is_hovering_interactive_object():

		change_cursor(CursorState.HOVER)

	else:

		change_cursor(CursorState.NEUTRAL)


# ==========================================
# DETECT INTERACTIVE OBJECTS
# ==========================================

func is_hovering_interactive_object() -> bool:

	var hovered: Node = (
		get_viewport().gui_get_hovered_control()
	)

	while hovered != null:

		if hovered is BaseButton:

			if not hovered.disabled:
				return true

		if hovered.is_in_group("cursor_hover"):
			return true

		hovered = hovered.get_parent()

	return false


# ==========================================
# NORMAL CURSOR STATES
# ==========================================

func change_cursor(new_state: int) -> void:

	if cursor_override_active:
		return

	if current_state == new_state:
		return

	current_state = new_state

	var texture: Texture2D = cursor_neutral
	var hotspot: Vector2 = neutral_hotspot

	match new_state:

		CursorState.HOVER:

			if cursor_hover != null:

				texture = cursor_hover
				hotspot = hover_hotspot

		CursorState.CLICK:

			if cursor_click != null:

				texture = cursor_click
				hotspot = click_hotspot

	apply_cursor(texture, hotspot)


# ==========================================
# APPLY CURSOR TEXTURE
# ==========================================

func apply_cursor(
	texture: Texture2D,
	hotspot: Vector2
) -> void:

	Input.set_custom_mouse_cursor(
		texture,
		Input.CURSOR_ARROW,
		hotspot
	)

	Input.set_custom_mouse_cursor(
		texture,
		Input.CURSOR_POINTING_HAND,
		hotspot
	)


# ==========================================
# ENABLE CUSTOM OVERRIDE
# ==========================================

func set_cursor_override(
	texture: Texture2D,
	hotspot: Vector2 = Vector2.ZERO
) -> void:

	# Keep the normal cursor if no
	# override texture has been assigned.
	if texture == null:

		push_warning("Cursor override texture is missing!")
		return

	# Disable the normal state system.
	cursor_override_active = true

	# Replace the cursor with a single texture.
	apply_cursor(texture, hotspot)

	print("Custom cursor override enabled!")


# ==========================================
# DISABLE CUSTOM OVERRIDE
# ==========================================

func clear_cursor_override() -> void:

	# Restore the normal cursor system.
	cursor_override_active = false

	# Force the cursor texture to refresh.
	current_state = -1

	change_cursor(CursorState.NEUTRAL)

	print("Normal cursor restored!")
