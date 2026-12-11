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


def run(*args: str, cwd: Path, expected: int = 0) -> subprocess.CompletedProcess[bytes]:
    global checks
    result = subprocess.run(
        [str(binary), *args],
        cwd=cwd,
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
    run("true", cwd=root)
    run("false", cwd=root, expected=1)

    if not run("pwd", cwd=root).stdout:
        raise SystemExit("pwd returned an empty path")

    if run("basename", "folder/file.txt", cwd=root).stdout != b"file.txt\r\n":
        raise SystemExit("basename output mismatch")
    if run("dirname", "folder/file.txt", cwd=root).stdout != b"folder\r\n":
        raise SystemExit("dirname output mismatch")
    if not run("hostname", cwd=root).stdout.strip():
        raise SystemExit("hostname returned an empty name")
    if b"Usage: uptime" not in run("uptime", "--help", cwd=root).stdout:
        raise SystemExit("uptime help output mismatch")
    if not run("uptime", "-p", cwd=root).stdout.startswith(b"up "):
        raise SystemExit("uptime pretty output mismatch")

    run("mkdir", "folder with spaces", cwd=root)
    file_path = root / "folder with spaces" / "sample.txt"
    file_path.write_bytes(b"flatcore95")
    stat_output = run("stat", "folder with spaces/sample.txt", cwd=root).stdout
    if b"sample.txt" not in stat_output or b"10 bytes" not in stat_output:
        raise SystemExit(f"stat output mismatch: {stat_output!r}")
    if run("cat", "folder with spaces/sample.txt", cwd=root).stdout != b"flatcore95":
        raise SystemExit("cat output mismatch")
    run("cat", "missing.txt", cwd=root, expected=1)
    run("cp", "folder with spaces/sample.txt", "copy.txt", cwd=root)
    if (root / "copy.txt").read_bytes() != b"flatcore95":
        raise SystemExit("cp did not copy file contents")
    run("mv", "copy.txt", "moved.txt", cwd=root)
    if not (root / "moved.txt").is_file() or (root / "copy.txt").exists():
        raise SystemExit("mv did not move the file")
    run("touch", "touched.txt", cwd=root)
    if not (root / "touched.txt").is_file():
        raise SystemExit("touch did not create a file")
    if b"sample.txt" not in run("ls", "folder with spaces", cwd=root).stdout:
        raise SystemExit("ls did not list the expected file")
    run("rm", "moved.txt", cwd=root)
    run("rm", "touched.txt", cwd=root)
    run("rm", "folder with spaces/sample.txt", cwd=root)
    run("rmdir", "folder with spaces", cwd=root)

print(f"Windows 95 smoke tests passed ({checks} commands).")
