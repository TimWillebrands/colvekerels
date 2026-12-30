extends Logger
## The errors and warnings of the game's scripts since a match began, for an agent that
## asks what it broke. It hears them from any thread, and says nothing itself.

const MOST := 20
const LONGEST := 300

var _found: Array[Dictionary] = []
var _more := 0
var _lock := Mutex.new()


func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, sort: int, traces: Array[ScriptBacktrace]) -> void:
	var at := "%s:%d" % [file, line] if file.begins_with("res://") else ""
	for trace in traces:
		if at == "" and trace.get_frame_count() > 0:
			at = "%s:%d" % [trace.get_frame_file(0), trace.get_frame_line(0)]
	if at == "":
		return   # of the engine itself, not of a script
	var what := (rationale if rationale != "" else code).left(LONGEST)
	_lock.lock()
	var known := false
	for one in _found:
		if one["at"] == at and one["what"] == what:
			one["times"] += 1
			known = true
	if not known and _found.size() < MOST:
		_found.append({"what": what, "at": at, "times": 1, "warning": sort == ERROR_TYPE_WARNING})
	elif not known:
		_more += 1
	_lock.unlock()


func found() -> Array[Dictionary]:
	_lock.lock()
	var copy := _found.duplicate(true)
	_lock.unlock()
	return copy


## How many others there were.
func more() -> int:
	return _more
