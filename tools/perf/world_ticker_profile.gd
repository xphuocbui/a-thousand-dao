extends SceneTree
## Thin CLI entrypoint for the repeatable 5,000+ cultivator seasonal WorldTicker profiler
## (ADR-0014 Milestone 0 Track 2). Delegates 100% of logic to `res://src/core/perf/world_ticker_profiler.gd`
## so editor/debug `-s` runs and release-export `-- --world-ticker-profile` runs share identical code.
##
## Usage (editor/debug console):
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- \
##       --seed 101 --seasons 24 --world 5000 [--ratings off|on] [--warmup 0] [--determinism] [--json]
##
## Usage (release export):
##   build/windows/TenThousandDaos.console.exe --headless -- --world-ticker-profile \
##       --seed 101 --seasons 24 --world 5000 [--ratings off|on] [--warmup 0] [--determinism] [--json]

const _Profiler := preload("res://src/core/perf/world_ticker_profiler.gd")


func _init() -> void:
	quit(_Profiler.run_from_args(OS.get_cmdline_user_args()))
