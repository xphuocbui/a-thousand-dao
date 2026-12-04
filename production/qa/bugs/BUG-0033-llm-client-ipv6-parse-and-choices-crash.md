# Bug Report

## Summary
**Title**: `LlmClient.parse_url` breaks IPv6 literals and `LlmClient.chat` crashes on non-Dictionary `choices[0]`
**ID**: BUG-0033
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Network
- **System**: Core / LLM Client (`src/core/llm/llm_client.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `LlmClient.parse_url`, `LlmClient.chat`
- **Game State**: Parked System `#29` (`LlmService`) configured with an IPv6 endpoint or receiving a malformed `choices[0]` response.

## Reproduction Steps
**Preconditions**: `LlmClient` instantiated.

1. Call `LlmClient.parse_url("http://[::1]:11434/v1/chat/completions")` and `LlmClient.parse_url("http://[::1]/v1")` (`llm_client.gd:144-166`).
2. Or pass HTTP 200 JSON `{"choices": [null]}` into `LlmClient.chat()` (`llm_client.gd:131-135`), which calls `(choices as Array)[0].get("message", {})` without checking `typeof(...) == TYPE_DICTIONARY`.

**Expected Result**: `parse_url` extracts `host = "::1"` (with `port = 11434` or default port), and `chat()` returns `_fail(...)` cleanly on non-Dictionary `choices[0]`.
**Actual Result**: `parse_url` returns `{host='[::1]', port=11434}` with port and `{host='[:', port=1}` without port; `chat()` raises a GDScript runtime error calling `.get()` on `Nil`/non-Dictionary `choices[0]`.

## Technical Context
- **Likely affected files**:
  - [llm_client.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/llm/llm_client.gd#L131-L166)
- **Related systems**: `LlmService` (`src/gameplay/narrative/llm_service.gd`, parked `#29`)
- **Possible root cause**: Unconditional `hostport.rfind(":")` splits inside IPv6 bracketed literals, and `choices[0]` type is unchecked before `.get()`.
- **Recommended Fix**: Check `typeof((choices as Array)[0]) != TYPE_DICTIONARY` in `chat()`, and handle `[host]` / `[host]:port` bracket syntax before falling back to single-colon `rfind(":")` in `parse_url()`.

## Evidence
- **Logs**:
  - `PROBE_02_LLM_PARSE_URL_IPV6`: `with_port={host='[::1]',port=11434} no_port={host='[:',port=1}`
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #8)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_02_LLM_PARSE_URL_IPV6`)

## Notes
- **[Runtime-Reproduced]**: `LlmClient.parse_url` IPv6 corruption reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_02_LLM_PARSE_URL_IPV6`).
- `LlmClient.chat` non-Dictionary `choices[0]` crash is **[Static-Verified]** at `src/core/llm/llm_client.gd:131-135`.
