extends Control
## The session menu: play alone, open a session, or join one.
## The layout is menu.tscn; this script only wires the buttons.

signal solo_requested
signal host_requested
signal join_requested(address: String)

@onready var _status: Label = %Status
@onready var _address: LineEdit = %Adres


func _ready() -> void:
	(%Solo as Button).pressed.connect(func() -> void: solo_requested.emit())
	(%Host as Button).pressed.connect(func() -> void: host_requested.emit())
	(%Join as Button).pressed.connect(_request_join)
	_address.text_submitted.connect(func(_text: String) -> void: _request_join())


func set_status(text: String) -> void:
	_status.text = text


func _request_join() -> void:
	join_requested.emit(_address.text.strip_edges())
