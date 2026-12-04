class_name BackgroundCall
extends RefCounted
## Runs one Callable on a worker thread so the UI keeps drawing (`.claude/rules/ui-code.md`: the UI never blocks the
## game thread). While it runs, the caller must not touch whatever the Callable uses: the HUD turns inert instead
## (design/ux/hud.md, The turn: "While a season resolves").
##
## Usage:
## [codeblock]
## var job := BackgroundCall.new()
## job.start(func(): return session.run(session.cultivate.bind(1)))
## # each frame: if job.is_done(): var result = job.finish()
## [/codeblock]

var _thread: Thread = null
var _result: Variant = null
var _done: bool = false
var _mutex := Mutex.new()
var _thread_starter: Callable = Callable()   # optional test hook: func(thread: Thread, work: Callable) -> Error


## Starts [param work] on a new thread. Returns false when a call is already running or thread start fails.
func start(work: Callable) -> bool:
	if _thread != null:
		return false
	_done = false
	_result = null
	_thread = Thread.new()
	var err: Error = _thread_starter.call(_thread, _run.bind(work)) if _thread_starter.is_valid() else _thread.start(_run.bind(work))
	if err != OK:
		_thread = null
		_done = false
		push_error("BackgroundCall: Thread.start failed (%d)" % err)
		return false
	return true


## True while a call is running and not yet collected with [method finish].
func is_running() -> bool:
	return _thread != null


## True once the running call has returned (collect it with [method finish]).
func is_done() -> bool:
	_mutex.lock()
	var d: bool = _done
	_mutex.unlock()
	return d and _thread != null


## Waits for the call to end, joins its thread, releases the stored result and returns it.
func finish() -> Variant:
	if _thread == null:
		return null
	_thread.wait_to_finish()
	_thread = null
	_mutex.lock()
	var out: Variant = _result
	_result = null
	_done = false
	_mutex.unlock()
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _thread != null:
			_thread.wait_to_finish()
			_thread = null
		_result = null


func _run(work: Callable) -> void:
	var r: Variant = work.call()
	_mutex.lock()
	_result = r
	_done = true
	_mutex.unlock()
