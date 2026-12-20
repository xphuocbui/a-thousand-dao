#!/usr/bin/env python3
"""Unit tests for .agents/hooks/guard_shell.py.

Run: ``python -I -m unittest discover -s tests/unit/tools -p "test_guard_shell.py" -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import pathlib
import subprocess
import sys
import unittest
from unittest import mock

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
AGENTS_DIR = REPO_ROOT / ".agents"
HOOKS_JSON_PATH = AGENTS_DIR / "hooks.json"
GUARD_PATH = AGENTS_DIR / "hooks" / "guard_shell.py"


def _load_guard():
    spec = importlib.util.spec_from_file_location("_test_loaded_guard_shell", GUARD_PATH)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


gs = _load_guard()


def _run_main(raw_stdin: str) -> dict:
    stdout = io.StringIO()
    with mock.patch.object(sys, "stdin", io.StringIO(raw_stdin)):
        with contextlib.redirect_stdout(stdout):
            gs.main()
    return json.loads(stdout.getvalue())


def _tool_payload(command: str, tool_name: str = "run_command") -> str:
    return json.dumps(
        {
            "toolCall": {
                "name": tool_name,
                "args": {"CommandLine": command},
            }
        },
        ensure_ascii=False,
    )


class GuardShellDestructiveTest(unittest.TestCase):
    def test_blocks_destructive_commands(self) -> None:
        cases = [
            ("git stash", "git stash"),
            ("git stash pop", "git stash"),
            ("git -C repo stash", "git stash"),
            ("git --no-pager stash", "git stash"),
            ("FOO=1 git stash", "git stash"),
            ("env git stash", "git stash"),
            ("env -i git stash", "git stash"),
            ("git reset --hard", "git reset --hard"),
            ("git reset --hard HEAD~1", "git reset --hard"),
            ("git 2>&1 reset --hard", "git reset --hard"),
            ("git clean -f", "git clean -f"),
            ("git clean -fd", "git clean -f"),
            ("git clean --force", "git clean -f"),
            ("git push --force", "git push --force"),
            ("git push -f", "git push --force"),
            ("git push origin +main", "git push --force"),
            ("git push --force-with-lease", "git push --force"),
            ("rm -rf build", "rm -rf"),
            ("rm -fr build", "rm -rf"),
            ("rm --recursive --force build", "rm -rf"),
            ("rm --recursive -f build", "rm -rf"),
            ("rm --force -r build", "rm -rf"),
            ("rm -r -f build", "rm -rf"),
            ("rm -Rf build", "rm -rf"),
            ("rm 2>&1 -rf build", "rm -rf"),
            ("Remove-Item -Recurse build", "Remove-Item -Recurse"),
            ("ri -r build", "Remove-Item -Recurse"),
            ("Remove-Item -Rec build", "Remove-Item -Recurse"),
            ("rmdir /s /q build", "rmdir /s"),
            ("rd /s build", "rd /s"),
            ("del /s foo", "del /s"),
            ("erase /s foo", "erase /s"),
            ("git <# note #> stash", "git stash"),
            ("powershell -Command @'\nfoo '@ bar\n'@; git stash", "git stash"),
        ]
        for cmd, expected in cases:
            with self.subTest(cmd=cmd):
                self.assertEqual(gs.check(cmd), expected)

    def test_allows_quoted_and_safe_git_commands(self) -> None:
        allowed = [
            "git status",
            "git push origin feat",
            "git reset --soft HEAD~1",
            "git clean -n",
            'git commit -m "avoid git stash and rm -rf"',
            'git commit -m \'fix "foo; git stash " bar\'',
            'git commit -m "fix \\"foo; git stash\\" bar"',
            'echo "git reset --hard"',
            'echo "Remove-Item -Recurse build"',
            "echo ok # don't; git stash",
            "echo ok <# ; git stash #>",
        ]
        for cmd in allowed:
            with self.subTest(cmd=cmd):
                self.assertIsNone(gs.check(cmd))


class GuardShellGdUnitTest(unittest.TestCase):
    def test_blocks_raw_gdunit_runs(self) -> None:
        denied = [
            "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/",
            "godot --headless 2>&1 -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/",
            "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/foo_test.gd",
            (
                "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd "
                "-a res://tests/foo_test.gd:test_a -a res://tests/foo_test.gd:test_b"
            ),
            "FOO=1 godot.exe --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/",
            'bash -c "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/"',
            'powershell -Command "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/"',
        ]
        for cmd in denied:
            with self.subTest(cmd=cmd):
                self.assertEqual(gs.check(cmd), gs.GDUNIT_BLOCK_REASON)

    def test_allows_single_method_gdunit_and_non_godot(self) -> None:
        allowed = [
            (
                "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd "
                "-a res://tests/foo_test.gd:test_bar"
            ),
            (
                "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd "
                "-a=res://tests/foo_test.gd:test_bar"
            ),
            (
                "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd "
                "--add=res://tests/foo_test.gd:test_bar"
            ),
            "godot --version",
            "godot --headless --path . -s res://tools/qa/crawl_ui.gd",
            "echo GdUnitCmdTool.gd",
        ]
        for cmd in allowed:
            with self.subTest(cmd=cmd):
                self.assertIsNone(gs.check(cmd))


class GuardShellGrepTest(unittest.TestCase):
    def test_blocks_bare_grep_variants(self) -> None:
        denied = [
            "grep foo bar",
            'egrep "a|b" file',
            "fgrep -n x file",
            "GREP foo bar",
            "Egrep foo bar",
            "FGREP foo bar",
            "grep.exe foo bar",
            "egrep.exe -r foo .",
            "fgrep.exe foo bar",
            "/usr/bin/grep -rn foo .",
            r"C:\Git\usr\bin\grep.exe foo",
            r'& "C:\Program Files\Git\usr\bin\grep.exe" foo',
            "cat a | grep foo",
            "Get-Content a.txt | egrep -i x",
            "git status; grep foo",
            "echo hi && egrep -rn x .",
            "grep&&echo ok",
            "false || fgrep bar file",
            "& grep foo",
            "FOO=1 fgrep bar",
            'FOO="a\nb" grep foo',
            "sudo env BAR=2 command exec grep foo",
            "SUDO ENV grep foo",
            "env -i grep foo",
            "env -u HOME -C /tmp grep foo",
            "env -- grep foo",
            "command -p grep foo",
            "command -v grep",
            "command -- grep foo",
            "exec -c -l -a fake grep foo",
            "sudo -u root -g wheel -E -n -- grep foo",
            "time -p grep foo",
            "nohup grep foo bar",
            "timeout 5 grep foo bar",
            "timeout -s KILL -k 2 5s grep foo bar",
            "busybox grep foo bar",
            "busybox egrep foo bar",
            "busybox fgrep foo bar",
            "echo hi\n  grep foo",
            "echo hi\r\ngrep foo",
            "2>/dev/null grep foo",
            "2> /dev/null grep foo",
            ">/dev/null grep foo",
            "<file grep foo",
            "$x = grep foo bar",
            "$x=grep foo bar",
            "if grep -q foo bar; then echo yes; fi",
            "for f in a b; do grep foo $f; done",
            "! grep -q foo bar",
            "if ! grep -q foo bar; then echo no; fi",
            "while grep foo bar; do sleep 1; done",
            "until grep foo bar; do sleep 1; done",
            "if true; then echo ok; else grep foo bar; fi",
            "elif grep foo bar",
            "$(grep foo bar)",
            'echo "$(grep foo bar)"',
            "(grep foo bar)",
            "`grep foo bar`",
            "Get-ChildItem | ForEach-Object { grep foo $_.FullName }",
            "# don't fail\ngrep foo bar",
            "<# don't #> grep foo",
            'echo "foo\\\\" | grep bar',
            'echo "foo``" | grep bar',
            "Select-String -Pattern ''foo|grep bar''",
            'echo @"\nfoo "@ bar\n"@; grep baz',
        ]
        for cmd in denied:
            with self.subTest(cmd=cmd):
                self.assertEqual(gs.check(cmd), gs.GREP_BLOCK_REASON)

    def test_blocks_shell_inline_grep_variants(self) -> None:
        denied = [
            'bash -c "grep foo bar"',
            "bash -c 'egrep -rn x .'",
            'sh -c "fgrep foo"',
            'dash -c "grep foo"',
            'zsh -c "grep foo"',
            'ash -c "grep foo"',
            'ksh -c "grep foo"',
            'git-bash -c "grep foo"',
            'bash -lc "cat a | grep foo"',
            'bash -ec "grep foo"',
            'bash -xc "grep foo"',
            'bash -l -c "grep foo"',
            'bash -euo pipefail -c "grep foo"',
            'bash --login -c "grep foo"',
            'bash -c -- "grep foo"',
            'bash -c - "grep foo"',
            'bash +e -c "grep foo"',
            'bash +o errexit -c "grep foo"',
            'bash --rcfile a.rc -c "grep foo"',
            'bash --init-file a.rc -c "grep foo"',
            'bash --command "grep foo"',
            'bash --command="grep foo"',
            'bash -co pipefail "grep foo"',
            'bash -oc pipefail "grep foo"',
            'bash 2>&1 -c "grep foo"',
            'bash -c "2>&1 grep foo"',
            'bash -c "echo \\"hello world\\" | grep foo"',
            "bash -c 'echo '\\''hello'\\'' | grep foo'",
            'busybox sh -c "grep foo"',
            'busybox ash -c "grep foo"',
            'busybox bash -c "grep foo"',
            'pwsh -c "grep foo"',
            'powershell /c "grep foo"',
            'pwsh -co "grep foo"',
            'pwsh -com "grep foo"',
            'powershell -Command "grep foo"',
            'pwsh --command "grep foo"',
            'pwsh -Command="grep foo"',
            'pwsh -c="grep foo"',
            'pwsh -cwa "grep foo" arg1',
            'pwsh -CommandWithArgs "grep foo" arg1',
            'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "cat a | grep foo"',
            'powershell -Exec Bypass -Command "grep foo"',
            'powershell -Version 5.1 -Command "grep foo"',
            'powershell -PSConsoleFile a.psc1 -Command "grep foo"',
            'pwsh -ConfigurationFile a.pssc -Command "grep foo"',
            'powershell -NoProfile "grep foo bar"',
            "powershell grep foo bar",
            "pwsh -Command grep foo",
            "powershell -NoProfile -Command { grep foo bar }",
            'cmd /c "grep foo"',
            "cmd /K grep foo",
            "wsl grep foo",
            'wsl -d Ubuntu -u root --cd /tmp --exec grep foo',
            'wsl -- bash -c "grep foo"',
            r'& "C:\Program Files\Git\bin\bash.exe" -lc "cat a | fgrep foo"',
            'FOO=1 bash -c "egrep x y"',
            'bash -c "FOO=1 /usr/bin/GREP.EXE -n bar baz"',
            "bash -c grep",
            """bash -c "sh -c 'grep foo'" """,
            """pwsh -Command @'\nbash -c "sh -c 'grep foo'"\n'@""",
            """pwsh -Command @'\r\nbash -c "grep foo"\r\n'@""",
        ]
        for cmd in denied:
            with self.subTest(cmd=cmd):
                self.assertEqual(gs.check(cmd), gs.GREP_BLOCK_REASON)

    def test_grep_recursion_depth_is_bounded(self) -> None:
        # 4 shell layers exceed MAX_SHELL_DEPTH (3), so the innermost grep is not reached.
        deep = """powershell -Command @"\npwsh -Command @'\nbash -c "sh -c 'grep foo'"\n'@\n"@"""
        self.assertIsNone(gs.check(deep))

    def test_allows_safe_grep_mentions_and_git_grep(self) -> None:
        allowed = [
            "git grep foo",
            'git -C repo grep -n "bar"',
            "git log --grep=foo",
            'bash -c "git grep foo"',
            r'bash -c "git grep foo\|grep"',
            'Select-String -Path foo.gd -Pattern "grep"',
            "Select-String -Pattern 'foo''|grep bar'",
            "Select-String -Pattern '''foo|grep bar'''",
            "echo 'a'\\''|grep b'",
            r"echo foo\;grep bar",
            r"echo foo\&grep bar",
            'echo "a `"b; grep foo`" c"',
            'git commit -m "block bare grep and bash -c grep"',
            'echo "do not use grep"',
            """echo "bash -c 'grep foo'" """,
            '''python -I -c "print('grep')"''',
            """python -I -c 'print("a; grep foo")'""",
            "python -I tools/run-tests-balanced.py tests/unit/test_grep_helper.gd",
            '''bash -c "echo 'grep is banned'"''',
            'bash -c "python -I tools/check.py"',
            "bash -c 'echo grep'",
            'bash -c "git status && git grep foo"',
            'bash -c "true" ; git grep foo',
            "bash tools/check_grep.sh",
            'bash script.sh -c "grep foo"',
            "bash -- grep",
            'bash +c "grep foo"',
            "pwsh -File script.ps1 -Command grep",
            "pwsh script.ps1 -Command grep",
            "pwsh -NoProfile",
            "pwsh -Command",
            '''pwsh -Command "Select-String -Path a.gd -Pattern 'grep'"''',
            '''pwsh -Command "echo 'grep is banned'"''',
            'powershell -NoProfile -Command { Select-String -Pattern "a | grep b" file.txt }',
            "powershell -Command @'\nfoo '@ bar\n'@",
            "echo @'\nfoo '@; grep bar\n'@",
            'echo @"\nfoo "@; grep bar\n"@',
            "# don't fail\necho ok",
            "echo ok # note; grep foo",
            "<# grep foo #> echo ok",
            '$x = "grep"',
            'Select-String -Pattern "2>&1" file',
            "busybox ls",
            "bash -c",
        ]
        for cmd in allowed:
            with self.subTest(cmd=cmd):
                self.assertIsNone(gs.check(cmd))


class GuardShellMainTest(unittest.TestCase):
    def test_main_denies_destructive_with_template(self) -> None:
        out = _run_main(_tool_payload("git stash"))
        self.assertEqual(out["decision"], "deny")
        self.assertIn("`git stash` is never allowed", out["reason"])
        self.assertTrue(out["reason"].startswith("Blocked by .agents/hooks.json: "))

    def test_main_denies_bare_grep_verbatim(self) -> None:
        out = _run_main(_tool_payload("grep foo bar"))
        self.assertEqual(out, {"decision": "deny", "reason": gs.GREP_BLOCK_REASON})
        self.assertIn("Select-String", out["reason"])
        self.assertIn("git grep", out["reason"])
        self.assertIn("python -I", out["reason"])
        self.assertIn("read_file", out["reason"])

    def test_main_denies_bash_c_grep_verbatim(self) -> None:
        out = _run_main(_tool_payload('bash -c "cat a | grep foo"'))
        self.assertEqual(out, {"decision": "deny", "reason": gs.GREP_BLOCK_REASON})

    def test_main_denies_gdunit_verbatim(self) -> None:
        cmd = "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/"
        out = _run_main(_tool_payload(cmd))
        self.assertEqual(out, {"decision": "deny", "reason": gs.GDUNIT_BLOCK_REASON})

    def test_main_allows_safe_commands(self) -> None:
        for cmd in ("git status", "git grep foo", "bash -c 'echo grep'"):
            with self.subTest(cmd=cmd):
                self.assertEqual(_run_main(_tool_payload(cmd)), {"decision": "allow"})

    def test_main_ignores_other_tools(self) -> None:
        out = _run_main(_tool_payload("grep foo bar", tool_name="read_file"))
        self.assertEqual(out, {"decision": "allow"})

    def test_main_fails_open_on_malformed_or_unexpected_payloads(self) -> None:
        payloads = [
            "{not valid json",
            "",
            "null",
            "[]",
            "{}",
            '{"toolCall": null}',
            '{"toolCall": {"name": "run_command", "args": {"CommandLine": null}}}',
            '{"toolCall": {"name": "run_command", "args": null}}',
        ]
        for raw in payloads:
            with self.subTest(raw=raw):
                self.assertEqual(_run_main(raw), {"decision": "allow"})


class GuardShellHooksJsonSubprocessTest(unittest.TestCase):
    def test_hooks_json_wiring_and_subprocess_execution(self) -> None:
        config = json.loads(HOOKS_JSON_PATH.read_text(encoding="utf-8"))
        entries = config["guard-shell"]["PreToolUse"]
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]["matcher"], "run_command")
        hook = entries[0]["hooks"][0]
        self.assertEqual(hook["type"], "command")
        self.assertEqual(hook["command"], "python -I hooks/guard_shell.py")

        cases = [
            (
                "git stash",
                {
                    "decision": "deny",
                    "reason": (
                        "Blocked by .agents/hooks.json: `git stash` is never allowed in this "
                        "repo (shared checkout; see GEMINI.md). Find a non-destructive way or ask the user."
                    ),
                },
            ),
            (
                "grep foo bar",
                {"decision": "deny", "reason": gs.GREP_BLOCK_REASON},
            ),
            (
                'bash -c "cat a | grep foo"',
                {"decision": "deny", "reason": gs.GREP_BLOCK_REASON},
            ),
            (
                "godot --headless -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/",
                {"decision": "deny", "reason": gs.GDUNIT_BLOCK_REASON},
            ),
            (
                "git status",
                {"decision": "allow"},
            ),
            (
                'git commit -m "thêm tiếng Việt 中文 — không chặn"',
                {"decision": "allow"},
            ),
            (
                'grep "tiếng Việt 中文" docs/notes.md',
                {"decision": "deny", "reason": gs.GREP_BLOCK_REASON},
            ),
        ]
        for cmd, expected in cases:
            with self.subTest(cmd=cmd):
                proc = subprocess.run(
                    [sys.executable, "-I", "hooks/guard_shell.py"],
                    cwd=AGENTS_DIR,
                    input=_tool_payload(cmd).encode("utf-8"),
                    capture_output=True,
                    check=False,
                    timeout=10,
                )
                self.assertEqual(proc.returncode, 0)
                self.assertEqual(proc.stderr.decode("utf-8", errors="replace"), "")
                self.assertEqual(json.loads(proc.stdout.decode("utf-8")), expected)


if __name__ == "__main__":
    unittest.main()
