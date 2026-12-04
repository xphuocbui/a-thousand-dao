class_name AtomicFileStore
extends RefCounted
## Pure Foundation crash-safe Windows-compatible backup-swap file I/O helper (ADR-0011 Section 2).
##
## Shared by [SaveStore], [CodexStore], and [AchievementStore] with zero dependencies on gameplay,
## UI, WorldDB, GameData, Node, or Autoloads. Provides:
## - Directory-path refusal guard (never renames, quarantines, or deletes directories).
## - Uniform `<dst>.tmp` -> `<dst>.swap` -> `<dst>` atomic commit protocol with explicit
##   [method FileAccess.store_string] boolean check, [method FileAccess.flush],
##   [method FileAccess.get_error], and [method FileAccess.close].
## - Zero double-deletion invariant: never deletes `<dst>.tmp` after `<dst>` moves to `<dst>.swap`.
## - Orphan `<dst>.swap` recovery on read.
## - Corrupt regular-file quarantine to `<dst>.corrupt.<ts>.bak` (with `.<n>` collision suffix).
## - Injectable `file_ops` delegate for deterministic fault-injection unit testing.
##
## Usage:
## [codeblock]
## var err: int = AtomicFileStore.write_text("user://saves/slot1.json", payload)
## var res: Dictionary = AtomicFileStore.read_text("user://saves/slot1.json", null, 67108864)
## [/codeblock]


## Default defensive byte cap (`64 MiB`) for [method quarantine_corrupt] copy fallback.
const DEFAULT_QUARANTINE_MAX_BYTES: int = 67108864
## Chunk size (`64 KiB`) used by [method quarantine_corrupt] when rename fails and fallback copy runs.
const QUARANTINE_CHUNK_BYTES: int = 65536


## Default filesystem delegate wrapping Godot's [FileAccess], [DirAccess], [ProjectSettings], and [Time].
## Subclass or duck-type in unit tests to inject deterministic faults at any I/O phase.
class DefaultFileOps extends RefCounted:
	## Globalizes a Godot virtual path (`user://`, `res://`) to an absolute OS path.
	func globalize_path(path: String) -> String:
		return ProjectSettings.globalize_path(path)


	## True if [param abs_path] exists on disk as a directory.
	func dir_exists(abs_path: String) -> bool:
		return DirAccess.dir_exists_absolute(abs_path)


	## True if [param path] exists on disk as a regular file.
	func file_exists(path: String) -> bool:
		return FileAccess.file_exists(path)


	## Recursively creates directory [param abs_path]. Returns [constant OK] or a Godot [enum Error].
	func make_dir_recursive(abs_path: String) -> int:
		return DirAccess.make_dir_recursive_absolute(abs_path)


	## Lists filenames directly inside directory [param abs_path].
	func get_files_at(abs_path: String) -> PackedStringArray:
		return DirAccess.get_files_at(abs_path)


	## Removes file at [param abs_path]. Returns [constant OK] or a Godot [enum Error].
	func remove(abs_path: String) -> int:
		return DirAccess.remove_absolute(abs_path)


	## Renames [param abs_from] to [param abs_to]. Returns [constant OK] or a Godot [enum Error].
	func rename(abs_from: String, abs_to: String) -> int:
		return DirAccess.rename_absolute(abs_from, abs_to)


	## Opens [param abs_path] for reading. Returns a [FileAccess]-compatible handle or null.
	func open_read(abs_path: String) -> Variant:
		return FileAccess.open(abs_path, FileAccess.READ)


	## Opens [param abs_path] for writing. Returns a [FileAccess]-compatible handle or null.
	func open_write(abs_path: String) -> Variant:
		return FileAccess.open(abs_path, FileAccess.WRITE)


	## Returns the last [method FileAccess.get_open_error].
	func get_open_error() -> int:
		return FileAccess.get_open_error()


	## Returns current Unix timestamp in whole seconds (used for corrupt quarantine filenames).
	func unix_time() -> int:
		return int(Time.get_unix_time_from_system())


## Returns [param file_ops] if non-null, otherwise a fresh [DefaultFileOps] instance.
static func resolve_ops(file_ops: RefCounted = null) -> RefCounted:
	return file_ops if file_ops != null else DefaultFileOps.new()


## Writes [param payload] to [param dst] using the Windows-safe `<dst>.swap` backup-swap protocol.
##
## Steps:
## 1. Refuse cleanly if `abs_dst` is an existing directory (`ERR_FILE_CANT_WRITE`).
## 2. Ensure parent directory exists; write to `<dst>.tmp`, verify `store_string() == true`,
##    call `flush()`, verify `get_error() == OK`, call `close()`. On failure remove `.tmp` only.
## 3. If `<dst>` exists: clear stale `<dst>.swap` (abort cleanly on failure, deleting `.tmp` and
##    leaving `<dst>` untouched), then rename `<dst>` -> `<dst>.swap` (delete `.tmp` on failure).
## 4. Rename `<dst>.tmp` -> `<dst>`: on `OK`, best-effort remove `<dst>.swap` and return `OK`.
##    On failure, NEVER delete `<dst>.tmp`; attempt best-effort restore `<dst>.swap` -> `<dst>`
##    and return the error.
static func write_text(dst: String, payload: String, file_ops: RefCounted = null) -> int:
	if dst == "":
		return ERR_INVALID_PARAMETER
	var ops: RefCounted = resolve_ops(file_ops)
	var abs_dst: String = ops.globalize_path(dst)
	if ops.dir_exists(abs_dst):
		return ERR_FILE_CANT_WRITE

	var parent_dir: String = abs_dst.get_base_dir()
	if parent_dir != "" and not ops.dir_exists(parent_dir):
		var mk_err: int = ops.make_dir_recursive(parent_dir)
		if mk_err != OK and not ops.dir_exists(parent_dir):
			return mk_err

	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"

	# Step 2: Stage full payload to <dst>.tmp.
	var f: Variant = ops.open_write(abs_tmp)
	if f == null:
		var open_err: int = ops.get_open_error()
		return open_err if open_err != OK else ERR_FILE_CANT_OPEN
	var wrote: bool = f.store_string(payload)
	var stage_err: int = OK
	if not wrote:
		stage_err = f.get_error()
		if stage_err == OK:
			stage_err = ERR_FILE_CANT_WRITE
	else:
		f.flush()
		stage_err = f.get_error()
	f.close()
	if stage_err != OK:
		if ops.file_exists(abs_tmp):
			ops.remove(abs_tmp)
		return stage_err

	# Step 3: Backup existing <dst> -> <dst>.swap.
	var had_dst: bool = ops.file_exists(abs_dst)
	if had_dst:
		if ops.file_exists(abs_swap):
			var rm_swap_err: int = ops.remove(abs_swap)
			if rm_swap_err != OK:
				if ops.file_exists(abs_tmp):
					ops.remove(abs_tmp)
				return rm_swap_err
		var bak_err: int = ops.rename(abs_dst, abs_swap)
		if bak_err != OK:
			if ops.file_exists(abs_tmp):
				ops.remove(abs_tmp)
			return bak_err

	# Step 4: Commit <dst>.tmp -> <dst> (zero double-deletion invariant).
	var commit_err: int = ops.rename(abs_tmp, abs_dst)
	if commit_err == OK:
		if ops.file_exists(abs_swap):
			ops.remove(abs_swap)
		return OK

	# NEVER delete abs_tmp after abs_dst moved to abs_swap; attempt best-effort restore.
	if had_dst and ops.file_exists(abs_swap) and not ops.file_exists(abs_dst):
		ops.rename(abs_swap, abs_dst)
	return commit_err


## Reads UTF-8 text from [param dst] with directory-path refusal, orphan `<dst>.swap` recovery,
## and an optional defensive byte cap [param max_bytes] (`-1` disables cap).
##
## Returns a Dictionary:
## `{status: "ok"|"missing"|"is_dir"|"open_error"|"too_large"|"read_error", path: String, text: String, recovered_from_swap: bool}`.
static func read_text(dst: String, file_ops: RefCounted = null, max_bytes: int = -1) -> Dictionary:
	if dst == "":
		return {"status": "missing", "path": "", "text": "", "recovered_from_swap": false}
	var ops: RefCounted = resolve_ops(file_ops)
	var abs_dst: String = ops.globalize_path(dst)
	if ops.dir_exists(abs_dst):
		return {"status": "is_dir", "path": abs_dst, "text": "", "recovered_from_swap": false}

	var read_path: String = abs_dst
	var recovered: bool = false
	if not ops.file_exists(abs_dst):
		var abs_swap: String = abs_dst + ".swap"
		if ops.file_exists(abs_swap):
			var restore_err: int = ops.rename(abs_swap, abs_dst)
			recovered = true
			if restore_err == OK and ops.file_exists(abs_dst):
				read_path = abs_dst
			else:
				read_path = abs_swap
		else:
			return {"status": "missing", "path": abs_dst, "text": "", "recovered_from_swap": false}

	var f: Variant = ops.open_read(read_path)
	if f == null:
		return {"status": "open_error", "path": read_path, "text": "", "recovered_from_swap": recovered}
	if max_bytes >= 0 and f.get_length() > max_bytes:
		f.close()
		return {"status": "too_large", "path": read_path, "text": "", "recovered_from_swap": recovered}
	var text: String = f.get_as_text()
	var read_err: int = f.get_error()
	f.close()
	if read_err != OK and read_err != ERR_FILE_EOF:
		return {"status": "read_error", "path": read_path, "text": "", "recovered_from_swap": recovered}
	return {"status": "ok", "path": read_path, "text": text, "recovered_from_swap": recovered}


## Quarantines a corrupt regular file at [param dst] (or [param src_abs] if recovered from `.swap`
## without rename) to `<dst>.corrupt.<ts>.bak`, appending `.<n>` before `.bak` on collision.
## Prefers OS rename (O(1) memory); if rename fails, performs a bounded chunked copy capped at
## [param max_bytes] (defaults to [constant DEFAULT_QUARANTINE_MAX_BYTES]) and refuses cleanly
## without OOM when oversized. Refuses cleanly if the source resolves to a directory.
## Returns the quarantined path (prefixed with [param dst]) on success, or `""` on failure.
static func quarantine_corrupt(
	dst: String,
	src_abs: String = "",
	file_ops: RefCounted = null,
	max_bytes: int = DEFAULT_QUARANTINE_MAX_BYTES
) -> String:
	if dst == "":
		return ""
	var ops: RefCounted = resolve_ops(file_ops)
	var abs_src: String = src_abs if src_abs != "" else ops.globalize_path(dst)
	if ops.dir_exists(abs_src):
		return ""
	if not ops.file_exists(abs_src):
		return ""

	var ts: int = ops.unix_time()
	var bak: String = "%s.corrupt.%d.bak" % [dst, ts]
	var abs_bak: String = ops.globalize_path(bak)
	var n: int = 0
	while ops.file_exists(abs_bak) or ops.dir_exists(abs_bak):
		n += 1
		bak = "%s.corrupt.%d.%d.bak" % [dst, ts, n]
		abs_bak = ops.globalize_path(bak)

	var moved: bool = ops.rename(abs_src, abs_bak) == OK
	if not moved:
		var cap: int = max_bytes if max_bytes >= 0 else DEFAULT_QUARANTINE_MAX_BYTES
		var rf: Variant = ops.open_read(abs_src)
		if rf == null:
			return ""
		var file_len: int = int(rf.get_length())
		if file_len < 0 or file_len > cap:
			rf.close()
			return ""
		var wf: Variant = ops.open_write(abs_bak)
		if wf == null:
			rf.close()
			return ""
		var copy_ok: bool = true
		var total_copied: int = 0
		while total_copied < file_len:
			var want: int = mini(QUARANTINE_CHUNK_BYTES, file_len - total_copied)
			var chunk: PackedByteArray = rf.get_buffer(want)
			var rerr: int = rf.get_error()
			if rerr != OK and rerr != ERR_FILE_EOF:
				copy_ok = false
				break
			if chunk.is_empty():
				break
			if total_copied + chunk.size() > cap:
				copy_ok = false
				break
			if not wf.store_buffer(chunk):
				copy_ok = false
				break
			total_copied += chunk.size()
			if wf.get_error() != OK:
				copy_ok = false
				break
		rf.close()
		if copy_ok:
			wf.flush()
			if wf.get_error() != OK:
				copy_ok = false
		wf.close()
		if copy_ok:
			moved = true
			ops.remove(abs_src)
		elif ops.file_exists(abs_bak):
			ops.remove(abs_bak)
	return bak if moved else ""
