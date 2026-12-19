class_name ButtonPressFeedback
extends Node
## Pointer press feedback for every button in the tree (production/qa/reports/ui-motion-review-2026-12-19.md, missed
## opportunity A): a mouse press shrinks the button to [constant UiMotion.PRESS_SCALE] in [constant UiMotion.PRESS_SEC]
## and the release springs it back in [constant UiMotion.RELEASE_SEC], both with [method UiMotion.ease_out].
##
## Uses the Godot 4.7 container-safe [member Control.offset_transform_scale] (containers reset [member Control.scale]).
## Keyboard and gamepad activations never animate (they repeat too often), reduced motion turns it off, and a button
## with meta [code]no_press_motion[/code] opts out. A button whose offset transform is in use by its own hover lift
## keeps it: the release only turns the offset transform off when nothing else moved it.

## Meta a button sets to opt out.
const META_OPT_OUT := &"no_press_motion"
const _META_WIRED := &"_press_motion_wired"
const _META_TWEEN := &"_press_motion_tween"

## Returns true when press motion should be skipped right now (wire it to the player's reduced-motion setting).
var reduced_motion_probe: Callable = func() -> bool: return false
## Returns true when the current press came from a pointer (tests replace it).
var pointer_probe: Callable = func() -> bool: return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

var _tree: SceneTree = null


func _enter_tree() -> void:
	_tree = get_tree()
	if not _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.connect(_on_node_added)
	wire_subtree(_tree.root)


func _exit_tree() -> void:
	if _tree != null and _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.disconnect(_on_node_added)
	_tree = null


## Wires every button under [param root] (and [param root] itself).
func wire_subtree(root: Node) -> void:
	if root == null:
		return
	wire(root)
	for child in root.get_children():
		wire_subtree(child)


## Wires one node when it is a button that has not opted out; returns true when it is wired after the call.
func wire(node: Node) -> bool:
	if not (node is BaseButton):
		return false
	var b := node as BaseButton
	if b.has_meta(META_OPT_OUT):
		return false
	if b.has_meta(_META_WIRED):
		return true
	b.set_meta(_META_WIRED, true)
	b.button_down.connect(_on_down.bind(b))
	b.button_up.connect(_on_up.bind(b))
	return true


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		wire(node)


func _on_down(b: BaseButton) -> void:
	if not is_instance_valid(b) or b.disabled:
		return
	if bool(reduced_motion_probe.call()) or not bool(pointer_probe.call()):
		return
	_animate(b, UiMotion.PRESS_SCALE, UiMotion.PRESS_SEC)


func _on_up(b: BaseButton) -> void:
	if not is_instance_valid(b) or not b.offset_transform_enabled:
		return
	if is_equal_approx(b.offset_transform_scale.x, 1.0) and not b.has_meta(_META_TWEEN):
		return
	if bool(reduced_motion_probe.call()):
		_finish(b)
		return
	_animate(b, 1.0, UiMotion.RELEASE_SEC)


func _animate(b: BaseButton, to_scale: float, dur: float) -> void:
	_kill(b)
	if not b.is_inside_tree():
		return
	b.offset_transform_enabled = true
	b.offset_transform_visual_only = true   # hit testing keeps the full rect: an edge press never slips off
	b.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var tw: Tween = b.create_tween()
	b.set_meta(_META_TWEEN, tw)
	tw.tween_property(b, "offset_transform_scale", Vector2.ONE * to_scale, dur).set_custom_interpolator(UiMotion.ease_out)
	if to_scale >= 1.0:
		tw.tween_callback(_finish.bind(b))


func _kill(b: BaseButton) -> void:
	if b.has_meta(_META_TWEEN):
		var tw: Variant = b.get_meta(_META_TWEEN)
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
		b.remove_meta(_META_TWEEN)


func _finish(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	_kill(b)
	b.offset_transform_scale = Vector2.ONE
	# Leave the offset transform on when the button's own hover lift (position / rotation) is using it.
	if b.offset_transform_position == Vector2.ZERO and is_zero_approx(b.offset_transform_rotation):
		b.offset_transform_enabled = false
