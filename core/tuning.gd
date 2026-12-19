extends Node
## Tuning data. Each module gets a Section backed by the `tuning.json` in its
## folder, with the ruleset's settings laid on top. Files are re-read when they
## change on disk, so numbers can be tuned while the game runs.

const POLL_SECONDS := 0.5

signal changed(section_name: String)


class Section extends RefCounted:
	var section_name: String = ""
	var path: String = ""
	var modified: int = 0
	var values: Dictionary = {}
	var overrides: Dictionary = {}

	func value(key: String, fallback: Variant = null) -> Variant:
		if overrides.has(key):
			return overrides[key]
		return values.get(key, fallback)

	func num(key: String, fallback: float) -> float:
		var found: Variant = value(key, fallback)
		if found is float or found is int:
			return float(found)
		return fallback

	func flag(key: String, fallback: bool) -> bool:
		var found: Variant = value(key, fallback)
		if found is bool:
			return found
		return fallback


var _sections: Dictionary = {}  # String -> Section
var _poll := 0.0


func section(section_name: String, path: String, overrides: Dictionary = {}) -> Section:
	var created := Section.new()
	created.section_name = section_name
	created.path = path
	created.overrides = overrides
	_read(created)
	_sections[section_name] = created
	return created


func clear() -> void:
	_sections.clear()


func _process(delta: float) -> void:
	_poll += delta
	if _poll < POLL_SECONDS:
		return
	_poll = 0.0
	for key: String in _sections:
		var entry: Section = _sections[key]
		if entry.path == "" or not FileAccess.file_exists(entry.path):
			continue
		if FileAccess.get_modified_time(entry.path) != entry.modified:
			_read(entry)
			print("[tuning] reloaded ", entry.path)
			changed.emit(entry.section_name)


func _read(entry: Section) -> void:
	if entry.path == "" or not FileAccess.file_exists(entry.path):
		return
	entry.modified = FileAccess.get_modified_time(entry.path)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(entry.path))
	if parsed is Dictionary:
		entry.values = parsed
	else:
		push_error("[tuning] %s is not a JSON object" % entry.path)
