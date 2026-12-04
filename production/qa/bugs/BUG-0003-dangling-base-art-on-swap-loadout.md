# Bug Report

## Summary
**Title**: Dangling `base_art` reference and slot-loop corruption on `V_SWAP_LOADOUT` / `V_COPY_FOE_ART` in `Fight::act` and `Fight::shape`
**ID**: BUG-0003
**Severity**: S1-Critical
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: Combat (`native/fight_core`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All (C++17 `fight_core`)
- **Scene/Level**: Combat execution (`fc::Fight::act`, `fc::Fight::shape`)
- **Game State**: Fighter `s` has `s.arts_ptr == &s.live_arts` (after swapping loadouts or `V_COPY_FOE_ART`) and fires an art with `steps`/`empower`/`movements` whose `pay()` or `EV_STEP_UNLOCKED`/`EV_EMPOWERED` triggers `V_SWAP_LOADOUT` or `V_COPY_FOE_ART`.

## Reproduction Steps
**Preconditions**: Fighter `s` has previously entered mutable arts (`s.arts_ptr == &s.live_arts`).

1. In `Fight::act` (`fight_engine.hpp:2447`), `const ArtDef &base_art = at_checked(s.arts(), i)` binds a reference into `s.live_arts`.
2. `Fight::shape(s, i, base_art)` (`2536`) executes `sd.pay` (`2886`), fires `EV_STEP_UNLOCKED` (`2899`), runs `em.pay` (`2910`), and fires `EV_EMPOWERED` (`2922`).
3. Any callback executing `swap_loadout(s)` (`509-513`, clearing/overwriting `s.live_arts`) or `copy_foe_art(s)` (reallocating `s.live_arts`) invalidates `base_art` while `shape()` (`2888-2924`) and `act()` (`2667-2672`) continue reading `base_art`.
4. Additionally, if `V_SWAP_LOADOUT` fires during slot `i` (`EV_ART_FIRED` / `EV_FOE_ART_FIRED`), `for (size_t i = 0; i < s.arts().size(); i++)` (`2436`) continues iterating across the newly swapped loadout in the same pulse.

**Expected Result**: `base_art` is copied by value before running `pay()`/`shape()`/`movements` whenever `s.arts_ptr == &s.live_arts`, and `Fight::act` exits the slot loop if a loadout swap changes `s.arts_ptr` or `s.using_alt_loadout`.
**Actual Result**: `shape()` (`2888-2924`) and `act()` (`2667-2672`) read freed/reallocated `base_art` memory (Use-After-Free), and a mid-loop loadout swap allows remaining iterations of `i` to execute slots from the new loadout in the same pulse.

## Technical Context
- **Likely affected files**:
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L496-L515)
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L2436-L2696)
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L2875-L2927)
- **Related systems**: Combat Track C loadout swap (`V_SWAP_LOADOUT`), `V_COPY_FOE_ART`
- **Possible root cause**: `base_art` is kept as a `const ArtDef &` into `s.live_arts` across `EffectRunner::run` / `fire_event` calls that can clear or reallocate `s.live_arts`, and `Fight::act` does not break on loadout swap.
- **Recommended Fix**: Snapshot `base_art` into a local `ArtDef` value at `Fight::shape` entry and before `pay()`/`shape()` in `Fight::act` (at least whenever `s.arts_ptr == &s.live_arts`), and check whether `s.arts_ptr` / `s.using_alt_loadout` changed during slot `i` to break out of the `act()` loop.

## Evidence
- **Logs**: None (note: `fuzz_deep_subsystems.gd` tested `V_SWAP_LOADOUT` on `EV_ART_FIRED`, which did not exercise `shape()`/`movements` with `s.arts_ptr == &s.live_arts`).
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #2)

## Notes
- **[Static-Verified]**: Directly verified in `native/fight_core/src/fight_engine.hpp:496-515`, `2436-2696`, and `2875-2927`.
