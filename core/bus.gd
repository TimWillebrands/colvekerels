extends RefCounted
## Local publish/subscribe between modules on one peer.
## An event is a name plus a Dictionary. Nothing here crosses the network.

var _subscribers: Dictionary = {}  # StringName -> Array[Callable]


func on(event: StringName, handler: Callable) -> void:
	if not _subscribers.has(event):
		_subscribers[event] = []
	_subscribers[event].append(handler)


func off(event: StringName, handler: Callable) -> void:
	if _subscribers.has(event):
		_subscribers[event].erase(handler)


func emit(event: StringName, data: Dictionary = {}) -> void:
	if not _subscribers.has(event):
		return
	var handlers: Array = _subscribers[event]
	for handler: Callable in handlers.duplicate():
		if handler.is_valid():
			handler.call(data)
		else:
			handlers.erase(handler)


func clear() -> void:
	_subscribers.clear()
