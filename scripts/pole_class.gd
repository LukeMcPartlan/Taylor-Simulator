extends CanvasLayer
## "POLE CLASS" cutscene — PLACEHOLDER.
## Luke: replace this scene's contents with your animation. Keep the
## `finished` signal: the Kia waits on it, then teleports Taylor home.
## (Any key press, or 5 seconds, ends the placeholder.)

signal finished

const AUTO_FINISH_SECONDS := 5.0

var _done := false
var _elapsed := 0.0


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed >= AUTO_FINISH_SECONDS:
		_finish()


func _input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventKey and (event as InputEventKey).pressed:
		_finish()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()
