#!/usr/bin/env python3
"""Focused smoke tests for the 32-bit Windows 95/98 executable."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path


binary = Path(sys.argv[1]).resolve()
checks = 0


def run(
    *args: str,
    cwd: Path,
    expected: int = 0,
    input_data: bytes | None = None,
) -> subprocess.CompletedProcess[bytes]:
    global checks
    result = subprocess.run(
        [str(binary), *args],
        cwd=cwd,
        input=input_data,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    checks += 1
    if result.returncode != expected:
        raise SystemExit(
            f"{args}: expected exit {expected}, got {result.returncode}\n"
            f"stdout={result.stdout!r}\nstderr={result.stderr!r}"
        )
    return result


if not binary.is_file():
    raise SystemExit(f"Windows 95 executable not found: {binary}")
if os.name != "nt":
    raise SystemExit("Windows 95 smoke tests must run on Windows (or a Win32-compatible environment).")

with tempfile.TemporaryDirectory(prefix="flatcore95-smoke-") as directory:
    root = Path(directory)
    help_output = run("help", cwd=root).stdout
    if b"Commands:" not in help_output or b"touch" not in help_output:
        raise SystemExit(f"help output did not list the supported commands: {help_output!r}")
    for command in (b"basename", b"dirname", b"stat", b"uptime"):
        if command not in help_output:
            raise SystemExit(f"help output did not include {command.decode()}")
    unknown = run("not-a-command", cwd=root, expected=127)
    if not unknown.stderr:
        raise SystemExit("unknown commands should report an error on stderr")
    run("mkdir", cwd=root, expected=2)

    if run("echo", "Flatcore 95", cwd=root).stdout != b"Flatcore 95\r\n":
        raise SystemExit("echo output mismatch")
    if run("echo", "one", "two words", cwd=root).stdout != b"one two words\r\n":
        raise SystemExit("echo did not tokenize and join quoted arguments")
    if run("echo", 'quoted "value"', cwd=root).stdout != b'quoted "value"\r\n':
        raise SystemExit("argument parsing did not preserve an escaped quote")
    if run("echo", "-n", "no newline", cwd=root).stdout != b"no newline":
        raise SystemExit("echo -n output mismatch")
    if run("echo", cwd=root).stdout != b"\r\n":
        raise SystemExit("echo without arguments should print a newline")
    run("true", cwd=root)
    run("false", cwd=root, expected=1)

    if not run("pwd", cwd=root).stdout:
        raise SystemExit("pwd returned an empty path")
    run("pwd", "unexpected", cwd=root, expected=2)

    if run("basename", "folder/file.txt", cwd=root).stdout != b"file.txt\r\n":
        raise SystemExit("basename output mismatch")
    if run("basename", "folder with spaces/file.txt", cwd=root).stdout != b"file.txt\r\n":
        raise SystemExit("basename did not preserve a quoted path")
    if run("dirname", "folder/file.txt", cwd=root).stdout != b"folder\r\n":
        raise SystemExit("dirname output mismatch")
    if not run("hostname", cwd=root).stdout.strip():
        raise SystemExit("hostname returned an empty name")
    if b"Usage: uptime" not in run("uptime", "--help", cwd=root).stdout:
        raise SystemExit("uptime help output mismatch")
    if not run("uptime", "-p", cwd=root).stdout.startswith(b"up "):
        raise SystemExit("uptime pretty output mismatch")
    if b"UTC" not in run("uptime", "--since", cwd=root).stdout:
        raise SystemExit("uptime --since should report the UTC boot time")

    run("mkdir", "folder with spaces", cwd=root)
    run("mkdir", "multi-dir-one", "multi-dir-two", cwd=root)
    if not (root / "multi-dir-one").is_dir() or not (root / "multi-dir-two").is_dir():
        raise SystemExit("mkdir did not process multiple directory operands")
    file_path = root / "folder with spaces" / "sample.txt"
    file_path.write_bytes(b"flatcore95")
    stat_output = run("stat", "folder with spaces/sample.txt", cwd=root).stdout
    if b"sample.txt" not in stat_output or b"10 bytes" not in stat_output:
        raise SystemExit(f"stat output mismatch: {stat_output!r}")
    if run("cat", "folder with spaces/sample.txt", cwd=root).stdout != b"flatcore95":
        raise SystemExit("cat output mismatch")
    if run("cat", cwd=root, input_data=b"stdin data").stdout != b"stdin data":
        raise SystemExit("cat without operands should copy standard input")
    if run("cat", "-", cwd=root, input_data=b"dash input").stdout != b"dash input":
        raise SystemExit("cat - should copy standard input")
    (root / "cat-first.txt").write_bytes(b"first")
    (root / "cat-second.txt").write_bytes(b"second")
    if run("cat", "cat-first.txt", "cat-second.txt", cwd=root).stdout != b"firstsecond":
        raise SystemExit("cat did not concatenate multiple files")
    run("cat", "missing.txt", cwd=root, expected=1)
    head_input = b"".join(f"line {line}\r\n".encode() for line in range(1, 13))
    head_expected = b"".join(f"line {line}\r\n".encode() for line in range(1, 11))
    (root / "head.txt").write_bytes(head_input)
    if run("head", "head.txt", cwd=root).stdout != head_expected:
        raise SystemExit("head did not limit file output to ten lines")
    if run("head", cwd=root, input_data=head_input).stdout != head_expected:
        raise SystemExit("head without operands should read standard input")
    run("cp", "folder with spaces/sample.txt", "copy.txt", cwd=root)
    if (root / "copy.txt").read_bytes() != b"flatcore95":
        raise SystemExit("cp did not copy file contents")
    run("mv", "copy.txt", "moved.txt", cwd=root)
    if not (root / "moved.txt").is_file() or (root / "copy.txt").exists():
        raise SystemExit("mv did not move the file")
    run("touch", "touched.txt", cwd=root)
    if not (root / "touched.txt").is_file():
        raise SystemExit("touch did not create a file")
    run("touch", "touch-one.txt", "touch-two.txt", cwd=root)
    if not (root / "touch-one.txt").is_file() or not (root / "touch-two.txt").is_file():
        raise SystemExit("touch did not process multiple file operands")
    run("touch", cwd=root, expected=2)
    if b"sample.txt" not in run("ls", "folder with spaces", cwd=root).stdout:
        raise SystemExit("ls did not list the expected file")
    run("rm", "moved.txt", cwd=root)
    run("rm", "touched.txt", "touch-one.txt", "touch-two.txt", cwd=root)
    run("rm", "folder with spaces/sample.txt", cwd=root)
    run("rmdir", "folder with spaces", cwd=root)
    run("rmdir", "multi-dir-one", "multi-dir-two", cwd=root)

print(f"Windows 95 smoke tests passed ({checks} commands).")
