extends RefCounted
## The share of a frame that goes to work which may wait: ground that is made again,
## plants on it, small pictures. All who have such work share the one budget, so that many
## of them together still leave the picture smooth.
##
##   await Beurt.room(get_tree())
##   var began := Time.get_ticks_usec()
##   ...one piece of the work...
##   Beurt.took(began)

## Microseconds of each frame.
const SHARE := 5000

static var _frame := -1
static var _spent := 0


## Comes back in the first frame that has time left.
static func room(tree: SceneTree) -> void:
	while _frame == Engine.get_process_frames() and _spent >= SHARE:
		await tree.process_frame


## So much went to it, since `began`.
static func took(began: int) -> void:
	if _frame != Engine.get_process_frames():
		_frame = Engine.get_process_frames()
		_spent = 0
	_spent += Time.get_ticks_usec() - began
