"""Antigravity PreToolUse hook: hard-block destructive shell commands and raw GdUnitCmdTool.gd runs.

Mirrors the deny list in .claude/settings.json for Antigravity sessions:
git stash, git reset --hard, git clean -f, git push --force / -f / +refspec,
rm -rf, Remove-Item -Recurse, rmdir /s, plus direct Godot GdUnitCmdTool.gd
invocations (unless targeting a single test method via `-a ..._test.gd:test_...`).

Reads the hook payload (JSON) on stdin, writes {"decision": ...} on stdout.
"allow" hands the call on to the normal permission policy (it does not
auto-approve). Quoted text is blanked first for destructive-command checks,
so a commit message that mentions "git stash" is not blocked; raw segments are
parsed quote-aware for the GdUnitCmdTool.gd check. A guard against accidents,
not against a determined caller: a command hidden inside `bash -c "..."` is
not seen. Fails open (allow) if the payload cannot be read.
"""
import json
import re
import sys

QUOTED = re.compile(r"@'.*?'@|@\".*?\"@|'[^']*'|\"[^\"]*\"", re.S)
SPLIT = re.compile(r"&&|\|\||[;&|\n]")
GIT_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace"}
PS_REMOVE = {"remove-item", "ri", "rm", "rmdir", "rd", "del", "erase"}
ENV_ASSIGN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=.*")
GDUNIT_BLOCK_REASON = (
    "Blocked by .agents/hooks.json: do not invoke GdUnitCmdTool.gd directly. "
    "Use 'python -I tools/run-tests-balanced.py <paths...> --jobs 6' "
    "(combine all target files/folders into one command; see .agents/rules/test-runner.md)."
)


def _git_reason(args):
    i = 0
    while i < len(args) and args[i].startswith("-"):
        i += 2 if args[i] in GIT_OPTS_WITH_VALUE else 1
    if i >= len(args):
        return None
    sub, rest = args[i].lower(), args[i + 1:]
    if sub == "stash":
        return "git stash"
    if sub == "reset" and "--hard" in rest:
        return "git reset --hard"
    if sub == "clean" and any(
        a == "--force" or (re.fullmatch(r"-[a-zA-Z]+", a) and "f" in a) for a in rest
    ):
        return "git clean -f"
    if sub == "push" and any(
        a.startswith("--force") or a.startswith("+")
        or (re.fullmatch(r"-[a-zA-Z]+", a) and "f" in a)
        for a in rest
    ):
        return "git push --force"
    return None


def _segment_reason(tokens):
    while tokens and tokens[0] in ("&", "sudo", "command", "exec"):
        tokens = tokens[1:]
    if not tokens:
        return None
    head = tokens[0].lower().rsplit("/", 1)[-1].rsplit("\\", 1)[-1]
    if head in ("git", "git.exe"):
        return _git_reason(tokens[1:])
    args = tokens[1:]
    low = [a.lower() for a in args]
    if head == "rm":
        short = "".join(a[1:] for a in args if re.fullmatch(r"-[a-zA-Z]+", a))
        if (("r" in short.lower()) and "f" in short) or (
            "--recursive" in low and "--force" in low
        ) or ("--recursive" in low and "f" in short) or ("--force" in low and "r" in short.lower()):
            return "rm -rf"
    if head in PS_REMOVE:
        if any(re.fullmatch(r"-r(e(c(u(r(s(e)?)?)?)?)?)?", a) for a in low):
            return "Remove-Item -Recurse"
        if head in ("rmdir", "rd", "del", "erase") and "/s" in low:
            return head + " /s"
    return None


def _strip_quotes(quoted):
    if quoted.startswith("@'") or quoted.startswith('@"'):
        return quoted[2:-2]
    return quoted[1:-1]


def _iter_raw_segments(command):
    """Yield token lists for each command segment, respecting quotes."""
    tokens = []
    cur = None
    pos = 0
    n = len(command)
    spans = [
        (m.start(), m.end(), _strip_quotes(m.group(0)))
        for m in QUOTED.finditer(command)
    ]
    span_idx = 0
    while pos < n:
        if span_idx < len(spans) and pos == spans[span_idx][0]:
            _, end, text = spans[span_idx]
            if cur is None:
                cur = []
            cur.append(text)
            pos = end
            span_idx += 1
            continue
        limit = spans[span_idx][0] if span_idx < len(spans) else n
        while pos < limit:
            ch = command[pos]
            if command.startswith("&&", pos) or command.startswith("||", pos):
                if cur is not None:
                    tokens.append("".join(cur))
                    cur = None
                if tokens:
                    yield tokens
                    tokens = []
                pos += 2
            elif ch in ";|&\r\n":
                if cur is not None:
                    tokens.append("".join(cur))
                    cur = None
                if tokens:
                    yield tokens
                    tokens = []
                pos += 1
            elif ch.isspace():
                if cur is not None:
                    tokens.append("".join(cur))
                    cur = None
                pos += 1
            else:
                if cur is None:
                    cur = []
                cur.append(ch)
                pos += 1
    if cur is not None:
        tokens.append("".join(cur))
    if tokens:
        yield tokens


def _gdunit_reason(tokens):
    while tokens and (
        tokens[0] in ("&", "sudo", "command", "exec", "env")
        or ENV_ASSIGN.fullmatch(tokens[0])
    ):
        tokens = tokens[1:]
    if not tokens:
        return None
    head = tokens[0].lower().rsplit("/", 1)[-1].rsplit("\\", 1)[-1]
    if "godot" not in head:
        return None
    args = tokens[1:]
    if not any("gdunitcmdtool.gd" in a.lower() for a in args):
        return None
    a_targets = []
    i = 0
    while i < len(args):
        a = args[i]
        low_a = a.lower()
        if low_a in ("-a", "--add"):
            a_targets.append(args[i + 1] if i + 1 < len(args) else "")
            i += 2
            continue
        if low_a.startswith("-a="):
            a_targets.append(a[3:])
        elif low_a.startswith("--add="):
            a_targets.append(a[6:])
        i += 1
    if len(a_targets) == 1 and "_test.gd:test_" in a_targets[0].lower():
        return None
    return GDUNIT_BLOCK_REASON


def check(command):
    blanked = QUOTED.sub(" Q ", command)
    for segment in SPLIT.split(blanked):
        reason = _segment_reason(segment.split())
        if reason:
            return reason
    for tokens in _iter_raw_segments(command):
        reason = _gdunit_reason(tokens)
        if reason:
            return reason
    return None


def main():
    try:
        payload = json.load(sys.stdin)
        call = payload.get("toolCall") or {}
        command = (call.get("args") or {}).get("CommandLine") or ""
        reason = check(command) if call.get("name") == "run_command" else None
    except Exception:  # unreadable payload: do not break every command
        reason = None
    if reason:
        msg = (
            reason
            if reason.startswith("Blocked by ")
            else f"Blocked by .agents/hooks.json: `{reason}` is never allowed in this "
            "repo (shared checkout; see GEMINI.md). Find a non-destructive way or ask the user."
        )
        out = {
            "decision": "deny",
            "reason": msg,
        }
    else:
        out = {"decision": "allow"}
    sys.stdout.write(json.dumps(out))


if __name__ == "__main__":
    main()
