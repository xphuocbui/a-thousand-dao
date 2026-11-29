# Godot 4.7.1 Empirical API Verification Probes

- **Date:** 2026-11-29
- **Role:** Godot 4.7.1 API Verification Specialist (Wave 0 Lane 0B)
- **Engine Binary:** `C:/Godot/Godot_v4.7.1-stable_win64_console.exe`
- **Engine Version (`--version`):** `4.7.1.stable.official.a13da4feb`
- **Engine Version (`Engine.get_version_info()`):** `{ "major": 4, "minor": 7, "patch": 1, "hex": 263937, "status": "stable", "build": "official", "hash": "a13da4feb8d8aefc283c3763d33a2f170a18d541", "timestamp": 0, "string": "4.7.1-stable (official)" }`
- **ADRs Covered:** ADR-0005, ADR-0006, ADR-0010, ADR-0012
- **Execution Command:**
  ```powershell
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  & "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s res://.scratch/probe_471.gd
  ```
- **Cleanup Status:** All temporary files in `.scratch/` (`probe_471.gd`, `test_vi.po`, `test_vi.mo`, `test_en.po`, `ext_probe.tres`, `probe_*.bin`) and the `.scratch/` directory itself were removed after verification (`Test-Path .scratch` -> `False`).

---

## Summary Table

| # | Area / Target ADR | Verdict | Key Empirical Takeaway on Godot 4.7.1 |
|---|---|---|---|
| 1 | `Dictionary`/`Array` `duplicate(true)` vs `duplicate_deep()` (ADR-0006) | **VERIFIED** | `duplicate_deep(deep_subresources_mode := 1)` **exists** on `Dictionary`, `Array`, and `Resource`. `duplicate(true)` cleanly deep-copies 3-level nested `{a: [{b: 1, c: {d: [10, 20]}}]}` without mutating source while keeping `Resource` refs shared. `duplicate_deep()` also duplicates `Resource` elements (both built-in and external `.tres`) unless `Resource.DEEP_DUPLICATE_NONE (0)` is passed. |
| 2 | `Dictionary`/`Array` `make_read_only()` & `store_var`/`get_var` (ADR-0012) | **VERIFIED** | `make_read_only()` is **shallow** (top-level only; nested dicts/arrays stay mutable). Top-level `dict[k] = v` / `arr[i] = v` on a read-only container aborts the GDScript function with `SCRIPT ERROR: Invalid assignment on read-only value`. Recursively frozen dicts serialize via `store_var()` (`true`) and deserialize via `get_var()` (default `allow_objects = false`) as **mutable** (`is_read_only() == false` at all depths), as do `duplicate(true)` / `duplicate_deep()`. |
| 3 | `FileAccess.store_var()` return type & `get_var(false)` with `RefCounted` (ADR-0012) | **VERIFIED — GOTCHA** | `store_var(value: Variant, full_objects: bool = false) -> bool` returns `true` (`TYPE_BOOL`). **Critical gotcha:** `store_var(rc, false)` **succeeds** on a `RefCounted` (encoding its instance ID) and `get_var(false)` **succeeds with no error**, returning an `EncodedObjectAsID` object — NOT `null` or error! `get_var(false)` only rejects objects with `ERR_UNAUTHORIZED` when serialized with `store_var(v, true)`. |
| 4 | AccessKit `AccessibilityServer`, `Control` props & `DisplayServer` helpers (ADR-0005 / ADR-0010) | **VERIFIED — GOTCHAS** | `AccessibilityServer` singleton exists with `AccessibilityLiveMode` (`LIVE_OFF=0`, `LIVE_POLITE=1`, `LIVE_ASSERTIVE=2`). `Control.accessibility_name`, `accessibility_description`, `accessibility_live` (typed `AccessibilityServer.AccessibilityLiveMode`) work cleanly in headless mode. **Gotchas:** (1) `DisplayServer.accessibility_should_increase_contrast()` (and reduce-animation/transparency/screen-reader) return **tri-state `int`** (`-1` = unsupported/headless), NOT `bool`; (2) `DisplayServer.ime_get_text()` logs an `ERROR` if `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` is `false`. |
| 5 | `TranslationServer`, `TranslationDomain`, `.po` / `.mo` runtime loading (ADR-0010) | **VERIFIED — GOTCHA** | `TranslationPO` does **not** exist; both raw `.po` and `.mo` load directly via `ResourceLoader.load()` **without editor `.import` files** (from both `res://` and OS paths) as `Translation` objects with full UTF-8 Vietnamese diacritics, `msgctxt`, `msgid_plural`, and `Plural-Forms`. `TranslationDomain` isolates cleanly. **Critical gotcha:** `OptimizedTranslation.generate()` returns `bool` (`true`), **but drops all `msgctxt` contextual messages** with warnings. |

---

## Probe 1: `Dictionary`/`Array` `duplicate(true)` vs `duplicate_deep()`

### Verified Signatures & Enums (`ClassDB` + GDScript Compiler Check)
```text
Resource.duplicate(deep: bool = false) -> Resource
Resource.duplicate_deep(deep_subresources_mode: Resource.DeepDuplicateMode = 1) -> Resource
enum Resource.DeepDuplicateMode:
  DEEP_DUPLICATE_NONE     = 0
  DEEP_DUPLICATE_INTERNAL = 1
  DEEP_DUPLICATE_ALL      = 2

Dictionary.duplicate(deep: bool = false) -> Dictionary
Dictionary.duplicate_deep(deep_subresources_mode: int = 1) -> Dictionary
Array.duplicate(deep: bool = false) -> Array
Array.duplicate_deep(deep_subresources_mode: int = 1) -> Array
```
- Calling `d.duplicate_deep(1, 2)` or `a.duplicate_deep(1, 2)` fails GDScript compilation with:
  `SCRIPT ERROR: Parse Error: Too many arguments for "duplicate_deep()" call. Expected at most 1 but received 2.`

### Observed Output
```text
Dictionary.duplicate(true) 3-level test:
  src_d after mutating copy: { "a": [{ "b": 1, "c": { "d": [10, 20] } }] }
  dup_d after mutating copy: { "a": [{ "b": 999, "c": { "d": [10, 20, 30] } }, { "extra": true }] }
  src untouched? true

Dictionary.duplicate(true) with nested Resource:
  same Resource ref at d['r']? true
  same Resource ref at d['sub'][0]? true

[Dict.duplicate_deep() 0-arg] OK -> { "src_b": 1, "copy_b": 42, "same_res": false, "copy_res_name": "orig" }
[Dict.duplicate_deep(DEEP_DUPLICATE_ALL)] OK -> { "src_b": 1, "copy_b": 42, "same_res": false, "src_res_name": "orig", "copy_res_name": "mut" }
[Dict.duplicate_deep(DEEP_DUPLICATE_NONE)] OK -> { "src_b": 1, "copy_b": 42, "same_res": true }

Array.duplicate(true) nested test:
  src_a: [{ "b": [1, 2] }] dup_a: [{ "b": [1, 2, 3] }] untouched? true
[Array.duplicate_deep() 0-arg] OK -> { "src_b": [1, 2], "copy_b": [1, 2, 99], "same_res": false }
[Array.duplicate_deep(DEEP_DUPLICATE_ALL)] OK -> { "src_b": [1, 2], "copy_b": [1, 2, 99], "same_res": false, "src_res_name": "orig", "copy_res_name": "mut" }

External .tres Resource (loaded via ResourceLoader.load, is_built_in=false):
  Dict.duplicate_deep() default same_ref? false
  Dict.duplicate_deep(NONE=0) same_ref? true
  Dict.duplicate_deep(INTERNAL=1) same_ref? false
  Dict.duplicate_deep(ALL=2) same_ref? false
  Array.duplicate_deep() default same_ref? false
  Array.duplicate_deep(NONE=0) same_ref? true
  Array.duplicate_deep(INTERNAL=1) same_ref? false
  Array.duplicate_deep(ALL=2) same_ref? false
```

### Architectural Impact (ADR-0006)
- For pure data-only `Dictionary` / `Array` trees (no `Resource` objects inside), `duplicate(true)` cleanly deep-copies arbitrary nesting (3+ levels verified) with zero mutation of the source, and is equivalent to `duplicate_deep(Resource.DEEP_DUPLICATE_NONE)`.
- Whenever a `Dictionary` / `Array` contains `Resource` instances that must be isolated per copy, use `duplicate_deep()` (note that `Dictionary.duplicate_deep()` and `Array.duplicate_deep()` duplicate direct `Resource` values even for external `.tres` resources unless `DEEP_DUPLICATE_NONE` is passed).

---

## Probe 2: `Dictionary.make_read_only()` & `Array.make_read_only()`

### Observed Output
```text
2a Dictionary after d.make_read_only():
  d.is_read_only()=true nested_dict.is_read_only()=false nested_arr.is_read_only()=false
ERROR: Dictionary is in read-only state.
   at: set (core/variant/dictionary.cpp:203)
SCRIPT ERROR: Invalid assignment on read-only value (on base: 'Dictionary').
  _try_dict_write returned: "" (empty/null means function aborted), d['top']=1
  after nested mutations: d['nested_dict']['x']=999 d['nested_arr']=[1, 2, 3]

2b Array after a.make_read_only():
  a.is_read_only()=true a[0].is_read_only()=false a[1].is_read_only()=false
ERROR: Array is in read-only state.
   at: push_back (core/variant/array.cpp:283)
SCRIPT ERROR: Invalid assignment on read-only value (on base: 'Array').
  _try_arr_append returned: "did_not_abort" size=2
  _try_arr_set returned: "" a[0]={ "k": 1 }
  after nested mutations: a[0]['k']=77 a[1]=[10, 20]

2c Recursively frozen flags:
  root=true meta=true items=true items[0]=true tags=true
  frozen.duplicate(true) is_read_only flags: root=false meta=false items=false items[0]=false tags=false
  frozen.duplicate_deep() is_read_only flags: root=false meta=false items=false
  store_var(frozen) ret=true (type=bool) err=0
  get_var() [default allow_objects=false] type=Dictionary err=0 equal? true
  loaded is_read_only flags: root=false meta=false items=false items[0]=false tags=false
  loaded mutated cleanly: new_key=ok ver=2 tags=["metal", "sharp", "mutated"]
```

### Architectural Impact (ADR-0012 / Data-Driven Config OQ #3)
- `make_read_only()` is **strictly shallow** on both `Dictionary` and `Array`. Static config tables MUST be frozen via a recursive post-order helper (`_freeze_recursive`) so nested dicts/arrays are also read-only.
- Index assignment (`d[k] = v`, `a[i] = v`) on a read-only container raises a runtime `SCRIPT ERROR` and **aborts the calling GDScript function**, whereas `a.append(x)` logs an `ERROR` and leaves the array unchanged without aborting the function.
- A recursively frozen `Dictionary` serializes cleanly through `FileAccess.store_var()` and deserializes via `FileAccess.get_var()` (default `allow_objects = false`) as **fully mutable** (`is_read_only() == false` at every depth). Calling `duplicate(true)` or `duplicate_deep()` on a frozen `Dictionary` also produces a **mutable** copy.

---

## Probe 3: `FileAccess.store_var()` Return Type & `get_var(false)` with `RefCounted` / `Object`

### Verified Signatures (`ClassDB`)
```text
FileAccess.store_var(value: Variant, full_objects: bool = false) -> bool
FileAccess.get_var(allow_objects: bool = false) -> Variant
FileAccess.store_buffer(buffer: PackedByteArray) -> bool
FileAccess.store_string(string: String) -> bool
```

### Observed Output
```text
3a store_var(plain_dict): ret=true typeof=1 (bool)

3b store_var(DummyRef.new(), false): ret=true len=16 err=0 orig_id=-9223372010011228719
  get_var(false): val=<EncodedObjectAsID#-9223372009960897069> typeof=Object class=EncodedObjectAsID err=0
  get_var(true):  val=<EncodedObjectAsID#-9223372009944119852> typeof=Object class=EncodedObjectAsID err=0
    v2_false.get_object_id() = -9223372010011228719 == orig_id? true

3c store_var({ok:123, obj:DummyRef.new()}, false): ret=true len=56
  get_var(false): val={ "ok": 123, "obj": <EncodedObjectAsID#-9223372009893788201> } err=0
  v3_false['obj']: typeof=Object class=EncodedObjectAsID

3d store_var(DummyRef.new() [inner script class], true):
  ERROR: Failed to encode a path to a custom script. (core/io/marshalls.cpp:1788)
  ERROR: Error when trying to encode Variant. (core/io/file_access.cpp:889)
  ret=false len=0
  get_var(false): val=<null> typeof=Nil err=18 (ERR_FILE_EOF; decode_variant: len < 4 -> ERR_INVALID_DATA)

3e store_var({ok:123, obj:DummyRef.new()}, true):
  ERROR: Failed to encode a path to a custom script.
  ret=false len=0
  get_var(false): val=<null> typeof=Nil err=18

3f store_var(RefCounted.new() [built-in], false): ret=true len=16 orig_id=-9223372010262886963
  get_var(false): val=<EncodedObjectAsID#-9223372010212555317> class=EncodedObjectAsID id_match=true err=0

3g store_var(RefCounted.new() [built-in], true): ret=true len=44
  get_var(false):
    ERROR: Condition "!p_allow_objects" is true. Returning: ERR_UNAUTHORIZED (core/io/marshalls.cpp:718)
    ERROR: Error when trying to encode Variant. (core/io/file_access.cpp:372)
    val=<null> typeof=Nil err=0
  get_var(true): val=<RefCounted#-9223372010128669231> typeof=Object class=RefCounted err=0

3h store_var({ok:1, res:Resource.new()}, true): ret=true len=152
  get_var(false):
    ERROR: Condition "!p_allow_objects" is true. Returning: ERR_UNAUTHORIZED (core/io/marshalls.cpp:718)
    ERROR: Error when trying to decode Variant. (core/io/marshalls.cpp:860)
    val=<null> typeof=Nil err=0
  get_var(true): val={ "ok": 1, "res": payload ():<Resource> } res_name=payload err=0
```

### Architectural Impact (ADR-0012 / Data-Driven Config Rule 9)
- `FileAccess.store_var()` returns `bool` (`true` on success, `false` on encoding failure) in 4.7.1.
- **Critical Finding:** `store_var(v, false)` does **not** reject `Object` / `RefCounted` values; it silently encodes them as a raw 64-bit `ObjectID` (`EncodedObjectAsID`), and `get_var(false)` **does not reject `EncodedObjectAsID`** — it returns an `EncodedObjectAsID` object with `err == 0`! Only `full_objects = true` serialized objects are blocked by `get_var(false)` (`ERR_UNAUTHORIZED`, returning `null` while leaving `FileAccess.get_error() == 0`).
- Therefore, Rule 9 (preventing accidental non-JSON `Object` / `RefCounted` leaks in saved `Dictionary` payloads) **cannot rely on `store_var(v, false)` / `get_var(false)` alone**: serialization/deserialization guards MUST explicitly walk the payload and reject any `TYPE_OBJECT` (including `EncodedObjectAsID`).

---

## Probe 4: AccessKit `AccessibilityServer`, `Control` Properties & `DisplayServer` Helpers

### Verified Classes, Enums & Signatures (`ClassDB`)
- `ClassDB.class_exists("AccessibilityServer") == true`
- `Engine.has_singleton("AccessibilityServer") == true` (76 methods; `AccessibilityServer.is_supported() == false` in headless mode)
- `AccessibilityServer` enums (7): `AccessibilityRole` (48 constants), `AccessibilityPopupType`, `AccessibilityFlags`, `AccessibilityAction`, `AccessibilityLiveMode`, `AccessibilityScrollUnit`, `AccessibilityScrollHint`.
- **`AccessibilityServer.AccessibilityLiveMode`:**
  - `AccessibilityServer.LIVE_OFF = 0`
  - `AccessibilityServer.LIVE_POLITE = 1`
  - `AccessibilityServer.LIVE_ASSERTIVE = 2`
- *(Backward-compat note)*: `DisplayServer.AccessibilityLiveMode` (and the other 6 `DisplayServer.Accessibility*` enums) still exist in 4.7.1, **but `Control` is typed against `AccessibilityServer.AccessibilityLiveMode`**:
  ```text
  Control.set_accessibility_live(mode: AccessibilityServer.AccessibilityLiveMode) -> void
  Control.get_accessibility_live() -> AccessibilityServer.AccessibilityLiveMode
  Control.set_accessibility_name(name: String) -> void
  Control.get_accessibility_name() -> String
  Control.set_accessibility_description(description: String) -> void
  Control.get_accessibility_description() -> String
  Control.set_accessibility_controls_nodes(node_path: Array) -> void
  Control.get_accessibility_controls_nodes() -> Array
  Control.set_accessibility_described_by_nodes(node_path: Array) -> void
  Control.get_accessibility_described_by_nodes() -> Array
  Control.set_accessibility_labeled_by_nodes(node_path: Array) -> void
  Control.get_accessibility_labeled_by_nodes() -> Array
  Control.set_accessibility_flow_to_nodes(node_path: Array) -> void
  Control.get_accessibility_flow_to_nodes() -> Array
  Control._accessibility_get_contextual_info() -> String
  Control._get_accessibility_container_name(node: Node) -> String
  Control.accessibility_drag() -> void
  Control.accessibility_drop() -> void
  ```
- **`Control` accessibility properties:**
  - `accessibility_name: String` (default `""`)
  - `accessibility_description: String` (default `""`)
  - `accessibility_live: AccessibilityServer.AccessibilityLiveMode` (default `0` / `LIVE_OFF`, hint `Off,Polite,Assertive`)
  - `accessibility_controls_nodes`, `accessibility_described_by_nodes`, `accessibility_labeled_by_nodes`, `accessibility_flow_to_nodes` (`Array[NodePath]`)
- **`DisplayServer` IME & Accessibility Helpers:**
  ```text
  DisplayServer.has_feature(feature: DisplayServer.Feature) -> bool
  DisplayServer.FEATURE_IME = 10
  DisplayServer.FEATURE_TEXT_TO_SPEECH = 19
  DisplayServer.FEATURE_ACCESSIBILITY_SCREEN_READER = 34
  DisplayServer.ime_get_text() -> String
  DisplayServer.ime_get_selection() -> Vector2i
  DisplayServer.window_set_ime_active(active: bool, window_id: int = 0) -> void
  DisplayServer.window_set_ime_position(position: Vector2i, window_id: int = 0) -> void
  DisplayServer.accessibility_should_increase_contrast() -> int
  DisplayServer.accessibility_should_reduce_animation() -> int
  DisplayServer.accessibility_should_reduce_transparency() -> int
  DisplayServer.accessibility_screen_reader_active() -> int
  ```

### Observed Headless Runtime Behavior
```text
Headless Control & Label defaults:
  accessibility_name = ""
  accessibility_description = ""
  accessibility_live = 0
[AccessKit Control + AccessibilityServer enum] OK ->
  { "name": "HP Bar", "desc": "Current health", "live": 1, "LIVE_OFF": 0, "LIVE_POLITE": 1, "LIVE_ASSERTIVE": 2 }

DisplayServer.get_name() = headless
DisplayServer.has_feature(DisplayServer.FEATURE_IME) = false
DisplayServer.has_feature(DisplayServer.FEATURE_ACCESSIBILITY_SCREEN_READER) = false
AccessibilityServer.is_supported() = false
DisplayServer.ime_get_text() -> logs:
  ERROR: IME or NOTIFICATION_WM_IME_UPDATE not supported by this display server.
    at: ime_get_text (servers/display/display_server.cpp:1121)
  returns ""
DisplayServer.accessibility_should_increase_contrast()    = -1
DisplayServer.accessibility_should_reduce_animation()     = -1
DisplayServer.accessibility_should_reduce_transparency()  = -1
DisplayServer.accessibility_screen_reader_active()        = -1
```

### Architectural Impact (ADR-0005 & ADR-0010)
- Always reference `AccessibilityServer.LIVE_OFF`, `AccessibilityServer.LIVE_POLITE`, `AccessibilityServer.LIVE_ASSERTIVE` (matching `Control.accessibility_live`'s 4.7 type).
- `DisplayServer.accessibility_should_increase_contrast()`, `accessibility_should_reduce_animation()`, `accessibility_should_reduce_transparency()`, and `accessibility_screen_reader_active()` return **tri-state `int`** (`1` = enabled, `0` = disabled, `-1` = unsupported/unknown in headless or platform), **not `bool`**. Treat `== 1` as active (never truthiness, since `-1` is truthy in GDScript!).
- Always guard `DisplayServer.ime_get_text()` with `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` to avoid error spam in headless test runs and unsupported platforms.

---

## Probe 5: `TranslationServer`, `TranslationDomain`, and `.po` / `.mo` Runtime Loading

### Verified `ClassDB` Classes & Extensions
- Classes containing `Translation`:
  - `Translation` (parent `Resource`)
  - `OptimizedTranslation` (parent `Translation`)
  - `TranslationDomain` (parent `RefCounted`)
  - `TranslationServer` (parent `Object`)
  - `ResourceImporterCSVTranslation` (parent `ResourceImporter`)
  - `EditorTranslationParserPlugin` / `GDScriptEditorTranslationParserPlugin`
- **`TranslationPO` does NOT exist in Godot 4.7.1.**
- `ResourceLoader.get_recognized_extensions_for_type("Translation") == ["tres", "po", "mo", "res", "translation"]`

### Verified Key Method Signatures (`ClassDB`)
```text
Translation.set_locale(locale: String) -> void
Translation.get_locale() -> String
Translation.add_message(src_message: StringName, xlated_message: StringName, context: StringName = &"") -> void
Translation.add_plural_message(src_message: StringName, xlated_messages: PackedStringArray, context: StringName = &"") -> void
Translation.get_message(src_message: StringName, context: StringName = &"") -> StringName
Translation.get_plural_message(src_message: StringName, src_plural_message: StringName, n: int, context: StringName = &"") -> StringName
Translation.get_message_count() -> int
Translation.set_plural_rules_override(rules: String) -> void
Translation.get_plural_rules_override() -> String

OptimizedTranslation.generate(from: Translation) -> bool

TranslationDomain.add_translation(translation: Translation) -> void
TranslationDomain.remove_translation(translation: Translation) -> void
TranslationDomain.translate(message: StringName, context: StringName = &"") -> StringName
TranslationDomain.translate_plural(message: StringName, message_plural: StringName, n: int, context: StringName = &"") -> StringName
TranslationDomain.set_locale_override(locale: String) -> void
TranslationDomain.get_locale_override() -> String
TranslationDomain.set_enabled(enabled: bool) -> void
TranslationDomain.is_enabled() -> bool

TranslationServer.add_translation(translation: Translation) -> void
TranslationServer.remove_translation(translation: Translation) -> void
TranslationServer.get_or_add_domain(domain: StringName) -> TranslationDomain
TranslationServer.has_domain(domain: StringName) -> bool
TranslationServer.remove_domain(domain: StringName) -> void
TranslationServer.translate(message: StringName, context: StringName = &"") -> StringName
TranslationServer.translate_plural(message: StringName, plural_message: StringName, n: int, context: StringName = &"") -> StringName
TranslationServer.get_plural_rules(locale: String) -> String
```

### Observed Runtime `.po` & `.mo` Loading Output (No Editor `.import` Files)
Fixture entries tested in both `.scratch/test_vi.po` and compiled GNU gettext little-endian `.scratch/test_vi.mo` (`Language: vi`, `Plural-Forms: nplurals=1; plural=0;`, UTF-8):
1. `sect.title` -> `"Tông Môn — Đại Điện (Luyện Khí → Hóa Thần)"`
2. `msgctxt "combat"`, `msgid "strike"` -> `"Xuất Chiêu"`
3. `msgctxt "mine"`, `msgid "strike"` -> `"Mạch Linh Thạch"`
4. `msgid "%d spirit stone"` / `msgid_plural "%d spirit stones"` -> `msgstr[0] "%d viên linh thạch"`
5. `msgctxt "inventory"`, `msgid "%d pill"` / `msgid_plural "%d pills"` -> `msgstr[0] "%d viên đan dược"`

```text
Raw .po (res://.scratch/test_vi.po, no .import):
  ResourceLoader.exists = true
  ResourceLoader.load -> <Translation> (class=Translation)
  locale="vi" msg_count=5
  get_plural_rules_override() = "Plural-Forms: nplurals=1; plural=0;"
  ResourceLoader.load(globalized OS path) -> true count=5

Raw .mo (res://.scratch/test_vi.mo, no .import):
  ResourceLoader.exists = true
  ResourceLoader.load -> <Translation> (class=Translation)
  locale="vi" msg_count=5
  get_plural_rules_override() = "Plural-Forms: nplurals=1; plural=0;"
  ResourceLoader.load(globalized OS path) -> true count=5

TranslationServer (main domain, locale="vi"):
  translate(&"sect.title")                                         = &"Tông Môn — Đại Điện (Luyện Khí → Hóa Thần)"
  translate(&"strike", &"combat")                                  = &"Xuất Chiêu"
  translate(&"strike", &"mine")                                    = &"Mạch Linh Thạch"
  translate_plural(&"%d spirit stone", &"%d spirit stones", 1)     = &"%d viên linh thạch"
  translate_plural(&"%d spirit stone", &"%d spirit stones", 5)     = &"%d viên linh thạch"
  translate_plural(&"%d pill", &"%d pills", 3, &"inventory")       = &"%d viên đan dược"

TranslationDomain (&"probe_domain", locale="vi"):
  main domain translate(&"sect.title") (isolated)                  = &"sect.title"
  dom.translate(&"sect.title")                                     = &"Tông Môn — Đại Điện (Luyện Khí → Hóa Thần)"
  dom.translate(&"strike", &"combat")                              = &"Xuất Chiêu"
  dom.translate(&"strike", &"mine")                                = &"Mạch Linh Thạch"
  dom.translate_plural(&"%d pill", &"%d pills", 3, &"inventory")   = &"%d viên đan dược"

English 2-form plural fixture (Plural-Forms: nplurals=2; plural=(n != 1);):
  n=0 -> &"%d spirit stones"
  n=1 -> &"%d spirit stone"
  n=2 -> &"%d spirit stones"
  TranslationServer.get_plural_rules("vi") = "nplurals=1; plural=0;"
  TranslationServer.get_plural_rules("en") = "nplurals=2; plural=(n != 1);"

OptimizedTranslation.generate(active_tr):
  WARNING: OptimizedTranslation does not support context, ignoring message 'strike' with context 'combat'.
  WARNING: OptimizedTranslation does not support context, ignoring message 'strike' with context 'mine'.
  WARNING: OptimizedTranslation does not support context, ignoring message '%d pill' with context 'inventory'.
  ret = true (type=bool)
  opt.get_message(&"sect.title")                                   = &"Tông Môn — Đại Điện (Luyện Khí → Hóa Thần)"
  opt.get_message(&"strike", &"combat")                            = &""
  opt.get_message(&"strike", &"mine")                              = &""
  opt.get_plural_message(&"%d spirit stone", &"%d spirit stones", 5) = &"%d viên linh thạch"
  opt.get_plural_message(&"%d pill", &"%d pills", 3, &"inventory") = &""
```

### Architectural Impact (ADR-0010)
- Both raw `.po` and compiled `.mo` files load directly at runtime via `ResourceLoader.load()` as `Translation` resources **without requiring editor import** (works for both `res://` and OS/external paths, enabling runtime mod/user locale loading).
- `TranslationPO` does not exist in 4.7.1 — type translation variables as `Translation`.
- `TranslationDomain` works cleanly via `TranslationServer.get_or_add_domain(domain)` with full `msgctxt` and `translate_plural` support and isolation from the main domain.
- **Do NOT use `OptimizedTranslation`** for catalogs containing `msgctxt` entries: `OptimizedTranslation.generate()` drops every contextualized message (including contextualized plurals) and emits warnings, even though it returns `true`. Keep `.po` / `.mo` loaded directly as `Translation` (or use `.mo` for compact binary delivery with full `msgctxt` + `msgid_plural` fidelity).
