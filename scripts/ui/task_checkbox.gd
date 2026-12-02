extends Control
## TaskCheckbox — the HUD task-list checkbox, drawn with lines instead of a
## font glyph. The HUD used to show ☐ / ✓ / 🔧 as Label text; those glyphs
## don't exist in the web build's fonts (no system-font fallback in the
## browser), so they rendered blank on itch.io. Drawn shapes render the
## same on desktop and web.
##
## States: OPEN (empty white box), DONE (green box, white check),
## DELEGATED (orange box, orange "L" for Luke).

enum State { OPEN, DONE, DELEGATED }

var state: int = State.OPEN:
	set(v):
		state = v
		queue_redraw()


func _ready() -> void:
	custom_minimum_size = Vector2(20, 20)


func _draw() -> void:
	var box := Rect2(Vector2(2, 2), Vector2(16, 16))
	match state:
		State.OPEN:
			draw_rect(box, Color.WHITE, false, 2.0)
		State.DONE:
			draw_rect(box, Color(0.45, 1.0, 0.55), true)
			# White check mark, two strokes.
			draw_line(Vector2(5, 10), Vector2(9, 14), Color.WHITE, 2.5)
			draw_line(Vector2(9, 14), Vector2(16, 5), Color.WHITE, 2.5)
		State.DELEGATED:
			draw_rect(box, Color(1.0, 0.8, 0.4), false, 2.0)
			# Orange "L" for Luke, two strokes.
			draw_line(Vector2(8, 5), Vector2(8, 15), Color(1.0, 0.8, 0.4), 2.5)
			draw_line(Vector2(8, 15), Vector2(14, 15), Color(1.0, 0.8, 0.4), 2.5)
