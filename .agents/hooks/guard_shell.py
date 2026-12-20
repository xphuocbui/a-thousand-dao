"""Antigravity PreToolUse hook: hard-block destructive shell commands, raw GdUnitCmdTool.gd runs, and bare grep.

Mirrors destructive denies from .claude/settings.json for Antigravity sessions:
git reset --hard, git clean -f, git push --force / -f / +refspec, rm -rf, and
Remove-Item -Recurse.

Adds Antigravity-specific project guards:
git stash, rmdir /s (and rd/del/erase /s), direct Godot GdUnitCmdTool.gd
invocations (unless targeting a single test method via `-a ..._test.gd:test_...`),
and bare grep/egrep/fgrep commands (plus nested shells, subshells, and
ScriptBlocks, which can hang on Windows PowerShell stdin).

Reads the hook payload (UTF-8 JSON) on stdin and writes {"decision": ...} on
stdout. "allow" hands the call on to the normal permission policy (it does not
auto-approve). Commands are lexed with a single-pass, quote-aware state machine
that handles POSIX and PowerShell quoting, here-strings, comments, escapes,
redirections, subshells, and ScriptBlocks, with bounded recursion into nested
shells/blocks. Fails open (allow) if the payload cannot be read.
"""
import json
import re
import sys

GIT_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace"}
PS_REMOVE = {"remove-item", "ri", "rm", "rmdir", "rd", "del", "erase"}
ENV_ASSIGN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=.*", re.S)
PS_VAR_ASSIGN = re.compile(r"^(?:\[[^\]]+\])?\$[A-Za-z_][A-Za-z0-9_:]*$")
PS_VAR_INLINE_ASSIGN = re.compile(r"^(?:\[[^\]]+\])?\$[A-Za-z_][A-Za-z0-9_:]*(\+?=)(.*)$", re.S)
GREP_COMMANDS = {"grep", "egrep", "fgrep"}
POSIX_SHELLS = {"bash", "sh", "dash", "zsh", "ash", "ksh", "git-bash"}
PWSH_SHELLS = {"pwsh", "powershell"}
POSIX_OPTS_WITH_VALUE = {"-o", "+o", "-O", "+O", "--rcfile", "--init-file"}
ENV_OPTS_WITH_VALUE = {"-u", "--unset", "-C", "--chdir", "-S", "--split-string", "-P", "-a", "--argv0"}
SUDO_OPTS_WITH_VALUE = {
    "-u", "--user", "-g", "--group", "-C", "--close-from", "-D", "--chdir",
    "-h", "--host", "-p", "--prompt", "-R", "--chroot", "-r", "--role",
    "-t", "--type", "-T", "--command-timeout", "-U", "--other-user",
}
TIME_OPTS_WITH_VALUE = {"-f", "--format", "-o", "--output"}
TIMEOUT_OPTS_WITH_VALUE = {"-s", "--signal", "-k", "--kill-after"}
WSL_OPTS_WITH_VALUE = {
    "-d", "--distribution", "-u", "--user", "--cd", "--shell-type",
    "--distribution-id", "-t", "--terminate", "--unregister", "--set-default",
}
SHELL_CONTROL_PREFIXES = {"if", "elif", "then", "else", "do", "while", "until", "!"}
PWSH_VALUE_ALIASES = {"ep", "ec", "ea", "if", "of", "ws", "wd", "config", "e"}
PWSH_VALUE_PREFIXES = (
    ("executionpolicy", 2),
    ("encodedcommand", 2),
    ("encodedarguments", 8),
    ("inputformat", 3),
    ("outputformat", 1),
    ("windowstyle", 2),
    ("workingdirectory", 2),
    ("configurationname", 3),
    ("configurationfile", 14),
    ("psconsolefile", 1),
    ("settingsfile", 2),
    ("custompipename", 2),
    ("version", 1),
)
OUTSIDE_BACKSLASH_ESCAPES = set("|;&'\"(){}`#$<> \t\\")
OUTSIDE_BACKTICK_ESCAPES = set("|;&'\"(){}`#$<> \t")
REDIR_STOP_CHARS = set(" \t\r\n;|&(){}<>")
MAX_SHELL_DEPTH = 3

GDUNIT_BLOCK_REASON = (
    "Blocked by .agents/hooks.json: do not invoke GdUnitCmdTool.gd directly. "
    "Use 'python -I tools/run-tests-balanced.py <paths...> --jobs 6' "
    "(combine all target files/folders into one command; see .agents/rules/test-runner.md)."
)
GREP_BLOCK_REASON = (
    "Blocked by .agents/hooks.json: do not run bare grep/egrep/fgrep "
    "(including inside bash -c / sh -c); they can hang on Windows PowerShell stdin. "
    "Use PowerShell 'Select-String', 'git grep', 'python -I', or 'read_file' instead."
)


class _Token:
    __slots__ = ("value", "raw", "quoted", "is_block", "is_redir", "redir_needs_arg")

    def __init__(
        self,
        value,
        raw,
        quoted=False,
        is_block=False,
        is_redir=False,
        redir_needs_arg=False,
    ):
        self.value = value
        self.raw = raw
        self.quoted = quoted
        self.is_block = is_block
        self.is_redir = is_redir
        self.redir_needs_arg = redir_needs_arg


def _match_herestring_open(s, pos):
    """Return (close_delim, body_start) if s[pos:] opens a PowerShell here-string."""
    n = len(s)
    if pos + 2 >= n:
        return None
    pair = s[pos : pos + 2]
    if pair not in ("@'", '@"'):
        return None
    j = pos + 2
    while j < n and s[j] in (" ", "\t"):
        j += 1
    if j < n and s[j] == "\r":
        j += 1
    if j < n and s[j] == "\n":
        close_delim = "'@" if pair == "@'" else '"@'
        return close_delim, j + 1
    return None


def _scan_herestring(s, pos):
    """Scan a PowerShell here-string starting at pos. Closes only at column 0."""
    matched = _match_herestring_open(s, pos)
    assert matched is not None
    close_delim, body_start = matched
    n = len(s)
    cur = body_start
    while cur <= n:
        if s.startswith(close_delim, cur):
            body_end = cur
            if body_end > body_start and s[body_end - 1] == "\n":
                body_end -= 1
                if body_end > body_start and s[body_end - 1] == "\r":
                    body_end -= 1
            return s[body_start:body_end], cur + 2
        nl = s.find("\n", cur)
        if nl == -1:
            return s[body_start:n], n
        cur = nl + 1
    return s[body_start:n], n


def _scan_single_quote(s, pos):
    """Scan a single-quoted string honoring PowerShell doubled '' escapes."""
    n = len(s)
    pos += 1
    out = []
    while pos < n:
        ch = s[pos]
        if ch == "'":
            if pos + 1 < n and s[pos + 1] == "'":
                out.append("'")
                pos += 2
                continue
            return "".join(out), pos + 1
        out.append(ch)
        pos += 1
    return "".join(out), pos


def _scan_double_quote(s, pos, nested):
    """Scan a double-quoted string honoring \\\"/\\\\/\\$, `\"/``/`$, and $(...)."""
    n = len(s)
    pos += 1
    out = []
    while pos < n:
        ch = s[pos]
        if ch == '"':
            return "".join(out), pos + 1
        if ch == "\\" and pos + 1 < n and s[pos + 1] in ('"', "\\", "$"):
            out.append(s[pos + 1])
            pos += 2
            continue
        if ch == "`" and pos + 1 < n and s[pos + 1] in ('"', "`", "$"):
            out.append(s[pos + 1])
            pos += 2
            continue
        if ch == "$" and pos + 1 < n and s[pos + 1] == "(":
            inner, end_pos = _scan_balanced(s, pos + 2, "(", ")")
            if end_pos is not None:
                if nested is not None:
                    nested.append(inner)
                out.append(s[pos:end_pos])
                pos = end_pos
                continue
        out.append(ch)
        pos += 1
    return "".join(out), pos


def _scan_balanced(s, start_pos, open_ch, close_ch):
    """Scan balanced open_ch..close_ch respecting quotes, escapes, and comments."""
    n = len(s)
    pos = start_pos
    depth = 1
    while pos < n:
        if _match_herestring_open(s, pos) is not None:
            _, pos = _scan_herestring(s, pos)
            continue
        if s.startswith("<#", pos):
            end = s.find("#>", pos + 2)
            pos = n if end == -1 else end + 2
            continue
        ch = s[pos]
        if ch == "#" and (pos == start_pos or s[pos - 1] in " \t\r\n;|&({"):
            nl = s.find("\n", pos + 1)
            pos = n if nl == -1 else nl + 1
            continue
        if ch == '"':
            _, pos = _scan_double_quote(s, pos, None)
            continue
        if ch == "'":
            _, pos = _scan_single_quote(s, pos)
            continue
        if ch == "\\" and pos + 1 < n and s[pos + 1] in ('"', "'", "\\", open_ch, close_ch, "`", "#"):
            pos += 2
            continue
        if ch == "`" and pos + 1 < n and s[pos + 1] in ('"', "'", "`", open_ch, close_ch, "#"):
            pos += 2
            continue
        if ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
            if depth == 0:
                return s[start_pos:pos], pos + 1
        pos += 1
    return None, None


def _scan_backtick(s, pos):
    """Classify a backtick outside quotes: line continuation, subshell, or none."""
    n = len(s)
    j = pos + 1
    while j < n and s[j] in (" ", "\t"):
        j += 1
    if j < n and s[j] == "\r":
        j += 1
    if j < n and s[j] == "\n":
        return "cont", None, j + 1
    # Scan for matching closing backtick.
    j = pos + 1
    out = []
    while j < n:
        ch = s[j]
        if ch == "`":
            return "subshell", "".join(out), j + 1
        if ch == "\\" and j + 1 < n and s[j + 1] in ("`", "\\", "$"):
            out.append(s[j + 1])
            j += 2
            continue
        if ch == '"':
            start = j
            _, j = _scan_double_quote(s, j, None)
            out.append(s[start:j])
            continue
        if ch == "'":
            start = j
            _, j = _scan_single_quote(s, j)
            out.append(s[start:j])
            continue
        out.append(ch)
        j += 1
    return "none", None, None


def _consume_redir_target(s, pos, nested):
    """Consume an attached redirection target (stopping at whitespace/operators)."""
    n = len(s)
    start = pos
    while pos < n:
        ch = s[pos]
        if ch in REDIR_STOP_CHARS:
            break
        if ch == '"':
            _, pos = _scan_double_quote(s, pos, nested)
        elif ch == "'":
            _, pos = _scan_single_quote(s, pos)
        elif ch == "\\" and pos + 1 < n and s[pos + 1] in OUTSIDE_BACKSLASH_ESCAPES:
            pos += 2
        else:
            pos += 1
    return pos, pos > start


def _lex_segments(command):
    """Yield (tokens, nested_blocks) for each command segment."""
    n = len(command)
    pos = 0
    tokens = []
    nested = []
    cur_val = None
    cur_start = 0
    cur_quoted = False

    def flush_token():
        nonlocal cur_val, cur_start, cur_quoted
        if cur_val is not None:
            tokens.append(
                _Token(
                    value="".join(cur_val),
                    raw=command[cur_start:pos],
                    quoted=cur_quoted,
                )
            )
            cur_val = None
            cur_quoted = False

    def flush_segment():
        nonlocal tokens, nested
        flush_token()
        if tokens or nested:
            seg = (tokens, nested)
            tokens = []
            nested = []
            return seg
        return None

    while pos < n:
        ch = command[pos]

        # PowerShell block comment <# ... #>
        if command.startswith("<#", pos):
            flush_token()
            end = command.find("#>", pos + 2)
            pos = n if end == -1 else end + 2
            continue

        # Line comment # ... when # starts a token
        if ch == "#" and cur_val is None:
            nl = command.find("\n", pos + 1)
            pos = n if nl == -1 else nl
            continue

        # PowerShell here-string @'...\n'@ or @"...\n"@
        if _match_herestring_open(command, pos) is not None:
            if cur_val is None:
                cur_val = []
                cur_start = pos
            text, end_pos = _scan_herestring(command, pos)
            cur_val.append(text)
            cur_quoted = True
            pos = end_pos
            continue

        # Double-quoted string
        if ch == '"':
            if cur_val is None:
                cur_val = []
                cur_start = pos
            text, end_pos = _scan_double_quote(command, pos, nested)
            cur_val.append(text)
            cur_quoted = True
            pos = end_pos
            continue

        # Single-quoted string
        if ch == "'":
            if cur_val is None:
                cur_val = []
                cur_start = pos
            text, end_pos = _scan_single_quote(command, pos)
            cur_val.append(text)
            cur_quoted = True
            pos = end_pos
            continue

        # Backslash escape or line continuation outside quotes
        if ch == "\\" and pos + 1 < n:
            nxt = command[pos + 1]
            if nxt == "\n":
                pos += 2
                continue
            if nxt == "\r" and pos + 2 < n and command[pos + 2] == "\n":
                pos += 3
                continue
            if nxt in OUTSIDE_BACKSLASH_ESCAPES:
                if cur_val is None:
                    cur_val = []
                    cur_start = pos
                cur_val.append(nxt)
                pos += 2
                continue

        # Backtick outside quotes: PS line continuation, bash subshell, or PS escape
        if ch == "`":
            kind, inner, end_pos = _scan_backtick(command, pos)
            if kind == "cont":
                flush_token()
                pos = end_pos
                continue
            if kind == "subshell":
                if cur_val is None:
                    cur_val = []
                    cur_start = pos
                nested.append(inner)
                cur_val.append(command[pos:end_pos])
                pos = end_pos
                continue
            if pos + 1 < n and command[pos + 1] in OUTSIDE_BACKTICK_ESCAPES:
                if cur_val is None:
                    cur_val = []
                    cur_start = pos
                cur_val.append(command[pos + 1])
                pos += 2
                continue

        # Command/array subexpression $(...) or @(...)
        if ch in ("$", "@") and pos + 1 < n and command[pos + 1] == "(":
            inner, end_pos = _scan_balanced(command, pos + 2, "(", ")")
            if end_pos is not None:
                if cur_val is None:
                    cur_val = []
                    cur_start = pos
                nested.append(inner)
                cur_val.append(command[pos:end_pos])
                pos = end_pos
                continue

        # Process substitution <(...) or >(...)
        if ch in ("<", ">") and pos + 1 < n and command[pos + 1] == "(":
            flush_token()
            inner, end_pos = _scan_balanced(command, pos + 2, "(", ")")
            if end_pos is not None:
                nested.append(inner)
                tokens.append(_Token(value=command[pos:end_pos], raw=command[pos:end_pos]))
                pos = end_pos
                continue

        # Subshell / grouping (...) at token start
        if ch == "(" and cur_val is None:
            inner, end_pos = _scan_balanced(command, pos + 1, "(", ")")
            if end_pos is not None:
                nested.append(inner)
                tokens.append(_Token(value=command[pos:end_pos], raw=command[pos:end_pos]))
                pos = end_pos
                continue

        # ScriptBlock / command group {...} at token start
        if ch == "{" and cur_val is None:
            inner, end_pos = _scan_balanced(command, pos + 1, "{", "}")
            if end_pos is not None:
                nested.append(inner)
                tokens.append(
                    _Token(
                        value=inner,
                        raw=command[pos:end_pos],
                        is_block=True,
                    )
                )
                pos = end_pos
                continue

        # Redirections: [fd]>..., [fd]<..., &>...
        if ch in (">", "<") or (ch == "&" and pos + 1 < n and command[pos + 1] == ">"):
            if (
                ch in (">", "<")
                and cur_val is not None
                and not cur_quoted
                and all(c in "0123456789*" for c in "".join(cur_val))
            ):
                redir_start = cur_start
                cur_val = None
            else:
                flush_token()
                redir_start = pos
            if ch == "&":
                pos += 2
                if pos < n and command[pos] == ">":
                    pos += 1
            elif ch == ">":
                pos += 1
                if pos < n and command[pos] in (">", "|", "&"):
                    pos += 1
            else:  # "<"
                pos += 1
                if pos < n and command[pos] == "<":
                    pos += 1
                    if pos < n and command[pos] in ("-", "<"):
                        pos += 1
                elif pos < n and command[pos] in (">", "&"):
                    pos += 1
            pos, has_target = _consume_redir_target(command, pos, nested)
            raw_redir = command[redir_start:pos]
            tokens.append(
                _Token(
                    value=raw_redir,
                    raw=raw_redir,
                    is_redir=True,
                    redir_needs_arg=not has_target,
                )
            )
            continue

        # Segment separators: &&, ||, ;, |, &, \r, \n
        if command.startswith("&&", pos) or command.startswith("||", pos):
            seg = flush_segment()
            if seg is not None:
                yield seg
            pos += 2
            continue
        if ch in ";|&\r\n":
            seg = flush_segment()
            if seg is not None:
                yield seg
            pos += 1
            continue

        # Horizontal whitespace
        if ch.isspace():
            flush_token()
            pos += 1
            continue

        # Regular character
        if cur_val is None:
            cur_val = []
            cur_start = pos
        cur_val.append(ch)
        pos += 1

    seg = flush_segment()
    if seg is not None:
        yield seg


def _strip_redirections(tokens):
    out = []
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        if tok.is_redir:
            i += 2 if tok.redir_needs_arg else 1
            continue
        out.append(tok)
        i += 1
    return out


def _exec_name(token):
    name = token.lower().rsplit("/", 1)[-1].rsplit("\\", 1)[-1]
    if name.endswith(".exe"):
        name = name[:-4]
    return name


def _skip_opts(tokens, start, opts_with_value):
    i = start
    while i < len(tokens):
        a = tokens[i].value
        if a == "--":
            return i + 1
        if a in opts_with_value:
            i += 2
            continue
        if a.startswith("-") and len(a) > 1:
            i += 1
            continue
        break
    return i


def _strip_wrappers(tokens):
    while tokens:
        t0 = tokens[0]
        v0 = t0.value
        low0 = v0.lower()

        # Leading redirections (defensive if caller did not pre-strip)
        if t0.is_redir:
            tokens = tokens[2:] if t0.redir_needs_arg else tokens[1:]
            continue

        # PowerShell assignment: `$x = cmd` / `$x += cmd` / `$x=cmd` / `[string]$x = cmd`
        if (
            not t0.quoted
            and PS_VAR_ASSIGN.fullmatch(v0)
            and len(tokens) >= 2
            and not tokens[1].quoted
            and tokens[1].value in ("=", "+=")
        ):
            rest = tokens[2:]
            if not rest:
                return []
            # Assigning a quoted string literal (e.g. `$x = "grep"`) is not execution.
            if rest[0].quoted and not rest[0].is_block:
                return []
            tokens = rest
            continue
        if not t0.quoted:
            m_ps = PS_VAR_INLINE_ASSIGN.fullmatch(v0)
            if m_ps:
                rhs = m_ps.group(2)
                if rhs:
                    tokens = [_Token(value=rhs, raw=rhs)] + tokens[1:]
                else:
                    rest = tokens[1:]
                    if not rest or (rest[0].quoted and not rest[0].is_block):
                        return []
                    tokens = rest
                continue

        # POSIX environment variable assignment: `FOO=1 cmd` (including multiline values)
        if not t0.raw.startswith(("'", '"')) and ENV_ASSIGN.fullmatch(v0):
            tokens = tokens[1:]
            continue

        # Shell control-flow prefixes: `if`, `elif`, `then`, `else`, `do`, `while`, `until`, `!`
        if not t0.quoted and low0 in SHELL_CONTROL_PREFIXES:
            tokens = tokens[1:]
            continue

        # Call operator `&`
        if not t0.quoted and v0 == "&":
            tokens = tokens[1:]
            continue

        head = _exec_name(v0)
        if head == "nohup":
            tokens = tokens[1:]
            continue
        if head == "env":
            i = 1
            while i < len(tokens):
                a = tokens[i].value
                if a == "--":
                    i += 1
                    break
                if a in ENV_OPTS_WITH_VALUE:
                    i += 2
                    continue
                if a == "-" or (a.startswith("-") and len(a) > 1):
                    i += 1
                    continue
                break
            tokens = tokens[i:]
            continue
        if head == "command":
            i = _skip_opts(tokens, 1, ())
            tokens = tokens[i:]
            continue
        if head == "exec":
            i = 1
            while i < len(tokens):
                a = tokens[i].value
                if a == "--":
                    i += 1
                    break
                if a == "-a" or (a.startswith("-") and not a.startswith("--") and a.endswith("a")):
                    i += 2
                    continue
                if a.startswith("-") and len(a) > 1:
                    i += 1
                    continue
                break
            tokens = tokens[i:]
            continue
        if head == "sudo":
            i = _skip_opts(tokens, 1, SUDO_OPTS_WITH_VALUE)
            tokens = tokens[i:]
            continue
        if head == "time":
            i = _skip_opts(tokens, 1, TIME_OPTS_WITH_VALUE)
            tokens = tokens[i:]
            continue
        if head == "timeout":
            i = _skip_opts(tokens, 1, TIMEOUT_OPTS_WITH_VALUE)
            # Skip required <duration> positional argument.
            if i < len(tokens):
                i += 1
            tokens = tokens[i:]
            continue
        break
    return tokens


def _git_reason(args):
    i = 0
    while i < len(args) and args[i].startswith("-"):
        i += 2 if args[i] in GIT_OPTS_WITH_VALUE else 1
    if i >= len(args):
        return None
    sub, rest = args[i].lower(), args[i + 1 :]
    if sub == "stash":
        return "git stash"
    if sub == "reset" and "--hard" in rest:
        return "git reset --hard"
    if sub == "clean" and any(
        a == "--force" or (re.fullmatch(r"-[a-zA-Z]+", a) and "f" in a) for a in rest
    ):
        return "git clean -f"
    if sub == "push" and any(
        a.startswith("--force")
        or a.startswith("+")
        or (re.fullmatch(r"-[a-zA-Z]+", a) and "f" in a)
        for a in rest
    ):
        return "git push --force"
    return None


def _segment_reason(tokens):
    if not tokens:
        return None
    head = _exec_name(tokens[0].value)
    args = [t.value for t in tokens[1:]]
    if head == "git":
        return _git_reason(args)
    low = [a.lower() for a in args]
    if head == "rm":
        short = "".join(a[1:] for a in args if re.fullmatch(r"-[a-zA-Z]+", a))
        if (
            (("r" in short.lower()) and "f" in short)
            or ("--recursive" in low and "--force" in low)
            or ("--recursive" in low and "f" in short)
            or ("--force" in low and "r" in short.lower())
        ):
            return "rm -rf"
    if head in PS_REMOVE:
        if any(re.fullmatch(r"-r(e(c(u(r(s(e)?)?)?)?)?)?", a) for a in low):
            return "Remove-Item -Recurse"
        if head in ("rmdir", "rd", "del", "erase") and "/s" in low:
            return head + " /s"
    return None


def _gdunit_reason(tokens):
    if not tokens:
        return None
    head = _exec_name(tokens[0].value)
    if "godot" not in head:
        return None
    args = [t.value for t in tokens[1:]]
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


def _grep_reason(tokens):
    if not tokens:
        return None
    head = _exec_name(tokens[0].value)
    if head in GREP_COMMANDS:
        return GREP_BLOCK_REASON
    if head == "busybox" and len(tokens) >= 2 and _exec_name(tokens[1].value) in GREP_COMMANDS:
        return GREP_BLOCK_REASON
    return None


def _posix_shell_commands(args):
    has_c = False
    i = 0
    while i < len(args):
        a = args[i].value
        if a in ("--", "-"):
            return [args[i + 1].value] if has_c and i + 1 < len(args) else []
        if a in POSIX_OPTS_WITH_VALUE:
            i += 2
            continue
        if a.startswith("--command="):
            return [a.split("=", 1)[1]]
        if a == "--command":
            return [args[i + 1].value] if i + 1 < len(args) else []
        if a.startswith("--"):
            i += 1
            continue
        if len(a) > 1 and a[0] in ("-", "+"):
            flags = a[1:]
            if a[0] == "-" and "c" in flags:
                has_c = True
            i += 1 + flags.count("o") + flags.count("O")
            continue
        return [a] if has_c else []
    return []


def _join_inline_tokens(rest):
    if not rest:
        return []
    if len(rest) == 1:
        tok = rest[0]
        if tok.is_block:
            return [tok.raw[1:-1]]
        return [tok.value]
    return [" ".join(t.raw[1:-1] if t.is_block else t.raw for t in rest)]


def _is_pwsh_command_opt(opt):
    return (
        opt == "c"
        or (len(opt) >= 2 and "command".startswith(opt))
    )


def _is_pwsh_cwa_opt(opt):
    return opt == "cwa" or (len(opt) >= 8 and "commandwithargs".startswith(opt))


def _is_pwsh_file_opt(opt):
    return len(opt) >= 1 and "file".startswith(opt)


def _is_pwsh_value_opt(opt):
    if opt in PWSH_VALUE_ALIASES:
        return True
    return any(len(opt) >= min_len and full.startswith(opt) for full, min_len in PWSH_VALUE_PREFIXES)


def _pwsh_shell_commands(args):
    i = 0
    while i < len(args):
        tok = args[i]
        a = tok.value
        is_switch = False
        if a.startswith("--") and len(a) > 2:
            opt_raw = a[2:]
            is_switch = True
        elif a.startswith("-") and len(a) > 1:
            opt_raw = a[1:]
            is_switch = True
        elif a.startswith("/") and len(a) > 1 and "/" not in a[1:]:
            opt_raw = a[1:]
            is_switch = True

        if is_switch:
            if "=" in opt_raw:
                key, val = opt_raw.split("=", 1)
                low_key = key.lower()
                if _is_pwsh_file_opt(low_key):
                    return []
                if _is_pwsh_command_opt(low_key) or _is_pwsh_cwa_opt(low_key):
                    return [val] if val else []
                i += 1
                continue
            low_opt = opt_raw.lower()
            if _is_pwsh_file_opt(low_opt):
                return []
            if _is_pwsh_cwa_opt(low_opt):
                return _join_inline_tokens(args[i + 1 : i + 2])
            if _is_pwsh_command_opt(low_opt):
                return _join_inline_tokens(args[i + 1 :])
            if _is_pwsh_value_opt(low_opt):
                i += 2
                continue
            i += 1
            continue

        # First positional argument: .ps1 runs a script file, anything else is inline command.
        if a.lower().endswith(".ps1"):
            return []
        return _join_inline_tokens(args[i:])
    return []


def _cmd_shell_commands(args):
    i = 0
    while i < len(args):
        low_a = args[i].value.lower()
        if low_a in ("/c", "/k"):
            return _join_inline_tokens(args[i + 1 :])
        if low_a.startswith("/"):
            i += 1
            continue
        return []
    return []


def _wsl_shell_commands(args):
    i = 0
    while i < len(args):
        a = args[i].value
        low_a = a.lower()
        if low_a in ("--exec", "-e", "--"):
            return _join_inline_tokens(args[i + 1 :])
        if low_a in WSL_OPTS_WITH_VALUE:
            i += 2
            continue
        if a.startswith("-"):
            i += 1
            continue
        return _join_inline_tokens(args[i:])
    return []


def _shell_inline_commands(head, args):
    if head in POSIX_SHELLS:
        return _posix_shell_commands(args)
    if head == "busybox" and args and _exec_name(args[0].value) in ("sh", "ash", "bash"):
        return _posix_shell_commands(args[1:])
    if head in PWSH_SHELLS:
        return _pwsh_shell_commands(args)
    if head == "cmd":
        return _cmd_shell_commands(args)
    if head == "wsl":
        return _wsl_shell_commands(args)
    return []


def _check_raw_command(command, depth=0):
    for raw_tokens, nested_blocks in _lex_segments(command):
        clean = _strip_redirections(raw_tokens)
        tokens = _strip_wrappers(clean)
        if tokens:
            reason = _segment_reason(tokens)
            if reason:
                return reason
            reason = _gdunit_reason(tokens)
            if reason:
                return reason
            reason = _grep_reason(tokens)
            if reason:
                return reason
        if depth >= MAX_SHELL_DEPTH:
            continue
        subcommands = []
        if tokens:
            head = _exec_name(tokens[0].value)
            subcommands.extend(_shell_inline_commands(head, tokens[1:]))
        for blk in nested_blocks:
            if blk not in subcommands:
                subcommands.append(blk)
        for nested in subcommands:
            reason = _check_raw_command(nested, depth + 1)
            if reason:
                return reason
    return None


def check(command):
    return _check_raw_command(command, 0)


def main():
    try:
        raw = (
            sys.stdin.buffer.read().decode("utf-8")
            if hasattr(sys.stdin, "buffer")
            else sys.stdin.read()
        )
        payload = json.loads(raw)
        if not isinstance(payload, dict):
            reason = None
        else:
            call = payload.get("toolCall")
            if not isinstance(call, dict) or call.get("name") != "run_command":
                reason = None
            else:
                args = call.get("args")
                command = args.get("CommandLine") if isinstance(args, dict) else None
                reason = check(command) if isinstance(command, str) and command else None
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
