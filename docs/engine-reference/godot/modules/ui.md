# Godot UI — Quick Reference

Last verified: 2026-12-14 (`Control.focus_behavior_recursive` & `Control.mouse_behavior_recursive` verified via installed Godot 4.7.1 ClassDB); 2026-10-17 (4.7 changes); 2026-02-12 (rest) | Engine: Godot 4.7

## What Changed Since ~4.3 (LLM Cutoff)

### 4.7 Changes
- **`RichTextLabel` images**: `ImageUpdateMask.UPDATE_WIDTH_IN_PERCENT` renamed
  `UPDATE_WIDTH_UNIT`; `add_image()` / `update_image()` take `width_unit` /
  `height_unit` (`RichTextLabel.ImageUnit`) instead of `*_in_percent` booleans,
  and `width` / `height` are `float`
- **`Control.accessibility_live`** is typed `AccessibilityServer.AccessibilityLiveMode`
- **Stretch defaults for new projects**: `display/window/stretch/mode`
  `canvas_items`, `aspect` `expand` (existing projects keep theirs) (4.7 migration guide: https://docs.godotengine.org/en/stable/tutorials/migrating/upgrading_to_godot_4.7.html)
- **`Control.offset_transform_*`**: visual offset transforms that containers
  do not reset; **`PopupMenu`** can show a search bar (4.7 release notes: https://godotengine.org/releases/4.7/)

### 4.6 Changes
- **Dual-focus system**: Mouse/touch focus is now SEPARATE from keyboard/gamepad focus
  - Visual feedback differs by input method
  - Custom focus implementations may need updating
- **TabContainer**: Tab properties editable directly in Inspector
- **TileMapLayer scene tile rotation**: Scene tiles can be rotated like atlas tiles

### 4.5 Changes
- **FoldableContainer**: New accordion-style UI node for collapsible sections
- **Recursive Control behavior**: Disable mouse and/or keyboard focus for entire node hierarchies via two separate properties (verified on Godot 4.7.1 ClassDB):
  - `Control.focus_behavior_recursive` (`Control.FocusBehaviorRecursive`: `FOCUS_BEHAVIOR_INHERITED = 0`, `FOCUS_BEHAVIOR_DISABLED = 1`, `FOCUS_BEHAVIOR_ENABLED = 2`) — disables **keyboard/gamepad focus ONLY** (does **NOT** block mouse clicks)
  - `Control.mouse_behavior_recursive` (`Control.MouseBehaviorRecursive`: `MOUSE_BEHAVIOR_INHERITED = 0`, `MOUSE_BEHAVIOR_DISABLED = 1`, `MOUSE_BEHAVIOR_ENABLED = 2`) — disables mouse input recursively across the subtree (**caveat:** setting `MOUSE_BEHAVIOR_DISABLED` on a container root disables `get_viewport().gui_get_hovered_control()` for all descendants and suppresses child hover tooltips)
- **Screen reader support**: Control nodes work with AccessKit
- **Live translation preview**: Test different locales in-editor
- **`RichTextLabel.push_meta`**: Added optional `tooltip` parameter (from 4.4)

### 4.4 Changes
- **`GraphEdit.connect_node`**: Added optional `keep_alive` parameter

## Current API Patterns

### Theme and Style (4.6)
```gdscript
# Editor uses new "Modern" theme by default
# For game UI, use custom themes as before:
var theme := Theme.new()
theme.set_color(&"font_color", &"Label", Color.WHITE)
theme.set_font_size(&"font_size", &"Label", 24)
```

### Focus Management (4.6 — CHANGED)
```gdscript
# Keyboard/gamepad focus (grab_focus still works)
func _ready() -> void:
    %StartButton.grab_focus()

# IMPORTANT: In 4.6, mouse hover is separate from keyboard focus
# Both can be active simultaneously on different controls
# Test your UI with BOTH mouse and keyboard/gamepad

# Focus neighbors (unchanged)
%Button1.focus_neighbor_bottom = %Button2.get_path()
%Button1.focus_neighbor_right = %Button3.get_path()
```

### FoldableContainer (4.5 — NEW)
```gdscript
# Accordion-style collapsible container
# Add as parent of content you want to make collapsible
# Children show/hide when header is clicked
# Configure via editor properties or code
```

### Recursive Disable (4.5 — NEW, verified on Godot 4.7.1 ClassDB)
```gdscript
# Two separate recursive properties on Control (introduced in Godot 4.5):
#   Control.focus_behavior_recursive : Control.FocusBehaviorRecursive
#     - Control.FOCUS_BEHAVIOR_INHERITED = 0
#     - Control.FOCUS_BEHAVIOR_DISABLED  = 1
#     - Control.FOCUS_BEHAVIOR_ENABLED   = 2
#   Control.mouse_behavior_recursive : Control.MouseBehaviorRecursive
#     - Control.MOUSE_BEHAVIOR_INHERITED = 0
#     - Control.MOUSE_BEHAVIOR_DISABLED  = 1
#     - Control.MOUSE_BEHAVIOR_ENABLED   = 2
#
# CRITICAL:
# 1. focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED disables keyboard focus ONLY
#    and does NOT block mouse clicks.
# 2. Setting mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED on a container
#    root disables get_viewport().gui_get_hovered_control() for the entire subtree and
#    suppresses all child hover tooltips.
#
# For disabled buttons that must keep hover tooltips and keyboard focus live (Art Bible §7.12),
# do NOT set mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED on the container root; use
# per-button BaseButton.disabled = true + handler busy guards + TooltipLayer.set_tip() instead:
%CommitButton.disabled = true

# Reserve mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED strictly for non-tooltip
# subtrees where suppressing pointer hit-testing and hover tooltips is intentionally desired:
%NonTooltipOverlay.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
%NonTooltipOverlay.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
```

### Localization-Ready UI (best practice)
```gdscript
# Use tr() for all visible strings
label.text = tr("MENU_START_GAME")

# Use auto-wrap for labels (text length varies by language)
label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

# Test with live translation preview in editor (4.5+)
```

## Common Mistakes
- Assuming `grab_focus()` affects mouse focus (keyboard/gamepad only in 4.6)
- Assuming `Control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED` blocks mouse clicks (it blocks keyboard/gamepad focus ONLY), or setting `Control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED` on a container root whose disabled children need hover tooltips (it disables `get_viewport().gui_get_hovered_control()` and suppresses child hover tooltips — use per-button `BaseButton.disabled = true` + handler busy guard + `TooltipLayer.set_tip()` per Art Bible §7.12 instead, reserving `mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` strictly for non-tooltip subtrees)
- Not testing UI with both mouse and gamepad after upgrading to 4.6
- Hardcoding strings instead of using `tr()` for localization
- Not using `FoldableContainer` for collapsible UI (new in 4.5, cleaner than custom)
